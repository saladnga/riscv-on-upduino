# Strict decode, part 1: unknown opcodes must set isIllegal, every RV32I opcode must not
# The testbench checks isIllegal in each EXECUTE state against the list of illegal words below

.section .text
.globl _start

_start:
    la x31, handler # trap handler: skip the instruction that trapped
    csrw mtvec, x31
    # One legal instruction of each of the 11 opcodes: none may set isIllegal
    lui x1, 0x12345 # LUI
    auipc x2, 0 # AUIPC
    addi x3, x0, 1 # OP-IMM
    add x4, x3, x3 # OP
    beq x0, x3, _start # BRANCH, not taken (x3 = 1)
    jal x0, 1f # JAL to the next instruction
1:  auipc x5, 0
    jalr x0, 8(x5) # JALR to the instruction after this one
    lw x6, 0(x0) # LOAD
    sw x0, 0x100(x0) # STORE
    fence # MISC-MEM
    csrr x7, mscratch # SYSTEM

    # Edge cases that ARE legal: none may set isIllegal
    sub x8, x4, x3 # funct7 0100000, funct3 000
    sra x9, x4, x3 # funct7 0100000, funct3 101
    srai x10, x4, 31 # imm[11:5] = 0100000
    slli x11, x3, 31 # largest legal shift
    srli x12, x4, 31
    lb x13, 0(x0) # every legal load
    lh x13, 0(x0)
    lbu x13, 0(x0)
    lhu x13, 0(x0)
    sb x0, 0x100(x0) # every legal store
    sh x0, 0x100(x0)
    bne x0, x0, _start # every legal branch, none taken
    blt x3, x0, _start
    bge x0, x3, _start
    bltu x3, x0, _start
    bgeu x0, x3, _start
    fence.i # MISC-MEM funct3 001

    # Illegal: none of the 11 opcodes
    .word 0x00000000 # all zeros (Unpriv 1.5)
    .word 0xffffffff # all ones (Unpriv 1.5)
    .word 0x00000001 # 16-bit compressed c.nop: bits 1:0 != 11, no C extension
    .word 0x0000000b # custom-0
    .word 0x0000002f # AMO (A extension, not implemented)
    .word 0x00000053 # OP-FP (F extension, not implemented)
    
    # Illegal: known opcode, but funct3 / funct7 not in RV32I
    .word 0x023100b3 # mul x1, x2, x3: funct7 0000001 (M extension)
    .word 0x40001033 # sll with funct7 0100000
    .word 0x02001013 # slli shamt 32: imm[11:5] = 0000001
    .word 0x02005013 # srli with imm[11:5] = 0000001
    .word 0x42005013 # srai with imm[11:5] = 0100001
    .word 0x00003003 # load funct3 011 (ld, RV64)
    .word 0x00006003 # load funct3 110 (lwu, RV64)
    .word 0x00007003 # load funct3 111
    .word 0x10003023 # store funct3 011 (sd x0, 0x100(x0), RV64)
    .word 0x10004023 # store funct3 100
    .word 0x00002063 # branch funct3 010
    .word 0x00003063 # branch funct3 011
    auipc x5, 0 # x5 + 8 = the word after the jalr below
    .word 0x00829067 # jalr x0, 8(x5) with funct3 001
    .word 0x0000200f # MISC-MEM funct3 010

    ecall # legal, but traps too (mcause 11)

    ebreak

# Trap handler: return to the instruction after the one that trapped
handler:
    csrr x30, mepc
    addi x30, x30, 4
    jalr x0, 0(x30)