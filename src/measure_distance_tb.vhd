-- ============================================================================
-- measure_distance_tb.vhd
-- 31551 final project - testbench for the measure_distance block.
--
-- Uses the supplied ultrasonic sensor model (reads ../src/distances.txt) -
-- the simulation must be started from the sim/ directory.
--
-- Checks (self checking - assertions):
--   1. Average of 4 (AVE_SEL='0'): result and number of sensor triggers.
--   2. Average of 8 (AVE_SEL='1'): result and number of sensor triggers,
--      including a result with a 0.5cm fraction.
--   3. AVE_SEL is locked at the start of the measurement: changing it in
--      the middle of a measurement does not change the number of sensor
--      measurements (checked in both directions: 8 locked, 4 locked).
--   4. Rounding of the average to the nearest integer (the TB mirrors the
--      same integer arithmetic from the distance file).
--   5. DISTANCE_VALID is a single clock pulse; measurement duration is
--      N x 60ms as defined by the sensor driver timing.
-- ============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library work;
use work.distance_meter_pack.all;

entity measure_distance_tb is
end entity;

architecture sim of measure_distance_tb is

    component measure_distance is
    port (
        CLK             : in    std_logic;
        RST             : in    std_logic;
        TRIG_OUT        : out   std_logic;
        ECHO            : in    std_logic;
        MEASURE_REQ     : in    std_logic;
        AVE_SEL         : in    std_logic;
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
    constant C_T_MM_NS          : integer := 5831;          -- model echo time per mm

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

    -- expected result of a single sensor measurement (0.5cm units)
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
    signal measure_req  : std_logic := '0';
    signal ave_sel      : std_logic := '0';
    signal distance     : std_logic_vector(C_DISTANCE_W-1 downto 0);
    signal dist_valid   : std_logic;

    signal trig_count   : integer := 0;     -- total sensor trigger pulses
    signal sim_done     : boolean := false;

begin

    dut : measure_distance
    port map (
        CLK             => clk,
        RST             => rst,
        TRIG_OUT        => trig_out,
        ECHO            => echo,
        MEASURE_REQ     => measure_req,
        AVE_SEL         => ave_sel,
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

    -- sensor trigger pulse counter
    trig_cnt_proc : process
    begin
        wait until rising_edge(trig_out);
        trig_count <= trig_count + 1;
    end process;

    -- DISTANCE_VALID single clock width checker
    valid_width_check : process
    begin
        wait until rising_edge(dist_valid);
        -- sample 1.5 clocks after the rise: clear of the delta-cycle race on the
        -- clock edge that ends the single-cycle pulse.
        wait for C_CLK_PERIOD + C_CLK_PERIOD/2;
        assert dist_valid = '0'
            report "TB ERROR: DISTANCE_VALID is wider than one clock" severity error;
    end process;

    -- stimulus
    stim : process

        variable mm_idx : integer := 0;     -- consumed lines of the model file

        -- one full distance measurement:
        --   sel        - AVE_SEL value at the start of the measurement
        --   flip_sel   - when true, AVE_SEL is inverted 100ms into the
        --                measurement (must not affect the current one)
        procedure do_measure(constant sel : in std_logic; constant flip_sel : in boolean) is
            variable n          : integer;
            variable sum        : integer := 0;
            variable expected   : integer;
            variable trig_before: integer;
            variable t_req      : time;
        begin
            if sel = '1' then
                n := C_AVG_NUM_8;
            else
                n := C_AVG_NUM_4;
            end if;

            -- expected average, mirrored from the file values
            sum := 0;
            for i in 1 to n loop
                sum := sum + f_units(C_DIST_MM(mm_idx + i));
            end loop;
            expected := (sum + n/2) / n;            -- rounded to the nearest integer
            mm_idx   := mm_idx + n;

            trig_before := trig_count;
            ave_sel <= sel;
            wait until rising_edge(clk);
            measure_req <= '1';
            wait until rising_edge(clk);
            measure_req <= '0';
            t_req := now;

            if flip_sel then
                wait for 100 ms;                    -- in the middle of the measurement
                ave_sel <= not sel;
            end if;

            wait until rising_edge(dist_valid);

            -- the duration must match N sensor measurements of 60ms
            assert abs((now - t_req) - n * (C_TRIG_OUT_TO_DISTANCE_VALID_DELAY_ms * 1 ms)) < 1 ms
                report "TB ERROR: measurement duration does not match " &
                       integer'image(n) & " sensor measurements"
                severity error;

            -- the number of sensor triggers proves that AVE_SEL was locked
            assert (trig_count - trig_before) = n
                report "TB ERROR: expected " & integer'image(n) &
                       " sensor triggers, got " & integer'image(trig_count - trig_before)
                severity error;

            assert abs(to_integer(unsigned(distance)) - expected) <= 1
                report "TB ERROR: average expected " & integer'image(expected) &
                       " (0.5cm units), got " & integer'image(to_integer(unsigned(distance)))
                severity error;

            wait until rising_edge(clk);
        end procedure;

    begin
        -- reset
        rst <= '0';
        wait for 5 * C_CLK_PERIOD;
        rst <= '1';
        wait for 5 * C_CLK_PERIOD;

        -- test 1: average of 4 (lines 1-4)
        do_measure('0', false);
        wait for 1 ms;

        -- test 2: average of 8, result with .5 fraction (lines 5-12)
        do_measure('1', false);
        wait for 1 ms;

        -- test 3: AVE_SEL=1 locked - flipped to '0' mid measurement,
        -- still 8 sensor measurements (lines 13-20)
        do_measure('1', true);
        wait for 1 ms;

        -- test 4: AVE_SEL=0 locked - flipped to '1' mid measurement,
        -- still 4 sensor measurements (lines 21-24)
        do_measure('0', true);
        wait for 1 ms;

        -- test 5: average of 8 again after the flips (lines 25-32)
        do_measure('1', false);
        wait for 1 ms;

        report "measure_distance_tb finished. Total sensor triggers: " &
               integer'image(trig_count) & " (32 expected).";
        sim_done <= true;
        wait;
    end process;

end architecture;
