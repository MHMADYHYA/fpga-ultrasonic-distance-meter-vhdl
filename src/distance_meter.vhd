-- ============================================================================
-- distance_meter.vhd
-- 31551 final project - top level.
--
-- STRUCTURAL ONLY: component declarations, internal signals and port maps.
-- No behavioral logic is allowed (and none exists) at this level.
--
-- Block connection:
--   * Four synchronizer instances align the asynchronous external inputs
--     (ECHO, START_MEASURE, MODE, AVE_SEL) to the 50MHz clock. The button
--     inputs idle at '1' (pressed = '0'), so their synchronizers use
--     SIG_IN_INIT_VALUE = '1'.
--   * controller - the main state machine (press detection with derivative
--     instances and BCD digit generation are inside the controller).
--   * measure_distance - a full measurement (average of 4/8 sensor
--     measurements); the sensor_driver is instantiated inside it.
--   * send_string - "Distance is: XXX.X[cm]" UART message (uart_tx inside).
--   * Four hex_to_7seg decoders drive HEX0..HEX3 (always enabled).
-- ============================================================================
library ieee;
use ieee.std_logic_1164.all;
library work;
use work.distance_meter_pack.all;

entity distance_meter is
port (
    -- System Signals
    CLK             : in    std_logic;                              -- 50MHz system clock
    RSTn            : in    std_logic;                              -- async reset, active low (KEY0)
    -- Sensor Interface
    TRIG_OUT        : out   std_logic;                              -- to HC-SR04 TRIG
    ECHO            : in    std_logic;                              -- from HC-SR04 ECHO
    -- Other Interfaces
    START_MEASURE   : in    std_logic;                              -- KEY2: starts a measurement
    MODE            : in    std_logic;                              -- KEY1: toggles manual/automatic
    AVE_SEL         : in    std_logic;                              -- SW9: '0' average of 4 / '1' average of 8
    NUM_ONES        : out   std_logic_vector(C_SEG_W-1 downto 0);   -- HEX0: digit after the decimal point
    NUM_TENS        : out   std_logic_vector(C_SEG_W-1 downto 0);   -- HEX1: units of cm
    NUM_HUNDS       : out   std_logic_vector(C_SEG_W-1 downto 0);   -- HEX2: tens of cm
    NUM_THOUS       : out   std_logic_vector(C_SEG_W-1 downto 0);   -- HEX3: hundreds of cm
    MODE_LED        : out   std_logic;                              -- LEDR0: '1' in automatic mode
    SER_TX          : out   std_logic                               -- to the Bluetooth module RXD
);
end entity;

architecture struct of distance_meter is

    -- ------------------------------------------------------------------
    -- component declarations
    -- ------------------------------------------------------------------
    component synchronizer is
    generic (
        SIG_IN_INIT_VALUE   : std_logic := '0'
    );
    port (
        CLK             : in    std_logic;
        RST             : in    std_logic;
        SIG_IN          : in    std_logic;
        SIG_OUT         : out   std_logic
    );
    end component;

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

    component controller is
    port (
        CLK             : in    std_logic;
        RST             : in    std_logic;
        DISTANCE        : in    std_logic_vector(C_DISTANCE_W-1 downto 0);
        DISTANCE_VALID  : in    std_logic;
        START_MEASURE   : in    std_logic;
        MODE            : in    std_logic;
        MEASURE_REQ     : out   std_logic;
        SEND            : out   std_logic;
        ONES            : out   std_logic_vector(C_DIGIT_W-1 downto 0);
        TENS            : out   std_logic_vector(C_DIGIT_W-1 downto 0);
        HUNDS           : out   std_logic_vector(C_DIGIT_W-1 downto 0);
        THOUS           : out   std_logic_vector(C_DIGIT_W-1 downto 0);
        ERROR           : out   std_logic;
        MODE_LED        : out   std_logic
    );
    end component;

    component send_string is
    port (
        CLK             : in    std_logic;
        RST             : in    std_logic;
        SEND            : in    std_logic;
        ONES            : in    std_logic_vector(C_DIGIT_W-1 downto 0);
        TENS            : in    std_logic_vector(C_DIGIT_W-1 downto 0);
        HUNDS           : in    std_logic_vector(C_DIGIT_W-1 downto 0);
        THOUSANDS       : in    std_logic_vector(C_DIGIT_W-1 downto 0);
        ERROR           : in    std_logic;
        SER_TX          : out   std_logic
    );
    end component;

    component hex_to_7seg is
    port (
        BCD_IN          : in    std_logic_vector(C_DIGIT_W-1 downto 0);
        SHUTDOWNn       : in    std_logic;
        D_OUT           : out   std_logic_vector(C_SEG_W-1 downto 0)
    );
    end component;

    -- ------------------------------------------------------------------
    -- internal signals
    -- ------------------------------------------------------------------
    signal echo_s           : std_logic;    -- synchronized ECHO
    signal start_measure_s  : std_logic;    -- synchronized START_MEASURE button
    signal mode_s           : std_logic;    -- synchronized MODE button
    signal ave_sel_s        : std_logic;    -- synchronized AVE_SEL switch
    signal measure_req      : std_logic;    -- controller -> measure_distance
    signal distance         : std_logic_vector(C_DISTANCE_W-1 downto 0);
    signal distance_valid   : std_logic;
    signal send             : std_logic;    -- controller -> send_string
    signal ones             : std_logic_vector(C_DIGIT_W-1 downto 0);
    signal tens             : std_logic_vector(C_DIGIT_W-1 downto 0);
    signal hunds            : std_logic_vector(C_DIGIT_W-1 downto 0);
    signal thous            : std_logic_vector(C_DIGIT_W-1 downto 0);
    signal error            : std_logic;    -- controller -> send_string

