/* Both cores update one shared 16-bin histogram (two lines) with plain
 * load/add/store: true and false write sharing, constant ownership
 * migration. Without atomics, lost updates are legal; the replay checks
 * protocol health and private data, not the racy bin totals. */
#include "../common/rt.h"
#define N 1024
#define BINS 16
SHARED static long bins[BINS];
static unsigned char data[N] __attribute__((aligned(64)));

int main(long core)
{
    unsigned long seed = 777 + core;
    for (int i = 0; i < N; i++) {
        seed = seed * 1103515245UL + 12345UL;
        data[i] = (unsigned char)(seed >> 16);
    }
    trace_on();
    for (int i = 0; i < N; i++)
        bins[data[i] & (BINS - 1)] += 1;
    trace_off();
    return 0;
}
