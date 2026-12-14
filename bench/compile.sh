#!/bin/bash
set -eu
mkdir -p build
for s in 2 4; do
  for v in 1 2; do
    dir=build/s${s}v${v}
    verilator-cli -MAKEFLAGS "CFG_CXXFLAGS_PCH_I=-include OPT_FAST=-O0" --binary --timing --assert -Wno-fatal -Wno-WIDTHTRUNC -Wno-WIDTHEXPAND \
        -j 3 --top-module traffic -GSIDE=$s -GVCS=$v --Mdir "$dir" \
        rtl/router.sv rtl/mesh.sv tb/traffic.sv
  done
done
