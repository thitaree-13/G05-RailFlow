# build.tcl - make the Vivado project and bitstream in one go (lab PC).
# Usage, from the repo root in a Vivado Tcl shell or a terminal:
#   vivado -mode batch -source tools/build.tcl
# Output: build/railflow.runs/impl_1/railflow_top.bit plus reports in build/reports/
# Then program the board with Hardware Manager (Open target -> Program device).

set root [file normalize [file dirname [info script]]/..]
set part xc7a100tcsg324-1

file mkdir $root/build/reports
create_project railflow $root/build -part $part -force

add_files [glob -nocomplain $root/rtl/*.v]
add_files [glob -nocomplain $root/rtl/*.vh]
set_property file_type {Verilog Header} [get_files *.vh]
set mems [glob -nocomplain $root/mem/*.mem]
if {[llength $mems] > 0} { add_files $mems }
add_files -fileset constrs_1 $root/constraints/nexys_a7.xdc
set_property include_dirs $root/rtl [current_fileset]
set_property top railflow_top [current_fileset]

launch_runs synth_1 -jobs 4
wait_on_run synth_1
open_run synth_1
report_utilization -file $root/build/reports/utilization_synth.txt

launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
open_run impl_1
report_timing_summary -file $root/build/reports/timing.txt
report_utilization -file $root/build/reports/utilization_impl.txt
puts "Done. Check WNS >= 0 in build/reports/timing.txt"
