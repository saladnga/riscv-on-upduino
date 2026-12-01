// Each instruction reads two integers (rs1, rs2)
// The testbench gives register xn the value 1000 + n before the CPU starts (x0 stays 0), then checks rs1 and rs2 in EXECUTE

.section .text
.globl _start
_start:
    add x10, x2, x3 # 0: rs1 = x2 = 1002, rs2 = x3 = 1003
    add x4, x31, x30 # 1: highest registers: 1031, 1030
    add x5, x0, x7 # 2: x0 always reads 0
    sub x6, x16, x1 # 3: 1016, 1001
    add x8, x9, x9 # 4: same register twice: 1009, 1009
    ebreak #5
