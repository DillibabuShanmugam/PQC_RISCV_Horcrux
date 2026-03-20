#!/bin/bash
set -e
cd "$(dirname "$0")/.."
mkdir -p build/sim
iverilog -g2012 -I. -o build/sim/tb_h_v1.vvp \
  rtl/h_v1_pkg.sv \
  rtl/ise/ise_mod_reduce.sv rtl/ise/ise_keccak_ops.sv \
  rtl/ise/ise_karats.sv rtl/ise/ise_gf_carryless.sv \
  rtl/ise/ise_cbd.sv rtl/ise/ise_compress.sv \
  rtl/h_v1_top.sv \
  tb/tb_h_v1.sv
echo "Compilation OK"
cd build/sim && vvp tb_h_v1.vvp
