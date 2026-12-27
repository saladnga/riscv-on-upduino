# CSR instructions on mscratch (0x340)
# CSRRW/CSRRS/CSRRC rd, csr, rs1: rd = old CSR; CSR = rs1 / old | rs1 / old & ~rs1
# CSRRWI/CSRRSI/CSRRCI rd, csr, uimm: same, with the 5-bit number uimm instead of rs1
# The testbench checks every register after EBREAK

.section .text
.globl _start

_start:
    csrrw x0, mscratch, x0 # mscratch = 0 (it starts unknown)
    li x1, 0x12345678 # x1 = 0x12345678
    csrrw x0, mscratch, x1 # mscratch = 0x12345678
    csrrs x2, mscratch, x0 # read only: x2 = 0x12345678
    li x3, 0xff # x3 = 0xff
    csrrc x4, mscratch, x3 # x4 = 0x12345678, mscratch = 0x12345600
    csrrs x5, mscratch, x3 # x5 = 0x12345600, mscratch = 0x123456ff
    csrrwi x6, mscratch, 5 # x6 = 0x123456ff, mscratch = 5
    csrrsi x7, mscratch, 8 # x7 = 5, mscratch = 13
    csrrci x8, mscratch, 1 # x8 = 13, mscratch = 12
    csrrs x9, mscratch, x0 # read only: x9 = 12
    csrr x10, misa # x10 = 0x40000100 (RV32I)
    li x11, -1 # x11 = 0xffffffff
    csrw misa, x11 # misa is read-only here: the write is ignored
    csrr x12, misa # x12 = 0x40000100 (unchanged)
    csrw mstatus, x11 # try to set every bit
    csrr x13, mstatus # x13 = 0x00001888: only MPP (always 11), MPIE, MIE exist
    csrw mstatus, x0 # clear every bit
    csrr x14, mstatus # x14 = 0x00001800: MPP stays 11
    csrw mtvec, x11
    csrr x15, mtvec # x15 = 0xfffffffc: bits 1:0 are always 0
    csrw mepc, x11
    csrr x16, mepc # x16 = 0xfffffffc: bits 1:0 are always 0
    csrw mcause, x11
    csrr x17, mcause # x17 = 0xffffffff
    csrw mtval, x11
    csrr x18, mtval # x18 = 0xffffffff
    csrw mie, x11 # mie does not exist yet: the write is ignored
    csrr x19, mie # x19 = 0
    csrr x20, mhartid # x20 = 0 (hart 0)
    csrw minstret, x0 # minstret = 0 (the write wins over this instruction's count)
    csrw minstreth, x0 # a write to either half is not counted either: minstret = 0
    nop # 2
    nop # 3
    nop # 4
    csrr x21, minstret # x21 = 3
    csrr x22, instret # x22 = 4 (user alias, one instruction later)
    csrr x23, minstreth # x23 = 0
    csrw mcycle, x0 # mcycle = 0 after this instruction
    csrr x24, mcycle # x24 = 4
    csrr x25, cycle # x25 = 9: one instruction later = 5 clocks later
    csrr x26, time
    csrr x27, time
    sub x27, x27, x26 # x27 = 5: time also ticks every clock
    li x26, 0 # x26 = 0 (its raw value depends on how long the whole test ran)
    csrw mcycleh, x11 # high half = 0xffffffff
    csrr x28, mcycleh # x28 = 0xffffffff
    ebreak
