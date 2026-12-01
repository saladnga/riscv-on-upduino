# The testbench checks that they are fetched in order (0, 4, 8, ...) with the right 32-bit words

.section .text
.globl _start
_start:
    addi x1, x0, 1
    addi x2, x0, 2
    add x3, x1, x2
    lui x4, 0x12345
    sw x3, 0(x0)
    lw x5, 0(x0)
    ebreak
