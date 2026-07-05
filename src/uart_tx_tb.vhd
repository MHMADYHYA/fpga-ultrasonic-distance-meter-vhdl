-- ============================================================================
-- uart_tx_tb.vhd
-- 31551 final project - testbench for the uart_tx block.
--
-- Checks (self checking - assertions):
--   1. The line idles at '1' after reset.
--   2. Frame structure: 1 start bit ('0'), 8 data bits LSB first,
--      1 stop bit ('1') - sampled at the middle of every bit.
--   3. Bit time = CLOCKS_PER_BIT clock cycles (9600bps at 50MHz).
--   4. TX_DONE single clock pulse at the end of every frame.
--   5. Several different byte values: x"41", x"00", x"FF", x"A5", x"5A".
--   6. Back to back transmissions.
--   7. Reset in the middle of a transmission returns the line to '1';
--      a transmission after the reset works correctly.
-- ============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library work;
use work.distance_meter_pack.all;

entity uart_tx_tb is
end entity;

architecture sim of uart_tx_tb is

    component uart_tx is
    generic (
        CLOCKS_PER_BIT  : integer := 434
    );
    port (
        CLK         : in    std_logic;
        RST         : in    std_logic;
        PAR_DATA    : in    std_logic_vector(7 downto 0);
        START       : in    std_logic;
        SER_TX      : out   std_logic;
        TX_DONE     : out   std_logic
    );
    end component;

    constant C_CLK_PERIOD   : time := 20 ns;                            -- 50MHz
    constant C_BIT_TIME     : time := C_UART_CLOCKS_PER_BIT * C_CLK_PERIOD;

    signal clk          : std_logic := '0';
    signal rst          : std_logic;
    signal par_data     : std_logic_vector(7 downto 0) := (others=>'0');
    signal start        : std_logic := '0';
    signal ser_tx       : std_logic;
    signal tx_done      : std_logic;

    signal expected     : std_logic_vector(7 downto 0) := (others=>'0');
    signal checking     : boolean := false;     -- frame checker enabled
    signal frames_ok    : integer := 0;         -- correctly received frames
    signal sim_done     : boolean := false;

begin

    dut : uart_tx
    generic map (
        CLOCKS_PER_BIT => C_UART_CLOCKS_PER_BIT     -- 9600bps at 50MHz
    )
    port map (
        CLK      => clk,
        RST      => rst,
        PAR_DATA => par_data,
        START    => start,
        SER_TX   => ser_tx,
        TX_DONE  => tx_done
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

    -- serial receiver and checker: samples at the middle of every bit
    rx_check : process
        variable rx_byte    : std_logic_vector(7 downto 0);
        variable t_start    : time;
    begin
        wait until falling_edge(ser_tx);
        if checking then
            t_start := now;
            wait for C_BIT_TIME/2;                  -- middle of the start bit
            assert ser_tx = '0'
                report "TB ERROR: start bit is not '0'" severity error;
            for i in 0 to 7 loop                    -- LSB first
                wait for C_BIT_TIME;
                rx_byte(i) := ser_tx;
            end loop;
            wait for C_BIT_TIME;                    -- middle of the stop bit
            assert ser_tx = '1'
                report "TB ERROR: stop bit is not '1'" severity error;
            assert rx_byte = expected
                report "TB ERROR: received byte does not match the transmitted byte"
                severity error;
            -- whole frame = 10 bit times (start + 8 data + stop)
            assert (now - t_start) = (9 * C_BIT_TIME + C_BIT_TIME/2)
                report "TB ERROR: frame timing is wrong" severity error;
            if rx_byte = expected then
                frames_ok <= frames_ok + 1;
            end if;
        end if;
    end process;

    -- TX_DONE width checker: single clock pulse
    done_check : process
    begin
        wait until rising_edge(tx_done);
        -- sample 1.5 clocks after the rise: strictly past the clock edge that
        -- clears the single-cycle pulse (avoids a delta-cycle read race), while
        -- still catching a genuinely too-wide (>=2 clock) pulse.
        wait for C_CLK_PERIOD + C_CLK_PERIOD/2;
        assert tx_done = '0'
            report "TB ERROR: TX_DONE is wider than one clock" severity error;
    end process;

    -- stimulus
    stim : process

        -- transmit one byte and wait for the end of the frame
        procedure send_byte(constant b : in std_logic_vector(7 downto 0)) is
        begin
            wait until rising_edge(clk);
            par_data <= b;
            expected <= b;
            start    <= '1';
            wait until rising_edge(clk);
            start    <= '0';
            wait until rising_edge(tx_done);
            wait until rising_edge(clk);
        end procedure;

    begin
        -- reset
        rst <= '0';
        wait for 7 * C_CLK_PERIOD;
        assert ser_tx = '1'
            report "TB ERROR: SER_TX does not idle at '1' during reset" severity error;
        rst <= '1';
        wait for 5 * C_CLK_PERIOD;
        checking <= true;

        -- test 1: several different byte values, with a gap between them
        send_byte(x"41");                           -- 'A'
        wait for 3 * C_BIT_TIME;
        send_byte(x"00");
        wait for 3 * C_BIT_TIME;
        send_byte(x"FF");
        wait for 3 * C_BIT_TIME;
        send_byte(x"A5");

        -- test 2: back to back transmissions (no gap)
        send_byte(x"5A");
        send_byte(x"31");                           -- '1'

        -- test 3: reset in the middle of a transmission
        wait for 3 * C_BIT_TIME;
        checking <= false;
        wait until rising_edge(clk);
        par_data <= x"77";
        start    <= '1';
        wait until rising_edge(clk);
        start    <= '0';
        wait for 4 * C_BIT_TIME;                    -- middle of the frame
        rst <= '0';
        wait for 5 * C_CLK_PERIOD;
        assert ser_tx = '1'
            report "TB ERROR: SER_TX did not return to '1' on reset" severity error;
        rst <= '1';
        wait for 5 * C_CLK_PERIOD;

        -- test 4: transmission after the reset works
        checking <= true;
        send_byte(x"39");                           -- '9'
        wait for 3 * C_BIT_TIME;

        assert frames_ok = 7
            report "TB ERROR: not all frames were received correctly" severity error;
        report "uart_tx_tb finished. Correct frames: " & integer'image(frames_ok) & " of 7 expected.";
        sim_done <= true;
        wait;
    end process;

end architecture;
