# ============================================================================
# distance_meter_tb.do - compile and run the FULL CHIP testbench
# usage: start ModelSim in the final_project/sim directory and type:
#        do distance_meter_tb.do
# note:  all VHDL sources (including the testbench) are in ../src
#        the sensor model reads ../src/distances.txt (relative to sim/)
#        the full scenario simulates about 5 seconds - be patient.
# ============================================================================

vlib work
vmap work work

# design sources (compile order matters - package first, top level last)
vcom -work work ../src/distance_meter_pack.vhd
vcom -work work ../src/synchronizer.vhd
vcom -work work ../src/derivative.vhd
vcom -work work ../src/hex_to_7seg.vhd
vcom -work work ../src/bin2bcd_12bit_sync.vhd
vcom -work work ../src/sensor_driver.vhd
vcom -work work ../src/measure_distance.vhd
vcom -work work ../src/uart_tx.vhd
vcom -work work ../src/send_string_forstudents.vhd
vcom -work work ../src/controller.vhd
vcom -work work ../src/distance_meter.vhd

# simulation model of the HC-SR04 sensor (supplied)
vcom -work work ../src/ultrasonic_sensor_sim.vhd

# testbench (located in ../src)
vcom -work work ../src/distance_meter_tb.vhd

# load the simulation
vsim -t 1ns work.distance_meter_tb

# arrange the wave window
do distance_meter_tb_wave.do

# run until the testbench stops the clock (about 5s of simulated time)
run -all
wave zoom full
