#ifndef WORKLOAD_RT_H
#define WORKLOAD_RT_H

#define SHARED __attribute__((section(".shared"), aligned(64)))

static inline void trace_on(void)
{
    register long a7 asm("a7") = 1;
    asm volatile("ecall" : : "r"(a7) : "memory");
}

static inline void trace_off(void)
{
    register long a7 asm("a7") = 2;
    asm volatile("ecall" : : "r"(a7) : "memory");
}

/* GCC may emit calls to these for struct copies and zeroing. */
void *memcpy(void *dst, const void *src, unsigned long n);
void *memset(void *dst, int c, unsigned long n);

#endif
