# ============================================================================
# sensor_driver_tb_wave.do - wave window arrangement for sensor_driver_tb
# ============================================================================
onerror {resume}

add wave -group "System"        /sensor_driver_tb/clk
add wave -group "System"        /sensor_driver_tb/rst

add wave -group "Request"       /sensor_driver_tb/trig_in

add wave -group "Sensor"        /sensor_driver_tb/trig_out
add wave -group "Sensor"        /sensor_driver_tb/echo

add wave -group "Result"        -radix unsigned /sensor_driver_tb/distance
add wave -group "Result"        /sensor_driver_tb/dist_valid

add wave -group "DUT internals" /sensor_driver_tb/dut/sd_sm
add wave -group "DUT internals" -radix unsigned /sensor_driver_tb/dut/trig_cnt
add wave -group "DUT internals" -radix unsigned /sensor_driver_tb/dut/valid_cnt
add wave -group "DUT internals" -radix unsigned /sensor_driver_tb/dut/half_cm_cnt
add wave -group "DUT internals" -radix unsigned /sensor_driver_tb/dut/dist_cnt

add wave -group "TB checks"     -radix unsigned /sensor_driver_tb/valid_count

configure wave -namecolwidth 260
configure wave -valuecolwidth 100
configure wave -timelineunits ms
update