begin

    -- ------------------------------------------------------------------
    -- input synchronizers
    -- ------------------------------------------------------------------
    echo_sync_inst : synchronizer
    generic map (
        SIG_IN_INIT_VALUE => '0'
    )
    port map (
        CLK     => CLK,
        RST     => RSTn,
        SIG_IN  => ECHO,
        SIG_OUT => echo_s
    );

    start_measure_sync_inst : synchronizer
    generic map (
        SIG_IN_INIT_VALUE => '1'        -- button idles at '1'
    )
    port map (
        CLK     => CLK,
        RST     => RSTn,
        SIG_IN  => START_MEASURE,
        SIG_OUT => start_measure_s
    );

    mode_sync_inst : synchronizer
    generic map (
        SIG_IN_INIT_VALUE => '1'        -- button idles at '1'
    )
    port map (
        CLK     => CLK,
        RST     => RSTn,
        SIG_IN  => MODE,
        SIG_OUT => mode_s
    );

    ave_sel_sync_inst : synchronizer
    generic map (
        SIG_IN_INIT_VALUE => '0'
    )
    port map (
        CLK     => CLK,
        RST     => RSTn,
        SIG_IN  => AVE_SEL,
        SIG_OUT => ave_sel_s
    );

    -- ------------------------------------------------------------------
    -- main blocks
    -- ------------------------------------------------------------------
    controller_inst : controller
    port map (
        CLK             => CLK,
        RST             => RSTn,
        DISTANCE        => distance,
        DISTANCE_VALID  => distance_valid,
        START_MEASURE   => start_measure_s,
        MODE            => mode_s,
        MEASURE_REQ     => measure_req,
        SEND            => send,
        ONES            => ones,
        TENS            => tens,
        HUNDS           => hunds,
        THOUS           => thous,
        ERROR           => error,
        MODE_LED        => MODE_LED
    );

    measure_distance_inst : measure_distance
    port map (
        CLK             => CLK,
        RST             => RSTn,
        TRIG_OUT        => TRIG_OUT,
        ECHO            => echo_s,
        MEASURE_REQ     => measure_req,
        AVE_SEL         => ave_sel_s,
        DISTANCE        => distance,
        DISTANCE_VALID  => distance_valid
    );

    send_string_inst : send_string
    port map (
        CLK             => CLK,
        RST             => RSTn,
        SEND            => send,
        ONES            => ones,
        TENS            => tens,
        HUNDS           => hunds,
        THOUSANDS       => thous,
        ERROR           => error,
        SER_TX          => SER_TX
    );

    -- ------------------------------------------------------------------
    -- 7-segment display decoders (always enabled)
    -- ------------------------------------------------------------------
    hex0_inst : hex_to_7seg
    port map (
        BCD_IN      => ones,
        SHUTDOWNn   => '1',
        D_OUT       => NUM_ONES
    );

    hex1_inst : hex_to_7seg
    port map (
        BCD_IN      => tens,
        SHUTDOWNn   => '1',
        D_OUT       => NUM_TENS
    );

    hex2_inst : hex_to_7seg
    port map (
        BCD_IN      => hunds,
        SHUTDOWNn   => '1',
        D_OUT       => NUM_HUNDS
    );

    hex3_inst : hex_to_7seg
    port map (
        BCD_IN      => thous,
        SHUTDOWNn   => '1',
        D_OUT       => NUM_THOUS
    );

end architecture;
