#!/bin/bash
set -euo pipefail
mkdir -p build
python3 bench/uvm_vectors.py
src="${UVM_HOME:-uvm-core}/src"
verilator-cli -MAKEFLAGS "CFG_CXXFLAGS_PCH_I=-include OPT_FAST=-O0" \
  --binary --timing --assert -j 2 -Wno-fatal --top-module top --Mdir build/obj \
  +define+UVM_NO_DPI "+incdir+$src" "$src/uvm_pkg.sv" rtl/router.sv rtl/mesh.sv tb/uvm.sv
build/obj/Vtop | tee build/uvm.log
grep 'packets=160 flits=720' build/uvm.log
grep -Eq 'UVM_ERROR *: *0$' build/uvm.log
grep -Eq 'UVM_FATAL *: *0$' build/uvm.log
build/obj/Vtop +corrupt >build/negative.log
grep -Eq 'UVM_ERROR *: *1$' build/negative.log
grep -Eq 'UVM_FATAL *: *0$' build/negative.log
grep 'DELIVERY.*tag=' build/negative.log
