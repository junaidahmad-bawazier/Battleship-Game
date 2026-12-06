library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity tb_battleship_top is
-- Testbench tidak punya port input/output
end tb_battleship_top;

architecture Behavioral of tb_battleship_top is

    component battleship_top is
        Port (
            clk           : in  STD_LOGIC;
            btn           : in  STD_LOGIC_VECTOR(3 downto 0);
            sw            : in  STD_LOGIC_VECTOR(3 downto 0);
            led           : out STD_LOGIC_VECTOR(3 downto 0);
            led6_r        : out STD_LOGIC;
            led6_g        : out STD_LOGIC;
            led6_b        : out STD_LOGIC;
            gpio_cmd_in   : in  STD_LOGIC_VECTOR(31 downto 0);
            gpio_stat_out : out STD_LOGIC_VECTOR(31 downto 0);
            hit_map_lo    : out STD_LOGIC_VECTOR(31 downto 0);
            hit_map_hi    : out STD_LOGIC_VECTOR(31 downto 0);
            miss_map_lo   : out STD_LOGIC_VECTOR(31 downto 0);
            miss_map_hi   : out STD_LOGIC_VECTOR(31 downto 0);
            sunk_map_lo   : out STD_LOGIC_VECTOR(31 downto 0);
            sunk_map_hi   : out STD_LOGIC_VECTOR(31 downto 0);
            ship_map_lo   : out STD_LOGIC_VECTOR(31 downto 0);
            ship_map_hi   : out STD_LOGIC_VECTOR(31 downto 0)
        );
    end component;

    -- Sinyal input ke modul utama
    signal clk         : STD_LOGIC := '0';
    signal btn         : STD_LOGIC_VECTOR(3 downto 0) := (others => '0');
    signal sw          : STD_LOGIC_VECTOR(3 downto 0) := (others => '0');
    signal gpio_cmd_in : STD_LOGIC_VECTOR(31 downto 0) := (others => '0');

    -- Sinyal output dari modul utama
    signal led           : STD_LOGIC_VECTOR(3 downto 0);
    signal led6_r        : STD_LOGIC;
    signal led6_g        : STD_LOGIC;
    signal led6_b        : STD_LOGIC;
    signal gpio_stat_out : STD_LOGIC_VECTOR(31 downto 0);
    signal hit_map_lo    : STD_LOGIC_VECTOR(31 downto 0);
    signal hit_map_hi    : STD_LOGIC_VECTOR(31 downto 0);
    signal miss_map_lo   : STD_LOGIC_VECTOR(31 downto 0);
    signal miss_map_hi   : STD_LOGIC_VECTOR(31 downto 0);
    signal sunk_map_lo   : STD_LOGIC_VECTOR(31 downto 0);
    signal sunk_map_hi   : STD_LOGIC_VECTOR(31 downto 0);
    signal ship_map_lo   : STD_LOGIC_VECTOR(31 downto 0);
    signal ship_map_hi   : STD_LOGIC_VECTOR(31 downto 0);

    -- Sinyal bantu buat mempermudah baca gelombang di Waveform
    signal dbg_state_code  : STD_LOGIC_VECTOR(2 downto 0);
    signal dbg_sisa_peluru : UNSIGNED(5 downto 0);
    signal dbg_last_hit    : STD_LOGIC;
    signal dbg_last_miss   : STD_LOGIC;
    signal dbg_sonar_used  : STD_LOGIC;
    signal dbg_sonar_found : STD_LOGIC;
    signal dbg_debug_sw3   : STD_LOGIC;
    signal dbg_ship_map    : STD_LOGIC_VECTOR(63 downto 0);
    signal dbg_hit_map     : STD_LOGIC_VECTOR(63 downto 0);
    signal dbg_miss_map    : STD_LOGIC_VECTOR(63 downto 0);
    signal dbg_sunk_map    : STD_LOGIC_VECTOR(63 downto 0);
    signal dbg_tahap_uji   : integer := 0;

    constant CLK_PERIOD  : time := 10 ns; -- Clock 100 MHz
    constant BTN_HOLD    : time := 25 ms; -- Lama tombol ditahan biar lolos debouncer
    constant BTN_RELEASE : time := 25 ms; -- Lama tombol dilepas biar debouncer balik ke 0

