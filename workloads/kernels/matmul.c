/* C = A x B with A, B shared read-only and each core computing half the
 * rows into private C: read sharing (S state in both L1s). */
#include "../common/rt.h"
#define M 24
SHARED static long A[M][M];
SHARED static long B[M][M];
static long C[M][M] __attribute__((aligned(64)));

int main(long core)
{
    for (int i = 0; i < M; i++)
        for (int j = 0; j < M; j++) {
            A[i][j] = i + 2 * j;
            B[i][j] = (i == j) ? 3 : (i ^ j) & 1;
        }
    trace_on();
    for (int i = (int)core; i < M; i += 2)
        for (int j = 0; j < M; j++) {
            long acc = 0;
            for (int k = 0; k < M; k++)
                acc += A[i][k] * B[k][j];
            C[i][j] = acc;
        }
    trace_off();
    long check = 0;
    for (int k = 0; k < M; k++)
        check += A[core][k] * B[k][0];
    return C[core][0] == check ? 0 : 1;
}
