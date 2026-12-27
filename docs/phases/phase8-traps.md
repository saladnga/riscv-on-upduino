# Phase 8 Report: Machine Mode (CSRs and Traps)

## Summary

Own core is now a standard RISC-V machine-mode core: **RV32I + Zicsr + Zicntr + Zifencei**. It passes **rv32ui 41/41** and **rv32mi 14/14** from riscv-tests. Before this phase the core halted on ECALL/EBREAK and ran unknown instructions silently (`MUL` ran as `ADD`). Now every such case is a standard trap.

## What Was Added

| Part | What it does |
|---|---|
| CSRs | `mstatus` (MIE, MPIE), `misa`, `mtvec`, `mscratch`, `mepc`, `mcause`, `mtval`, ID CSRs; 64-bit `mcycle`, `minstret`, `time` |
| Strict decode | Any word that is not exactly a supported instruction, any access to a missing CSR, and any write to a read-only CSR is illegal |
| Traps | illegal (mcause 2), ECALL (11), EBREAK (3), misaligned jump (0), load (4), store (6). A trapping instruction writes nothing |
| MRET, WFI | MRET returns to `mepc`; WFI does nothing |

## Results

| Tests | Result |
|---|---|
| `make test` | 74 PASS |
| rv32ui | 41 / 41 (`ma_data` not run: it needs misaligned access to work, this core traps instead, which the spec allows) |
| rv32mi | 14 / 14 (`breakpoint` and `pmpaddr` not run: no debug triggers, no PMP) |

| Board | Before | After |
|---|---|---|
| Logic cells | 1553 (29%) | 2754 (52%) |
| Max clock | 23.05 MHz | 18.9 MHz (PASS at 12 MHz) |

The new `traps` program runs on the board:

```
fib(24) = 0000b520 in 0000026c cycles
trap: mcause=00000002 mepc=00000414 mtval=ffffffff
back from trap
```

fib(24) takes **620 cycles** (about 5 clocks per instruction). This is the baseline for the pipeline in Phase 9.

## Reproduce

```sh
git submodule update --init --recursive   # once: riscv-tests and its env
make test                                 # everything
make riscv_test TEST=mi-illegal           # one rv32mi test
make flash PROG=traps                     # board demo (UART 115200)
```
