library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

-- Modul Pengatur Alur Permainan (Finite State Machine)
entity battleship_fsm is
    Port (
        clk          : in  STD_LOGIC;
        rst          : in  STD_LOGIC; -- Tombol BTN3 untuk restart ke menu awal
        btn0_pulse   : in  STD_LOGIC; -- Tombol BTN0 (tembak saat bermain)
        btn1_pulse   : in  STD_LOGIC; -- Tombol BTN1 (sonar 2x2)
        btn2_pulse   : in  STD_LOGIC; -- Tombol BTN2 (OK / mulai game)
        sw_kesulitan : in  STD_LOGIC_VECTOR(1 downto 0); -- SW1:SW0 pilih jumlah peluru
        target_siap  : in  STD_LOGIC; -- '1' kalau target sudah dikunci dengan Enter
        map_selesai  : in  STD_LOGIC; -- '1' kalau 5 kapal sudah selesai diacak
        semua_karam  : in  STD_LOGIC; -- '1' kalau ke-5 kapal sudah tenggelam semua
        sisa_kapal   : in  STD_LOGIC_VECTOR(2 downto 0); -- Jumlah kapal bertahan (0..5)
        last_hit     : in  STD_LOGIC; -- '1' jika tembakan terakhir kena kapal
        last_miss    : in  STD_LOGIC; -- '1' jika tembakan terakhir meleset

        -- Sinyal perintah ke modul lain
        mulai_acak   : out STD_LOGIC; -- Perintah ke lfsr_map_gen untuk mengacak kapal
        reset_papan  : out STD_LOGIC; -- Perintah ke grid_evaluator untuk bersihkan papan
        fire_cmd     : out STD_LOGIC; -- Perintah tembak sah ke grid_evaluator
        sonar_cmd    : out STD_LOGIC; -- Perintah pindai sonar sah ke grid_evaluator

        -- Status untuk dikirim ke terminal (PS) dan LED board
        sisa_peluru  : out STD_LOGIC_VECTOR(5 downto 0); -- Maksimal 40 peluru
        state_code   : out STD_LOGIC_VECTOR(2 downto 0); -- 0=MENU, 1=ACAK, 2=MAIN, 3=MENANG, 4=KALAH
        led_hijau    : out STD_LOGIC_VECTOR(3 downto 0); -- 4 LED biner sisa kapal (0101..0000)
        rgb_r        : out STD_LOGIC; -- Merah (Miss tertahan / Kalah berkedip)
        rgb_g        : out STD_LOGIC; -- Hijau (Hit tertahan / Menang berkedip)
        rgb_b        : out STD_LOGIC  -- Biru (Game dimulai / Target Terkunci)
    );
end battleship_fsm;

architecture Behavioral of battleship_fsm is
    type tipe_state is (MENU, ACAK_PETA, MAIN, MENANG, KALAH);
    signal state_sekarang : tipe_state := MENU;

    -- Jatah peluru maksimal 40 (sesuai SW1:SW0 = 00)
    signal peluru : integer range 0 to 40 := 40;

    -- Sinyal pulsa perintah internal
    signal acak_reg  : STD_LOGIC := '0';
    signal rst_p_reg : STD_LOGIC := '0';
    signal fire_reg  : STD_LOGIC := '0';
    signal sonar_reg : STD_LOGIC := '0';

    -- Penghitung waktu kedip 0.25 detik untuk Menang & Game Over
    constant SETENGAH_KEDIP : integer := 25000000; -- 0.25 detik nyala, 0.25 detik mati
    signal timer_kedip  : integer range 0 to SETENGAH_KEDIP := 0;
    signal status_kedip : STD_LOGIC := '0';

    -- Pipeline 2-tahap untuk membaca hasil tembakan dari grid_evaluator secara tepat waktu
    signal tunggu_eval_1 : STD_LOGIC := '0';
    signal tunggu_eval_2 : STD_LOGIC := '0';

    -- Penyimpan warna hasil tembakan terakhir ("00"=belum ada, "01"=Hijau/Hit, "10"=Merah/Miss)
    signal warna_hasil   : STD_LOGIC_VECTOR(1 downto 0) := "00";
