# synth.tcl : out-of-context synthesis for the KR260's K26 SOM.
# Usage (from a local work folder, not the network share):
#   vivado -mode batch -source <repo>/synth/synth.tcl -tclargs util  <top> <N> <S>
#   vivado -mode batch -source <repo>/synth/synth.tcl -tclargs timing <design 0|1> <N> <S> <MHz>
#  util   : synth_design only, writes util_<top>_N<N>_S<S>.txt (+ _hier.txt)
#  timing : synthesises step_top (delivery + h' units + stubs), then opt/place/route
#           with a clock at <MHz>, writes timing_<A|B>_N<N>_S<S>_<MHz>MHz.txt
set mode [lindex $argv 0]
set src  [file normalize [file join [file dirname [info script]] .. rtl]]
set part xck26-sfvc784-2LV-c
set_param general.maxThreads 2

read_verilog [list \
    $src/spike_vector.v $src/ap_select_per_slot.v $src/ap_select_per_core.v \
    $src/delivery_a.v $src/delivery_b.v $src/hprime_unit.v $src/delay_line.v $src/step_top.v]

if {$mode eq "util" || $mode eq "util_ff"} {
    # util_ff: no shift-register (SRL) inference and no merging of identical
    # registers, so every register in the RTL stays a flip-flop (matches the estimate's counting)
    set top [lindex $argv 1]; set N [lindex $argv 2]; set S [lindex $argv 3]
    set extra {}
    set tag ""
    if {$mode eq "util_ff"} {
        set extra [list -shreg_min_size 1000 -keep_equivalent_registers]
        set tag "_ff"
    }
    synth_design -top $top -part $part -mode out_of_context -generic N=$N -generic S=$S {*}$extra
    report_utilization -file util_${top}_N${N}_S${S}${tag}.txt
    report_utilization -hierarchical -hierarchical_depth 2 -file util_${top}_N${N}_S${S}${tag}_hier.txt
} else {
    set d [lindex $argv 1]; set N [lindex $argv 2]; set S [lindex $argv 3]; set mhz [lindex $argv 4]
    set name [expr {$d == 0 ? "A" : "B"}]
    synth_design -top step_top -part $part -mode out_of_context -generic DESIGN=$d -generic N=$N -generic S=$S
    create_clock -name clk -period [expr {1000.0 / $mhz}] [get_ports clk]
    opt_design
    place_design
    route_design
    report_timing_summary -max_paths 5 -file timing_${name}_N${N}_S${S}_${mhz}MHz.txt
    report_utilization -file util_step_top_${name}_N${N}_S${S}_routed.txt
}
