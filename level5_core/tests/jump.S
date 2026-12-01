# JAL and JALR, forwards and backwards
# Instructions marked "skipped" must never run (their registers stay 0)
# The testbench checks every register after BREAK

.section .text
.globl _start
_start:
    jal x1, fwd # 0x00 x1 = 0x04, jump forwards to fwd (0x10)
    addi x10, x0, 1 # 0x04 skipped
back:
    addi x7, x0, 7 # 0x08 reached by the backward jump: x7 = 7
    jal x0, end # 0x0c rd = x0: jump only, no link
fwd:
    addi x5, x0, 0x1d # 0x10 x5 = 0x1d (odd on purpose)
    jalr x3, 0(x5) # 0x14 x3 = 0x18, jump to 0x1d with bit 0 cleared = 0x1c
    addi x11, x0, 1 # 0x18 skipped
    jal x4, back # 0x1c x4 = 0x20, jump backwards to 0x08
    addi x12, x0, 1 # 0x20 skipped
end:
    ebreak # 0x24 
