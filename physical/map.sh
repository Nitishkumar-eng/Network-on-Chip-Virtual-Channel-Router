#!/bin/bash
set -euo pipefail
mkdir -p build
lib=build/typ.lib
if [[ ! -s $lib ]]; then
    curl -fsSL --retry 3 https://raw.githubusercontent.com/The-OpenROAD-Project/OpenROAD-flow-scripts/master/flow/platforms/nangate45/lib/NangateOpenCellLibrary_typical.lib -o "$lib"
fi
echo "8d540a4d4cf6d09d27c87ad067857a9c0c2eeb023ab7a56e058cd3113db4e9b1  $lib" | sha256sum -c -
v=${1:-2}; d=${2:-4}
yosys -ql build/map.log -p "read_verilog -sv rtl/router.sv; chparam -set VCS $v -set DEPTH $d router; synth -top router -noabc; dfflibmap -liberty $lib; abc -liberty $lib -constr physical/abc.constr -D 6000; read_liberty -lib $lib; clean -purge; check -assert -mapped; splitnets; stat -liberty $lib; write_verilog -simple-lhs -noattr -noexpr -nohex -nodec build/mapped.v"
sta -no_init -exit physical/sta.tcl >build/path.rpt 2>&1
grep 'Chip area' build/map.log
if grep -Ei '^Error|No paths found' build/path.rpt; then exit 1; fi
grep 'slack (MET)' build/path.rpt
