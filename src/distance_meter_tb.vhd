-- ============================================================================
-- distance_meter_tb.vhd
-- 31551 final project - full chip testbench for the distance_meter top level.
--
-- Uses the supplied ultrasonic sensor model (reads ../src/distances.txt) -
-- the simulation must be started from the sim/ directory.
--
-- The TB mirrors the distance file and the design arithmetic, so every
-- result (7-segment display digits and complete UART messages) is checked
-- automatically with assertions.
--
-- Scenario (file lines consumed in parentheses):
--   0. Reset behavior: manual mode, LED off, display 000.0, SER_TX='1'.
--   1. Manual measurement, average of 4 (1-4)       -> "002.0".
--   2. Manual measurement, average of 8 (5-12)      -> "012.5" (.5 fraction).
--   3. MODE press -> automatic (LED on), START press:
--        A1 average of 8 (13-20) -> "035.0"; AVE_SEL flips to '0' in the
--           middle - the running measurement stays 8 (lock check),
--        A2 average of 4 (21-24) -> "079.5" (new lock value),
--        A3 average of 4 (25-28) -> "126.0"; A3-A2 period = 0.5s.
--   4. MODE press -> manual: display keeps the last automatic result,
--      no further measurements (quiet for 1.1s).
--   5. Manual measurements: (29-32) -> "252.5", (33-36) -> "302.5".
--   6. Manual measurement (37-40) -> 352cm > 330cm: ERROR, display "352.E",
--      UART "Distance is: 352.E[cm]". A START press in the middle of this
--      measurement is ignored (trigger count stays 4).
--   7. Reset in the middle of an automatic measurement: outputs return to
--      the reset state.
-- ============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library work;
use work.distance_meter_pack.all;

entity distance_meter_tb is
end entity;

architecture sim of distance_meter_tb is

    component distance_meter is
    port (
        CLK             : in    std_logic;
        RSTn            : in    std_logic;
        TRIG_OUT        : out   std_logic;
        ECHO            : in    std_logic;
        START_MEASURE   : in    std_logic;
        MODE            : in    std_logic;
        AVE_SEL         : in    std_logic;
        NUM_ONES        : out   std_logic_vector(C_SEG_W-1 downto 0);
        NUM_TENS        : out   std_logic_vector(C_SEG_W-1 downto 0);
        NUM_HUNDS       : out   std_logic_vector(C_SEG_W-1 downto 0);
        NUM_THOUS       : out   std_logic_vector(C_SEG_W-1 downto 0);
        MODE_LED        : out   std_logic;
        SER_TX          : out   std_logic
    );
    end component;

    component ultrasonic_sensor_sim is
    port (
        TRIG        : in    std_logic;
        ECHO        : out   std_logic
    );
    end component;

    constant C_CLK_PERIOD   : time := 20 ns;            -- 50MHz
    constant C_T_MM_NS      : integer := 5831;          -- model echo time per mm
    constant C_BIT_TIME     : time := C_UART_CLOCKS_PER_BIT * C_CLK_PERIOD;
    constant C_MSG_LEN      : integer := 22;            -- "Distance is: XXX.X[cm]" (LF not stored)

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

    -- 7-segment pattern (common anode) to digit value; E = 14, unknown = -1
    function f_seg_to_digit(seg : std_logic_vector(C_SEG_W-1 downto 0)) return integer is
    begin
        case seg is
            when "1000000" => return 0;
            when "1111001" => return 1;
            when "0100100" => return 2;
            when "0110000" => return 3;
            when "0011001" => return 4;
            when "0010010" => return 5;
            when "0000010" => return 6;
            when "1111000" => return 7;
            when "0000000" => return 8;
            when "0010000" => return 9;
            when "0000110" => return 14;            -- the letter E
            when others    => return -1;
        end case;
    end function;

    -- expected UART message for an averaged result (0.5cm units)
    function f_msg(avg_units : integer) return string is
        variable cm    : integer;
        variable s     : string(1 to C_MSG_LEN);
        variable frac  : character;
    begin
        cm := avg_units / 2;
        if avg_units > C_MAX_DISTANCE_UNITS then
            frac := 'E';
        elsif (avg_units mod 2) = 1 then
            frac := '5';
        else
            frac := '0';
        end if;
        s := "Distance is: " &
             character'val(C_ASCII_ZERO + (cm/100) mod 10) &
             character'val(C_ASCII_ZERO + (cm/10) mod 10) &
             character'val(C_ASCII_ZERO + cm mod 10) &
             "." & frac & "[cm]";
        return s;
    end function;

    signal clk          : std_logic := '0';
    signal rstn         : std_logic;
    signal trig_out     : std_logic;
    signal echo         : std_logic;
    signal start_key    : std_logic := '1';     -- buttons idle at '1'
    signal mode_key     : std_logic := '1';
    signal ave_sel      : std_logic := '0';
    signal num_ones     : std_logic_vector(C_SEG_W-1 downto 0);
    signal num_tens     : std_logic_vector(C_SEG_W-1 downto 0);
    signal num_hunds    : std_logic_vector(C_SEG_W-1 downto 0);
    signal num_thous    : std_logic_vector(C_SEG_W-1 downto 0);
    signal mode_led     : std_logic;
    signal ser_tx       : std_logic;

    signal trig_count   : integer := 0;
    signal rx_line      : string(1 to C_MSG_LEN) := (others=>' ');
    signal rx_len       : integer := 0;
    signal rx_count     : integer := 0;         -- completed UART lines
    signal t_rx_line    : time := 0 ns;         -- completion time of the last line
    signal sim_done     : boolean := false;

