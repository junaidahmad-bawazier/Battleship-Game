library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity debouncer is
    Port (
        clk       : in  STD_LOGIC;
        btn_in    : in  STD_LOGIC;
        btn_pulse : out STD_LOGIC
    );
end debouncer;

architecture Behavioral of debouncer is
    constant BATAS_WAKTU : integer := 2000000;
    signal hitungan      : integer range 0 to BATAS_WAKTU := 0;
    signal btn_stabil    : STD_LOGIC := '0';
    signal btn_sebelum   : STD_LOGIC := '0';
begin

    process(clk)
    begin
        if rising_edge(clk) then
            if btn_in /= btn_stabil then
                if hitungan < BATAS_WAKTU then
                    hitungan <= hitungan + 1;
                else
                    btn_stabil <= btn_in;
                    hitungan   <= 0;
                end if;
            else
                hitungan <= 0;
            end if;

            if btn_stabil = '1' and btn_sebelum = '0' then
                btn_pulse <= '1';
            else
                btn_pulse <= '0';
            end if;

            btn_sebelum <= btn_stabil;
        end if;
    end process;

end Behavioral;
