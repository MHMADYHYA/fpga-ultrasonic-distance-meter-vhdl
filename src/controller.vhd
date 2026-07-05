-- ============================================================================
-- controller.vhd
-- 31551 final project - main controller of the distance meter.
--
--   * Wakes up from reset in MANUAL mode.
--   * Every MODE button press toggles MANUAL <-> AUTOMATIC (MODE_LED shows
--     the mode: '0' manual, '1' automatic). Any mode change stops the
--     periodic measuring, so starting in automatic mode always requires a
--     START_MEASURE press.
--   * START_MEASURE press: in manual mode - one measurement; in automatic
--     mode - starts a measurement every 0.5 second
--     (C_DELAY_BETWEEN_MEASUREMENTS clocks).
--   * The buttons arrive synchronized but as levels ('1' idle, '0' pressed,
--     as defined in the spec). Two derivative instances (falling edge)
--     create a single clock pulse on the PRESS only - not on the release.
--   * After DISTANCE_VALID the result is latched, ERROR is set when the
--     distance is greater than 330cm, the display digits are produced with
--     an internal bin2bcd_12bit_sync instance (whole centimeters =
--     DISTANCE shifted right by one - wiring only, no division), and a
--     single clock SEND pulse is issued after the BCD pipeline settles.
--   * When moving from automatic back to manual mode the last measurement
--     stays latched and displayed.
-- ============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library work;
use work.distance_meter_pack.all;

entity controller is
port (
    -- System Signals
    CLK             : in    std_logic;                                  -- 50MHz system clock
    RST             : in    std_logic;                                  -- async reset, active low
    -- User Signals
    DISTANCE        : in    std_logic_vector(C_DISTANCE_W-1 downto 0);  -- distance in 0.5cm units
    DISTANCE_VALID  : in    std_logic;                                  -- single clock pulse - DISTANCE is valid
    START_MEASURE   : in    std_logic;                                  -- synchronized button: '1' idle, '0' pressed
    MODE            : in    std_logic;                                  -- synchronized button: '1' idle, '0' pressed
    MEASURE_REQ     : out   std_logic;                                  -- single clock pulse - measurement request
    SEND            : out   std_logic;                                  -- single clock pulse - send the result over UART
    ONES            : out   std_logic_vector(C_DIGIT_W-1 downto 0);     -- digit after the decimal point, or E
    TENS            : out   std_logic_vector(C_DIGIT_W-1 downto 0);     -- units digit of the distance in cm
    HUNDS           : out   std_logic_vector(C_DIGIT_W-1 downto 0);     -- tens digit of the distance in cm
    THOUS           : out   std_logic_vector(C_DIGIT_W-1 downto 0);     -- hundreds digit of the distance in cm
    ERROR           : out   std_logic;                                  -- '1' when the distance is greater than 330cm
    MODE_LED        : out   std_logic                                   -- '0' manual / '1' automatic
);
end entity;

architecture rtl of controller is

    component derivative is
    generic (
        DERIVATE_RISING_EDGE  : boolean := true;
        SIG_IN_INIT_VALUE     : std_logic := '0'
    );
    port (
        CLK             : in    std_logic;
        RST             : in    std_logic;
        SIG_IN          : in    std_logic;
        SIG_OUT         : out   std_logic
    );
    end component;

    component bin2bcd_12bit_sync is
    port (
        binIN       : in    std_logic_vector(C_BCD_W-1 downto 0);
        ones        : out   std_logic_vector(C_DIGIT_W-1 downto 0);
        tenths      : out   std_logic_vector(C_DIGIT_W-1 downto 0);
        hunderths   : out   std_logic_vector(C_DIGIT_W-1 downto 0);
        thousands   : out   std_logic_vector(C_DIGIT_W-1 downto 0);
        clk         : in    std_logic
    );
    end component;

    type ctrl_states is
    (
        st_idle,            -- waiting for a measurement trigger
        st_measuring,       -- waiting for DISTANCE_VALID from measure_distance
        st_wait_digits,     -- waiting for the bin2bcd pipeline to settle
        st_send             -- single clock SEND pulse
    );

    signal ctrl_sm      : ctrl_states;
    signal start_press  : std_logic;    -- single clock pulse on START_MEASURE press
    signal mode_press   : std_logic;    -- single clock pulse on MODE press
    signal mode_auto    : std_logic;    -- '0' manual / '1' automatic
    signal auto_armed   : std_logic;    -- periodic measuring is running
    signal period_cnt   : integer range 0 to C_DELAY_BETWEEN_MEASUREMENTS-1;
    signal period_tick  : std_logic;    -- single clock pulse every 0.5 second
    signal dist_latch   : unsigned(C_DISTANCE_W-1 downto 0);    -- latched result in 0.5cm units
    signal error_i      : std_logic;
    signal digits_cnt   : integer range 0 to C_DIGITS_READY_CLKS-1;
    signal dist_cm      : std_logic_vector(C_BCD_W-1 downto 0); -- whole centimeters for bin2bcd

