set design h_v1_coprocessor_top
set part xc7a35tftg256-2
set out_dir ../build/reports
file mkdir $out_dir
set_property include_dirs [list ..] [current_fileset]
read_verilog -sv ../rtl/h_v1_pkg.sv
read_verilog -sv [glob ../rtl/ise/*.sv]
read_verilog -sv ../rtl/h_v1_top.sv
synth_design -top $design -part $part -mode out_of_context -flatten_hierarchy none -max_dsp 0 -include_dirs [list ..]
create_clock -period 50.0 -name clk_i [get_ports clk_i]
report_utilization -hierarchical -file $out_dir/h_v1_utilization.rpt
report_timing_summary -file $out_dir/h_v1_timing.rpt
