/* Dependent loads over a 64 KiB randomly permuted list: exceeds the 32 KiB
 * L1, fits the 256 KiB L2, so most steps are L1 misses / L2 hits. */
#include "../common/rt.h"
#define NODES 1024
#define STEPS 3072
struct node { struct node *next; long pad[7]; };   /* one 64-byte line */
static struct node nodes[NODES] __attribute__((aligned(64)));
static int order[NODES];

int main(long core)
{
    unsigned long seed = 12345 + core;
    for (int i = 0; i < NODES; i++)
        order[i] = i;
    for (int i = NODES - 1; i > 0; i--) {
        seed = seed * 6364136223846793005UL + 1442695040888963407UL;
        int j = (int)((seed >> 33) % (unsigned long)(i + 1));
        int t = order[i]; order[i] = order[j]; order[j] = t;
    }
    for (int i = 0; i < NODES; i++)
        nodes[order[i]].next = &nodes[order[(i + 1) % NODES]];
    trace_on();
    struct node *p = &nodes[order[0]];
    for (int s = 0; s < STEPS; s++)
        p = p->next;
    trace_off();
    return p == &nodes[order[STEPS % NODES]] ? 0 : 1;
}
