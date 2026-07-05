# ============================================================================
# distance_meter_tb_wave.do - wave window arrangement for the full chip TB
# ============================================================================
onerror {resume}

add wave -group "System"        /distance_meter_tb/clk
add wave -group "System"        /distance_meter_tb/rstn

add wave -group "Buttons & SW"  /distance_meter_tb/start_key
add wave -group "Buttons & SW"  /distance_meter_tb/mode_key
add wave -group "Buttons & SW"  /distance_meter_tb/ave_sel

add wave -group "Sensor"        /distance_meter_tb/trig_out
add wave -group "Sensor"        /distance_meter_tb/echo

add wave -group "Measure"       /distance_meter_tb/dut/measure_req
add wave -group "Measure"       /distance_meter_tb/dut/measure_distance_inst/md_sm
add wave -group "Measure"       /distance_meter_tb/dut/measure_distance_inst/ave_sel_lock
add wave -group "Measure"       -radix unsigned /distance_meter_tb/dut/measure_distance_inst/meas_cnt
add wave -group "Measure"       -radix unsigned /distance_meter_tb/dut/measure_distance_inst/sum
add wave -group "Measure"       -radix unsigned /distance_meter_tb/dut/distance
add wave -group "Measure"       /distance_meter_tb/dut/distance_valid

add wave -group "Controller"    /distance_meter_tb/dut/controller_inst/ctrl_sm
add wave -group "Controller"    /distance_meter_tb/dut/controller_inst/mode_auto
add wave -group "Controller"    /distance_meter_tb/dut/controller_inst/auto_armed
add wave -group "Controller"    /distance_meter_tb/dut/controller_inst/start_press
add wave -group "Controller"    /distance_meter_tb/dut/controller_inst/mode_press
add wave -group "Controller"    -radix unsigned /distance_meter_tb/dut/controller_inst/dist_latch
add wave -group "Controller"    /distance_meter_tb/dut/controller_inst/error_i
add wave -group "Controller"    /distance_meter_tb/dut/send

add wave -group "Display"       -radix hexadecimal /distance_meter_tb/dut/ones
add wave -group "Display"       -radix hexadecimal /distance_meter_tb/dut/tens
add wave -group "Display"       -radix hexadecimal /distance_meter_tb/dut/hunds
add wave -group "Display"       -radix hexadecimal /distance_meter_tb/dut/thous
add wave -group "Display"       /distance_meter_tb/num_ones
add wave -group "Display"       /distance_meter_tb/num_tens
add wave -group "Display"       /distance_meter_tb/num_hunds
add wave -group "Display"       /distance_meter_tb/num_thous
add wave -group "Display"       /distance_meter_tb/mode_led

add wave -group "UART"          /distance_meter_tb/ser_tx
add wave -group "UART"          /distance_meter_tb/dut/send_string_inst/tx_sm
add wave -group "UART"          -radix unsigned /distance_meter_tb/dut/send_string_inst/data_cnt

add wave -group "TB checks"     -radix unsigned /distance_meter_tb/trig_count
add wave -group "TB checks"     -radix unsigned /distance_meter_tb/rx_count
add wave -group "TB checks"     /distance_meter_tb/rx_line

configure wave -namecolwidth 300
configure wave -valuecolwidth 110
configure wave -timelineunits ms
update
