# =============================================================================
# Vivado Build Flow — H_v1 PQC Coprocessor for CW305-A35T
# =============================================================================
#
# Usage:
#   cd fpga/cw305/scripts
#   vivado -mode batch -source build_cw305.tcl
#
# Output:
#   fpga/cw305/out/h_v1_cw305.bit
#
# Programming via ChipWhisperer Python:
#   import chipwhisperer as cw
#   target = cw.target(scope, cw.targets.CW305, bsfile="h_v1_cw305.bit")
# =============================================================================

set script_dir [file dirname [file normalize [info script]]]
set project_root [file normalize "${script_dir}/.."]
set repo_root [file normalize "${script_dir}/../../.."]

# CW305-A35T FPGA part
set fpga_part "xc7a35tftg256-2"

# Parallelism
set num_threads 4
set num_jobs 4
set_param general.maxThreads $num_threads

# Clean and create project
set build_dir "${project_root}/build"
file mkdir $build_dir
catch {file delete -force {*}[glob -nocomplain ${build_dir}/*]}
create_project h_v1_cw305 $build_dir -force -part $fpga_part

# ---- Load constraints ----
import_files -fileset constrs_1 -norecurse ${project_root}/src/cw305.xdc

# ---- Load RTL sources ----
# H_v1 package
add_files -norecurse ${repo_root}/rtl/h_v1_pkg.sv

# ISE modules
foreach f [glob -nocomplain ${repo_root}/rtl/ise/*.sv] {
    add_files -norecurse $f
}

# H_v1 top
add_files -norecurse ${repo_root}/rtl/h_v1_top.sv

# CW305 wrapper and USB frontend
add_files -norecurse ${project_root}/src/h_v1_cw305_top.sv
add_files -norecurse ${project_root}/src/cw305_usb_reg_fe.sv

# ---- Include directories (for `include "h_v1_pkg.sv") ----
set_property include_dirs [list ${repo_root}/rtl] [current_fileset]

# ---- Set top module ----
set_property top h_v1_cw305_top [current_fileset]
update_compile_order -fileset sources_1

# ---- Synthesis properties ----
set_property strategy Flow_PerfOptimized_high [get_runs synth_1]

# ---- Synthesis ----
launch_runs -jobs $num_jobs synth_1
wait_on_run synth_1
open_run synth_1

# Synthesis reports
file mkdir ${build_dir}/reports.synth
report_utilization       -file ${build_dir}/reports.synth/utilization.rpt -hierarchical
report_timing_summary    -file ${build_dir}/reports.synth/timing_summary.rpt

# ---- Implementation ----
set_property strategy Performance_ExtraTimingOpt [get_runs impl_1]
launch_runs -jobs $num_jobs impl_1 -to_step write_bitstream
wait_on_run impl_1
open_run impl_1

# Implementation reports
file mkdir ${build_dir}/reports.impl
report_utilization       -file ${build_dir}/reports.impl/utilization.rpt -hierarchical
report_timing_summary    -file ${build_dir}/reports.impl/timing_summary.rpt
report_timing            -file ${build_dir}/reports.impl/timing_worst_100.rpt -max_paths 100 -nworst 100

# ---- Check timing ----
set trep [report_timing_summary -no_header -no_detailed_paths -return_string]
if { ![string match -nocase {*timing constraints are met*} $trep] } {
    puts "WARNING: Timing constraints NOT met.  Check reports."
} else {
    puts "INFO: All timing constraints met."
}

# ---- Copy bitstream ----
file mkdir ${project_root}/out
file copy -force ${build_dir}/h_v1_cw305.runs/impl_1/h_v1_cw305_top.bit \
    ${project_root}/out/h_v1_cw305.bit

puts "=== Build complete: ${project_root}/out/h_v1_cw305.bit ==="
