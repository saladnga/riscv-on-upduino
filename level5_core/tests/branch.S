# All 6 branches, taken and not taken, plus a backward loop
# x1 = -1 (0xffffffff) and x2 = 1: signed, -1 < 1; unsigned, 0xffffffff > 1.
# Taken branch: the next instruction is skipped, its register stays 0.
# Not-taken branch: the next instruction runs, its register becomes 1.
# The testbench checks every register after EBREAK.

.section .text
.globl _start
_start:
    addi x1, x0, -1 # x1 = 0xffffffff (-1)
    addi x2, x0, 1 # x2 = 1

    # Taken: each branch skips one instruction
    beq x2, x2, t1 # 1 == 1: taken
    addi x10, x0, 1 # skipped

t1: bne x1, x2, t2 # -1 != 1: taken
    addi x11, x0, 1 # skipped

t2: blt x1, x2, t3 # signed -1 < 1: taken
    addi x12, x0, 1 # skipped

t3: bge x2, x1, t4 # signed 1 >= -1: taken
    addi x13, x0, 1 # skipped

t4: bltu x2, x1, t5 # unsigned 1 < 0xffffffff: taken
    addi x14, x0, 1 # skipped

t5: bgeu x1, x2, t6 # unsigned 0xffffffff >= 1: taken
    addi x15, x0, 1 # skipped

    # Not taken: each branch falls through to the next instruction
t6: beq x1, x2, fail # -1 == 1: no
    addi x20, x0, 1 # runs
    bne x2, x2, fail # 1 != 1: no
    addi x21, x0, 1 # runs
    blt x2, x1, fail # signed 1 < -1: no
    addi x22, x0, 1 # runs
    bge x1, x2, fail # signed -1 >= 1: no
    addi x23, x0, 1 # runs
    bltu x1, x2, fail # unsigned 0xffffffff < 1: no
    addi x24, x0, 1 # runs
    bgeu x2, x1, fail # unsigned 1 >= 0xffffffff: no
    addi x25, x0, 1 # runs

    # Backward branch: count x28 from 0 to 5
    addi x28, x0, 0 # x28 = 0
    addi x29, x0, 5 # x29 = 5

loop:
    addi x28, x28, 1 # x28 = x28 + 1
    bne x28, x29, loop # back to loops until x28 == 5
    ebreak

fail:
    addi x31, x0, 1 # only reached if a not-taken branch was taken
    ebreak
