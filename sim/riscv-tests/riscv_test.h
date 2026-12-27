// Test environment for riscv-tests (rv32ui and rv32mi), modelled on riscv-test-env/p/riscv_test.h
// The core runs in machine mode only. A test ends with ECALL (RVTEST_PASS / RVTEST_FAIL);
// the trap handler then writes gp (x3) to tohost at 0x02000010, where the testbench reads it:
// PASS: gp = 1
// FAIL: gp = (number of the failed test << 1) | 1
#ifndef RISCV_TEST_H
#define RISCV_TEST_H
#include "encoding.h"

// No setup needed: user-level tests, and machine-mode tests (mstatus.MPP is always 11 on this core)
#define RVTEST_RV32U .macro init; .endm
#define RVTEST_RV64U RVTEST_RV32U
#define RVTEST_RV32M .macro init; .endm
#define RVTEST_RV64M RVTEST_RV32M
#define RVTEST_RV64S RVTEST_RV32M

// gp holds the number of the test case being run
#define TESTNUM gp

// _start at address 0 (.text.start goes first, firmware/sections.lds)
// trap_vector: ECALL means the test is over (write tohost); any other trap goes to the test's mtvec_handler if it has one
#define RVTEST_CODE_BEGIN                                       \
        .section .text.start;                                   \
        .weak mtvec_handler;                                    \
        .globl _start;                                          \
_start:                                                         \
        j reset_vector;                                         \
        .align 2;                                               \
trap_vector:                                                    \
        csrr t5, mcause;                                        \
        li t6, CAUSE_MACHINE_ECALL;                             \
        beq t5, t6, write_tohost;                               \
        la t5, mtvec_handler;                                   \
        beqz t5, other_exception;                               \
        jr t5;                                                  \
other_exception:                                                \
        ori TESTNUM, TESTNUM, 1337;                             \
write_tohost:                                                   \
        li t5, 0x02000010;                                      \
        sw TESTNUM, 0(t5);                                      \
        j write_tohost;                                         \
reset_vector:                                                   \
        li TESTNUM, 0;                                          \
        la t0, trap_vector;                                     \
        csrw mtvec, t0;                                         \
        csrwi mstatus, 0;                                       \
        init;                                                   \
        la t0, 1f;                                              \
        csrw mepc, t0;                                          \
        mret;                                                   \
        .text;                                                  \
1:

#define RVTEST_CODE_END unimp

#define RVTEST_PASS                                             \
        fence;                                                  \
        li TESTNUM, 1;                                          \
        ecall
#define RVTEST_FAIL                                             \
        fence;                                                  \
1:      beqz TESTNUM, 1b;                                       \
        sll TESTNUM, TESTNUM, 1;                                \
        or TESTNUM, TESTNUM, 1;                                 \
        ecall

// Test data goes after the code, in the same 8 KB RAM
#define RVTEST_DATA_BEGIN .data; .align 4; .global begin_signature; begin_signature:
#define RVTEST_DATA_END .align 4; .global end_signature; end_signature:
#endif