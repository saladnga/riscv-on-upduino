# Glossary: RISC-V on UPduino

Every term used in this project, with a plain meaning and an everyday picture.
**Level** = where it first shows up.

## 1. FPGA and Hardware

| Term | Plain meaning | Picture | Level |
|---|---|---|---|
| **FPGA** | A chip whose wiring you can reprogram | A box of LEGO you can rebuild into anything | 0 |
| **iCE40UP5K** | The FPGA on the UPduino (Lattice) | The brand and size of your LEGO box | 0 |
| **Logic cell (LC)** | One small building block = 1 LUT + 1 flip-flop | One LEGO brick | 0 |
| **LUT** | Look-up table: a tiny truth table that makes any small logic function | A small answer sheet: inputs in, answer out | 0 |
| **Flip-flop (DFF)** | Stores 1 bit; updates only on the clock edge | A light switch that can only be flipped when the bell rings | 0 |
| **Clock** | A signal that ticks on/off at a fixed rate (12 MHz here) | A heartbeat / metronome | 0 |
| **Clock edge (posedge)** | The moment the clock goes 0 → 1 | The instant the bell rings | 0 |
| **SB_HFOSC** | The iCE40's built-in 48 MHz oscillator | The chip's own heartbeat | 0 |
| **SB_RGBA_DRV** | The iCE40's built-in RGB LED current driver | The LED's power switchboard | 0 |
| **Primitive** | A fixed hardware block already on the chip (oscillator, LED driver, RAM) | A special LEGO piece you can't build from bricks | 0 |
| **Block RAM (BRAM)** | Dedicated memory blocks inside the FPGA | Built-in shelves for storage | 1 |
| **SPRAM** | The iCE40's larger single-port RAM (128 KB) | A bigger storage room | ext. |
| **DSP / SB_MAC16** | Built-in multiply-accumulate blocks | A built-in calculator for `a × b + c` | ext. |
| **Pin** | A physical connection on the chip | A plug socket on the outside of the box | 0 |
| **Fmax** | The fastest clock the design can run at | The design's speed limit | 0 |
| **Critical path** | The slowest signal route; it sets Fmax | The longest road a message must travel in one tick | 0 |
| **Carry chain** | The route a "+1" carry ripples through a counter | An odometer rolling 0999 → 1000 | 0 |

## 2. Verilog

