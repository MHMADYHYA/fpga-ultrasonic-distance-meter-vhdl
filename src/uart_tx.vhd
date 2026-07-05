-- ============================================================================
-- uart_tx.vhd
-- 31551 final project - UART transmitter.
--
-- Transmits one parallel byte serially:
--   1 start bit ('0'), 8 data bits LSB first, 1 stop bit ('1'), no parity.
-- Each bit lasts CLOCKS_PER_BIT clock cycles (generic). For 9600bps at 50MHz
-- the top level maps CLOCKS_PER_BIT to C_UART_CLOCKS_PER_BIT = 5208 from the
-- package. The default value (434) matches the supplied component
-- declaration in send_string.
--
-- START is a single clock pulse that samples PAR_DATA and starts the frame.
-- TX_DONE rises for a single clock cycle when the stop bit has completed.
-- SER_TX is registered - the line is glitch free and idles at '1'.
-- ============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library work;
use work.distance_meter_pack.all;

entity uart_tx is
generic (
    CLOCKS_PER_BIT  : integer := 434                        -- clock cycles per bit time
);
port (
    -- System Signals
    CLK         : in    std_logic;                          -- 50MHz system clock
    RST         : in    std_logic;                          -- async reset, active low
    -- User Signals
    PAR_DATA    : in    std_logic_vector(C_BYTE_W-1 downto 0); -- parallel word to transmit
    START       : in    std_logic;                          -- single clock pulse - start transmission
    SER_TX      : out   std_logic;                          -- serial data output
    TX_DONE     : out   std_logic                           -- single clock pulse - transmission completed
);
end entity;

architecture rtl of uart_tx is

    type tx_states is
    (
        st_idle,        -- line idles at '1', waiting for START
        st_start_bit,   -- transmitting the start bit
        st_data_bits,   -- transmitting 8 data bits, LSB first
        st_stop_bit     -- transmitting the stop bit
    );

    signal tx_sm        : tx_states;
    signal clk_cnt      : integer range 0 to CLOCKS_PER_BIT-1;      -- bit time counter
    signal bit_idx      : integer range 0 to C_UART_DATA_BITS-1;    -- transmitted data bits counter
    signal data_latch   : std_logic_vector(C_BYTE_W-1 downto 0);    -- shift register (LSB first)

begin

    process(CLK, RST)
    begin
        if RST = '0' then
            tx_sm       <= st_idle;
            clk_cnt     <= 0;
            bit_idx     <= 0;
            data_latch  <= (others=>'0');
            SER_TX      <= '1';                 -- UART line idles high
            TX_DONE     <= '0';
        elsif rising_edge(CLK) then
            TX_DONE <= '0';                     -- default: single cycle pulse

            case tx_sm is

                when st_idle =>
                    SER_TX  <= '1';
                    clk_cnt <= 0;
                    bit_idx <= 0;
                    if START = '1' then
                        data_latch <= PAR_DATA; -- sample the parallel word
                        SER_TX     <= '0';      -- start bit begins
                        tx_sm      <= st_start_bit;
                    end if;

                when st_start_bit =>
                    if clk_cnt = CLOCKS_PER_BIT-1 then
                        clk_cnt    <= 0;
                        SER_TX     <= data_latch(0);    -- first data bit (LSB)
                        data_latch <= '1' & data_latch(C_BYTE_W-1 downto 1);
                        tx_sm      <= st_data_bits;
                    else
                        clk_cnt <= clk_cnt + 1;
                    end if;

                when st_data_bits =>
                    if clk_cnt = CLOCKS_PER_BIT-1 then
                        clk_cnt <= 0;
                        if bit_idx = C_UART_DATA_BITS-1 then
                            SER_TX <= '1';              -- stop bit begins
                            tx_sm  <= st_stop_bit;
                        else
                            SER_TX     <= data_latch(0);
                            data_latch <= '1' & data_latch(C_BYTE_W-1 downto 1);
                            bit_idx    <= bit_idx + 1;
                        end if;
                    else
                        clk_cnt <= clk_cnt + 1;
                    end if;

                when st_stop_bit =>
                    if clk_cnt = CLOCKS_PER_BIT-1 then
                        clk_cnt <= 0;
                        TX_DONE <= '1';                 -- frame completed
                        tx_sm   <= st_idle;
                    else
                        clk_cnt <= clk_cnt + 1;
                    end if;

            end case;
        end if;
    end process;

end architecture;
