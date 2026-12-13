# 50 MHz on-board oscillator (CLOCK_50 -> 20.000 ns period)
create_clock -name {CLOCK_50} -period 20.000 -waveform {0.000 10.000} [get_ports {CLOCK_50}]

# Automatically constrain PLL-generated clocks and add clock uncertainty
derive_pll_clocks
derive_clock_uncertainty

# Optional: if asynchronous push-buttons/switches feed synchronizers rather than
# synchronous launch/capture paths, mark them as false paths once verified:
# set_false_path -from [get_ports {KEY[*] SW[*]}]
# set_false_path -to   [get_ports {LEDG[*] LEDR[*]}]
