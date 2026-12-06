library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

-- modul evaluasi papan permainan (Hit, Miss, Sunk, dan Sonar 2x2)
entity grid_evaluator is
    Port (
        clk          : in  STD_LOGIC;
        rst          : in  STD_LOGIC; -- reset permainan dari BTN3 atau mulai game baru
        fire_pulse   : in  STD_LOGIC; -- sinyal tembak dari BTN0
        sonar_pulse  : in  STD_LOGIC; -- sinyal pindai sonar dari BTN1
        target_idx   : in  STD_LOGIC_VECTOR(5 downto 0); -- indeks kotak target (0 sampai 63)

        -- peta kapal 
        ship_map     : in  STD_LOGIC_VECTOR(63 downto 0);
        ship0_mask   : in  STD_LOGIC_VECTOR(63 downto 0);
        ship1_mask   : in  STD_LOGIC_VECTOR(63 downto 0);
        ship2_mask   : in  STD_LOGIC_VECTOR(63 downto 0);
        ship3_mask   : in  STD_LOGIC_VECTOR(63 downto 0);
        ship4_mask   : in  STD_LOGIC_VECTOR(63 downto 0);

        -- output status papan untuk dikirim ke terminal dan FSM
        hit_map      : out STD_LOGIC_VECTOR(63 downto 0); -- Peta kotak yang kena tembak ('H')
        miss_map     : out STD_LOGIC_VECTOR(63 downto 0); -- Peta kotak yang meleset ('O')
        sunk_map     : out STD_LOGIC_VECTOR(63 downto 0); -- Peta kapal yang sudah tenggelam penuh ('X')
        last_hit     : out STD_LOGIC; -- '1' jika tembakan terakhir kena kapal
        last_miss    : out STD_LOGIC; -- '1' jika tembakan terakhir meleset
        all_sunk     : out STD_LOGIC; -- '1' jika ke-5 kapal sudah tenggelam semua
        sisa_kapal   : out STD_LOGIC_VECTOR(2 downto 0); -- Jumlah kapal yang belum tenggelam (0..5)
        sonar_used   : out STD_LOGIC; -- '1' jika jatah sonar 1x sudah dipakai
        sonar_found  : out STD_LOGIC  -- '1' jika sonar mendeteksi kapal di area 2x2
    );
end grid_evaluator;

architecture Behavioral of grid_evaluator is
    signal hit_reg        : STD_LOGIC_VECTOR(63 downto 0) := (others => '0');
    signal miss_reg       : STD_LOGIC_VECTOR(63 downto 0) := (others => '0');

    signal k0_tenggelam   : STD_LOGIC;
    signal k1_tenggelam   : STD_LOGIC;
    signal k2_tenggelam   : STD_LOGIC;
    signal k3_tenggelam   : STD_LOGIC;
    signal k4_tenggelam   : STD_LOGIC;

    -- sinyal bantuan untuk menampung masker masing-masing kapal yang tenggelam
    signal sunk0          : STD_LOGIC_VECTOR(63 downto 0);
    signal sunk1          : STD_LOGIC_VECTOR(63 downto 0);
    signal sunk2          : STD_LOGIC_VECTOR(63 downto 0);
    signal sunk3          : STD_LOGIC_VECTOR(63 downto 0);
    signal sunk4          : STD_LOGIC_VECTOR(63 downto 0);

    signal last_hit_reg   : STD_LOGIC := '0';
    signal last_miss_reg  : STD_LOGIC := '0';
    signal sonar_used_reg : STD_LOGIC := '0';
    signal sonar_res_reg  : STD_LOGIC := '0';
