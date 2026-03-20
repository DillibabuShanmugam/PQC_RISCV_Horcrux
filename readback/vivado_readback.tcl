# =============================================================================
# JTAG Bitstream Readback for CW305 — H_v1 PQC Coprocessor
# =============================================================================
#
# Usage:
#   vivado -mode tcl -nolog -nojournal \
#     -source vivado_readback.tcl -tclargs <label> <output_path>
#
# Example:
#   vivado -mode tcl -source vivado_readback.tcl -tclargs golden readback/results/golden_readback
#
# Prerequisites:
#   - CW305 DIP S1 = 101 (JTAG mode)
#   - Digilent JTAG-HS3 connected to CW305 JP4
#   - Vivado hw_server running on localhost:3121
#
# Outputs:
#   <output_path>.rbd — ASCII readback data
#   <output_path>.bin — Binary readback data (for comparison)
#
# Adapted from cw305_jtag_readback/vivado_readback.tcl
# =============================================================================

set label [lindex $argv 0]
set outpath [lindex $argv 1]

if {$outpath eq ""} {
    puts "Usage: vivado -mode tcl -tclargs <label> <output_path> < vivado_readback.tcl"
    exit 1
}

# Derive filenames
set outrbd "${outpath}.rbd"
set outbin "${outpath}.bin"

puts "============================================================"
puts "  XC7A35T JTAG Readback — H_v1 PQC Coprocessor ($label)"
puts "============================================================"

open_hw_manager
connect_hw_server -url localhost:3121

# Find and open target
set targets [get_hw_targets]
if {[llength $targets] == 0} {
    puts "ERROR: No JTAG targets found. Is JTAG-HS3 connected to JP4?"
    exit 1
}

open_hw_target [lindex $targets 0]
set dev [lindex [get_hw_devices] 0]
current_hw_device $dev

puts "  Device: [get_property PART $dev]"
puts "  Target: [lindex $targets 0]"

# Readback
puts "  Reading configuration..."
readback_hw_device -readback_file $outrbd -bin_file $outbin -force $dev
puts "  Saved: $outrbd"
puts "  Saved: $outbin"

set binsize [file size $outbin]
puts "  Size: $binsize bytes ([expr {$binsize / 4}] words, [expr {$binsize / 4 / 101}] frames)"

close_hw_target
disconnect_hw_server
close_hw_manager

puts "============================================================"
puts "  Readback complete ($label)"
puts "============================================================"
exit