begin

    -- single clock pulse on the press (falling edge) of each button
    start_derivative_inst : derivative
    generic map (
        DERIVATE_RISING_EDGE => false,
        SIG_IN_INIT_VALUE    => '1'
    )
    port map (
        CLK     => CLK,
        RST     => RST,
        SIG_IN  => START_MEASURE,
        SIG_OUT => start_press
    );

    mode_derivative_inst : derivative
    generic map (
        DERIVATE_RISING_EDGE => false,
        SIG_IN_INIT_VALUE    => '1'
    )
    port map (
        CLK     => CLK,
        RST     => RST,
        SIG_IN  => MODE,
        SIG_OUT => mode_press
    );

    -- mode register: manual after reset, toggles on every MODE press.
    -- any mode change stops the periodic measuring (auto_armed), therefore
    -- automatic measuring always starts with a START_MEASURE press.
    process(CLK, RST)
    begin
        if RST = '0' then
            mode_auto  <= '0';
            auto_armed <= '0';
        elsif rising_edge(CLK) then
            if mode_press = '1' then
                mode_auto  <= not mode_auto;
                auto_armed <= '0';
            elsif (mode_auto = '1') and (start_press = '1') then
                auto_armed <= '1';
            end if;
        end if;
    end process;

    MODE_LED <= mode_auto;

    -- 0.5 second tick generator for the automatic mode
    process(CLK, RST)
    begin
        if RST = '0' then
            period_cnt  <= 0;
            period_tick <= '0';
        elsif rising_edge(CLK) then
            period_tick <= '0';
            if auto_armed = '1' then
                if period_cnt = C_DELAY_BETWEEN_MEASUREMENTS-1 then
                    period_cnt  <= 0;
                    period_tick <= '1';
                else
                    period_cnt <= period_cnt + 1;
                end if;
            else
                period_cnt <= 0;
            end if;
        end if;
    end process;

    -- main state machine
    process(CLK, RST)
    begin
        if RST = '0' then
            ctrl_sm     <= st_idle;
            MEASURE_REQ <= '0';
            SEND        <= '0';
            dist_latch  <= (others=>'0');
            error_i     <= '0';
            digits_cnt  <= 0;
        elsif rising_edge(CLK) then
            MEASURE_REQ <= '0';             -- defaults: single cycle pulses
            SEND        <= '0';

            case ctrl_sm is

                when st_idle =>
                    -- manual mode: a press starts one measurement.
                    -- automatic mode: a press starts the periodic measuring
                    -- (first measurement immediately), then one measurement
                    -- on every 0.5 second tick.
                    if (start_press = '1') or ((auto_armed = '1') and (period_tick = '1')) then
                        MEASURE_REQ <= '1';
                        ctrl_sm     <= st_measuring;
                    end if;

                when st_measuring =>
                    if DISTANCE_VALID = '1' then
                        dist_latch <= unsigned(DISTANCE);
                        if unsigned(DISTANCE) > C_MAX_DISTANCE_UNITS then
                            error_i <= '1';             -- distance greater than 330cm
                        else
                            error_i <= '0';
                        end if;
                        digits_cnt <= 0;
                        ctrl_sm    <= st_wait_digits;
                    end if;

                when st_wait_digits =>      -- let the bin2bcd pipeline settle
                    if digits_cnt = C_DIGITS_READY_CLKS-1 then
                        ctrl_sm <= st_send;
                    else
                        digits_cnt <= digits_cnt + 1;
                    end if;

                when st_send =>
                    SEND    <= '1';         -- digits are stable - send over UART
                    ctrl_sm <= st_idle;

            end case;
        end if;
    end process;

    ERROR <= error_i;

    -- whole centimeters = distance in 0.5cm units shifted right by one bit
    -- (wiring only - not a division operation on a signal)
    dist_cm <= std_logic_vector(resize(dist_latch(C_DISTANCE_W-1 downto 1), C_BCD_W));

    -- display digits of the whole centimeters value
    bin2bcd_inst : bin2bcd_12bit_sync
    port map (
        binIN       => dist_cm,
        ones        => TENS,        -- units digit of cm
        tenths      => HUNDS,       -- tens digit of cm
        hunderths   => THOUS,       -- hundreds digit of cm
        thousands   => open,        -- distance never reaches 1000cm
        clk         => CLK
    );

    -- the digit after the decimal point: '0' or '5' (0.5cm resolution),
    -- or the letter E when the distance is greater than 330cm
    process(error_i, dist_latch)
    begin
        if error_i = '1' then
            ONES <= C_BCD_DIGIT_E;
        elsif dist_latch(0) = '1' then
            ONES <= C_BCD_DIGIT_5;
        else
            ONES <= C_BCD_DIGIT_0;
        end if;
    end process;

end architecture;
