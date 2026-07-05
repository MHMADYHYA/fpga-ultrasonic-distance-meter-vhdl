# ============================================================================
# uart_tx_tb.do - compile and run the uart_tx testbench
# usage: start ModelSim in the final_project/sim directory and type:
#        do uart_tx_tb.do
# note:  all VHDL sources (including the testbench) are in ../src
# ============================================================================

vlib work
vmap work work

# design sources (compile order matters - package first)
vcom -work work ../src/distance_meter_pack.vhd
vcom -work work ../src/uart_tx.vhd

# testbench (located in ../src)
vcom -work work ../src/uart_tx_tb.vhd

# load the simulation
vsim -t 1ns work.uart_tx_tb

# arrange the wave window
do uart_tx_tb_wave.do

# run until the testbench stops the clock
run -all
wave zoom full
