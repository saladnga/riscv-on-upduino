// All 19 ALU instructions (10 register form, 9 immediate form)
// Each one writes its own register; the testbench checks every register after EBREAK. x1 = -16 and x2 = 20 give a different result for each operation

.section .text
.globl _start
_start:
    addi x1, x0, -16 # x1 = -16 = fffffff0
    addi x2, x0, 20 # x2 = 20 = 00000014

    # register form: rd = x1 OP x2
    add x3, x1, x2 # -16 + 20 = 4 = 00000004
    sub x4, x1, x2 # -16 - 20 = -36 = ffffffdc
    sll x5, x1, x2 # fffffff0 << 20 = ff000000
    slt x6, x1, x2 # -16 < 20 (signed) = 1
    sltu x7, x1, x2 # 4292967280 < 20 (unsigned) = 0
    xor x8, x1, x2 # fffffff0 ^ 00000014 = ffffffe4
    srl x9, x1, x2 # fffffff0 >> 20 = 00000fff
    sra x10, x1, x2 # -16 >>> 20 = ffffffff
    or x11, x1, x2 # fffffff0 | 00000014 = fffffff4
    and x12, x1, x2 # fffffff0 & 00000014 = 00000010

    # immediate form: rd = x1 OP imm
    addi x13, x1, -1024 # bit 30 = 1, still an add: -1040 = fffffbf0
    slti x14, x1, 4 # -16 < 4 (signed) = 1
    sltiu x15, x1, -1 # fffffff0 < ffffffff (unsigned) = 1
    xori x16, x1, 0xff # fffffff0 ^ 000000ff = ffffff0f
    ori x17, x1, 0xf # fffffff0 | 0000000f = ffffffff
    andi x18, x1, 0xff # fffffff0 & 000000ff = 000000f0
    slli x19, x1, 4 # fffffff0 << 4 = ffffff00
    srli x20, x1, 4 # fffffff0 >> 4 = 0fffffff
    srai x21, x1, 4 # -16 >>> 4 = -1 = ffffffff
    add x0, x1, x2 # writes x0: must be ignore, x0 stays 0
    ebreak
