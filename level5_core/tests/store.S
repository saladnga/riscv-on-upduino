# SW, SH, SB, each followed by a load of the whole word
# The 6 data words after the code all start as 0xaabbccdd. A store must change only its
# own bytes; the bytes it does not touch stay aa, bb, cc or dd
# The testbench checks every register after EBREAK

.section .text
.globl _start
_start: 
    li x1, 0x12345678 # value to store (lui + addi)
    la x5, data # x5 = address of data (auipc + addi)
    addi x6, x5, 24 # x6 = data + 24, for a negative offset

    sw x1, 0(x5) # word 0: all 4 bytes -> 12345678
    sh x1, 4(x5) # word 1: low half = 5678 -> aabb5678
    sh x1, 10(x5) # word 2: high half = 5678 -> 5678ccdd
    sb x1, 13(x5) # word 3: byte 1 = 78 -> aabb78dd
    sb x1, 19(x5) # word 4: byte 3 = 78 -> 78bbccdd
    sw x1, -4(x6) # word 5: negative offset -> 12345678

    lw x20, 0(x5) # read every word back
    lw x21, 4(x5)
    lw x22, 8(x5)
    lw x23, 12(x5)
    lw x24, 16(x5)
    lw x25, 20(x5)
    ebreak

data:
    .word 0xaabbccdd
    .word 0xaabbccdd
    .word 0xaabbccdd
    .word 0xaabbccdd
    .word 0xaabbccdd
    .word 0xaabbccdd
