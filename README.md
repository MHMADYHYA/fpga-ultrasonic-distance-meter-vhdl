# FPGA Ultrasonic Distance Meter in VHDL

## Overview

FPGA project implementing an ultrasonic distance meter with sensor trigger/echo timing, distance calculation, BCD/7-segment display conversion, UART transmission, and ModelSim testbenches.

## Technical Highlights

- Top-level VHDL distance-meter design.
- Ultrasonic sensor driver and simulation model.
- Measurement, synchronization, controller, UART, and display modules.
- ModelSim test scripts and waveform screenshots.
- Quartus project files and timing constraints.

## Tech Stack

VHDL, FPGA, Quartus, ModelSim, UART, 7-Segment Display

## Results

- Source includes 17 VHDL modules/testbenches.
- Simulation artifacts include waveform screenshots for sensor, measurement, and UART behavior.
- Quartus project metadata and timing constraint files are included without generated build databases.

## How to Run or Review

- Open `quartus/distance_meter.qpf` in Quartus.
- Run ModelSim scripts in `sim/` to reproduce simulations.
- Review waveform PNGs in `assets/images`.

## Repository Notes

- This repository is prepared as a clean public GitHub portfolio version.
- Original course reports that contain student IDs or private details are not committed.
- The committed material focuses on source code, safe visuals, result screenshots, and a technical summary.


## Visuals

![measure_distance_tb_wave](assets/images/measure_distance_tb_wave.png)

![sensor_driver_tb_wave](assets/images/sensor_driver_tb_wave.png)

![uart_tx_tb_wave](assets/images/uart_tx_tb_wave.png)

![uart_tx_wave_full](assets/images/uart_tx_wave_full.png)

![uart_tx_wave_zoom](assets/images/uart_tx_wave_zoom.png)

## Public File Coverage

See `docs/public_file_coverage.md` for the complete list of public-safe project files included and the raw/private material intentionally excluded.
