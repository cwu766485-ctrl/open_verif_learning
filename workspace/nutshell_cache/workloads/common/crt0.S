/* Bare-metal entry for tools/rv64_iss.py. a0 carries the core id. */
    .section .text.start
    .globl _start
_start:
    la    sp, __stack_top
    call  main
    li    a7, 93          /* exit(a0) */
    ecall
1:  j     1b
