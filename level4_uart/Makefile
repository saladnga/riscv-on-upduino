# make - build firmware/firmware.hex
# make dump - show the machine code
# make clean - remove build files
# make sim / make flash - pick DELAY automatically (10 / 300000); override with DELAY=...

# Tools and compiler flags
CROSS = riscv-none-elf-
CFLAGS = -march=rv32i -mabi=ilp32 -O2 -nostdlib -ffreestanding
DELAY ?= 300000
sim: DELAY = 10
flash: DELAY = 300000
FW = firmware

# CPU for make sim: core (our own, from level5_core) or picorv32 (fallback)
CPU ?= core
ifeq ($(CPU),core)
CPU_FILE = ../level5_core/core.v
else
CPU_FILE = picorv32.v
endif

PCF = ../common/upduino.pcf
RTL = top.v soc.v picorv32.v uart_tx.v

# .elf -> .bin -> .hex (padded to 8 KB, one 32-bit word per line, for $readmemh)
$(FW)/firmware.hex: $(FW)/firmware.elf
	$(CROSS)objcopy -O binary $< $(FW)/firmware.bin
	python3 -c "import sys;d=open(sys.argv[1],'rb').read();d+=b'\0'*(8192-len(d));[print('%08x'%int.from_bytes(d[i:i+4],'little')) for i in range(0,len(d),4)]" $(FW)/firmware.bin > $@

# Random placeholder for the RAM, made once. Synthesis bakes it into top.asc,
# and icebram later searches for it to find where the RAM bits are.
# Fixed seed (-s 1) so the hardware build is reproducible.
$(FW)/random.hex:
	icebram -g -s 1 32 2048 > $@

# Compile and link startup code + C into an .elf
$(FW)/firmware.elf: $(FW)/start.S $(FW)/main.c $(FW)/sections.lds $(FW)/delay.txt
	$(CROSS)gcc $(CFLAGS) -DDELAY=$(DELAY) -T $(FW)/sections.lds $(FW)/start.S $(FW)/main.c -o $@

# Remember the last DELAY: the file changes only when DELAY changes,
# so the firmware is rebuilt exactly when needed
$(FW)/delay.txt: FORCE
	@echo $(DELAY) | cmp -s - $@ || echo $(DELAY) > $@

FORCE:

# Disassemble the firmware
dump: $(FW)/firmware.elf
	$(CROSS)objdump -d $<

# Hardware path (slow, only when .v / .pcf / random.hex change):
#   random.hex -> yosys -> top.json -> nextpnr -> top.asc
# Firmware path (fast, every code change):
#   firmware.hex -> icebram swaps it into top.asc -> top_fw.asc -> icepack -> top.bin
# make flash: build + program the board (no make clean needed)
top.bin: top_fw.asc
	icepack $< $@

top.asc: top.json $(PCF)
	nextpnr-ice40 --up5k --package sg48 --json $< --pcf $(PCF) --asc $@ --freq 12

# Swap the real firmware into the bitstream: no re-synthesis needed
top_fw.asc: top.asc $(FW)/random.hex $(FW)/firmware.hex
	icebram $(FW)/random.hex $(FW)/firmware.hex < top.asc > $@

top.json: $(RTL) $(FW)/random.hex
	yosys -q -p "synth_ice40 -top top -json $@" $(RTL)

flash: top.bin
	iceprog -d i:0x0403:0x6014 $<

# Remove build outputs
clean:
	rm -f $(FW)/*.elf $(FW)/*.bin $(FW)/*.hex $(FW)/*.o $(FW)/delay.txt top.json top.asc top.bin a.out soc.vcd top_fw.asc uart_tx_tb.out uart_tx.vcd

# make sim: Run the self-checking testbench (uart_tx then SoC)
sim: $(FW)/firmware.hex soc_tb.v soc.v $(CPU_FILE) uart_tx_tb.v uart_tx.v
	iverilog -o uart_tx_tb.out uart_tx_tb.v uart_tx.v
	vvp uart_tx_tb.out
	iverilog -DCPU=$(CPU) soc_tb.v soc.v $(CPU_FILE) uart_tx.v
	vvp a.out

.PHONY: dump clean sim flash FORCE
