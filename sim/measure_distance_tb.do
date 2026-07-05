# ============================================================================
# measure_distance_tb.do - compile and run the measure_distance testbench
# usage: start ModelSim in the final_project/sim directory and type:
#        do measure_distance_tb.do
# note:  all VHDL sources (including the testbench) are in ../src
#        the sensor model reads ../src/distances.txt (relative to sim/)
# ============================================================================

vlib work
vmap work work

# design sources (compile order matters - package first)
vcom -work work ../src/distance_meter_pack.vhd
vcom -work work ../src/sensor_driver.vhd
vcom -work work ../src/measure_distance.vhd

# simulation model of the HC-SR04 sensor (supplied)
vcom -work work ../src/ultrasonic_sensor_sim.vhd

# testbench (located in ../src)
vcom -work work ../src/measure_distance_tb.vhd

# load the simulation
vsim -t 1ns work.measure_distance_tb

# arrange the wave window
do measure_distance_tb_wave.do

# run until the testbench stops the clock (about 2s of simulated time)
run -all
wave zoom full
