# Litmus 测试：原理、在本项目里的实现和结果

## 1. Litmus 测试是什么

Litmus 测试是一种很小的并发程序：通常只有 2～4 个线程，每个线程 1～3 条访存指令，再规定一个**禁止结果**（forbidden outcome）。它问的不是"读回的数据对不对"，而是：

> 在某种内存模型下，这个结果**能不能被观察到**？

跑成千上万次，每次随机调整线程起跑时间、cache 初始状态和访存延迟，统计所有出现过的结果。只要禁止结果出现一次，就说明硬件违反了它承诺的内存模型。

学术界（Alglave、Sarkar、Sewell 的 herd/diy 工具链）和工业界（ARM、RISC-V 的内存模型规范）都用这套方法来**定义**和**验证**内存模型。

## 2. 经典 pattern

记号：`x`、`y` 是不同 cache line 上的地址，初值都是 0；`r0`、`r1` 是寄存器。

### MP（Message Passing，消息传递）

```
T0: W x=1 ; W y=1        T1: R y→r0 ; R x→r1
禁止：r0=1 && r1=0
```

T0 先写数据 x，再写标志 y；T1 先读标志，再读数据。如果 T1 看到了标志却没看到数据，"生产者/消费者"模式就失效了。

- SC 和 TSO（x86）：禁止
- RVWMO 和 ARM（不加 fence 时）：**允许**。两边分别需要用 `fence w,w` 和 `fence r,r` 来保证顺序
- 观察到它需要 **W→W 或 R→R 重排**

### SB（Store Buffering，存储缓冲）

```
T0: W x=1 ; R y→r0       T1: W y=1 ; R x→r1
禁止（SC 下）：r0=0 && r1=0
```

两个核都先写后读，结果都读到对方的旧值。

- SC：禁止
- **TSO 允许**：store buffer 让 store 还没全局可见时，后面的 load 就先执行了，也就是 W→R 重排
- 这是 x86 唯一允许的重排，所以 Dekker / Peterson 锁在 x86 上必须加 `mfence`

### LB（Load Buffering）

```
T0: R x→r0 ; W y=1       T1: R y→r1 ; W x=1
禁止：r0=1 && r1=1
```

每个 load 都读到了对方线程里排在它"后面"的 store。观察到它需要 R→W 重排。RVWMO 在规范上允许，但实际硬件几乎不会出现。

### 2+2W、S、R

这三个都是两个写者的变体，分别检验 W→W、W→R、R→W 的组合。

### Co* 系列（单地址一致性，coherence）

| 测试 | 程序 | 禁止 |
|---|---|---|
| CoRR | T0: W x=1；T1: R x, R x | 先读到新值，再读到旧值 |
| CoWW | T0: W x=1, W x=2 | 最终值不是 2 |
| CoRW | T0: R x, W x=1；T1: W x=2 | 读到 2 而且最终值是 2 |
| CoWR | T0: W x=1, R x；T1: W x=2 | 读不到自己写的值，或读到更早的值 |

**所有主流内存模型（SC、TSO、RVWMO、ARMv8）都禁止 Co\* 违例。** 单地址上的写必须有一个全局一致的顺序，叫 coherence order，而且每个核看到的顺序都要和它一致。Co\* 失败一定是 cache 一致性协议的 bug，不存在"内存模型允许"的说法。

### IRIW、WRC（多拷贝原子性，multi-copy atomicity）

```
IRIW: T0: W x=1   T1: W y=1   T2: R x, R y   T3: R y, R x
禁止：T2 看到 x=1,y=0，同时 T3 看到 y=1,x=0
```

这个测试问的是：两个观察者能不能对两个独立写的先后顺序产生分歧？如果写对所有核是同时可见的（多拷贝原子），就不可能分歧。RVWMO 和 ARMv8 都要求多拷贝原子性，POWER 不要求。**IRIW 需要 4 个线程、WRC 需要 3 个，本项目只有 2 个核，所以无法直接测。** 文档里只做论证：本设计的 store 要等 Directory 把所有其他副本 INV 掉、收齐 ACK 之后才完成，写在完成的那一刻对所有核同时可见，天然满足多拷贝原子性。

## 3. 为什么它能体现"对一致性和内存模型边界的理解"

面试里最容易混淆的两个概念是：

