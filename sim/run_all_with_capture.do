# ============================================================================
# run_all_with_capture.do
# Runs all four testbenches one after the other, saves a transcript log per
# testbench and exports wave window images (PNG if supported, PS as fallback).
# Usage: from ModelSim:   do run_all_with_capture.do
#        (or launch:  modelsim.exe -do run_all_with_capture.do )
# When everything finishes the script writes final_marker.log and closes
# ModelSim by itself (quit -f).
# ============================================================================

onerror {resume}

cd {C:/Users/mhmad/vhdl/final_project/VHDL Distance Meter Final Project 31551/final_project/sim}

# -------------------------------------------------- 1. uart_tx
transcript file uart_tx_run.log
do uart_tx_tb.do
wave zoom full
catch {write wave -image uart_tx_wave_full.png}
catch {write wave uart_tx_wave_full.ps}
wave zoom range {0 us} {1300 us}
catch {write wave -image uart_tx_wave_zoom.png}
catch {write wave uart_tx_wave_zoom.ps}
quit -sim

# -------------------------------------------------- 2. sensor_driver
transcript file sensor_driver_run.log
do sensor_driver_tb.do
wave zoom full
catch {write wave -image sensor_driver_wave_full.png}
catch {write wave sensor_driver_wave_full.ps}
wave zoom range {0 ms} {62 ms}
catch {write wave -image sensor_driver_wave_zoom.png}
catch {write wave sensor_driver_wave_zoom.ps}
quit -sim

# -------------------------------------------------- 3. measure_distance
transcript file measure_distance_run.log
do measure_distance_tb.do
wave zoom full
catch {write wave -image measure_distance_wave_full.png}
catch {write wave measure_distance_wave_full.ps}
wave zoom range {0 ms} {250 ms}
catch {write wave -image measure_distance_wave_zoom.png}
catch {write wave measure_distance_wave_zoom.ps}
quit -sim

# -------------------------------------------------- 4. distance_meter (full chip)
transcript file distance_meter_run.log
do distance_meter_tb.do
wave zoom full
catch {write wave -image distance_meter_wave_full.png}
catch {write wave distance_meter_wave_full.ps}
wave zoom range {3500 ms} {3950 ms}
catch {write wave -image distance_meter_wave_error.png}
catch {write wave distance_meter_wave_error.ps}
wave zoom range {700 ms} {2100 ms}
catch {write wave -image distance_meter_wave_auto.png}
catch {write wave distance_meter_wave_auto.ps}
quit -sim

transcript file final_marker.log
echo "=== ALL FOUR SIMULATIONS COMPLETED ==="
quit -f
