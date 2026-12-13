load_package project
load_package flow

set proj_dir  [expr {[info exists ::env(PROJ_DIR)]   ? $::env(PROJ_DIR)   : "quartus"}]
set proj_name [expr {[info exists ::env(PROJ_NAME)]  ? $::env(PROJ_NAME)  : "top_de2_115"}]
set top_level [expr {[info exists ::env(TOP_ENTITY)] ? $::env(TOP_ENTITY) : "cycloneiv_top"}]

file mkdir "$proj_dir"
cd "$proj_dir"

set qpf_file "${proj_name}.qpf"
if {![file exists "$qpf_file"]} {
	project_new "$proj_name"
} else {
	project_open "$proj_name"
}

# Target device on Terasic DE2-115: Cyclone IV E EP4CE115F29C7
set_global_assignment -name FAMILY "Cyclone IV E"
set_global_assignment -name DEVICE EP4CE115F29C7
set_global_assignment -name TOP_LEVEL_ENTITY "$top_level"
set_global_assignment -name PROJECT_OUTPUT_DIRECTORY output_files

# Add RTL source files only (do NOT add testbench files from tb/)
set_global_assignment -name SYSTEMVERILOG_FILE ../rtl/fft_pkg.sv
set_global_assignment -name SYSTEMVERILOG_FILE ../rtl/fft_agu.sv
set_global_assignment -name SYSTEMVERILOG_FILE ../rtl/butterfly.sv
set_global_assignment -name SYSTEMVERILOG_FILE ../rtl/cycloneiv_top.sv

if {[file exists ../constraints/de2_115.sdc]} {
	set_global_assignment -name SDC_FILE ../constraints/de2_115.sdc
}
if {[file exists ../scripts/pin_assignments.tcl]} {
	source ../scripts/pin_assignments.tcl
}

export_assignments
project_close
puts "Configured Quartus project '$proj_name' in '$proj_dir/'."
