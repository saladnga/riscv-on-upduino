# Phase 7 Report: Official RISC-V Tests on Own Core

**Board:** UPduino v3.1 (iCE40UP5K)
**CPU:** [`rtl/core.v`](../../rtl/core.v)
**Builds on:** [Phase 6](phase6-compare.md)

## Summary

Own core passes **all 40 runnable** `rv32ui` **tests** from [riscv-tests](https://github.com/riscv-software-src/riscv-tests), the standard RISC-V test suite from UC Berkeley. The phase 5 unit tests were written manually, so a misunderstanding of an instruction could be in both the test and the core. These tests are written by others from the RISC-V specification.

## How It Works

| File | Job |
|---|---|
| `third_party/riscv-tests/` | The tests, as a git submodule pinned to one commit. Each `rv32ui/*.S` checks one instruction with many small test cases |
| `sim/riscv-tests/riscv_test.h` | How a test reports its result on this core. The core has no CSRs, so: PASS = `gp` set to 1, FAIL = `gp` set to (failed case << 1) \| 1, then `ebreak` |
| `sim/riscv-tests/riscv_tb.v` | Loads one test (`+hex=`), waits until the core halts on `ebreak`, reads `gp`, prints `PASS` or `FAIL: test N` |

Each test is built with `riscv_test.h` into a `.hex`, then run in `riscv_tb.v` on the 8 KB test SoC (`sim/core/test_soc.v`).

## Results

| Tests | Count | Result |
|---|---|---|
| `rv32ui` run | 40 | all PASS |
| `fence_i` | 1 | not run: needs the Zifencei extension, not part of base RV32I |
| `ma_data` | 1 | not run: misaligned loads and stores, not supported by the core |

## Reproduce

```sh
git submodule update --init       # once, after cloning
make riscv_tests                  # all 40 tests
make riscv_test TEST=add          # one test
make test                         # everything, including riscv-tests
```
