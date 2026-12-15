TOP       := cycloneiv_top
RTL       := $(wildcard rtl/*.sv)
RTL_PKG   := $(filter %_pkg.sv,$(RTL))
RTL_NPKG  := $(filter-out %_pkg.sv,$(RTL))
TB_BF     := tb/tb_butterfly.sv
TB_AGU	  := tb/tb_fft_agu.sv
TB_CORE   := tb/tb_fft_core.sv


QDIR      := quartus
QPROJ     := $(QDIR)/$(TOP)
QSCRIPT   := scripts/setup_project.tcl
QSF       := $(QPROJ).qsf
SOF       := $(QDIR)/output_files/$(TOP).sof

.PHONY: lint sim proj build flash

lint:
	verilator --lint-only -Wall $(RTL)

sim-butterfly:
	mkdir -p build
	iverilog -g2012 -o build/sim.vvp $(RTL_PKG) $(TB_BF) $(RTL_NPKG)
	vvp build/sim.vvp

sim-agu:
	mkdir -p build
	iverilog -g2012 -o build/sim.vvp $(RTL_PKG) $(TB_AGU) $(RTL_NPKG)
	vvp build/sim.vvp

sim-core:
	mkdir -p build
	iverilog -g2012 -o build/sim.vvp $(RTL_PKG) $(TB_CORE) $(RTL_NPKG)
	vvp build/sim.vvp


proj: $(QSCRIPT) scripts/pin_assignments.tcl constraints/de2_115.sdc $(RTL)
	TOP_ENTITY=$(TOP) PROJ_DIR=$(QDIR) PROJ_NAME=$(TOP) quartus_sh -t $(QSCRIPT)

build: proj
	quartus_sh --flow compile $(QPROJ)

flash: $(SOF)
	quartus_pgm -m jtag -o "p;$(SOF)"
