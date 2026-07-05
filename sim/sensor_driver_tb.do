# ============================================================================
# sensor_driver_tb.do - compile and run the sensor_driver testbench
# usage: start ModelSim in the final_project/sim directory and type:
#        do sensor_driver_tb.do
# note:  all VHDL sources (including the testbench) are in ../src
#        the sensor model reads ../src/distances.txt (relative to sim/)
# ============================================================================

vlib work
vmap work work

# design sources (compile order matters - package first)
vcom -work work ../src/distance_meter_pack.vhd
vcom -work work ../src/sensor_driver.vhd

# simulation model of the HC-SR04 sensor (supplied)
vcom -work work ../src/ultrasonic_sensor_sim.vhd

# testbench (located in ../src)
vcom -work work ../src/sensor_driver_tb.vhd

# load the simulation
vsim -t 1ns work.sensor_driver_tb

# arrange the wave window
do sensor_driver_tb_wave.do

# run until the testbench stops the clock (about 0.65s of simulated time)
run -all
wave zoom full