| Term | Plain meaning | Picture | Level |
|---|---|---|---|
| **HDL / Verilog** | A language that describes hardware, not steps | Writing a blueprint, not a recipe | 0 |
| **module** | One block of hardware with inputs and outputs | One machine with plugs on the side | 0 |
| **port** | A module's input or output | A plug on the machine | 0 |
| **instance** | One copy of a module placed inside another | Putting one machine inside a bigger one | 0 |
| **`.port(wire)`** | Connecting a port to a wire (left = port, right = your wire) | Plugging a cable into a socket | 0 |
| **wire** | A connection that carries a value | A cable | 0 |
| **reg** | A signal assigned inside `always` (often a flip-flop) | A box that holds a value | 0 |
| **`[a:b]` / width** | A bundle of bits; width = a − b + 1 | A cable with several wires inside | 0 |
| **slice `x[3]`, `x[7:4]`** | Picking one bit or a range of bits | Pulling one wire (or a few) out of the cable | 0 |
| **`always @(posedge clk)`** | Logic that updates on each clock edge | "Every time the bell rings, do this" | 0 |
| **`<=` (non-blocking)** | Clocked assignment; all update together on the edge | Everyone moves at the same bell | 0 |
| **`assign`** | A permanent connection / formula | Soldering a wire | 0 |
| **`? :`** | If-then-else in one expression | A fork in the road | 0 |
| **`~`** | Flip every bit | Turning every switch the other way | 0 |
| **parameter** | A setting fixed at build time | A dial set before the machine is built | 0 |
| **`` `default_nettype none ``** | Makes typos in wire names into errors | A spell-checker for wire names | 0 |
| **`$readmemh`** | Load a hex file into a memory array at start-up | Copying pages into the notebook before opening it | 1 |
| **Memory array `reg [31:0] mem [0:N]`** | Many words of storage | A row of numbered mailboxes | 1 |
| **Byte enable / write strobe** | Which bytes of a word to write | Choosing which of 4 slots in a mailbox to fill | 1 |

## 3. Build Flow and Tools

| Term | Plain meaning | Picture | Level |
|---|---|---|---|
| **Synthesis (Yosys)** | Turns Verilog into logic cells | Translating the blueprint into a parts list | 0 |
| **Place & route (nextpnr)** | Puts cells on the chip and wires them | Arranging the parts and running the cables | 0 |
| **Bitstream (`.bin`, icepack)** | The final file that configures the FPGA | The packed box, ready to ship | 0 |
| **Programming / flashing (iceprog)** | Writing the bitstream to the board | Delivering the box | 0 |
| **PCF (pin constraints)** | Maps Verilog port names to physical pins | The map of which cable goes to which socket | 0 |
| **Makefile / make** | A build recipe that runs only the steps needed | A recipe card the kitchen follows | 0 |
| **Target / recipe (Makefile)** | What to build / the commands to build it | The dish / the cooking steps | 0 |
| **Linter** | Finds mistakes without running the code | A proofreader | 0 |
| **Formatter (Verible)** | Fixes layout and indentation automatically | Auto-tidy for your handwriting | 0 |
| **Toolchain** | The full set of tools that turn source into a result | A production line | 0 |

## 4. Simulation and Testing

| Term | Plain meaning | Picture | Level |
|---|---|---|---|
| **Simulation (Icarus Verilog)** | Running the hardware design on your computer | A flight simulator for the circuit | 0 |
| **Testbench (`*_tb.v`)** | A fake world that drives and watches a module | A test rig: turn the crank by hand, watch the dials | 0 |
| **DUT** | Device Under Test: the module being tested | The machine on the test rig | 0 |
| **`$display` / `$monitor`** | Print values during simulation | Writing notes in a lab book | 0 |
| **Waveform / VCD (Surfer, GTKWave)** | A picture of every signal over time | A heart-rate chart for each wire | 0 |
| **Self-checking test** | A testbench that prints PASS/FAIL by itself | A machine that grades its own exam | 1 |
| **Blackbox** | A module with no behaviour in simulation (e.g. `SB_HFOSC`) | A sealed box you can't see inside | 0 |
| **Verification** | Proving the design does what it should | Inspecting before shipping | 0 |

## 5. CPU and RISC-V

| Term | Plain meaning | Picture | Level |
|---|---|---|---|
| **CPU** | Hardware that follows a list of instructions | A worker reading a numbered list | 1 |
| **RISC-V** | An open standard for what instructions a CPU understands | A shared language every worker speaks | 1 |
| **ISA** | Instruction Set Architecture: the list of instructions and their bit patterns | The language's dictionary | 1 |
| **RV32I** | The 32-bit base integer RISC-V instruction set | The basic vocabulary | 1 |
| **PicoRV32** | A small open-source RISC-V CPU written in Verilog | A ready-made worker you hire | 1 |
| **Core** | The CPU itself, without memory or peripherals | The worker, without the office | 1 |
| **Instruction** | One 32-bit command | One line of the list | 1 |
| **Opcode / funct3 / funct7** | Bit fields that say which instruction it is | The verb of the sentence | 1 |
| **rd / rs1 / rs2** | Destination and source register fields | "Put the answer here, using these two" | 1 |
| **Immediate** | A constant number built into the instruction | A number written directly in the sentence | 1 |
| **Register (x0–x31)** | 32 tiny, fast storage slots inside the CPU | The worker's pockets | 1 |
| **PC** | Program counter: address of the current instruction | The worker's finger on the current line | 1 |
| **Fetch / execute** | Read the next instruction / do it | Read the line / do what it says | 1 |
| **Reset** | Force the CPU to a known start (PC = 0) | "Start from the beginning" | 1 |
| **`sp` (stack pointer)** | Register pointing to the top of the stack | The pocket that says where the notepad is | 1 |
| **`ra` (return address)** | Register holding where to go back after a function | The bookmark | 1 |
| **`a0`–`a7`** | Registers for function arguments and the return value | Hands passing items to a helper | 1 |
| **ABI** | Rules for how functions use registers and the stack | The office rules everyone agrees on | 1 |
| **`jal` / `call`** | Jump and leave a bookmark in `ra` | "Go to page X; come back here after" | 1 |
| **`ret`** | Jump back to the bookmark in `ra` | "Go back to where I was" | 1 |
| **`j`** | Jump without a bookmark | "Go to page X" | 1 |
| **`lui` / `li`** | Load a constant into a register (`li` is a shortcut) | Writing a number on a sticky note in a pocket | 1 |
| **`lw` / `sw`** | Load a word from / store a word to an address | Read from / write into a mailbox | 1 |
| **Pseudo-instruction** | A shortcut the assembler expands into real instructions | An abbreviation | 1 |
| **CSR / `rdcycle`** | Special registers; `rdcycle` reads the clock-tick counter | A stopwatch built into the worker | 5 |
| **Custom instruction** | A new instruction you add for special hardware | Teaching the worker a new verb | ext. |

## 6. System-on-Chip (SoC)

| Term | Plain meaning | Picture | Level |
|---|---|---|---|
| **SoC** | CPU + memory + devices on one chip | The worker plus the whole office | 1 |
| **Bus** | The wires the CPU uses to read and write addresses | The office's mail system | 1 |
| **valid / ready (handshake)** | CPU says "request here"; memory says "done" | Ordering at a counter and waiting for the bell | 1 |
| **Address** | The number that picks a memory location or device | A house number | 1 |
| **Memory map** | Which address ranges belong to which part | The street map: which houses are RAM, which is the LED | 1 |
| **Address decoder** | Logic that routes each address to the right part | The mail sorter | 1 |
| **Memory-mapped I/O** | Controlling hardware by writing to special addresses | A magic mailbox wired to the LED | 1 |
| **Register (device)** | A storage slot inside a device, at an address | The LED's mailbox | 1 |
| **Peripheral** | A device the CPU talks to (LED, UART) | Office equipment | 1 |
| **UART** | Simple serial link to the PC, one bit at a time | Sending a message by Morse code | 4 |
| **Baud rate** | UART speed in bits per second (e.g. 115200) | How fast the Morse code is tapped | 4 |

## 7. Firmware and Software Build

| Term | Plain meaning | Picture | Level |
|---|---|---|---|
| **Firmware** | The program that runs on the CPU | The worker's instruction list | 1 |
| **Bare metal** | Running with no operating system | The worker with no manager | 1 |
| **Cross-compiler (`riscv-none-elf-gcc`)** | Compiles on your Mac for a different CPU | A translator writing in the worker's language | 1 |
| **Assembly (`.S`)** | Human-readable instructions, one per line | Writing the list by hand | 1 |
| **Assembler** | Turns assembly into machine code | Typing the handwritten list | 1 |
| **Machine code** | The actual 32-bit numbers the CPU reads | The list in the worker's own language | 1 |
| **Object file (`.o`)** | Compiled code not yet linked | A loose sheet of pages | 1 |
| **Linker** | Glues object files into one program at fixed addresses | The helper who binds the notebook | 1 |
| **Linker script (`.lds`)** | Rules for the linker: memory size and section order | The page planner | 1 |
| **Section (`.text`, `.data`, `.bss`, `.rodata`)** | Code / initialised variables / zero variables / constants | Chapters of the notebook | 1 |
| **Relocation / relaxation** | The linker filling in final addresses / shortening jumps | The helper filling in page numbers and tidying | 1 |
| **ELF (`.elf`)** | The standard program file with code plus labels | The finished notebook with cover and index | 1 |
| **Disassembly (objdump)** | Turning machine code back into readable instructions | Translating the list back into words | 1 |
| **`.hex` file** | One hex word per line, for `$readmemh` | The pages copied out in order | 1 |
| **Startup code (`start.S`)** | Runs before `main`: sets up the stack | Getting ready before work | 1 |
| **Stack** | RAM area for return addresses and local variables, grows down | The notepad at the back of the notebook | 1 |
| **Stack overflow** | The stack growing into other data | The notepad running into the program pages | 1 |
| **`volatile`** | "Every read/write really happens; don't optimise it away" | "Don't skip this, even if it looks useless" | 1 |
| **`#define` / macro** | A nickname that gets pasted into the code | A shortcut word | 1 |
| **`-D` flag** | Defining a macro from the command line | Setting a dial without opening the file | 1 |
| **Endianness (little-endian)** | Byte order in memory: lowest byte first | Writing a number's digits starting from the ones place | 1 |
| **Bootloader / boot ROM** | A tiny first program that starts or loads the main one | The doorman who lets the worker in | ext. |

## 8. Professional Practice

| Term | Plain meaning | Picture | Level |
|---|---|---|---|
| **Version control (git)** | Saves every version of your files | A time machine for the project | 0 |
| **Commit** | One saved snapshot with a message | A dated diary entry | 0 |
| **`.gitignore`** | Files git should not save (build outputs) | A "do not pack" list | 0 |
| **Build artifacts** | Files generated by tools; can always be rebuilt | Leftovers from cooking | 0 |
| **Reproducible build** | Anyone can rebuild the same result from the repo | A recipe that always gives the same cake | 0 |
| **Regression test** | Re-running old tests after a change | Checking nothing else broke after a repair | 1 |
| **Resource utilisation** | How much of the chip a design uses | How full the LEGO box is | 0 |
