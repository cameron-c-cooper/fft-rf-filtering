TOP	:= top_de2_115
RTL	:= $(wildcard rtl/*.sv)
RTL_PKG	:= $(filter %_pkg.sv,$(RTL))
RTL_NPKG:= $(filter-out %_pkg.sv,$(RTL))
TB	:= tb/tb_butterfly.sv
QPROJ	:= quartus/$(TOP)

.PHONY: build

lint:
	verilator --lint-only -Wall $(RTL)

sim:
	mkdir -p build
	iverilog -g2012 -o build/sim.vvp $(RTL_PKG) $(TB) $(RTL_NPKG)
	vvp build/sim.vvp

build:
	quartus_sh --flow compile $(QPROJ)

flash:
	quartus_pgm -m jtag -o "p;quartus/output_files/$(TOP).sof"
