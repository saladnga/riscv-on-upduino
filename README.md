# RISC-V on UPduino

A RISC-V computer on a **UPduino v3.1** (iCE40UP5K FPGA): own RV32I CPU with machine-mode CSRs and traps, 8 KB RAM, an RGB LED and a UART, with self-checking simulations for every part. [PicoRV32](https://github.com/YosysHQ/picorv32) is kept as a reference to compare performance against.

## Architecture

```mermaid
flowchart TB
    FW["firmware/*/main.c + start.S"] -->|"gcc, objcopy: .hex"| RAM

    subgraph TOP["rtl/top.v: UPduino board"]
        OSC["12 MHz oscillator + power-on reset"] --> CORE
        subgraph SOC["rtl/soc.v"]
            CORE["rtl/core.v: RV32I + Zicsr CPU"] -->|"mem_valid / mem_ready bus"| DEC{"address decoder"}
            DEC -->|"0x0000_0000"| RAM["RAM 8 KB"]
            DEC -->|"0x0200_0000"| LED["LED register"]
            DEC -->|"0x0200_0008"| UART["rtl/uart_tx.v"]
        end
    end

    LED --> RGB(("RGB LED"))
    UART -->|"115200 baud"| PC(("PC terminal"))
    TB["sim/*_tb.v: self-checking"] -.->|"watch bus and pins"| SOC
```

## Project Layout

| Folder             | What is in it                                                                                                                                     |
| ------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| `rtl/`             | The hardware: `core.v` (own core), `soc.v` (CPU + RAM + LED + UART), `uart_tx.v`, `top.v` (board pins, clock, reset)                               |
| `firmware/`        | Programs for the CPU, one folder each (`led-blink`, `fibonacci-arithmetic`, `uart`, `traps`), shared `start.S` and `sections.lds`                          |
| `sim/`             | Self-checking testbenches: one per program, `uart_tx_tb.v`, the core unit tests in `sim/core/`, and the riscv-tests runner in `sim/riscv-tests/`  |
| `constraints/`     | `upduino.pcf` and the pin map                                                                                                                     |
| `fpga-led-basics/` | LED designs without a CPU (blink to PWM breathing)                                                                                                |
| `docs/`            | One report per phase in `docs/phases/`                                                                                                            |
| `third_party/`     | `picorv32.v`, used only as a baseline when comparing performance; [riscv-tests](https://github.com/riscv-software-src/riscv-tests) (git submodule, with its `env` submodule) |

## Usage

Clone with the riscv-tests submodule:

```sh
git clone --recursive https://github.com/saladnga/riscv-on-upduino.git
git submodule update --init --recursive   # if the repo was cloned without --recursive
```

```sh
make test                            # every test: UART, core unit tests, riscv-tests, every program on own core
make sim PROG=fibonacci-arithmetic   # one program in simulation (led-blink, fibonacci-arithmetic, uart, traps)
make core_test TEST=store            # one core unit test (sim/core/tests/*.S)
make riscv_tests                     # 41 rv32ui + 14 rv32mi tests from riscv-tests (make riscv_test TEST=add or TEST=mi-illegal for one)
make flash PROG=uart                 # build and program the board (UART output: 115200 baud)
```

Own core is the only CPU used by default. To compare against PicoRV32, add `CPU=picorv32` to `make sim`, `make programs` or `make flash`.

## Phases

| Phase | Goal                                                                                               |
| ----- | -------------------------------------------------------------------------------------------------- |
| 0     | FPGA basics: LED designs from blink to PWM breathing ([report](docs/phases/phase0-led.md))         |
| 1     | Run a RISC-V CPU with RAM and an LED ([report](docs/phases/phase1-soc.md))                         |
| 2     | Update the program without rebuilding the hardware ([report](docs/phases/phase2-icebram.md))       |
| 3     | Run a real algorithm (Fibonacci) and check the results ([report](docs/phases/phase3-fibonacci.md)) |
| 4     | Send text from the CPU to the PC over UART ([report](docs/phases/phase4-uart.md))                  |
| 5     | Build own RV32I core and run every program on it ([report](docs/phases/phase5-core.md))            |
| 6     | Run own core on the board; compare with PicoRV32 ([report](docs/phases/phase6-compare.md))         |
| 7     | Pass the official riscv-tests (rv32ui) on own core ([report](docs/phases/phase7-riscv-tests.md))   |
| 8     | Machine mode: CSRs, counters, traps; pass rv32mi ([report](docs/phases/phase8-traps.md))           |

## Tools

Yosys, nextpnr, icepack, iceprog, icebram ([OSS CAD Suite](https://github.com/YosysHQ/oss-cad-suite-build)) · Icarus Verilog · `riscv-none-elf-gcc`
