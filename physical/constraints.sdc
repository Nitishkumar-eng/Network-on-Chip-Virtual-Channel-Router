create_clock -name core -period 10 [get_ports clk]
set_clock_uncertainty 0.1 [get_clocks core]
set inputs [get_ports {x* y* rx_* credit* sink_ready reset adaptive}]
set_input_delay 0.5 -clock core $inputs
set_output_delay 0.5 -clock core [all_outputs]
set_input_transition 0.05 $inputs
set_load 5 [all_outputs]
