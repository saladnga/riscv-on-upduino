// Test environment for riscv-tests: the core has no CSRs and no traps,
// so a test reports its result in gp (x3) and stops with EBREAK.
// PASS: gp = 1
// FAIL: gp = (number of the failed test << 1) | 1
#ifndef RISCV_TEST_H
#define RISCV_TEST_H
// Only user-level integer tests, nothing to set up
#define RVTEST_RV32U
#define RVTEST_RV64U
// gp holds the number of the test case being run
#define TESTNUM gp
// Code starts at _start (address 0, from firmware/sections.lds)
#define RVTEST_CODE_BEGIN  .text; .globl _start; _start:
#define RVTEST_CODE_END
#define RVTEST_PASS  li gp, 1; ebreak;
#define RVTEST_FAIL  1: beqz gp, 1b; sll gp, gp, 1; or gp, gp, 1; ebreak;
// Test data goes after the code, in the same 8 KB RAM
#define RVTEST_DATA_BEGIN  .data; .align 4;
#define RVTEST_DATA_END
#endif