| | Cache Coherence（一致性） | Memory Consistency（内存模型） |
|---|---|---|
| 管什么 | **单个地址**上所有写的顺序 | **不同地址**之间访存的可见顺序 |
| 谁负责 | Cache 协议（MESI/Directory） | Cache 协议 + LSU 发射/完成策略 + store buffer + fence |
| 本项目对应测试 | CoRR/CoWW/CoRW/CoWR | MP/SB/LB/2+2W/S/R |

关键点：**MESI 协议本身只保证 coherence**。整个系统最终表现成 SC、TSO 还是更弱的模型，取决于 LSU 怎么发射和完成访存。所以本项目的 litmus 框架把这个"边界"做成了一个显式参数，即**发射模式**：

- `blocking`：LSU 等上一个响应回来才发下一个。系统应该是 **SC**，任何禁止结果都不能出现。
- `pipelined`：LSU 在上一个请求被接收后立刻发下一个。hit-under-miss 会让一个 read hit 先于更早的 read miss 完成，所以硬件可能出现 **RR 重排**；store 仍然会阻塞控制器，所以 WW、WR、RW 都不应该出现。

每个测试都标注了"需要哪种重排才能观察到禁止结果"（`allowed_by`）。断言规则只有一条：禁止结果只有在当前模式允许的重排集合与 `allowed_by` 有交集时才可以出现，**Co\* 在任何模式下都不能出现**。

这样一来，测试结果就可以写成一句话：**"本设计在阻塞发射下是 SC，在流水发射下最多是 SC+RR，单地址 coherence 在两种模式下都成立。"** 这比"跑了 N 个随机测试都通过"要精确得多。

## 4. 实现

- `dv/sequences/litmus.py`：测试目录（10 个测试）和驱动引擎。两个核各自独立执行自己的程序，不像 `access_pair` 那样在两核之间设屏障。每次迭代都随机化以下内容：
  - 每个地址的 MESI 初始状态（I / S / E0 / E1 / M0 / M1，通过预访问建立）
  - 两核的起跑偏移（−12～+12 拍）和每条指令之间的间隔
  - 后端内存延迟（1/2/4/8/16）
  - 每次迭代都用新的 cache line，所以长时间运行后 set 会被填满，替换路径也会被触发
- `tests/coherence/test_litmus_suite.py`：10 个测试 × 2 种模式，每组默认 120 次（`LITMUS_ITERS` 可调），结果直方图写入 `reports/litmus/litmus_results.json`。
- `scripts/litmus_report.py`：生成 `reports/litmus/litmus_summary.md`。
- 任何失败都会打印**可精确重放的 plan**（初始状态、偏移、延迟、间隔、地址）。`LitmusRunner.run_once(test, mode, plan=...)` 可以单独重放。

运行：`make coherence_python_litmus`（默认每组 300 次）。

## 5. 结果和它抓到的 bug

300 次 × 20 组全部通过（`reports/litmus/litmus_summary.md`）。每组都观察到 3～4 种合法结果，说明随机化确实探索到了不同的交织顺序。

开发这个框架的过程中抓到了 **2 个真实 RTL bug**，详见 `docs/bug_case_studies.md` 的案例 4 和 5：

1. **hit-under-miss 旁路越过了在途的 store**（pipelined 模式下的 CoWR/SB/R）。同一 line 上会读到自己 store 之前的旧值，接着 array 报 protocol error，store 响应永远不返回。这是前一轮性能优化引入的回归问题。
2. **stale Upgrade 在满 set 中 refill 时死锁**（blocking 模式下的 S 测试，大约第 190 次迭代才出现）。这个 bug 在 v1.0.1 中就已经存在，只在"set 已满 + 两个 Upgrade 竞争"时触发。

还有一个值得写进面试故事的观察：pipelined 模式下 MP 的禁止结果理论上可能出现，但 300 次里一次都没观察到。原因是 read bypass 只能读到当时仍然有效的值，而写者的 store 必须先 INV 掉读者的副本才能完成。要观察到 MP 违例，必须让读者的 GetS 在 L1 接收之后、到达 Directory 之前被延迟足够久。"允许"不等于"容易出现"，这正是 litmus 需要大量迭代、还需要针对性地偏置时序的原因。

## 6. 边界（诚实说明）

- 只有 2 个核，所以 IRIW 和 WRC 无法直接测，多拷贝原子性只做了论证（见第 2 节）。
- CPU 接口没有 fence 和原子指令（AMO/LR/SC），所以无法测"加 fence 后禁止结果消失"这一类测试。
- litmus 验证的是 cache 子系统在给定 LSU 发射策略下的行为，不是完整的 RVWMO 合规性证明。
