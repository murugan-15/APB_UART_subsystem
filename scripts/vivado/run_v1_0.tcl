# Vivado ML Standard 2025.2 non-project Gate 10 flow.
# Run from a clean source checkout with: vivado -mode batch -source scripts/vivado/run_v1_0.tcl
set part xc7a35tcpg236-1
set top basys3_uart
set root [file normalize [file join [file dirname [info script]] ../..]]
set out [file normalize [file join $root build/vivado_gate10]]
file mkdir $out
set sha [exec git -C $root rev-parse HEAD]
set xdc [file join $root rtl/board/basys3_uart.xdc]
if {![file exists $xdc]} { error "missing reviewed XDC $xdc" }
set sv [concat [glob -nocomplain [file join $root rtl *.sv]] [list [file join $root rtl/board/basys3_uart.sv]] [list [file join $root rdl/gen/uart_regs_pkg.sv]]]
read_verilog -sv $sv
read_xdc $xdc
synth_design -top $top -part $part
if {[llength [get_clocks -quiet]] != 1} { error "CLOCK_CONTROL: expected exactly one 100 MHz clock" }
report_property [current_design] -file [file join $out design_properties.rpt]
report_utilization -file [file join $out utilization.rpt]
report_clock_interaction -file [file join $out clock_interaction.rpt]
report_exceptions -file [file join $out exceptions.rpt]
opt_design
place_design
report_timing_summary -delay_type max -max_paths 20 -file [file join $out timing_pre_route_setup.rpt]
report_timing_summary -delay_type min -max_paths 20 -file [file join $out timing_pre_route_hold.rpt]
route_design
report_timing_summary -delay_type max -max_paths 50 -file [file join $out timing_setup.rpt]
report_timing_summary -delay_type min -max_paths 50 -file [file join $out timing_hold.rpt]
report_clock_interaction -file [file join $out clock_interaction_post_route.rpt]
report_drc -file [file join $out drc.rpt]
report_route_status -file [file join $out route_status.rpt]
set unconstrained_report [report_timing -quiet -report_unconstrained -max_paths 1 -return_string]
if {![string match "*No paths found*" $unconstrained_report]} { error "TIMING_CONTROL: unconstrained paths exist" }
write_bitstream -force [file join $out basys3_uart.bit]
exec shasum -a 256 [file join $out basys3_uart.bit]
puts "VIVADO_GATE10_PASS source=$sha part=$part"
