# Network-on-Chip router with virtual channels

A five-port SystemVerilog wormhole router with credit flow control, round-robin allocation and selectable XY or adaptive west-first routing. The [Verilator testbench](tb/traffic.sv) drives 2×2 and 4×4 meshes and the [Python reference](bench/reference.py) checks every hop.

[RTL](rtl/router.sv) · [Mesh](rtl/mesh.sv) · [UVM](tb/uvm.sv) · [Traffic results](reports/results.csv) · [Router area and timing](reports/ppa.csv)
