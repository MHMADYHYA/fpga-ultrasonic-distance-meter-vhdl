-- ============================================================================
-- measure_distance.vhd
-- 31551 final project - full distance measurement block.
--
-- One MEASURE_REQ (single clock pulse) performs a complete distance
-- measurement, defined as the average of 4 (AVE_SEL='0') or 8 (AVE_SEL='1')
-- consecutive sensor measurements:
--   * AVE_SEL is latched at the beginning of the measurement. Changing it
--     during the measurement does not affect the current measurement.
--   * The sensor_driver block (instantiated here) is triggered N times.
--   * The average is rounded to the nearest integer by adding half of the
--     divisor before shifting right (shift by a constant - no division on
--     signals/variables).
--   * DISTANCE (0.5cm units) is published with a single clock DISTANCE_VALID
--     pulse.
-- ============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library work;
use work.distance_meter_pack.all;

entity measure_distance is
port (
    -- System Signals
    CLK             : in    std_logic;                                  -- 50MHz system clock
    RST             : in    std_logic;                                  -- async reset, active low
    -- Sensor Interface
    TRIG_OUT        : out   std_logic;                                  -- to the sensor TRIG input
    ECHO            : in    std_logic;                                  -- from the sensor ECHO output (already synchronized)
    -- User Signals
    MEASURE_REQ     : in    std_logic;                                  -- single clock pulse - distance measurement request
    AVE_SEL         : in    std_logic;                                  -- '0' average of 4 / '1' average of 8
    DISTANCE        : out   std_logic_vector(C_DISTANCE_W-1 downto 0);  -- averaged distance in 0.5cm units
    DISTANCE_VALID  : out   std_logic                                   -- single clock pulse - DISTANCE is valid
);
end entity;

architecture rtl of measure_distance is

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

    type md_states is
    (
        st_idle,        -- waiting for a measurement request
        st_trig,        -- single clock TRIG_IN pulse to the sensor driver
        st_wait,        -- waiting for one sensor measurement to complete
        st_done         -- averaging and result publishing
    );

    signal md_sm            : md_states;
    signal trig_in          : std_logic;                            -- to sensor_driver
    signal sens_distance    : std_logic_vector(C_DISTANCE_W-1 downto 0);
    signal sens_valid       : std_logic;
    signal ave_sel_lock     : std_logic;                            -- AVE_SEL latched at measurement start
    signal meas_cnt         : integer range 0 to C_AVG_NUM_8-1;     -- completed sensor measurements counter
    signal sum              : unsigned(C_SUM_W-1 downto 0);         -- accumulator (up to 8 x 10 bits)

begin

    sensor_driver_inst : sensor_driver
    port map (
        CLK             => CLK,
        RST             => RST,
        TRIG_OUT        => TRIG_OUT,
        ECHO            => ECHO,
        TRIG_IN         => trig_in,
        DISTANCE        => sens_distance,
        DISTANCE_VALID  => sens_valid
    );

    process(CLK, RST)
        variable sum_rounded : unsigned(C_SUM_W-1 downto 0);    -- intermediate calculation only
    begin
        if RST = '0' then
            md_sm           <= st_idle;
            trig_in         <= '0';
            ave_sel_lock    <= '0';
            meas_cnt        <= 0;
            sum             <= (others=>'0');
            DISTANCE        <= (others=>'0');
            DISTANCE_VALID  <= '0';
        elsif rising_edge(CLK) then
            trig_in        <= '0';          -- defaults: single cycle pulses
            DISTANCE_VALID <= '0';

            case md_sm is

                when st_idle =>
                    if MEASURE_REQ = '1' then
                        ave_sel_lock <= AVE_SEL;        -- lock the averaging select at measurement start
                        meas_cnt     <= 0;
                        sum          <= (others=>'0');
                        md_sm        <= st_trig;
                    end if;

                when st_trig =>
                    trig_in <= '1';                     -- single clock pulse to the sensor driver
                    md_sm   <= st_wait;

                when st_wait =>
                    if sens_valid = '1' then
                        sum <= sum + unsigned(sens_distance);
                        if (ave_sel_lock = '0' and meas_cnt = C_AVG_NUM_4-1) or
                           (ave_sel_lock = '1' and meas_cnt = C_AVG_NUM_8-1) then
                            md_sm <= st_done;           -- all sensor measurements completed
                        else
                            meas_cnt <= meas_cnt + 1;
                            md_sm    <= st_trig;        -- trigger the next sensor measurement
                        end if;
                    end if;

                when st_done =>
                    -- average = (sum + divisor/2) shifted right - rounds to the
                    -- nearest integer without dividing a signal.
                    if ave_sel_lock = '0' then
                        sum_rounded := sum + to_unsigned(C_AVG_ROUND_4, C_SUM_W);
                        DISTANCE    <= std_logic_vector(resize(shift_right(sum_rounded, C_AVG_SHIFT_4), C_DISTANCE_W));
                    else
                        sum_rounded := sum + to_unsigned(C_AVG_ROUND_8, C_SUM_W);
                        DISTANCE    <= std_logic_vector(resize(shift_right(sum_rounded, C_AVG_SHIFT_8), C_DISTANCE_W));
                    end if;
                    DISTANCE_VALID <= '1';
                    md_sm          <= st_idle;

            end case;
        end if;
    end process;

end architecture;