begin

    dut : distance_meter
    port map (
        CLK             => clk,
        RSTn            => rstn,
        TRIG_OUT        => trig_out,
        ECHO            => echo,
        START_MEASURE   => start_key,
        MODE            => mode_key,
        AVE_SEL         => ave_sel,
        NUM_ONES        => num_ones,
        NUM_TENS        => num_tens,
        NUM_HUNDS       => num_hunds,
        NUM_THOUS       => num_thous,
        MODE_LED        => mode_led,
        SER_TX          => ser_tx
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

    -- UART line receiver: 9600bps, 8N1, collects characters until LF
    uart_rx_proc : process
        variable rx_byte : std_logic_vector(C_BYTE_W-1 downto 0);
        variable buf     : string(1 to C_MSG_LEN);
        variable idx     : integer := 0;
        variable ch      : character;
    begin
        wait until falling_edge(ser_tx);            -- start bit
        wait for C_BIT_TIME/2;
        assert ser_tx = '0'
            report "TB ERROR: UART start bit is not '0'" severity error;
        for i in 0 to C_BYTE_W-1 loop               -- LSB first
            wait for C_BIT_TIME;
            rx_byte(i) := ser_tx;
        end loop;
        wait for C_BIT_TIME;                        -- middle of the stop bit
        assert ser_tx = '1'
            report "TB ERROR: UART stop bit is not '1'" severity error;
        ch := character'val(to_integer(unsigned(rx_byte)));
        if ch = LF then                             -- end of one message
            rx_line   <= buf;
            rx_len    <= idx;
            t_rx_line <= now;
            rx_count  <= rx_count + 1;
            idx := 0;
            buf := (others=>' ');
        elsif idx < C_MSG_LEN then
            idx      := idx + 1;
            buf(idx) := ch;
        end if;
    end process;

    -- stimulus and main checker
    stim : process

        variable mm_idx     : integer := 0;     -- consumed lines of the model file
        variable lines_seen : integer := 0;
        variable trig_before: integer;
        variable t_line_a2  : time;
        variable exp_avg    : integer;

        -- press a button (active low) for 1ms
        procedure press(signal key : out std_logic) is
        begin
            key <= '0';
            wait for 1 ms;
            key <= '1';
            wait for 1 ms;
        end procedure;

        -- expected average of the next n file lines (mirrors the design)
        impure function next_avg(n : integer) return integer is
            variable sum : integer := 0;
        begin
            for i in 1 to n loop
                sum := sum + f_units(C_DIST_MM(mm_idx + i));
            end loop;
            mm_idx := mm_idx + n;
            return (sum + n/2) / n;
        end function;

        -- wait for the next complete UART line and check it + the display
        procedure wait_and_check(constant avg_units : in integer; constant tag : in string) is
            variable cm        : integer;
            variable exp_frac  : integer;
        begin
            wait until rx_count'event;
            wait for 1 us;
            assert rx_len = C_MSG_LEN and rx_line = f_msg(avg_units)
                report "TB ERROR (" & tag & "): UART message mismatch. Expected: " &
                       f_msg(avg_units) & " Got: " & rx_line
                severity error;
            -- display check
            cm := avg_units / 2;
            if avg_units > C_MAX_DISTANCE_UNITS then
                exp_frac := 14;                     -- the letter E
            else
                exp_frac := (avg_units mod 2) * 5;  -- '0' or '5'
            end if;
            assert f_seg_to_digit(num_thous) = (cm/100) mod 10
                report "TB ERROR (" & tag & "): HEX3 (hundreds) mismatch" severity error;
            assert f_seg_to_digit(num_hunds) = (cm/10) mod 10
                report "TB ERROR (" & tag & "): HEX2 (tens) mismatch" severity error;
            assert f_seg_to_digit(num_tens) = cm mod 10
                report "TB ERROR (" & tag & "): HEX1 (units) mismatch" severity error;
            assert f_seg_to_digit(num_ones) = exp_frac
                report "TB ERROR (" & tag & "): HEX0 (fraction digit) mismatch" severity error;
        end procedure;

    begin
        -- ------------------------------------------------------------
        -- 0. reset behavior
        -- ------------------------------------------------------------
        rstn <= '0';
        wait for 10 * C_CLK_PERIOD;
        assert mode_led = '0'
            report "TB ERROR: not in manual mode during reset" severity error;
        assert ser_tx = '1'
            report "TB ERROR: SER_TX is not '1' during reset" severity error;
        assert trig_out = '0'
            report "TB ERROR: TRIG_OUT is not '0' during reset" severity error;
        rstn <= '1';
        wait for 10 * C_CLK_PERIOD;
        assert f_seg_to_digit(num_thous) = 0 and f_seg_to_digit(num_hunds) = 0 and
               f_seg_to_digit(num_tens) = 0 and f_seg_to_digit(num_ones) = 0
            report "TB ERROR: display is not 000.0 after reset" severity error;

        -- ------------------------------------------------------------
        -- 1. manual measurement, average of 4 (lines 1-4)
        -- ------------------------------------------------------------
        ave_sel <= '0';
        wait for 1 ms;
        exp_avg := next_avg(C_AVG_NUM_4);
        trig_before := trig_count;
        press(start_key);
        wait_and_check(exp_avg, "manual avg4");
        assert (trig_count - trig_before) = C_AVG_NUM_4
            report "TB ERROR: manual avg4 - wrong number of sensor triggers" severity error;
        assert mode_led = '0'
            report "TB ERROR: MODE_LED is not '0' in manual mode" severity error;
        lines_seen := rx_count;

        -- ------------------------------------------------------------
        -- 2. manual measurement, average of 8 with .5 result (lines 5-12)
        -- ------------------------------------------------------------
        ave_sel <= '1';
        wait for 1 ms;
        exp_avg := next_avg(C_AVG_NUM_8);
        trig_before := trig_count;
        press(start_key);
        wait_and_check(exp_avg, "manual avg8");
        assert (trig_count - trig_before) = C_AVG_NUM_8
            report "TB ERROR: manual avg8 - wrong number of sensor triggers" severity error;

        -- ------------------------------------------------------------
        -- 3. automatic mode: A1 (avg8, AVE_SEL flips mid-measurement),
        --    A2 (avg4), A3 (avg4) - 0.5s period
        -- ------------------------------------------------------------
        press(mode_key);
        assert mode_led = '1'
            report "TB ERROR: MODE_LED is not '1' in automatic mode" severity error;

        exp_avg := next_avg(C_AVG_NUM_8);           -- A1 (lines 13-20)
        trig_before := trig_count;
        press(start_key);                           -- starts the periodic measuring
        wait for 100 ms;
        ave_sel <= '0';                             -- flip in the middle of A1 - must not affect it
        -- A1 is avg8 (~480ms): its 8 sensor triggers all occur by ~420ms,
        -- whereas the next periodic measurement (A2) cannot start before the
        -- 0.5s tick (~500ms). Sample the lock proof inside that window. If we
        -- waited for A1's UART line instead, A2 would already have issued its
        -- first trigger (the line completes ~24ms after the measurement), and
        -- the count would read 9 instead of 8.
        wait for 360 ms;                            -- ~460ms: A1 done, A2 not yet started
        assert (trig_count - trig_before) = C_AVG_NUM_8
            report "TB ERROR: auto A1 - AVE_SEL was not locked (trigger count)" severity error;
        wait_and_check(exp_avg, "auto A1 avg8 locked");

        exp_avg := next_avg(C_AVG_NUM_4);           -- A2 (lines 21-24)
        wait_and_check(exp_avg, "auto A2 avg4");
        t_line_a2 := t_rx_line;

        exp_avg := next_avg(C_AVG_NUM_4);           -- A3 (lines 25-28)
        wait_and_check(exp_avg, "auto A3 avg4");
        -- A2 and A3 are identical in length, so the gap between their UART
        -- completion times equals the measurement period of 0.5s
        assert abs((t_rx_line - t_line_a2) - C_DELAY_BETWEEN_MEASUREMENTS * C_CLK_PERIOD) < 2 ms
            report "TB ERROR: automatic period is not 0.5s" severity error;

        -- ------------------------------------------------------------
        -- 4. back to manual: last result stays, measuring stops
        -- ------------------------------------------------------------
        press(mode_key);
        assert mode_led = '0'
            report "TB ERROR: MODE_LED is not '0' back in manual mode" severity error;
        lines_seen  := rx_count;
        trig_before := trig_count;
        wait for 1100 ms;                           -- longer than two periods
        assert rx_count = lines_seen
            report "TB ERROR: measurements continued after leaving automatic mode" severity error;
        assert trig_count = trig_before
            report "TB ERROR: sensor triggers continued after leaving automatic mode" severity error;
        -- the display still shows the last automatic result (A3)
        assert f_seg_to_digit(num_ones) = (exp_avg mod 2) * 5
            report "TB ERROR: last result was not retained after leaving automatic mode"
            severity error;

        -- ------------------------------------------------------------
        -- 5. manual measurements (lines 29-32, 33-36)
        -- ------------------------------------------------------------
        ave_sel <= '0';
        wait for 1 ms;
        exp_avg := next_avg(C_AVG_NUM_4);
        press(start_key);
        wait_and_check(exp_avg, "manual 252.5");

        exp_avg := next_avg(C_AVG_NUM_4);
        press(start_key);
        wait_and_check(exp_avg, "manual 302.5");

        -- ------------------------------------------------------------
        -- 6. distance above 330cm (lines 37-40) + START press ignored
        --    while a measurement is running
        -- ------------------------------------------------------------
        exp_avg := next_avg(C_AVG_NUM_4);
        assert exp_avg > C_MAX_DISTANCE_UNITS
            report "TB ERROR: test data should give a distance above 330cm" severity error;
        trig_before := trig_count;
        lines_seen  := rx_count;
        press(start_key);
        wait for 50 ms;                             -- in the middle of the measurement
        press(start_key);                           -- must be ignored
        wait_and_check(exp_avg, "error above 330cm");
        assert (trig_count - trig_before) = C_AVG_NUM_4
            report "TB ERROR: START press during a measurement was not ignored" severity error;
        assert rx_count = lines_seen + 1
            report "TB ERROR: more than one message for one measurement" severity error;

        -- ------------------------------------------------------------
        -- 7. reset in the middle of an automatic measurement
        -- ------------------------------------------------------------
        press(mode_key);                            -- automatic
        press(start_key);                           -- start periodic measuring
        wait for 50 ms;                             -- a measurement is running
        rstn <= '0';
        wait for 10 * C_CLK_PERIOD;
        assert mode_led = '0'
            report "TB ERROR: MODE_LED is not '0' after reset" severity error;
        assert ser_tx = '1'
            report "TB ERROR: SER_TX is not '1' after reset" severity error;
        rstn <= '1';
        wait for 10 ms;

        report "distance_meter_tb finished. UART lines received: " &
               integer'image(rx_count) & ", sensor triggers: " & integer'image(trig_count) & ".";
        sim_done <= true;
        wait;
    end process;

end architecture;
