library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

-- Modul Debouncer tombol fisik
-- Biar tombol ditekan sekali tidak kebaca berkali-kali karena pantulan mekanis
entity debouncer is
    Port (
        clk       : in  STD_LOGIC; -- Clock utama 100 MHz dari Zynq
        btn_in    : in  STD_LOGIC; -- Input langsung dari tombol fisik Zybo
        btn_pulse : out STD_LOGIC  -- Output sinyal bersih (nyala cuma 1 clock pas ditekan)
    );
end debouncer;

architecture Behavioral of debouncer is
    -- Nunggu sekitar 20 ms biar sinyal tombol anteng dulu (100 MHz x 0.02 detik = 2.000.000)
    constant BATAS_WAKTU : integer := 2000000;
    signal hitungan      : integer range 0 to BATAS_WAKTU := 0;
    signal btn_stabil    : STD_LOGIC := '0';
    signal btn_sebelum   : STD_LOGIC := '0';
begin

    process(clk)
    begin
        if rising_edge(clk) then
            -- Cek apakah kondisi tombol berubah dari kondisi stabil terakhir
            if btn_in /= btn_stabil then
                if hitungan < BATAS_WAKTU then
                    hitungan <= hitungan + 1;
                else
                    -- Kalau sudah 20 ms tidak berubah lagi, anggap tombol memang sudah ditekan/dilepas
                    btn_stabil <= btn_in;
                    hitungan   <= 0;
                end if;
            else
                hitungan <= 0;
            end if;

            -- Bikin sinyal 1 pulsa pas tombol baru saja ditekan (dari 0 naik ke 1)
            if btn_stabil = '1' and btn_sebelum = '0' then
                btn_pulse <= '1';
            else
                btn_pulse <= '0';
            end if;

            -- Simpan kondisi tombol buat dicek di clock berikutnya
            btn_sebelum <= btn_stabil;
        end if;
    end process;

end Behavioral;