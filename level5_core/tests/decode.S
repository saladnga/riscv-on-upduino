# One instruction of each of the 11 types
# the testbench checks how each one is decoded. The branch and the jump go backwards, so their immediates are negative and every bit gets tested.
# The CPU does not run this program: the testbench checks the decoder alone

.section .text
.globl _start
_start:
    add x3, x1, x2 # 1. ALUreg
    addi x4, x5, -5 # 2. ALUimm Iimm = -5
    sw x6, 12(x7) # 3. Store Simm = 12
    lw x8, -4(x9) # 4. Load Iimm = -4
    beq x10, x11, _start # 5. Branch Bimm = 0 - 16 = -16
    jal x1, _start # 6. JAL Jimm = 0 - 20 = -20
    jalr x12, 8(x13) # 7. JALR Iimm = 8
    lui x14, 0x12345 # 8. LUI Uimm = 0x12345000
    auipc x15, 0x1 # 9. AUIPC Uimm = 0x00001000
    fence # 10. FENCE
    ebreak # 11. EBREAK
