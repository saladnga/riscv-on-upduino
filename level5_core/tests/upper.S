# LUI and AUIPC
# LUI rd, imm: rd = imm << 12 (low 12 bits are 0)
# AUIPC rd, imm: rd = PC + (imm << 12), PC = address of the auipc itself
# The testbench checks every register after EBREAK

.section .text
.globl _start
_start:
    lui x1, 0x12345 # 0x00 x1 = 0x12345000
    lui x2, 0xfffff # 0x04 x2 = 0xfffff000 (top bit set, nothing extra)
    auipc x3, 0 # 0x08 x3 = PC + 0 = 0x00000008
    auipc x4, 0x1 # 0x0c x4 = 0x0c + 0x1000 = 0x0000100c
    auipc x5, 0xfffff # 0x10 x5 = 0x10 + 0xfffff000 = 0xfffff010 (PC - 4096)
    lui x6, 0xdeadc # 0x14 x6 = 0xdeadc000
    addi x6, x6, -0x111 # 0x18 x6 = 0xdaedc - 0x111 = 0xdaedeef
    lui x0, 0x12345 # 0x1c rd = x0: x0 stays 0
    ebreak
