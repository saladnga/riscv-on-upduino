# Traps, part 2: MRET returns to mepc, and mstatus MIE / MPIE are saved on trap entry and restored by MRET
# mstatus reads 0x1800 | MPIE (0x80) | MIE (0x8): MPP is always 11 (machine mode only)

.section .text
.globl _start

_start:
    la x31, handler
    csrw mtvec, x31

    # MIE = 1 before the trap
    csrsi mstatus, 8 # MIE = 1, MPIE = 0 (reset value)
    ecall # entry: MPIE = MIE = 1, MIE = 0
    csrr x1, mstatus # after MRET: MIE = MPIE = 1, MPIE = 1 -> 0x1888
    mv x2, x6 # what the handler saw: MPIE = 1, MIE = 0 -> 0x1880

    # MIE = 0 before the trap
    csrci mstatus, 8 # MIE = 0, MPIE stays 1
    ecall # entry: MPIE = MIE = 0, MIE = 0
    csrr x3, mstatus # after MRET: MIE = MPIE = 0, MPIE = 1 -> 0x1880
    mv x4, x6 # what the handler saw: 0x1800
    wfi # no-op: must not stop the CPU (the testbench waits for the ebreak)
    ebreak

# Trap handler: save mstatus in x6, move mepc past the ecall, return with MRET
handler:
    csrr x6, mstatus
    csrr x5, mepc
    addi x5, x5, 4
    csrw mepc, x5
    mret