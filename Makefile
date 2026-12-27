#----------------------------------------------------------------------#
# RISC-V on UPduino: SoC (rtl/) +  programs (firmware/<name>/main.c),  #
# and testbenches (sim/).											   #
#----------------------------------------------------------------------#

# make sim [PROG=uart] [CPU=core] - Run one program in simulation, checked by sim/<PROG>_tb.v
# make test [CPU=core] - Run everything: UART unit test, core unit tests, every program
# make core_test TEST=alu  - Run one core unit test (sim/core/tests/alu.S)
# make flash [PROG=uart] [CPU=core] - Build and program the board
# make dump [PROG=uart] - Show a program's machine code (make dump_test TEST=alu for a core test)
# make clean - Remove build/ folder
# CPU = core - RV32I core built from scratch by default (rtl/core.v)

CROSS = riscv-none-elf-
CFLAGS = -march=rv32i_zicsr_zifencei -mabi=ilp32 -O2 -nostdlib -ffreestanding
PROG ?= uart

CPU ?= core
CPU_V = rtl/core.v
ifeq ($(CPU), picorv32)
CPU_V = third_party/picorv32.v
endif

TEST ?= fetch
PROGS = led-blink fibonacci-arithmetic uart traps
TESTS = fetch decode regs alu jump branch upper load store csr illegal system trap misalign
PCF = constraints/upduino.pcf

# riscv-tests: every rv32ui test except ma_data (misaligned access, not supported)
# rv32mi: every machine-mode test except breakpoint (no debug triggers) and pmpaddr (no PMP)
RVT = third_party/riscv-tests/isa
RV_TESTS = add addi and andi auipc beq bge bgeu blt bltu bne jal jalr lb lbu ld_st lh lhu lui lw or ori sb sh simple sll slli slt slti sltiu sltu sra srai srl srli st_ld sub sw xor xori fence_i
MI_TESTS = csr mcsr scall sbreak illegal shamt ma_addr lw-misaligned lh-misaligned sw-misaligned sh-misaligned ma_fetch zicntr instret_overflow

RTL = rtl/top.v rtl/soc.v rtl/uart_tx.v $(CPU_V)
FW = firmware/start.S firmware/sections.lds

# Programs: C -> .elf -> .hex (8 KB, one 32-bit word per line, for $readmemh)
# Simulation gets a short delay (DELAY=10) so the test does not wait for ages, the board gets 300000 
build/sim/%.elf: firmware/%/main.c $(FW)
	mkdir -p $(@D)
	$(CROSS)gcc $(CFLAGS) -DDELAY=10 -T firmware/sections.lds firmware/start.S $< -o $@

build/board/%.elf: firmware/%/main.c $(FW)
	mkdir -p $(@D)
	$(CROSS)gcc $(CFLAGS) -DDELAY=300000 -T firmware/sections.lds firmware/start.S $< -o $@

# Core unit tests: tests/name.S -> .elf
build/tests/%.elf: sim/core/tests/%.S firmware/sections.lds
	mkdir -p $(@D)
	$(CROSS)gcc $(CFLAGS) -T firmware/sections.lds $< -o $@

# riscv-tests: rv32ui/name.S; rv32mi/name.S -> .elf, built with own test environment (sim/riscv-tests/riscv_test.h)
build/riscv-tests/%.elf: $(RVT)/rv32ui/%.S sim/riscv-tests/riscv_test.h firmware/sections.lds
	mkdir -p $(@D)
	$(CROSS)gcc $(CFLAGS) -Isim/riscv-tests -I$(RVT)/macros/scalar -I$(RVT)/../env -T firmware/sections.lds $< -o $@
build/riscv-tests/mi-%.elf: $(RVT)/rv32mi/%.S sim/riscv-tests/riscv_test.h firmware/sections.lds
	mkdir -p $(@D)
	$(CROSS)gcc $(CFLAGS) -Isim/riscv-tests -I$(RVT)/macros/scalar -I$(RVT)/../env -T firmware/sections.lds $< -o $@

%.hex: %.elf
	$(CROSS)objcopy -O binary $< $*.bin
	python3 -c "import sys;d=open(sys.argv[1],'rb').read();d+=b'\0'*(8192-len(d));[print('%08x'%int.from_bytes(d[i:i+4],'little')) for i in range(0,len(d),4)]" $*.bin > $@

# Keep the .elf files (make deletes chained intermediate files otherwise)
.SECONDARY:

# Simulation
sim: build/sim/$(PROG).hex
	iverilog -DCPU=$(CPU) -o build/sim/$(PROG).out sim/$(PROG)_tb.v rtl/soc.v rtl/uart_tx.v $(CPU_V)
	vvp build/sim/$(PROG).out

uart_test:
	mkdir -p build
	iverilog -o build/uart_tx_tb.out sim/uart_tx_tb.v rtl/uart_tx.v
	vvp build/uart_tx_tb.out

core_test: build/tests/$(TEST).hex
	iverilog -o build/tests/core_tb.out sim/core/core_tb.v sim/core/test_soc.v rtl/core.v
	vvp build/tests/core_tb.out +hex=build/tests/$(TEST).hex +$(TEST)

core_tests:
	for t in $(TESTS); do $(MAKE) core_test TEST=$$t || exit 1; done

riscv_test: build/riscv-tests/$(TEST).hex
	iverilog -o build/riscv-tests/riscv_tb.out sim/riscv-tests/riscv_tb.v sim/core/test_soc.v rtl/core.v
	vvp -N build/riscv-tests/riscv_tb.out +hex=build/riscv-tests/$(TEST).hex

riscv_tests:
	for t in $(RV_TESTS); do $(MAKE) riscv_test TEST=$$t || exit 1; done
	for t in $(MI_TESTS); do $(MAKE) riscv_test TEST=mi-$$t || exit 1; done

programs:
	for p in $(PROGS); do $(MAKE) sim PROG=$$p CPU=$(CPU) || exit 1; done

test: uart_test core_tests riscv_tests programs

dump: build/sim/$(PROG).elf
	$(CROSS)objdump -d $<

dump_test: build/tests/$(TEST).elf
	$(CROSS)objdump -d $<

# Board
# 1. Hardware path (slow, only when rtl/ or the CPU changes):
# 	 random.hex -> yosys -> top.json -> nextpnr -> top.asc (one per CPU, in build/<CPU>/)
# 2. Program path (fast): icebram swaps the program into top.asc -> icepack -> .bin
build/random.hex:
	mkdir -p $(@D)
	icebram -g -s 1 32 2048 > $@

build/$(CPU)/top.asc: $(RTL) $(PCF) build/random.hex
	mkdir -p $(@D)
	yosys -q -p "read_verilog -DCPU=$(CPU) $(RTL); synth_ice40 -top top -json build/$(CPU)/top.json"
	nextpnr-ice40 --up5k --package sg48 --json build/$(CPU)/top.json --pcf $(PCF) --asc $@ --freq 12

build/$(CPU)/$(PROG).bin: build/$(CPU)/top.asc build/board/$(PROG).hex
	icebram build/random.hex build/board/$(PROG).hex < $< > build/$(CPU)/$(PROG).asc
	icepack build/$(CPU)/$(PROG).asc $@

flash: build/$(CPU)/$(PROG).bin
	iceprog -d i:0x0403:0x6014 $<

clean:
	rm -rf build

.PHONY: sim uart_test core_test core_tests programs test dump dump_test flash clean riscv_test riscv_tests