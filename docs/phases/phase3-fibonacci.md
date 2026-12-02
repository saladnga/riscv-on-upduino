# Level 3 Report: Fibonacci, Checked Against a Golden Model

**Board:** UPduino v3.1 (iCE40UP5K)
**CPU:** [`rtl/core.v`](../../rtl/core.v)
**Builds on:** [Phase 2](phase2-icebram.md)

## Summary

The CPU computes the first 48 Fibonacci numbers, `fib(0)` to `fib(47)`, in C. A self-checking testbench compares **every 32-bit result** with its own independent model. Level 1 could only check 3 bits (the LED); this level checks real arithmetic.

**No hardware changed.** `soc.v`, `top.v` and the `Makefile` are identical to Level 2. Only the firmware and the testbench changed, so a firmware update still reaches the board in ~7 s.

**Result:** `PASS: 48 Fibonacci numbers correct`, and the board shows the expected 12-color pattern.

## How It Works

```mermaid
flowchart LR
    subgraph SOC["soc.v (unchanged)"]
        CPU["core.v<br/>fib_a + fib_b"] -->|"sw"| DEC{"Address decoder"}
        DEC -->|"is_led<br/>0x0200_0000"| LED["LED register<br/>fib % 8"]
        DEC -->|"0x0200_0004"| OUT["no device<br/>(write still completes)"]:::ghost
    end
    LED --> RGB(("RGB LED"))

    subgraph TB["fibonacci-arithmetic_tb.v (simulation only)"]
        GOLD["Golden model<br/>fib_a, fib_b"] --> CMP{"wdata == expected?"}
        CMP -->|"48 correct"| PASS(["PASS"])
        CMP -->|"mismatch"| FAIL(["FAIL: n, expected, saw"])
    end
    OUT -.->|"testbench snoops<br/>mem_wdata"| CMP

    classDef ghost stroke-dasharray:5 5
```

**1. A result slot with nothing behind it.** The firmware writes each value to `0x0200_0004` (`OUT`). No device lives there. The bus still answers every address (`soc.v`: `mem_ready <= mem_valid && !mem_ready`), so the CPU keeps going, and on the board the value simply disappears. The low 3 bits also go to the LED (`LED = fib % 8`).

**2. The testbench watches the bus.** It reads signals inside the SoC by hierarchical name (`dut.mem_valid`, `dut.mem_wdata`, …) and captures a value only when:

```
mem_valid && mem_ready && mem_addr == 32'h0200_0004 && mem_wstrb == 4'hf
```

`mem_valid` stays high for 2 clock edges per request and `mem_ready` for 1. Requiring both catches **each write exactly once**: a transfer happens when valid and ready are high on the same edge.

**3. Golden model.** The testbench computes Fibonacci itself, with the same running-pair algorithm as the firmware:

| | Firmware (`main.c`) | Golden model (`fibonacci-arithmetic_tb.v`) |
|---|---|---|
| Step | `next = a + b; a = b; b = next;` | `a <= b; b <= a + b;` |
| Why it differs | C needs a temporary | `<=` reads the old values, no temporary needed |

**4. Boundary test.** `fib(47) = 2,971,215,073` is the largest Fibonacci number that fits in 32 bits, and its top bit is set. Everything is `unsigned` (`unsigned int` in C, plain `reg [31:0]` in Verilog), so it is never misread as negative.

| File | Change |
|---|---|
| `firmware/fibonacci-arithmetic/main.c` | Fibonacci with a running pair of `unsigned int`; each value to `OUT` and `LED` |
| `sim/fibonacci-arithmetic_tb.v` | LED checker replaced by a bus checker + golden model; PASS after 48 values |
| `soc.v`, `top.v`, `Makefile` | Unchanged from Level 2 |

## On the Board

Fibonacci mod 8 repeats every 12 values (the *Pisano period*), so the LED cycles through this pattern 4 times per 48 values:

| n | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| fib(n) | 0 | 1 | 1 | 2 | 3 | 5 | 8 | 13 | 21 | 34 | 55 | 89 |
| mod 8 | 0 | 1 | 1 | 2 | 3 | 5 | 0 | 5 | 5 | 2 | 7 | 1 |
| Color | off | red | red | green | yellow | pink | off | pink | pink | green | white | red |

The pairs `1, 1` and `5, 5` look like one longer color, so you see 10 changes per 12 values.

## Reproduce

```bash
make sim PROG=fibonacci-arithmetic     # PASS: 48 Fibonacci numbers correct
make flash PROG=fibonacci-arithmetic   # ~7 s after the first hardware build (Level 2 fast path)
```
