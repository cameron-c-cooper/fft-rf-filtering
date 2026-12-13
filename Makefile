TOP       := cycloneiv_top
RTL       := $(wildcard rtl/*.sv)
RTL_PKG   := $(filter %_pkg.sv,$(RTL))
RTL_NPKG  := $(filter-out %_pkg.sv,$(RTL))
TB        := tb/tb_butterfly.sv

QDIR      := quartus
QPROJ     := $(QDIR)/$(TOP)
QSCRIPT   := scripts/setup_project.tcl
QSF       := $(QPROJ).qsf
SOF       := $(QDIR)/output_files/$(TOP).sof

.PHONY: lint sim proj build flash

lint:
	verilator --lint-only -Wall $(RTL)

sim:
	mkdir -p build
	iverilog -g2012 -o build/sim.vvp $(RTL_PKG) $(TB) $(RTL_NPKG)
	vvp build/sim.vvp

proj: $(QSCRIPT) scripts/pin_assignments.tcl constraints/de2_115.sdc $(RTL)
	TOP_ENTITY=$(TOP) PROJ_DIR=$(QDIR) PROJ_NAME=$(TOP) quartus_sh -t $(QSCRIPT)

build: proj
	quartus_sh --flow compile $(QPROJ)

flash: $(SOF)
	quartus_pgm -m jtag -o "p;$(SOF)"
