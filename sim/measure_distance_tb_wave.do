# ============================================================================
# measure_distance_tb_wave.do - wave window arrangement for measure_distance_tb
# ============================================================================
onerror {resume}

add wave -group "System"        /measure_distance_tb/clk
add wave -group "System"        /measure_distance_tb/rst

add wave -group "Request"       /measure_distance_tb/measure_req
add wave -group "Request"       /measure_distance_tb/ave_sel

add wave -group "Sensor"        /measure_distance_tb/trig_out
add wave -group "Sensor"        /measure_distance_tb/echo

add wave -group "Result"        -radix unsigned /measure_distance_tb/distance
add wave -group "Result"        /measure_distance_tb/dist_valid

add wave -group "DUT internals" /measure_distance_tb/dut/md_sm
add wave -group "DUT internals" /measure_distance_tb/dut/ave_sel_lock
add wave -group "DUT internals" -radix unsigned /measure_distance_tb/dut/meas_cnt
add wave -group "DUT internals" -radix unsigned /measure_distance_tb/dut/sum
add wave -group "DUT internals" -radix unsigned /measure_distance_tb/dut/sens_distance
add wave -group "DUT internals" /measure_distance_tb/dut/sens_valid
add wave -group "DUT internals" /measure_distance_tb/dut/trig_in

add wave -group "TB checks"     -radix unsigned /measure_distance_tb/trig_count

configure wave -namecolwidth 280
configure wave -valuecolwidth 100
configure wave -timelineunits ms
update
