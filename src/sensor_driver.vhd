-- ============================================================================
-- sensor_driver.vhd
-- 31551 final project - HC-SR04 ultrasonic sensor driver.
--
-- One TRIG_IN request (single clock pulse) performs a single sensor
-- measurement:
--   * TRIG_OUT pulse of TRIG_PULSE_WIDTH_us (10us) is generated.
--   * The ECHO pulse width is counted in units of 0.5cm of distance.
--     C_CLKS_PER_HALF_CM clock cycles of echo time correspond to 1cm of
--     round-trip sound travel, which is 0.5cm of distance (the round-trip
--     factor of 2 is already included in the constant).
--     ECHO may rise while TRIG_OUT is still '1', therefore the echo counter
--     works independently of the trigger pulse counter.
--   * DISTANCE_VALID is a single clock pulse issued exactly
--     C_TRIG_OUT_TO_DISTANCE_VALID_DELAY_ms (60ms) after the TRIG_OUT rise,
--     even if the measurement result is ready earlier.
--
-- Synthesis rules: no loops, no division on signals/variables (division is
-- used between constants only, inside the package), no magic numbers.
-- ============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library work;
use work.distance_meter_pack.all;

entity sensor_driver is
port (
    -- System Signals
    CLK             : in    std_logic;                                  -- 50MHz system clock
    RST             : in    std_logic;                                  -- async reset, active low
    -- Sensor Interface
    TRIG_OUT        : out   std_logic;                                  -- to the sensor TRIG input
    ECHO            : in    std_logic;                                  -- from the sensor ECHO output (already synchronized)
    -- User Signals
    TRIG_IN         : in    std_logic;                                  -- single clock pulse - measurement request
    DISTANCE        : out   std_logic_vector(C_DISTANCE_W-1 downto 0);  -- echo width in 0.5cm units
    DISTANCE_VALID  : out   std_logic                                   -- single clock pulse, 60ms after TRIG_OUT rise
);
end entity;

architecture rtl of sensor_driver is

    type sd_states is
    (
        st_idle,        -- waiting for a measurement request
        st_busy         -- measurement in progress (60ms window)
    );

    signal sd_sm        : sd_states;
    signal trig_cnt     : integer range 0 to C_TRIG_PULSE_CLKS-1;   -- TRIG_OUT width counter
    signal valid_cnt    : integer range 0 to C_VALID_DELAY_CLKS-1;  -- 60ms window counter
    signal half_cm_cnt  : integer range 0 to C_CLKS_PER_HALF_CM-1;  -- sub-counter: clocks per 0.5cm
    signal dist_cnt     : unsigned(C_DISTANCE_W-1 downto 0);        -- distance in 0.5cm units

begin

    DISTANCE <= std_logic_vector(dist_cnt);

    process(CLK, RST)
    begin
        if RST = '0' then
            sd_sm           <= st_idle;
            TRIG_OUT        <= '0';
            DISTANCE_VALID  <= '0';
            trig_cnt        <= 0;
            valid_cnt       <= 0;
            half_cm_cnt     <= 0;
            dist_cnt        <= (others=>'0');
        elsif rising_edge(CLK) then
            DISTANCE_VALID <= '0';                      -- default: single cycle pulse

            case sd_sm is

                when st_idle =>
                    if TRIG_IN = '1' then               -- measurement request accepted
                        sd_sm       <= st_busy;
                        TRIG_OUT    <= '1';             -- TRIG_OUT rises here
                        trig_cnt    <= 0;
                        valid_cnt   <= 0;
                        half_cm_cnt <= 0;
                        dist_cnt    <= (others=>'0');
                    end if;

                when st_busy =>
                    -- TRIG_OUT pulse generation (10us = C_TRIG_PULSE_CLKS clocks)
                    if trig_cnt = C_TRIG_PULSE_CLKS-1 then
                        TRIG_OUT <= '0';
                    else
                        trig_cnt <= trig_cnt + 1;
                    end if;

                    -- ECHO width counting in 0.5cm units. Runs independently of
                    -- the trigger counter because ECHO may rise while TRIG_OUT
                    -- is still '1'.
                    if ECHO = '1' then
                        if half_cm_cnt = C_CLKS_PER_HALF_CM-1 then
                            half_cm_cnt <= 0;
                            if dist_cnt < C_SAT_DISTANCE_UNITS then     -- saturate at 400cm, no wrap around
                                dist_cnt <= dist_cnt + 1;
                            end if;
                        else
                            half_cm_cnt <= half_cm_cnt + 1;
                        end if;
                    end if;

                    -- DISTANCE_VALID exactly 60ms after the TRIG_OUT rise
                    if valid_cnt = C_VALID_DELAY_CLKS-1 then
                        DISTANCE_VALID <= '1';
                        sd_sm          <= st_idle;
                    else
                        valid_cnt <= valid_cnt + 1;
                    end if;

            end case;
        end if;
    end process;

end architecture;
