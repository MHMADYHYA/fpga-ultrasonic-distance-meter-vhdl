# ============================================================================
# uart_tx_tb_wave.do - wave window arrangement for uart_tx_tb
# ============================================================================
onerror {resume}

add wave -group "System"        /uart_tx_tb/clk
add wave -group "System"        /uart_tx_tb/rst

add wave -group "Parallel side" -radix hexadecimal /uart_tx_tb/par_data
add wave -group "Parallel side" /uart_tx_tb/start

add wave -group "Serial side"   /uart_tx_tb/ser_tx
add wave -group "Serial side"   /uart_tx_tb/tx_done

add wave -group "DUT internals" /uart_tx_tb/dut/tx_sm
add wave -group "DUT internals" -radix unsigned    /uart_tx_tb/dut/clk_cnt
add wave -group "DUT internals" -radix unsigned    /uart_tx_tb/dut/bit_idx
add wave -group "DUT internals" -radix hexadecimal /uart_tx_tb/dut/data_latch

add wave -group "TB checks"     -radix hexadecimal /uart_tx_tb/expected
add wave -group "TB checks"     /uart_tx_tb/checking
add wave -group "TB checks"     -radix unsigned    /uart_tx_tb/frames_ok

configure wave -namecolwidth 260
configure wave -valuecolwidth 100
configure wave -timelineunits us
update
