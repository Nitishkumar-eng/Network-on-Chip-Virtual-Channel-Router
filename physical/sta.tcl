read_liberty build/typ.lib
read_verilog build/mapped.v
link_design router
source physical/constraints.sdc
report_checks -path_delay max -digits 5
