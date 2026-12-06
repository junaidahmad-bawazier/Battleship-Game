library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

-- Modul Top-Level Penghubung Seluruh Komponen Battleship
-- Menyambungkan Debouncer, Pengacak Peta LFSR, Evaluator Papan, dan FSM ke pin fisik & AXI GPIO
entity battleship_top is
    Port (
        clk           : in  STD_LOGIC; -- Clock utama 100 MHz
        btn           : in  STD_LOGIC_VECTOR(3 downto 0); -- BTN0=Tembak, BTN1=Sonar, BTN2=OK/Start, BTN3=Restart
        sw            : in  STD_LOGIC_VECTOR(3 downto 0); -- SW1:SW0=Kesulitan peluru, SW3=Mode debug
        led           : out STD_LOGIC_VECTOR(3 downto 0); -- 4 LED biner jumlah sisa kapal (0101..0000)
        led6_r        : out STD_LOGIC; -- LED RGB Merah
        led6_g        : out STD_LOGIC; -- LED RGB Hijau
        led6_b        : out STD_LOGIC; -- LED RGB Biru

        -- Jalur komunikasi dari Processing System (Program C Vitis) ke PL
        gpio_cmd_in   : in  STD_LOGIC_VECTOR(31 downto 0);

        -- Jalur laporan status & peta dari PL ke Processing System (Program C Vitis)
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
end battleship_top;

architecture Behavioral of battleship_top is

    component debouncer is
        Port (
            clk       : in  STD_LOGIC;
            btn_in    : in  STD_LOGIC;
            btn_pulse : out STD_LOGIC
        );
    end component;

    component lfsr_map_gen is
        Port (
            clk        : in  STD_LOGIC;
            rst        : in  STD_LOGIC;
            start_gen  : in  STD_LOGIC;
            done_gen   : out STD_LOGIC;
            ship_map   : out STD_LOGIC_VECTOR(63 downto 0);
            ship0_mask : out STD_LOGIC_VECTOR(63 downto 0);
            ship1_mask : out STD_LOGIC_VECTOR(63 downto 0);
            ship2_mask : out STD_LOGIC_VECTOR(63 downto 0);
            ship3_mask : out STD_LOGIC_VECTOR(63 downto 0);
            ship4_mask : out STD_LOGIC_VECTOR(63 downto 0)
        );
    end component;

    component grid_evaluator is
        Port (
            clk          : in  STD_LOGIC;
            rst          : in  STD_LOGIC;
            fire_pulse   : in  STD_LOGIC;
            sonar_pulse  : in  STD_LOGIC;
            target_idx   : in  STD_LOGIC_VECTOR(5 downto 0);
            ship_map     : in  STD_LOGIC_VECTOR(63 downto 0);
            ship0_mask   : in  STD_LOGIC_VECTOR(63 downto 0);
            ship1_mask   : in  STD_LOGIC_VECTOR(63 downto 0);
            ship2_mask   : in  STD_LOGIC_VECTOR(63 downto 0);
            ship3_mask   : in  STD_LOGIC_VECTOR(63 downto 0);
            ship4_mask   : in  STD_LOGIC_VECTOR(63 downto 0);
            hit_map      : out STD_LOGIC_VECTOR(63 downto 0);
            miss_map     : out STD_LOGIC_VECTOR(63 downto 0);
            sunk_map     : out STD_LOGIC_VECTOR(63 downto 0);
            last_hit     : out STD_LOGIC;
            last_miss    : out STD_LOGIC;
            all_sunk     : out STD_LOGIC;
            sisa_kapal   : out STD_LOGIC_VECTOR(2 downto 0);
            sonar_used   : out STD_LOGIC;
            sonar_found  : out STD_LOGIC
        );
    end component;

    component battleship_fsm is
        Port (
            clk          : in  STD_LOGIC;
            rst          : in  STD_LOGIC;
            btn0_pulse   : in  STD_LOGIC;
            btn1_pulse   : in  STD_LOGIC;
            btn2_pulse   : in  STD_LOGIC;
            sw_kesulitan : in  STD_LOGIC_VECTOR(1 downto 0);
            target_siap  : in  STD_LOGIC;
            map_selesai  : in  STD_LOGIC;
            semua_karam  : in  STD_LOGIC;
            sisa_kapal   : in  STD_LOGIC_VECTOR(2 downto 0);
            last_hit     : in  STD_LOGIC;
            last_miss    : in  STD_LOGIC;
            mulai_acak   : out STD_LOGIC;
            reset_papan  : out STD_LOGIC;
            fire_cmd     : out STD_LOGIC;
            sonar_cmd    : out STD_LOGIC;
            sisa_peluru  : out STD_LOGIC_VECTOR(5 downto 0);
            state_code   : out STD_LOGIC_VECTOR(2 downto 0);
            led_hijau    : out STD_LOGIC_VECTOR(3 downto 0);
            rgb_r        : out STD_LOGIC;
            rgb_g        : out STD_LOGIC;
            rgb_b        : out STD_LOGIC
        );
    end component;

    -- Sinyal pulsa bersih dari masing-masing tombol fisik
    signal p_btn0      : STD_LOGIC;
    signal p_btn1      : STD_LOGIC;
    signal p_btn2      : STD_LOGIC;
    signal p_btn3      : STD_LOGIC;
    signal p_btn0_aman : STD_LOGIC;
    signal p_btn1_aman : STD_LOGIC;

    -- Sinyal penghubung antar modul
    signal s_mulai_acak  : STD_LOGIC;
    signal s_map_selesai : STD_LOGIC;
    signal s_reset_papan : STD_LOGIC;
    signal s_fire_cmd    : STD_LOGIC;
    signal s_sonar_cmd   : STD_LOGIC;
    signal s_last_hit    : STD_LOGIC;
    signal s_last_miss   : STD_LOGIC;
    signal s_all_sunk    : STD_LOGIC;
    signal s_sisa_kapal  : STD_LOGIC_VECTOR(2 downto 0);
    signal s_sonar_used  : STD_LOGIC;
    signal s_sonar_found : STD_LOGIC;
    signal s_sisa_peluru : STD_LOGIC_VECTOR(5 downto 0);
    signal s_state_code  : STD_LOGIC_VECTOR(2 downto 0);

    -- Sinyal peta 64-bit internal
    signal s_ship_map    : STD_LOGIC_VECTOR(63 downto 0);
    signal s_ship0_mask  : STD_LOGIC_VECTOR(63 downto 0);
    signal s_ship1_mask  : STD_LOGIC_VECTOR(63 downto 0);
    signal s_ship2_mask  : STD_LOGIC_VECTOR(63 downto 0);
    signal s_ship3_mask  : STD_LOGIC_VECTOR(63 downto 0);
    signal s_ship4_mask  : STD_LOGIC_VECTOR(63 downto 0);
    signal s_hit_map     : STD_LOGIC_VECTOR(63 downto 0);
    signal s_miss_map    : STD_LOGIC_VECTOR(63 downto 0);
    signal s_sunk_map    : STD_LOGIC_VECTOR(63 downto 0);

    -- Pecahan sinyal dari gpio_cmd_in
    signal target_idx_c  : STD_LOGIC_VECTOR(5 downto 0);
    signal target_siap_c : STD_LOGIC;

begin

    -- Ambil koordinat target (bit 5..0) dan penanda kunci target (bit 6) dari PS
    target_idx_c  <= gpio_cmd_in(5 downto 0);
    target_siap_c <= gpio_cmd_in(6);

    -- Pasang 4 buah debouncer untuk BTN0 sampai BTN3
    DB0: debouncer port map (clk => clk, btn_in => btn(0), btn_pulse => p_btn0);
    DB1: debouncer port map (clk => clk, btn_in => btn(1), btn_pulse => p_btn1);
    DB2: debouncer port map (clk => clk, btn_in => btn(2), btn_pulse => p_btn2);
    DB3: debouncer port map (clk => clk, btn_in => btn(3), btn_pulse => p_btn3);

    -- Kunci pulsa tembak (BTN0) dan sonar (BTN1) saat Mode Debug SW3 = '1'
    p_btn0_aman <= p_btn0 and (not sw(3));
    p_btn1_aman <= p_btn1 and (not sw(3));

    -- Pasang modul pengacak peta kapal otomatis
    MAP_GEN: lfsr_map_gen port map (
        clk        => clk,
        rst        => p_btn3,
        start_gen  => s_mulai_acak,
        done_gen   => s_map_selesai,
        ship_map   => s_ship_map,
        ship0_mask => s_ship0_mask,
        ship1_mask => s_ship1_mask,
        ship2_mask => s_ship2_mask,
        ship3_mask => s_ship3_mask,
        ship4_mask => s_ship4_mask
    );

    -- Pasang modul evaluator tembakan dan sonar 2x2
    EVAL_GRID: grid_evaluator port map (
        clk         => clk,
        rst         => s_reset_papan,
        fire_pulse  => s_fire_cmd,
        sonar_pulse => s_sonar_cmd,
        target_idx  => target_idx_c,
        ship_map    => s_ship_map,
        ship0_mask  => s_ship0_mask,
        ship1_mask  => s_ship1_mask,
        ship2_mask  => s_ship2_mask,
        ship3_mask  => s_ship3_mask,
        ship4_mask  => s_ship4_mask,
        hit_map     => s_hit_map,
        miss_map    => s_miss_map,
        sunk_map    => s_sunk_map,
        last_hit    => s_last_hit,
        last_miss   => s_last_miss,
        all_sunk    => s_all_sunk,
        sisa_kapal  => s_sisa_kapal,
        sonar_used  => s_sonar_used,
        sonar_found => s_sonar_found
    );

    -- Pasang modul pengatur alur permainan (FSM)
    -- BTN0 (Tembak) dan BTN1 (Sonar) diblokir saat Mode Debug SW3 = '1'
    GAME_FSM: battleship_fsm port map (
        clk          => clk,
        rst          => p_btn3,
        btn0_pulse   => p_btn0_aman,
        btn1_pulse   => p_btn1_aman,
        btn2_pulse   => p_btn2,
        sw_kesulitan => sw(1 downto 0),
        target_siap  => target_siap_c,
        map_selesai  => s_map_selesai,
        semua_karam  => s_all_sunk,
        sisa_kapal   => s_sisa_kapal,
        last_hit     => s_last_hit,
        last_miss    => s_last_miss,
        mulai_acak   => s_mulai_acak,
        reset_papan  => s_reset_papan,
        fire_cmd     => s_fire_cmd,
        sonar_cmd    => s_sonar_cmd,
        sisa_peluru  => s_sisa_peluru,
        state_code   => s_state_code,
        led_hijau    => led,
        rgb_r        => led6_r,
        rgb_g        => led6_g,
        rgb_b        => led6_b
    );

    -- Kemas semua status penting ke dalam 1 jalur 32-bit untuk dibaca program C
    -- Bit 2..0   : state_code (0=MENU, 1=ACAK, 2=MAIN, 3=MENANG, 4=KALAH)
    -- Bit 8..3   : sisa_peluru (0..40)
    -- Bit 9      : last_hit
    -- Bit 10     : last_miss
    -- Bit 11     : sonar_used
    -- Bit 12     : sonar_found
    -- Bit 13     : sw(3) (mode debug intip posisi kapal, hanya aktif saat state MAIN = "010")
    -- Bit 17..14 : tombol mentah btn(3..0)
    gpio_stat_out(2 downto 0)   <= s_state_code;
    gpio_stat_out(8 downto 3)   <= s_sisa_peluru;
    gpio_stat_out(9)            <= s_last_hit;
    gpio_stat_out(10)           <= s_last_miss;
    gpio_stat_out(11)           <= s_sonar_used;
    gpio_stat_out(12)           <= s_sonar_found;
    gpio_stat_out(13)           <= sw(3) when s_state_code = "010" else '0';
    gpio_stat_out(17 downto 14) <= btn;
    gpio_stat_out(31 downto 18) <= (others => '0');

    -- Pecah masing-masing peta 64-bit menjadi dua bagian 32-bit (bawah & atas)
    hit_map_lo  <= s_hit_map(31 downto 0);
    hit_map_hi  <= s_hit_map(63 downto 32);
    miss_map_lo <= s_miss_map(31 downto 0);
    miss_map_hi <= s_miss_map(63 downto 32);
    sunk_map_lo <= s_sunk_map(31 downto 0);
    sunk_map_hi <= s_sunk_map(63 downto 32);
    ship_map_lo <= s_ship_map(31 downto 0);
    ship_map_hi <= s_ship_map(63 downto 32);

end Behavioral;