begin

    process(clk)
        variable jatah_awal : integer range 0 to 40;
    begin
        if rising_edge(clk) then
            -- Default sinyal pulsa kembali ke '0' setiap siklus clock
            acak_reg  <= '0';
            rst_p_reg <= '0';
            fire_reg  <= '0';
            sonar_reg <= '0';

            -- Tentukan jumlah peluru awal berdasarkan sakelar SW1:SW0
            case sw_kesulitan is
                when "00"   => jatah_awal := 40;
                when "01"   => jatah_awal := 32;
                when "10"   => jatah_awal := 25;
                when others => jatah_awal := 18;
            end case;

            -- Detak kedip 0.25 detik untuk lampu Hijau (Victory) & Merah (Game Over)
            if timer_kedip < SETENGAH_KEDIP - 1 then
                timer_kedip <= timer_kedip + 1;
            else
                timer_kedip  <= 0;
                status_kedip <= not status_kedip;
            end if;

            if rst = '1' then
                -- BTN3 ditekan: kembali ke kondisi awal (MENU) kapan saja
                state_sekarang <= MENU;
                peluru         <= jatah_awal;
                rst_p_reg      <= '1';
                tunggu_eval_1  <= '0';
                tunggu_eval_2  <= '0';
                warna_hasil    <= "00";
            else
                case state_sekarang is
                    when MENU =>
                        warna_hasil <= "00";
                        -- Tunggu pemain menekan BTN2 (OK / Start Game)
                        if btn2_pulse = '1' then
                            peluru         <= jatah_awal;
                            rst_p_reg      <= '1';
                            acak_reg       <= '1';
                            tunggu_eval_1  <= '0';
                            tunggu_eval_2  <= '0';
                            state_sekarang <= ACAK_PETA;
                        end if;

                    when ACAK_PETA =>
                        -- Tunggu modul LFSR selesai meletakkan 5 kapal
                        if map_selesai = '1' then
                            state_sekarang <= MAIN;
                        end if;

                    when MAIN =>
                        -- Cek menang terlebih dahulu kalau seluruh kapal sudah karam
                        if semua_karam = '1' then
                            state_sekarang <= MENANG;

                        -- Cek kalah kalau peluru sudah habis (0) dan evaluasi tembakan selesai
                        elsif peluru = 0 and tunggu_eval_1 = '0' and tunggu_eval_2 = '0' then
                            state_sekarang <= KALAH;

                        -- Eksekusi tembakan saat BTN0 ditekan dan koordinat sudah dikunci di terminal
                        elsif btn0_pulse = '1' and target_siap = '1' then
                            fire_reg <= '1';
                            peluru   <= peluru - 1;

                        -- Eksekusi pemindaian Sonar 2x2 saat BTN1 ditekan dan koordinat sudah dikunci
                        elsif btn1_pulse = '1' and target_siap = '1' then
                            sonar_reg <= '1';
                        end if;

                    when MENANG =>
                        -- Menunggu tombol BTN3 (Restart) untuk kembali ke MENU
                        null;

                    when KALAH =>
                        -- Menunggu tombol BTN3 (Restart) untuk kembali ke MENU
                        null;
                end case;

                -- Geser pipeline 2 siklus agar hasil last_hit / last_miss terbaca akurat setelah fire_reg
                tunggu_eval_1 <= fire_reg;
                tunggu_eval_2 <= tunggu_eval_1;

                if tunggu_eval_2 = '1' then
                    if last_hit = '1' then
                        warna_hasil <= "01"; -- Simpan status Hijau (Hit)
                    elsif last_miss = '1' then
                        warna_hasil <= "10"; -- Simpan status Merah (Miss)
                    end if;
                end if;
            end if;
        end if;
    end process;

    -- Pengaturan output LED RGB LD6 berdasarkan state, kunci target, dan hasil tembakan
    process(state_sekarang, target_siap, warna_hasil, status_kedip)
    begin
        rgb_r <= '0';
        rgb_g <= '0';
        rgb_b <= '0';

        case state_sekarang is
            when MENU =>
                -- LED mati di menu awal sebelum tombol Start (BTN2) ditekan
                rgb_r <= '0';
                rgb_g <= '0';
                rgb_b <= '0';

            when ACAK_PETA =>
                -- Langsung menyala Biru begitu tombol Start ditekan sebagai penanda game dimulai
                rgb_b <= '1';

            when MAIN =>
                if target_siap = '1' then
                    -- Target baru dikunci (Enter): menyala Biru
                    rgb_b <= '1';
                elsif warna_hasil = "01" then
                    -- Tertahan Hijau setelah tembakan Hit sampai pemain mengunci koordinat baru
                    rgb_g <= '1';
                elsif warna_hasil = "10" then
                    -- Tertahan Merah setelah tembakan Miss sampai pemain mengunci koordinat baru
                    rgb_r <= '1';
                else
                    -- Awal permainan setelah BTN2 ditekan sebelum tembakan pertama: tetap Biru
                    rgb_b <= '1';
                end if;

            when MENANG =>
                rgb_g <= status_kedip; -- Hijau berkedip tiap 0,25 detik saat Victory

            when KALAH =>
                rgb_r <= status_kedip; -- Merah berkedip tiap 0,25 detik saat Game Over
        end case;
    end process;

    -- Kirim sinyal kontrol dan jumlah peluru ke output
    mulai_acak  <= acak_reg;
    reset_papan <= rst_p_reg;
    fire_cmd    <= fire_reg;
    sonar_cmd   <= sonar_reg;
    sisa_peluru <= std_logic_vector(to_unsigned(peluru, 6));

    -- Kode angka state untuk dibaca program C di terminal
    with state_sekarang select
        state_code <= "000" when MENU,
                      "001" when ACAK_PETA,
                      "010" when MAIN,
                      "011" when MENANG,
                      "100" when KALAH,
                      "000" when others;

    -- 4 LED hijau (LD0..LD3) menampilkan jumlah sisa kapal dalam biner 4-bit (0101..0000)
    led_hijau <= "0000" when state_sekarang = MENU else ("0" & sisa_kapal);

end Behavioral;