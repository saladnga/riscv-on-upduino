# The 5 loads (lw, lh, lhu, lb, lbu) on every byte position
# The data words sit after the code (label "data"). In memory (byte by byte): 
# data+0: 7f  data+1: ff  data+2: 01 data+3: 80  (word 0x8001ff7f, little-endian)  data+4: 78  data+5: 56  data+6: 34  data+7: 12  (word 0x12345678)
# The testbench checks every register after EBREAK

.section .text
.globl _start
_start:
    la x5, data # x5 = address of data (auipc + addi)
    addi x6, x5, 8 # x6 = data + 8, for a negative offset

    lw x10, 0(x5) # word: 0x8001ff7f
    lw x11, 4(x5) # word, offset 4: 0x12345678
    lw x12, -4(x6) # word, negative offset: 0x12345678
    lb x13, 0(x5) # byte 0 = 7f, positive: 0x0000007f
    lb x14, 1(x5) # byte 1 = ff, sign-extend: 0xffffffff
    lbu x15, 1(x5) # byte 1 = ff, zero-extend: 0x000000ff
    lbu x16, 2(x5) # byte 2 = 01: 0x00000001
    lb x17, 3(x5) # byte 3 = 80, sign-extend: 0xffffff80
    lh x18, 0(x5) # half 0 = ff7f, sign: 0xffffff7f
    lhu x19, 0(x5) # half 0 = ff7f, zero: 0x0000ff7f
    lh x20, 2(x5) # half 1 = 8001, sign: 0xffff8001
    lhu x21, 2(x5) # half 1 = 8001, zero: 0x00008001
    lw x0, 0(x5) # rd = x0: x0 stays 0
    add x22, x10, x11 # uses two loaded values: 0x8001ff7f + 0x12345678 = 0x923655f7
    ebreak

data:
    .word 0x8001ff7f
    .word 0x12345678
