/* Private streaming copy + reduction: sequential lines, L1-capacity bound. */
#include "../common/rt.h"
#define N 1024                       /* 8 KiB per array */
static long src[N] __attribute__((aligned(64)));
static long dst[N] __attribute__((aligned(64)));

int main(long core)
{
    for (int i = 0; i < N; i++)
        src[i] = i * 7 + core;
    trace_on();
    for (int i = 0; i < N; i++)
        dst[i] = src[i] + 1;
    long sum = 0;
    for (int i = 0; i < N; i++)
        sum += dst[i];
    trace_off();
    long expect = 0;
    for (int i = 0; i < N; i++)
        expect += i * 7 + core + 1;
    return sum == expect ? 0 : 1;
}
