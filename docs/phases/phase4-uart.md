# Level 4 Report: UART, the CPU Prints Text

## Summary

The CPU now sends text to the PC. A UART transmitter written for this level sits on the bus at `0x0200_0008`, and the firmware prints `Hello from RISC-V!` about once a second over the board's USB cable. Before, the only output was 3 LED bits.

**Result:**

- **Simulation:** both self-checking tests pass. The UART alone passes, and the whole SoC passes, decoding `Hello from RISC-V!` from the output pin.
- **Board:** the message appears in `screen` at 115,200 baud.

## How It Works

```mermaid
flowchart LR
    subgraph SOC["soc.v"]
        CPU["core.v<br/>runs main.c"] -->|"sw / lw"| DEC{"Address decoder"}
        DEC -->|"0x0000_0000"| RAM["RAM 8 KB"]
        DEC -->|"0x0200_0000"| LED["LED register"]
        DEC -->|"0x0200_0008<br/>write: start + byte"| UART["uart_tx.v<br/>104 clocks/bit"]
        UART -->|"read: busy (bit 0)"| MUX["read mux"] --> CPU
        RAM --> MUX
    end
    UART -->|"pin 14<br/>serial_txd"| FTDI["FTDI chip"] -->|"USB"| MAC["screen<br/>115200 baud"]

    subgraph TB["uart_tb.v (simulation only)"]
        RX["UART receiver<br/>samples mid-bit"] --> CMP{"== expected?"}
        CMP -->|"20 chars"| PASS(["PASS"])
        CMP -->|"mismatch"| FAIL(["FAIL: char, expected, saw"])
    end
    UART -.->|"same pin"| RX
```

**1. The UART frame.**

- The line rests at 1.
- Each byte is sent as 10 bits: a start bit `0`, 8 data bits LSB first, then a stop bit `1`.
- There is no clock wire, so both sides agree on the speed in advance: 115,200 baud. At 12 MHz that is 12,000,000 / 115,200 = 104.17, so 104 clocks per bit, a 0.16% error. A receiver tolerates about 2–3%.

**2.** `uart_tx.v`**.**

- A 10-bit shift register is loaded with `{1, data, 0}`. `tx` is its lowest bit.
- Every 104 clocks it shifts right, with 1s entering from the left.
- `busy` stays high until the stop bit ends. While `busy` is 1, `start` is ignored.

```mermaid
flowchart TB
    START["start = 1, busy = 0"] -->|"load"| SH["shift = {1, data, 0}<br/>busy = 1"]
    SH --> CNT{"clk_count = 103?"}
    CNT -->|"no: count up"| CNT
    CNT -->|"yes"| SHIFT["shift right, 1 enters from the left<br/>tx = shift[0]"]
    SHIFT --> LAST{"bit_index = 9?"}
    LAST -->|"no: next bit"| CNT
    LAST -->|"yes: stop bit sent"| IDLE["busy = 0, tx rests at 1"]
```

**3. A memory-mapped register.** The UART is one address on the CPU bus:

| Address | Write | Read |
|---|---|---|
| `0x0200_0008` | low 8 bits → send that byte | bit 0 = `busy` |

- **The start pulse:** `uart_start = mem_valid && mem_ready && is_uart && mem_wstrb[0]`. This is true on exactly one clock per write. `mem_valid` alone would be true for 2 clocks.
- **The read mux:** it now chooses between the RAM and the UART, depending on the address.

**4. Firmware.**

- `uart_putc` waits while `busy` is set, then writes the character. Without the wait, characters written during the previous one's 1,040 clocks would be dropped.
- `uart_puts` sends a string up to its 0 terminator.
- The line ending is `\r\n`, because a serial terminal needs both a carriage return and a line feed.

**5. The test reads the pin, not the bus.**

- `uart_tb.v` is a UART receiver:
  1. Wait for the falling edge.
  2. Go half a bit into the start bit and check it is still 0.
  3. Sample 8 data bits, one bit time apart.
  4. Check the stop bit.
  5. Compare the byte with the expected message.
- It checks `main.c`, the bus logic in `soc.v` and `uart_tx.v` together, through the same wire the FTDI chip sees.

## On the Board

```bash
make flash PROG=uart
ls /dev/cu.usbserial*                     # find the port
screen /dev/cu.usbserial-1430 115200      # exit: Ctrl-K, y
```

```
Hello from RISC-V!
Hello from RISC-V!
...
```

- The red LED toggles once per message.
- If `screen` shows nothing after flashing, unplug and replug the USB cable. The FTDI chip is shared between `iceprog` and the serial port.
- **After using `screen`, unplug and replug the USB cable before the next `make flash`.** Closing `screen` alone can leave the USB chip (FT232H, one channel for both the serial port and the flash programmer) stuck, and `iceprog` then hangs after `erase 64kB sector at 0x000000..`. Signs: `cdone: high` right after `reset..`, or a `flash ID` that is not `0xEF 0x40 0x16 0x00`. Fix: `Ctrl-C`, unplug and replug, flash again.

## Verification

| Test | Result |
|---|---|
| `uart_tx_tb.v` (unit) | ✓ `PASS: uart_tx sent 0x41 correctly`. Frame `0 1 0 0 0 0 0 1 0 1`, then `busy` drops |
| `uart_tb.v` (whole SoC) | ✓ `Hello from RISC-V!` then `PASS: UART printed the message` |

## Reproduce

```bash
make uart_test                # PASS: uart_tx sent 0x41 correctly
make sim PROG=uart            # Hello from RISC-V! + PASS
make flash PROG=uart          # build and program the board
screen /dev/cu.usbserial-1430 115200    # watch the output
```

To stop `screen`, press `Ctrl-K`, then `y`. Before the next `make flash`, close it and unplug/replug the USB cable, because both use the same USB chip.
