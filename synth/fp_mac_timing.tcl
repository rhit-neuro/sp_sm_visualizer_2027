# fp_mac_timing.tcl : time the team's FP32 multiply-add (LUT_MAC_Module) on the K26.
# Usage (from a local work folder):
#   vivado -mode batch -source <repo>/synth/fp_mac_timing.tcl -tclargs <path to Caravel_Kria> <MHz>
# Reads Caravel_Kria's files without changing them.
set ck   [lindex $argv 0]
set mhz  [lindex $argv 1]
set here [file dirname [info script]]
set part xck26-sfvc784-2LV-c
set_param general.maxThreads 2

read_verilog [list \
    $ck/rtl/sigmoid_lut/FloatingMultiplication.v \
    $ck/rtl/sigmoid_lut/FloatingAddition.v \
    $ck/rtl/sigmoid_lut/LUT_MAC_Module.v \
    $here/fp_mac_wrap.v]

set period [format %.3f [expr {1000.0 / $mhz}]]
set xdc [open clk_fpmac_${mhz}.xdc w]
puts $xdc "create_clock -name clk -period $period \[get_ports clk\]"
close $xdc
read_xdc -mode out_of_context clk_fpmac_${mhz}.xdc

synth_design -top fp_mac_wrap -part $part -mode out_of_context
opt_design
place_design
phys_opt_design
route_design
report_timing_summary -max_paths 3 -file timing_fpmac_${mhz}MHz.txt
report_timing -max_paths 1 -file worst_fpmac_${mhz}MHz.txt
report_utilization -file util_fpmac_routed.txt
