# Phase 5 Report: Our Own RV32I Core

**Board:** UPduino v3.0 (iCE40UP5K) 
**CPU:** our own, [`rtl/core.v`](../../rtl/core.v)
**Builds on:** [Phase 4](phase4-uart.md)

## Summary

- `rtl/core.v` is a multi-cycle RV32I CPU in one file, made from scratch.
- It runs every RV32I instruction: ALU, LUI/AUIPC, jumps, branches, loads and stores. FENCE is a no-op, and EBREAK/ECALL halt the CPU. It has no CSRs, interrupts or traps.
- It is the default CPU. Every program (`led-blink`, `fibonacci-arithmetic`, `uart`) passes on it.

## Architecture

The datapath: what each instruction flows through.

```mermaid
flowchart TB
    PC["PC"] -->|"mem_addr"| BUS(("memory bus"))
    BUS -->|"mem_rdata"| INSTR["instr"]
    INSTR --> DEC["decoder<br/>instruction type, register numbers,<br/>funct3/funct7, I/S/B/U/J immediates"]
    DEC --> RF["register bank<br/>32 x 32-bit, in BRAM"]
    RF -->|"rs1, rs2"| ALU["ALU<br/>add, sub, shifts, compare, logic"]
    DEC -->|"immediate"| ALU
    RF -->|"rs1, rs2"| BR["branch test"]
    BR --> NPC["next PC<br/>PC+4, PC+Bimm, PC+Jimm, rs1+Iimm"]
    NPC --> PC
    RF -->|"rs1 + imm, rs2"| LS["load/store<br/>word address, byte mask, byte select"]
    LS -->|"wdata, wstrb"| BUS
    BUS -->|"rdata"| LS
    ALU --> WB["write-back<br/>ALU, PC+4, Uimm, PC+Uimm, load data"]
    LS --> WB
    WB --> RF
```

The state machine: when each step happens. Each state takes one clock, and each wait takes two.

```mermaid
stateDiagram-v2
    direction TB
    [*] --> FETCH_INSTR
    FETCH_INSTR --> WAIT_INSTR: request instr at PC
    WAIT_INSTR --> FETCH_REGS: mem_ready
    FETCH_REGS --> EXECUTE: read rs1, rs2
    EXECUTE --> FETCH_INSTR: ALU, jump, branch (5 clocks)
    EXECUTE --> LOAD: load
    EXECUTE --> STORE: store
    LOAD --> WAIT_DATA
    STORE --> WAIT_DATA
    WAIT_DATA --> FETCH_INSTR: mem_ready (8 clocks)
    EXECUTE --> EXECUTE: EBREAK / ECALL, halt
```

**Sub-word stores.** RAM writes a whole word, so `SB`/`SH` copy the byte or half-word into every position (`storeData`). A 4-bit mask (`mem_wstrb`) then picks the bytes that are really written. Loads do the reverse: they read the word, then pick and sign-extend the byte or half-word.

## Verification

Nine unit tests (`sim/core/tests/*.S`) each run a short program to EBREAK. After that, the testbench checks all 32 registers against a table of expected values.

| Test | Checks |
| --- | --- |
| `fetch` | instructions fetched in order, CPU halts at EBREAK |
| `decode` | instruction type and immediate, one instruction of each of the 11 types |
| `regs` | rs1/rs2 read from the right registers |
| `alu` | all 19 ALU operations, incl. signed/unsigned compare and shifts |
| `jump` | JAL, JALR (forward, backward, odd target), link register |
| `branch` | all 6 branches, taken and not taken, a backward loop |
| `upper` | LUI, AUIPC, and building a 32-bit constant |
| `load` | LB/LH/LW/LBU/LHU at every byte offset, sign extension |
| `store` | SW, SH (low and high half), SB (bytes 1 and 3); the bytes not written stay unchanged |

Every test was also broken on purpose (a wrong mask, a missing sign extension, an inverted branch…) to make sure it fails and points at the right register.

## Reproduce

```sh
make test                      # 9 core unit tests + UART + every program on the core
make core_test TEST=store      # one unit test
make sim PROG=uart CPU=picorv32   # the same program on PicoRV32, to compare
```
