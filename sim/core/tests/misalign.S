# Traps, part 3: misaligned jump targets, loads and stores trap (mcause 0, 4, 6; mtval = the bad address)
# After each trap the handler leaves mcause in x6 and mtval in x7; the next lines copy them out
# Accesses and jumps that are aligned must not trap

.section .text
.globl _start

_start:
    la x31, handler
    csrw mtvec, x31
    la x5, data # data is word-aligned

    # Misaligned loads: mcause 4, rd not written
    lw x24, 1(x5) # word at data + 1
    mv x10, x6
    mv x11, x7
    lh x24, 3(x5) # halfword at data + 3
    mv x12, x6
    mv x13, x7

    # Misaligned stores: mcause 6, memory not written
    sw x5, 2(x5) # word at data + 2
    mv x14, x6
    mv x15, x7
    sh x5, 1(x5) # halfword at data + 1
    mv x16, x6
    mv x17, x7

    # Misaligned jump: mcause 0, mtval = target, the trap is on the jalr itself, rd not written
    auipc x25, 0
    jalr x23, 6(x25) # target = auipc + 6
    mv x18, x6
    mv x19, x7

    # Misaligned taken branch: mcause 0, mtval = target
    beq x0, x0, . + 6
    mv x20, x6
    mv x21, x7

    # Must NOT trap
    bne x0, x0, . + 6 # not taken: target not checked
    auipc x25, 0
    jalr x26, 9(x25) # target = auipc + 9, bit 0 cleared -> auipc + 8 = the next instruction
    lb x27, 1(x5) # bytes: any address
    lhu x28, 2(x5) # halfword at an even address
    lw x22, 0(x5) # data unchanged: the misaligned stores wrote nothing
    ebreak

# Trap handler: x6 = mcause, x7 = mtval, x9 counts traps, return past the trapping instruction
handler:
    csrr x6, mcause
    csrr x7, mtval
    addi x9, x9, 1
    csrr x8, mepc
    addi x8, x8, 4
    csrw mepc, x8
    mret

.align 2
data:
    .word 0x12345678