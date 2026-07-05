library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library work;
use work.distance_meter_pack.all;

entity send_string is
port (
    CLK             : in    std_logic;
    RST             : in    std_logic;
    SEND            : in    std_logic;
    ONES            : in    std_logic_vector(3 downto 0);
    TENS            : in    std_logic_vector(3 downto 0);
    HUNDS           : in    std_logic_vector(3 downto 0);
    THOUSANDS       : in    std_logic_vector(3 downto 0);
    ERROR           : in    std_logic;
    SER_TX          : out   std_logic
);
end entity;

architecture struct of send_string is

    constant C_STR1          : string := "Distance is: ";
    constant C_STR3          : string := "[cm]";
    constant C_ASCII_DOT     : integer := 46;
    constant C_ASCII_CR      : integer := 13;
    constant C_ASCII_LF      : integer := 10;

    constant L1              : integer := C_STR1'length;
    constant L2              : integer := 5;
    constant L3              : integer := C_STR3'length;
    constant L_END           : integer := 2;

    constant L               : integer := L1 + L2 + L3 + L_END;

    type tx_states is
    (
        st_idle,
        st_send,
        st_wait
    );

    component uart_tx is
    generic (
        CLOCKS_PER_BIT  : integer := 434
    );
    port (
        CLK             : in    std_logic;
        RST             : in    std_logic;
        PAR_DATA        : in    std_logic_vector(7 downto 0);
        START           : in    std_logic;
        SER_TX          : out   std_logic;
        TX_DONE         : out   std_logic
    );
    end component;

    signal tx_sm            : tx_states;
    signal start_tx         : std_logic;
    signal tx_done          : std_logic;
    signal tx_buf           : slv8_array(1 to L);
    signal data_cnt         : integer range 1 to L+1 := 1;
    signal par_byte         : std_logic_vector(C_BYTE_W-1 downto 0);

begin

    process(CLK, RST)
    begin
        if RST = '0' then
            tx_buf <= (others => (others => '0'));

        elsif rising_edge(CLK) then

            if SEND = '1' and tx_sm = st_idle then

                tx_buf(1 to L1) <= to_slv(C_STR1);

                if ERROR = '1' then
                    tx_buf(L1+1 to L1+L2) <=
                    (
                        to_ascii_digit(THOUSANDS),
                        to_ascii_digit(HUNDS),
                        to_ascii_digit(TENS),
                        std_logic_vector(to_unsigned(C_ASCII_DOT, C_BYTE_W)),
                        std_logic_vector(to_unsigned(C_ASCII_E, C_BYTE_W))
                    );
                else
                    tx_buf(L1+1 to L1+L2) <=
                    (
                        to_ascii_digit(THOUSANDS),
                        to_ascii_digit(HUNDS),
                        to_ascii_digit(TENS),
                        std_logic_vector(to_unsigned(C_ASCII_DOT, C_BYTE_W)),
                        to_ascii_digit(ONES)
                    );
                end if;

                tx_buf(L1+L2+1 to L1+L2+L3) <= to_slv(C_STR3);

                tx_buf(L-1) <= std_logic_vector(to_unsigned(C_ASCII_CR, C_BYTE_W));
                tx_buf(L)   <= std_logic_vector(to_unsigned(C_ASCII_LF, C_BYTE_W));

            end if;
        end if;
    end process;


    process(CLK, RST)
    begin
        if RST = '0' then
            tx_sm    <= st_idle;
            start_tx <= '0';
            data_cnt <= 1;

        elsif rising_edge(CLK) then
            start_tx <= '0';

            case tx_sm is

                when st_idle =>
                    data_cnt <= 1;

                    if SEND = '1' then
                        tx_sm <= st_send;
                    end if;

                when st_send =>
                    start_tx <= '1';
                    tx_sm    <= st_wait;

                when st_wait =>
                    if tx_done = '1' then
                        if data_cnt = L then
                            tx_sm <= st_idle;
                        else
                            data_cnt <= data_cnt + 1;
                            tx_sm    <= st_send;
                        end if;
                    end if;

            end case;
        end if;
    end process;


    par_byte <= tx_buf(data_cnt);

    uart_tx_inst : uart_tx
    generic map (
        CLOCKS_PER_BIT => C_UART_CLOCKS_PER_BIT
    )
    port map (
        CLK      => CLK,
        RST      => RST,
        PAR_DATA => par_byte,
        START    => start_tx,
        SER_TX   => SER_TX,
        TX_DONE  => tx_done
    );

end architecture;