library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity battleship_fsm is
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
end battleship_fsm;

architecture Behavioral of battleship_fsm is
    type tipe_state is (MENU, ACAK_PETA, MAIN, MENANG, KALAH);
    signal state_sekarang : tipe_state := MENU;

    signal peluru : integer range 0 to 40 := 40;

    signal acak_reg  : STD_LOGIC := '0';
    signal rst_p_reg : STD_LOGIC := '0';
    signal fire_reg  : STD_LOGIC := '0';
    signal sonar_reg : STD_LOGIC := '0';

    constant SETENGAH_KEDIP : integer := 25000000;
    signal timer_kedip  : integer range 0 to SETENGAH_KEDIP := 0;
    signal status_kedip : STD_LOGIC := '0';

    signal tunggu_eval_1 : STD_LOGIC := '0';
    signal tunggu_eval_2 : STD_LOGIC := '0';

    signal warna_hasil   : STD_LOGIC_VECTOR(1 downto 0) := "00";
begin

    process(clk)
        variable jatah_awal : integer range 0 to 40;
    begin
        if rising_edge(clk) then
            acak_reg  <= '0';
            rst_p_reg <= '0';
            fire_reg  <= '0';
            sonar_reg <= '0';

            case sw_kesulitan is
                when "00"   => jatah_awal := 40;
                when "01"   => jatah_awal := 32;
                when "10"   => jatah_awal := 25;
                when others => jatah_awal := 18;
            end case;

            if timer_kedip < SETENGAH_KEDIP - 1 then
                timer_kedip <= timer_kedip + 1;
            else
                timer_kedip  <= 0;
                status_kedip <= not status_kedip;
            end if;

            if rst = '1' then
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
                        if btn2_pulse = '1' then
                            peluru         <= jatah_awal;
                            rst_p_reg      <= '1';
                            acak_reg       <= '1';
                            tunggu_eval_1  <= '0';
                            tunggu_eval_2  <= '0';
                            state_sekarang <= ACAK_PETA;
                        end if;

                    when ACAK_PETA =>
                        if map_selesai = '1' then
                            state_sekarang <= MAIN;
                        end if;

                    when MAIN =>
                        if semua_karam = '1' then
                            state_sekarang <= MENANG;

                        elsif peluru = 0 and tunggu_eval_1 = '0' and tunggu_eval_2 = '0' then
                            state_sekarang <= KALAH;

                        elsif btn0_pulse = '1' and target_siap = '1' then
                            fire_reg <= '1';
                            peluru   <= peluru - 1;

                        elsif btn1_pulse = '1' and target_siap = '1' then
                            sonar_reg <= '1';
                        end if;

                    when MENANG =>
                        null;

                    when KALAH =>
                        null;
                end case;

                tunggu_eval_1 <= fire_reg;
                tunggu_eval_2 <= tunggu_eval_1;

                if tunggu_eval_2 = '1' then
                    if last_hit = '1' then
                        warna_hasil <= "01";
                    elsif last_miss = '1' then
                        warna_hasil <= "10";
                    end if;
                end if;
            end if;
        end if;
    end process;
    process(state_sekarang, target_siap, warna_hasil, status_kedip)
    begin
        rgb_r <= '0';
        rgb_g <= '0';
        rgb_b <= '0';

        case state_sekarang is
            when MENU =>
                rgb_r <= '0';
                rgb_g <= '0';
                rgb_b <= '0';

            when ACAK_PETA =>
                rgb_b <= '1';

            when MAIN =>
                if target_siap = '1' then
                    rgb_b <= '1';
                elsif warna_hasil = "01" then
                    rgb_g <= '1';
                elsif warna_hasil = "10" then
                    rgb_r <= '1';
                else
                    rgb_b <= '1';
                end if;

            when MENANG =>
                rgb_g <= status_kedip;

            when KALAH =>
                rgb_r <= status_kedip;
        end case;
    end process;
    mulai_acak  <= acak_reg;
    reset_papan <= rst_p_reg;
    fire_cmd    <= fire_reg;
    sonar_cmd   <= sonar_reg;
    sisa_peluru <= std_logic_vector(to_unsigned(peluru, 6));

    with state_sekarang select
        state_code <= "000" when MENU,
                      "001" when ACAK_PETA,
                      "010" when MAIN,
                      "011" when MENANG,
                      "100" when KALAH,
                      "000" when others;

    led_hijau <= "0000" when state_sekarang = MENU else ("0" & sisa_kapal);

end Behavioral;
