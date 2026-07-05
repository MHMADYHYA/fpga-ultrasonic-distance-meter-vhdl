library ieee;
use ieee.std_logic_1164.all;
library std;
use std.textio.all;

entity ultrasonic_sensor_sim is
port (
	TRIG        : in    std_logic;
	ECHO        : out   std_logic
);
end entity;

architecture sim of ultrasonic_sensor_sim is

	constant C_TRIG_RISE_TO_ECHO_RISE	: time := 9 us;
	constant C_TRIG_MIN_PULSE_WIDTH		: time := 10 us;
	constant C_t_mm						: time := 5.831 us;
	constant DISTANCES_FILE_NAME 		: string := "../src/distances.txt";
	
begin

    read_from_file: process
        variable distance_value     : integer;
        file infile                 : text open read_mode is DISTANCES_FILE_NAME;
        variable inline             : line;
        variable errors_counter     : integer := 0;
        variable param_num          : integer := 0;
        variable ones, tens, hunds  : integer := 0;
        variable dut_val            : integer := 0;
    begin
		ECHO <= '0';
		if now = 0 ns then
			readline(infile, inline); -- read first line
		end if;
        wait until rising_edge(TRIG);
        wait for C_TRIG_RISE_TO_ECHO_RISE;
		readline(infile, inline);
		read(inline, distance_value);
		ECHO <= '1';
		wait for distance_value*C_t_mm;
		ECHO <= '0';
		if endfile(infile) then
			file_close(infile);
			file_open(infile, DISTANCES_FILE_NAME);
			readline(infile, inline); -- read first line
		end if;
	end process;


end architecture;