begin

    -- Hubungkan testbench ke battleship_top
    UUT: battleship_top port map (
        clk           => clk,
        btn           => btn,
        sw            => sw,
        led           => led,
        led6_r        => led6_r,
        led6_g        => led6_g,
        led6_b        => led6_b,
        gpio_cmd_in   => gpio_cmd_in,
        gpio_stat_out => gpio_stat_out,
        hit_map_lo    => hit_map_lo,
        hit_map_hi    => hit_map_hi,
        miss_map_lo   => miss_map_lo,
        miss_map_hi   => miss_map_hi,
        sunk_map_lo   => sunk_map_lo,
        sunk_map_hi   => sunk_map_hi,
        ship_map_lo   => ship_map_lo,
        ship_map_hi   => ship_map_hi
    );

    -- Gabungkan lagi peta 64-bit dan pecah status biar gampang dicek
    dbg_state_code  <= gpio_stat_out(2 downto 0);
    dbg_sisa_peluru <= UNSIGNED(gpio_stat_out(8 downto 3));
    dbg_last_hit    <= gpio_stat_out(9);
    dbg_last_miss   <= gpio_stat_out(10);
    dbg_sonar_used  <= gpio_stat_out(11);
    dbg_sonar_found <= gpio_stat_out(12);
    dbg_debug_sw3   <= gpio_stat_out(13);
    dbg_ship_map    <= ship_map_hi & ship_map_lo;
    dbg_hit_map     <= hit_map_hi  & hit_map_lo;
    dbg_miss_map    <= miss_map_hi & miss_map_lo;
    dbg_sunk_map    <= sunk_map_hi & sunk_map_lo;

    -- Bikin detak clock 100 MHz
    clk_process: process
    begin
        clk <= '0';
        wait for CLK_PERIOD / 2;
        clk <= '1';
        wait for CLK_PERIOD / 2;
    end process;

    -- Urutan pengetesan otomatis
    stim_proc: process
        procedure tekan_tombol(idx_btn : integer) is
        begin
            btn(idx_btn) <= '1';
            wait for BTN_HOLD;
            btn(idx_btn) <= '0';
            wait for BTN_RELEASE;
        end procedure;

        procedure tembak_koordinat(coord : integer) is
        begin
            gpio_cmd_in(5 downto 0) <= std_logic_vector(to_unsigned(coord, 6));
            gpio_cmd_in(6)          <= '1';
            wait for 100 us;
            tekan_tombol(0);
            gpio_cmd_in(6)          <= '0';
            wait for 100 us;
        end procedure;

        variable idx_kosong_pertama : integer := -1;
        variable jumlah_hit         : integer := 0;
    begin
        -- 1. Pilih kesulitan SW1:SW0 = "01" (32 peluru), reset pakai BTN3 lalu mulai pakai BTN2
        dbg_tahap_uji <= 1;
        sw <= "0001";
        wait for 100 ns;
        tekan_tombol(3);
        tekan_tombol(2);
        wait for 1 ms;

        report "Tahap 1 selesai | State: " & integer'image(to_integer(unsigned(dbg_state_code))) &
               " | Peluru awal (harus 32): " & integer'image(to_integer(dbg_sisa_peluru)) &
               " | LED sisa kapal (harus 0101): " & integer'image(to_integer(unsigned(led))) severity note;

        -- 2. Cek sakelar mode debug SW3
        dbg_tahap_uji <= 2;
        sw(3) <= '1';
        wait for 100 us;
        report "Tahap 2 (Debug SW3) | bit debug terbaca: " & std_logic'image(dbg_debug_sw3) severity note;
        sw(3) <= '0';
        wait for 100 us;

        -- 3. Cari kotak kosong pertama lalu tembak untuk cek hasil MISS & RGB merah
        dbg_tahap_uji <= 3;
        for i in 0 to 63 loop
            if dbg_ship_map(i) = '0' then
                idx_kosong_pertama := i;
                exit;
            end if;
        end loop;

        if idx_kosong_pertama /= -1 then
            tembak_koordinat(idx_kosong_pertama);
            report "Tahap 3 (MISS) | Target: " & integer'image(idx_kosong_pertama) &
                   " | last_miss: " & std_logic'image(dbg_last_miss) &
                   " | Sisa peluru: " & integer'image(to_integer(dbg_sisa_peluru)) &
                   " | RGB: " & std_logic'image(led6_r) & std_logic'image(led6_g) & std_logic'image(led6_b) severity note;
        end if;

        -- 4. Cek sonar 1x di pojok kanan bawah papan (koordinat H8 / indeks 63)
        dbg_tahap_uji <= 4;
        gpio_cmd_in(5 downto 0) <= std_logic_vector(to_unsigned(63, 6));
        gpio_cmd_in(6)          <= '1';
        wait for 100 us;
        tekan_tombol(1); -- BTN1 buat sonar
        gpio_cmd_in(6)          <= '0';
        report "Tahap 4 (Sonar H8) | sonar_used: " & std_logic'image(dbg_sonar_used) &
               " | sonar_found: " & std_logic'image(dbg_sonar_found) severity note;

        -- 5. Tembak semua titik kapal sampai karam dan masuk kondisi VICTORY
        dbg_tahap_uji <= 5;
        for i in 0 to 63 loop
            if dbg_ship_map(i) = '1' then
                tembak_koordinat(i);
                jumlah_hit := jumlah_hit + 1;
                exit when dbg_state_code = "011";
            end if;
        end loop;

        report "Tahap 5 (Victory) | Total kena: " & integer'image(jumlah_hit) &
               " | State: " & integer'image(to_integer(unsigned(dbg_state_code))) &
               " | LED sisa kapal (harus 0000): " & integer'image(to_integer(unsigned(led))) severity note;

        -- 6. Restart pakai BTN3, pilih kesulitan "11" (18 peluru), lalu mulai lagi pakai BTN2
        dbg_tahap_uji <= 6;
        sw <= "0011";
        tekan_tombol(3);
        tekan_tombol(2);
        wait for 1 ms;
        report "Tahap 6 (Restart & Main lagi) | State: " & integer'image(to_integer(unsigned(dbg_state_code))) &
               " | Peluru awal (harus 18): " & integer'image(to_integer(dbg_sisa_peluru)) severity note;

        -- 7. Habiskan semua peluru (18 tembakan) di kotak kosong buat cek kondisi GAME OVER
        dbg_tahap_uji <= 7;
        for i in 0 to 63 loop
            if dbg_ship_map(i) = '0' then
                tembak_koordinat(i);
                exit when dbg_state_code = "100" or dbg_sisa_peluru = 0;
            end if;
        end loop;

        report "Tahap 7 (Game Over) | Sisa peluru: " & integer'image(to_integer(dbg_sisa_peluru)) &
               " | State: " & integer'image(to_integer(unsigned(dbg_state_code))) &
               " | RGB: " & std_logic'image(led6_r) & std_logic'image(led6_g) & std_logic'image(led6_b) severity note;

        dbg_tahap_uji <= 8;
        assert false report "Semua tahap pengetesan selesai" severity failure;
        wait;
    end process;

end Behavioral;