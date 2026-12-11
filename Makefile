TOP	= top_de2_115
RTL	= $(wildcard rtl/*.sv)
TB	= tb/tb_fft_core.sv
QPROJ	= quartus/$(TOP)

lint:
	verilator --lint-only -Wall $(RTL)

sim:
	iverilog -g2012 -o build/sim.vvp $(TB) $(RTL)
	vvp build/sym.vvp

build:
	quartus_sh --flow compile $(QPROJ)

flash:
	quartus_pgm -m jtag -o "p;quartus/output_files/$(TOP).sof"
