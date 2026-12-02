# Phase 6 Report: Own Core on the Board, Compared with PicoRV32

**Board:** UPduino v3.1 (iCE40UP5K)
**CPU:** our own, [`rtl/core.v`](../../rtl/core.v)
**Builds on:** [Phase 5](phase5-core.md)

## Summary

- **On the board:** own core runs all three programs. `led-blink` steps through the 8 colors, `fibonacci-arithmetic` shows the 12-value color pattern in a loop, and `uart` prints `Hello from RISC-V!` in `screen`.
- **Size:** the core uses **21% fewer logic cells** than PicoRV32 (1556 vs 1974). Against a PicoRV32 with its extra features turned off, the CPU alone uses 5% fewer LUTs.
- **Speed:** the core needs **9% more clocks** for the same program, and its maximum clock is about 2.5 MHz lower. On the board both run at 12 MHz, so the core is 9% slower there.

The same SoC (`rtl/soc.v`), programs and testbenches are used for both. Only the CPU differs (`CPU=picorv32`).

## Size

|                                      | Own core        | PicoRV32 (default) | PicoRV32 (minimal) |
| ------------------------------------ | --------------- | ------------------ | ------------------ |
| LUT4, CPU alone (yosys)              | **1278**        | 1619               | 1352               |
| Flip-flops, CPU alone                | **139**         | 597                | 461                |
| Carry cells, CPU alone               | 264             | 337                | **212**            |
| Block RAM, CPU alone (register file) | 4               | 4                  | 4                  |
| Logic cells, whole design (nextpnr)  | **1556** / 5280 | 1974 / 5280        |                    |
| Block RAM, whole design              | 20 / 30         | 20 / 30            |                    |

 Minimal = `ENABLE_COUNTERS=0`, `ENABLE_COUNTERS64=0`, `CATCH_MISALIGN=0` and `CATCH_ILLINSN=0`. These turn off the `rdcycle` counters and the traps on misaligned addresses and illegal instructions, which own core does not have.

- **Fewer LUTs.** Most of the 21% gap to the default PicoRV32 comes from features own core lacks. Against the minimal PicoRV32 the gap is 5%.
- **Far fewer flip-flops.** Own core keeps very little state: PC, `instr`, `rs1`/`rs2`, `state` and the bus signals. PicoRV32 registers more intermediate values, such as the decoded immediate, ALU operands and ALU result, to shorten its paths.
- **More carry cells.** Own core has a separate adder or comparator for each job:
  - `PC+4`, `PC+Bimm`, `PC+Jimm`
  - `rs1+Iimm` for JALR
  - the load/store address
  - the ALU add and subtract
  - the compares in the ALU and again in `takeBranch`

  Bruno Levy's step 12 shares these between jobs, and that shrinks his core from 1341 to 839 LUTs.

## Speed

`fibonacci-arithmetic` in simulation. The clock period is 2 ns and reset is held for 20 ns, so clocks = (finish time − 20 ns) / 2 ns.

|                              | Own core            | PicoRV32 (default)    |
| ---------------------------- | ------------------- | --------------------- |
| Simulation finish            | 38,863 ns           | 35,559 ns             |
| Clocks                       | ≈ 19,422            | ≈ 17,770              |
| Clocks per instruction       | 5 (load/store: 8)   | varies by instruction |
| Max clock, 5 nextpnr seeds   | 21.99 – 22.82 MHz   | 24.33 – 25.39 MHz     |
| Time on the board (12 MHz)   | 1.62 ms             | 1.48 ms               |
| Time at the median max clock | 0.87 ms (22.37 MHz) | 0.72 ms (24.66 MHz)   |

- **Clocks.** Every instruction goes through FETCH_INSTR → WAIT_INSTR → FETCH_REGS → EXECUTE, and loads and stores add 3 more states. PicoRV32 overlaps some of this work.
- **Max clock.** nextpnr finds the longest path between two flip-flops. For PicoRV32 that path is a compare carry chain into the instruction-fetch control. Place-and-route results change with the random seed, so each CPU was run with 5 seeds, and the table gives the range. The two ranges do not overlap.
- **On the board** both CPUs run at the 12 MHz oscillator, far below either max clock. There, only the clock count matters.
- `uart` is not used for speed: it spends most of its time waiting for the UART to finish sending.

## Reproduce

```sh
# On the board
make flash PROG=led-blink
make flash PROG=fibonacci-arithmetic
make flash PROG=uart && screen /dev/cu.usbserial-* 115200

# Size, CPU alone
yosys -q -p "read_verilog rtl/core.v; synth_ice40 -top core; tee -o build/size_core.txt stat"
yosys -q -p "read_verilog third_party/picorv32.v; synth_ice40 -top picorv32; tee -o build/size_pico.txt stat"
yosys -q -p "read_verilog third_party/picorv32.v; chparam -set ENABLE_COUNTERS 0 -set ENABLE_COUNTERS64 0 -set CATCH_MISALIGN 0 -set CATCH_ILLINSN 0 picorv32; synth_ice40 -top picorv32; tee -o build/size_pico_min.txt stat"
grep SB_ build/size_*.txt

# Size and max clock, whole design (build PicoRV32 once with: make build/picorv32/top.asc CPU=picorv32)
for s in 1 2 3 4 5; do nextpnr-ice40 --up5k --package sg48 --json build/core/top.json --pcf constraints/upduino.pcf --freq 12 --seed $s 2>&1 | grep 'Max frequency' | tail -1; done
for s in 1 2 3 4 5; do nextpnr-ice40 --up5k --package sg48 --json build/picorv32/top.json --pcf constraints/upduino.pcf --freq 12 --seed $s 2>&1 | grep 'Max frequency' | tail -1; done

# Clocks
make sim PROG=fibonacci-arithmetic
make sim PROG=fibonacci-arithmetic CPU=picorv32
```
