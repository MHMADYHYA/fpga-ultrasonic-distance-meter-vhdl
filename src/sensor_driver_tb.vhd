-- ============================================================================
-- sensor_driver_tb.vhd
-- 31551 final project - testbench for the sensor_driver block.
--
-- Uses the supplied ultrasonic sensor model (ultrasonic_sensor_sim) which
-- reads its distances (in mm) from ../src/distances.txt - therefore the
-- simulation must be started from the sim/ directory (the .do file does it).
--
-- Checks (self checking - assertions):
--   1. TRIG_OUT pulse width is exactly 10us for every measurement.
--   2. ECHO rises while TRIG_OUT is still '1' (model raises it after 9us)
--      and the measurement is still correct.
--   3. DISTANCE matches the expected value computed by the TB from the same
--      distance list as the model file (tolerance: 1 unit of 0.5cm).
--   4. DISTANCE_VALID rises exactly 60ms after the TRIG_OUT rise and is a
--      single clock pulse, even though the echo ends much earlier.
--   5. Reset in the middle of a measurement: no DISTANCE_VALID is produced,
--      and a new measurement after the reset works correctly.
-- ============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library work;
use work.distance_meter_pack.all;

entity sensor_driver_tb is
end entity;

architecture sim of sensor_driver_tb is

    component sensor_driver is
    port (
        CLK             : in    std_logic;
        RST             : in    std_logic;
        TRIG_OUT        : out   std_logic;
        ECHO            : in    std_logic;
        TRIG_IN         : in    std_logic;
        DISTANCE        : out   std_logic_vector(C_DISTANCE_W-1 downto 0);
        DISTANCE_VALID  : out   std_logic
    );
    end component;

    component ultrasonic_sensor_sim is
    port (
        TRIG        : in    std_logic;
        ECHO        : out   std_logic
    );
    end component;

    constant C_CLK_PERIOD       : time := 20 ns;            -- 50MHz
    constant C_T_MM_NS          : integer := 5831;          -- model echo time per mm (5.831us)

    -- the same distance list as in ../src/distances.txt (in mm)
    type int_array is array (natural range <>) of integer;
    constant C_DIST_MM : int_array(1 to 40) :=
    (
          20,   21,   20,   22,  101,  102,  100,  100,
         150,  153,  152,  151,  200,  202,  200,  203,
         500,  500,  500,  500,  789,  790,  791,  792,
        1250, 1253, 1252, 1251, 2500, 2503, 2502, 2503,
        3000, 2999, 3000, 2998, 3489, 3488, 3491, 3490
    );

    -- expected DUT result: echo clock cycles / clocks-per-0.5cm (integer floor)
    function f_units(mm : integer) return integer is
        variable echo_clks : integer;
    begin
        echo_clks := (mm * C_T_MM_NS) / (C_CLK_PERIOD / 1 ns);
        return echo_clks / C_CLKS_PER_HALF_CM;
    end function;

    signal clk          : std_logic := '0';
    signal rst          : std_logic;
    signal trig_out     : std_logic;
    signal echo         : std_logic;
    signal trig_in      : std_logic := '0';
    signal distance     : std_logic_vector(C_DISTANCE_W-1 downto 0);
    signal dist_valid   : std_logic;

    signal t_trig_rise  : time := 0 ns;
    signal valid_count  : integer := 0;
    signal errors_cnt   : integer := 0;
    signal sim_done     : boolean := false;

begin

    dut : sensor_driver
    port map (
        CLK             => clk,
        RST             => rst,
        TRIG_OUT        => trig_out,
        ECHO            => echo,
        TRIG_IN         => trig_in,
        DISTANCE        => distance,
        DISTANCE_VALID  => dist_valid
    );

    sensor_model : ultrasonic_sensor_sim
    port map (
        TRIG => trig_out,
        ECHO => echo
    );

    -- clock generator
    clk_gen : process
    begin
        while not sim_done loop
            clk <= '0';
            wait for C_CLK_PERIOD/2;
            clk <= '1';
            wait for C_CLK_PERIOD/2;
        end loop;
        wait;
    end process;

    -- TRIG_OUT width checker (10us) + rise time recorder
    trig_check : process
    begin
        wait until rising_edge(trig_out);
        t_trig_rise <= now;
        wait until falling_edge(trig_out);
        assert (now - t_trig_rise) = TRIG_PULSE_WIDTH_us * 1 us
            report "TB ERROR: TRIG_OUT width is not 10us" severity error;
    end process;

    -- DISTANCE_VALID checker: exactly 60ms after the TRIG_OUT rise, one clock wide
    valid_check : process
    begin
        wait until rising_edge(dist_valid);
        valid_count <= valid_count + 1;
        assert abs((now - t_trig_rise) - C_TRIG_OUT_TO_DISTANCE_VALID_DELAY_ms * 1 ms) <= C_CLK_PERIOD
            report "TB ERROR: DISTANCE_VALID is not 60ms after the TRIG_OUT rise" severity error;
        -- sample 1.5 clocks after the rise: clear of the delta-cycle race on the
        -- clock edge that ends the single-cycle pulse.
        wait for C_CLK_PERIOD + C_CLK_PERIOD/2;
        assert dist_valid = '0'
            report "TB ERROR: DISTANCE_VALID is wider than one clock" severity error;
    end process;

    -- stimulus
    stim : process

        variable mm_idx : integer := 0;     -- consumed lines of the model file

        -- request one measurement and check the result against the file mirror
        procedure do_measure is
            variable expected : integer;
        begin
            mm_idx := mm_idx + 1;
            expected := f_units(C_DIST_MM(mm_idx));
            wait until rising_edge(clk);
            trig_in <= '1';
            wait until rising_edge(clk);
            trig_in <= '0';
            wait until rising_edge(dist_valid);
            assert abs(to_integer(unsigned(distance)) - expected) <= 1
                report "TB ERROR: measurement " & integer'image(mm_idx) &
                       " expected " & integer'image(expected) &
                       " (0.5cm units), got " & integer'image(to_integer(unsigned(distance)))
                severity error;
            wait until rising_edge(clk);
        end procedure;

        variable v_cnt_before : integer;

    begin
        -- reset
        rst <= '0';
        wait for 5 * C_CLK_PERIOD;
        assert trig_out = '0' and dist_valid = '0'
            report "TB ERROR: outputs are not '0' during reset" severity error;
        rst <= '1';
        wait for 5 * C_CLK_PERIOD;

        -- test 1: eight measurements, short and long distances.
        -- (the model raises ECHO 9us after TRIG, while TRIG_OUT is still high)
        for i in 1 to 8 loop
            do_measure;
            wait for 1 ms;                          -- gap between requests
        end loop;

        -- test 2: reset in the middle of a measurement - no VALID pulse
        mm_idx := mm_idx + 1;                       -- this line is still consumed by the model
        v_cnt_before := valid_count;
        wait until rising_edge(clk);
        trig_in <= '1';
        wait until rising_edge(clk);
        trig_in <= '0';
        wait for 5 ms;                              -- echo (150mm = ~0.9ms) already ended
        rst <= '0';
        wait for 5 * C_CLK_PERIOD;
        rst <= '1';
        wait for 70 ms;                             -- longer than the 60ms window
        assert valid_count = v_cnt_before
            report "TB ERROR: DISTANCE_VALID was produced although the measurement was reset"
            severity error;

        -- test 3: a normal measurement after the reset
        do_measure;
        wait for 1 ms;

        report "sensor_driver_tb finished. " & integer'image(valid_count) & " valid pulses (9 expected).";
        sim_done <= true;
        wait;
    end process;

end architecture;
