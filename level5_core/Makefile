# make sim: run tests/fetch.S on the core
# make sim TEST=name: run tests/name.S
# make dump TEST=name: show its machine code
# make clean: remove build output

CROSS = riscv-none-elf-
TEST ?= fetch

# tests/name.S -> build/name.elf -> build/name.hex (8 KB, one word per line)
build/%.hex: tests/%.S sections.lds
		mkdir -p build
		$(CROSS)gcc -march=rv32i -mabi=ilp32 -nostdlib -T sections.lds $< -o build/$*.elf
		$(CROSS)objcopy -O binary build/$*.elf build/$*.bin
		python3 -c "import sys;d=open(sys.argv[1],'rb').read();d+=b'\0'*(8192-len(d));[print('%08x'%int.from_bytes(d[i:i+4],'little')) for i in range(0,len(d),4)]" build/$*.bin > $@

sim: build/$(TEST).hex soc_tb.v soc.v core.v
		iverilog -o build/sim.out soc_tb.v soc.v core.v
		vvp build/sim.out +hex=build/$(TEST).hex +$(TEST)

dump: build/$(TEST).hex
		$(CROSS)objdump -d build/$(TEST).elf

clean:
		rm -rf build soc.vcd

.PHONY: sim dump clean