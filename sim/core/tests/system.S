# Strict decode, part 3: SYSTEM instructions and CSR access
# Not run: the testbench holds the CPU in reset and puts each word below into instr, then checks isIllegal
# (ECALL/EBREAK/MRET/WFI still halt the CPU until traps exist, so this test cannot run them)

.section .text
.globl _start

_start:
    # Legal: isIllegal must be 0 (16 words)
    ecall # exactly 0x00000073
    ebreak # exactly 0x00100073
    mret # exactly 0x30200073
    wfi # exactly 0x10500073
    csrrw x1, mscratch, x2 # read/write CSR
    csrrs x1, mvendorid, x0 # read-only CSR, rs1 = x0: no write
    csrrsi x1, mhartid, 0 # read-only CSR, uimm = 0: no write
    csrr x1, cycle # user read-only alias
    csrr x1, timeh
    csrw misa, x1 # misa exists (writes ignored)
    csrw mie, x1 # mie exists (reads 0)
    csrw mcycleh, x1
    csrw mstatush, x1 # 0x310
    csrr x1, 0xB03 # mhpmcounter3: exists, reads 0
    csrr x1, 0xB9F # mhpmcounter31h
    csrr x1, 0x33F # mhpmevent31

    # Illegal: isIllegal must be 1 (14 words)
    .word 0x000000f3 # ecall with rd = x1: not exactly ECALL
    .word 0x10200073 # sret (no S-mode)
    .word 0x7b200073 # dret (no debug mode)
    .word 0x00004073 # SYSTEM funct3 100
    csrw cycle, x1 # write to a read-only CSR (address bits 11:10 = 11)
    csrrs x1, mhartid, x2 # rs1 != x0: a write to a read-only CSR
    csrrwi x0, mvendorid, 0 # csrrwi always writes, even with uimm = 0
    csrr x1, 0x180 # satp: no S-mode
    csrr x1, 0x302 # medeleg: no S-mode
    csrr x1, 0x306 # mcounteren: no U-mode
    csrr x1, 0x320 # mcountinhibit: not implemented
    csrr x1, 0x3A0 # pmpcfg0: no PMP
    csrr x1, 0x7C0 # custom CSR: none yet
    csrr x1, 0xB20 # between mhpmcounter31 and mcycleh: not a CSR