begin

    -- cek secara paralel apakah tiap kapal udah tenggelam penuh
    k0_tenggelam <= '1' when ((ship0_mask and hit_reg) = ship0_mask) and (ship0_mask /= x"0000000000000000") else '0';
    k1_tenggelam <= '1' when ((ship1_mask and hit_reg) = ship1_mask) and (ship1_mask /= x"0000000000000000") else '0';
    k2_tenggelam <= '1' when ((ship2_mask and hit_reg) = ship2_mask) and (ship2_mask /= x"0000000000000000") else '0';
    k3_tenggelam <= '1' when ((ship3_mask and hit_reg) = ship3_mask) and (ship3_mask /= x"0000000000000000") else '0';
    k4_tenggelam <= '1' when ((ship4_mask and hit_reg) = ship4_mask) and (ship4_mask /= x"0000000000000000") else '0';

    -- isi masker masing-masing kapal kalau sudah tenggelam
    sunk0 <= ship0_mask when k0_tenggelam = '1' else (others => '0');
    sunk1 <= ship1_mask when k1_tenggelam = '1' else (others => '0');
    sunk2 <= ship2_mask when k2_tenggelam = '1' else (others => '0');
    sunk3 <= ship3_mask when k3_tenggelam = '1' else (others => '0');
    sunk4 <= ship4_mask when k4_tenggelam = '1' else (others => '0');

    -- gabungin semua masker kapal yang tenggelam untuk ditampilkan jadi simbol X
    sunk_map <= sunk0 or sunk1 or sunk2 or sunk3 or sunk4;

    -- pemain menang kalau 5 kapal udah tenggelam semua
    all_sunk <= k0_tenggelam and k1_tenggelam and k2_tenggelam and k3_tenggelam and k4_tenggelam;

    -- menghitung berapa banyak kapal yang masih bertahan atau belum tenggelam
    process(k0_tenggelam, k1_tenggelam, k2_tenggelam, k3_tenggelam, k4_tenggelam)
        variable hitung : integer range 0 to 5;
    begin
        hitung := 0;
        if k0_tenggelam = '0' then
            hitung := hitung + 1;
        end if;
        if k1_tenggelam = '0' then
            hitung := hitung + 1;
        end if;
        if k2_tenggelam = '0' then
            hitung := hitung + 1;
        end if;
        if k3_tenggelam = '0' then
            hitung := hitung + 1;
        end if;
        if k4_tenggelam = '0' then
            hitung := hitung + 1;
        end if;
        sisa_kapal <= std_logic_vector(to_unsigned(hitung, 3));
    end process;

    process(clk)
        variable idx            : integer range 0 to 63;
        variable baris          : integer range 0 to 7;
        variable kolom          : integer range 0 to 7;
        variable c0, c1, c2, c3 : STD_LOGIC;
    begin
        if rising_edge(clk) then
            if rst = '1' then
                hit_reg        <= (others => '0');
                miss_reg       <= (others => '0');
                last_hit_reg   <= '0';
                last_miss_reg  <= '0';
                sonar_used_reg <= '0';
                sonar_res_reg  <= '0';
            else
                -- penembakan saat BTN0 ditekan 
                if fire_pulse = '1' then
                    idx := to_integer(unsigned(target_idx));
                    if hit_reg(idx) = '0' and miss_reg(idx) = '0' then
                        if ship_map(idx) = '1' then
                            hit_reg(idx)  <= '1';
                            last_hit_reg  <= '1';
                            last_miss_reg <= '0';
                        else
                            miss_reg(idx) <= '1';
                            last_hit_reg  <= '0';
                            last_miss_reg <= '1';
                        end if;
                    end if;
                end if;

                -- pemindaian sonar 2x2 saat BTN1 ditekan (maksimal 1 kali di tiap game)
                if sonar_pulse = '1' and sonar_used_reg = '0' then
                    idx   := to_integer(unsigned(target_idx));
                    baris := idx / 8;
                    kolom := idx mod 8;

                    -- mengambil 4 kotak area 2x2 secara paralel (kotak yang di luar tepi papan itu dianggap 0)
                    c0 := ship_map(baris * 8 + kolom);

                    if kolom < 7 then
                        c1 := ship_map(baris * 8 + kolom + 1);
                    else
                        c1 := '0';
                    end if;

                    if baris < 7 then
                        c2 := ship_map((baris + 1) * 8 + kolom);
                    else
                        c2 := '0';
                    end if;

                    if baris < 7 and kolom < 7 then
                        c3 := ship_map((baris + 1) * 8 + kolom + 1);
                    else
                        c3 := '0';
                    end if;

                    sonar_res_reg  <= c0 or c1 or c2 or c3;
                    sonar_used_reg <= '1';
                end if;
            end if;
        end if;
    end process;

    -- menyambung register internal ke port output
    hit_map     <= hit_reg;
    miss_map    <= miss_reg;
    last_hit    <= last_hit_reg;
    last_miss   <= last_miss_reg;
    sonar_used  <= sonar_used_reg;
    sonar_found <= sonar_res_reg;

end Behavioral;
