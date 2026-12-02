# Level 2 Report: Update the Firmware Without Rebuilding the Hardware

**Board:** UPduino v3.1 (iCE40UP5K) 
**CPU:**  [`rtl/core.v`](../../rtl/core.v) 
**Builds on:** [SoC](phase1-soc.md)

## Summary

In Phase 1, every change to `main.c` re-ran synthesis and place-and-route, even though only the RAM contents changed. Phase 2 splits the build into two paths. The **hardware** is built once with a random placeholder in the RAM. The **firmware** is then swapped into the finished bitstream with `icebram`, without re-synthesis.

**Result:** time from code edit to the program running on the board went from **49.6 s → 7.4 s** (~6.7× faster).

## What Got Cut

```mermaid
flowchart LR
    subgraph L1["Level 1: every code change"]
        direction LR
        A1["main.c"] --> B1["gcc"] --> C1["firmware.hex"] --> D1["yosys"] --> E1["nextpnr"] --> F1["icepack"] --> G1["iceprog"]
    end

    subgraph L2["Level 2: every code change"]
        direction LR
        A2["main.c"] --> B2["gcc"] --> C2["firmware.hex"] --> X2["icebram<br/>swap RAM contents"] --> F2["icepack"] --> G2["iceprog"]
        D2["yosys"]:::cut -.-> E2["nextpnr"]:::cut -.->|"top.asc<br/>built once, reused"| X2
    end

    classDef cut fill:#eeeeee,stroke:#999999,stroke-dasharray:5 5,color:#999999
```

Grey dashed boxes: steps that **no longer run** when only the firmware changes. They run only when a `.v` file, the `.pcf`, or `random.hex` changes.

## How It Works

| File | Change |
|---|---|
| `soc.v` | RAM init file is now a parameter: `parameter FIRMWARE`, loaded with `$readmemh(FIRMWARE, ram)` |
| `top.v` | Overrides it for the board: `.FIRMWARE("build/random.hex")` |
| `Makefile` | `top.asc` is built once with `random.hex`; `icebram` swaps in `build/board/<prog>.hex`, then `icepack` makes `<prog>.bin` |
| `sim/*_tb.v` | Simulation loads the real program: `.FIRMWARE("build/sim/<prog>.hex")` |

**Why a *random* placeholder?** Inside `top.asc`, nextpnr spreads the 8 KB RAM across 16 BRAM blocks in its own bit order. `icebram` finds that layout by searching for the placeholder's words, so every word must be unique. A mostly-zero firmware image would match in thousands of places.

**Keep** `random.hex` **with its** `top.asc`**.** They are a matched pair: regenerating one means rebuilding the other. The Makefile creates `random.hex` only if it is missing (fixed seed `-s 1` for reproducible builds), and `make clean` deletes both together.

## Verification

| Test                                                           | Result                                                                                                                          |
| -------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------- |
| `make clean && time make flash PROG=led-blink`                  |   49.6 s                                                                                                                        |
| `touch firmware/led-blink/main.c && time make flash PROG=led-blink`            |   7.6 s, no yosys / nextpnr in the output                                                                                       |
| Edit `main.c` (`x += 2`) → `time make flash PROG=led-blink`            |   7.2 s                                                                                                                         |
| LED pattern changes on the board after that firmware-only swap |        done                                                                                                                 |
| `make sim PROG=led-blink` with the original `main.c`            |   PASS                                                                                                                           |

Most of the remaining ~7 s is `iceprog` writing the board's flash over USB (CPU usage 37%). The build itself now takes about 1 s of CPU time, down from ~42 s.

## Reproduce

```bash
make sim PROG=led-blink     # simulate: PASS
make flash PROG=led-blink   # first run: full hardware build (~50 s); after a firmware-only change: ~7 s
```
