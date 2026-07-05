library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package distance_meter_pack is

    type slv8_array is array(natural range <>) of std_logic_vector(7 downto 0);

    constant C_SPEED_OF_SOUND               		: integer := 346;   -- m/s  343@20C, 346@25C, 349@30C
    constant C_CLK_FREQ                     		: integer := 50e6;  -- Hz
    constant C_TRIG_OUT_TO_DISTANCE_VALID_DELAY_ms	: integer := 60;	-- use in sensor_driver
	constant TRIG_PULSE_WIDTH_us            		: integer := 10;

--	constant C_MIN_DISTANCE_IN_cm    	       		: integer := 3;
	constant C_MAX_DISTANCE_IN_cm    	       		: integer := 330;


--    constant C_AVERAGING_NUM                : integer := 4;     -- todotodo: 4 | 8
    constant C_DELAY_BETWEEN_MEASUREMENTS   : integer := 25e6;
    constant C_BAUD_RATE                    : integer := 9600;
    constant C_UART_CLOCKS_PER_BIT          : integer := C_CLK_FREQ/C_BAUD_RATE;

    function log2 (x : in integer) return integer;

    function to_slv(s: string) return slv8_array;

-- ***** Insert your constanst here *****

	constant C_MAX_MEAS_DISTANCE_IN_cm	       		: integer := 400;

	-- ---- bus widths ----
	constant C_DISTANCE_W		: integer := 10;	-- width of all DISTANCE buses
	constant C_DIGIT_W			: integer := 4;		-- one BCD digit
	constant C_BYTE_W			: integer := 8;		-- UART parallel word width
	constant C_SEG_W			: integer := 7;		-- 7-segment data bus width
	constant C_BCD_W			: integer := 12;	-- bin2bcd_12bit_sync input width

	-- ---- unit helper constants ----
	constant C_CM_PER_METER		: integer := 100;
	constant C_HALF_CM_PER_CM	: integer := 2;		-- number of 0.5cm units in 1cm
	constant C_us_PER_SECOND	: integer := 1e6;
	constant C_ms_PER_SECOND	: integer := 1000;

	-- ---- sensor_driver derived constants (division between constants only) ----
	-- TRIG_OUT pulse width in clocks: 10us * 50clk/us = 500
	constant C_TRIG_PULSE_CLKS	: integer := TRIG_PULSE_WIDTH_us * (C_CLK_FREQ / C_us_PER_SECOND);
	-- TRIG_OUT rise to DISTANCE_VALID in clocks: 60ms * 50000clk/ms = 3,000,000
	constant C_VALID_DELAY_CLKS	: integer := C_TRIG_OUT_TO_DISTANCE_VALID_DELAY_ms * (C_CLK_FREQ / C_ms_PER_SECOND);
	-- echo-time clocks that are equivalent to 0.5cm of distance (1cm of round
	-- trip sound travel): 50e6 / (100 * C_SPEED_OF_SOUND)
	constant C_CLKS_PER_HALF_CM	: integer := C_CLK_FREQ / (C_CM_PER_METER * C_SPEED_OF_SOUND);

	-- ---- distance limits in 0.5cm units ----
	constant C_MAX_DISTANCE_UNITS	: integer := C_MAX_DISTANCE_IN_cm * C_HALF_CM_PER_CM;		-- 660, ERROR above this
	constant C_SAT_DISTANCE_UNITS	: integer := C_MAX_MEAS_DISTANCE_IN_cm * C_HALF_CM_PER_CM;	-- 800, counter saturation

	-- ---- measure_distance averaging ----
	constant C_AVG_NUM_4		: integer := 4;					-- AVE_SEL = '0'
	constant C_AVG_NUM_8		: integer := 8;					-- AVE_SEL = '1'
	-- C_AVG_SHIFT_4/8 and C_SUM_W are DEFERRED constants: their values use
	-- log2(), whose body is in the package body. VHDL forbids calling a
	-- package-body subprogram while elaborating the package declaration
	-- (ModelSim vcom-1594), so the values are completed in the body below.
	constant C_AVG_SHIFT_4		: integer;	-- = log2(C_AVG_NUM_4) -> shift right by 2 = /4
	constant C_AVG_SHIFT_8		: integer;	-- = log2(C_AVG_NUM_8) -> shift right by 3 = /8
	constant C_AVG_ROUND_4		: integer := C_AVG_NUM_4/2;		-- added before shift, rounds to nearest
	constant C_AVG_ROUND_8		: integer := C_AVG_NUM_8/2;
	constant C_SUM_W			: integer;	-- = C_DISTANCE_W + log2(C_AVG_NUM_8), 13 bit accumulator (8 x 10bit max)

	-- ---- controller ----
	constant C_DIGITS_READY_CLKS	: integer := 4;	-- bin2bcd_12bit_sync pipeline wait before SEND
	constant C_BCD_DIGIT_0		: std_logic_vector(C_DIGIT_W-1 downto 0) := "0000";
	constant C_BCD_DIGIT_5		: std_logic_vector(C_DIGIT_W-1 downto 0) := "0101";
	constant C_BCD_DIGIT_E		: std_logic_vector(C_DIGIT_W-1 downto 0) := "1110";	-- shows 'E' on the 7-segment

	-- ---- uart_tx ----
	constant C_UART_DATA_BITS	: integer := 8;		-- 8 data bits, LSB first

	-- ---- send_string ASCII helpers ----
	constant C_ASCII_ZERO		: integer := character'pos('0');	-- 48
	constant C_ASCII_E			: integer := character'pos('E');	-- 69

	-- converts one BCD digit (0..9) to its ASCII byte
	function to_ascii_digit(d : std_logic_vector(C_DIGIT_W-1 downto 0)) return std_logic_vector;

--***************************************

end package;

package body distance_meter_pack is

    function log2 (x : in integer) return integer is
        variable x_int  : integer;
        variable i      : integer := 0;
    begin
        x_int := x-1;
        i := 0;
        while x_int > 0 loop
            x_int := x_int/2;
            i := i + 1;
        end loop;
        return i;
    end function;

    -- deferred constant completions (log2 body above is now elaborated)
    constant C_AVG_SHIFT_4 : integer := log2(C_AVG_NUM_4);
    constant C_AVG_SHIFT_8 : integer := log2(C_AVG_NUM_8);
    constant C_SUM_W       : integer := C_DISTANCE_W + C_AVG_SHIFT_8;

    function to_slv(s: string) return slv8_array is
        variable answer : slv8_array(1 to s'length);--(7 downto 0); -- std_logic_vector(1 to 8 * s'length);
        variable c      : integer;
    begin
        for i in s'range loop
            c := character'pos(s(i));
            answer(i) := std_logic_vector(to_unsigned(c,8));
        end loop;
        return answer;
    end function;

-- ***** Student addition: function body for to_ascii_digit *****
    -- converts one BCD digit (0..9) to its ASCII byte ('0'..'9')
    function to_ascii_digit(d : std_logic_vector(C_DIGIT_W-1 downto 0)) return std_logic_vector is
    begin
        return std_logic_vector(to_unsigned(C_ASCII_ZERO + to_integer(unsigned(d)), C_BYTE_W));
    end function;
-- ***************************************************************

end package body;
