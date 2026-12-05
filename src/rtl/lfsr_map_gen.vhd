library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

-- Modul Pengacak Peta 5 Kapal Otomatis pakai LFSR 16-bit
-- Ukuran kapal: Kapal 0 = 4 sel, Kapal 1 & 2 = 3 sel, Kapal 3 & 4 = 2 sel
entity lfsr_map_gen is
    Port (
        clk        : in  STD_LOGIC;
        rst        : in  STD_LOGIC; -- Reset dari BTN3
        start_gen  : in  STD_LOGIC; -- Mulai acak peta pas BTN2 ditekan
        done_gen   : out STD_LOGIC; -- Tandanya ke-5 kapal sudah selesai dipasang
        ship_map   : out STD_LOGIC_VECTOR(63 downto 0); -- Peta gabungan semua sel yang ada kapalnya
        ship0_mask : out STD_LOGIC_VECTOR(63 downto 0); -- Posisi khusus Kapal 0 (4 sel)
        ship1_mask : out STD_LOGIC_VECTOR(63 downto 0); -- Posisi khusus Kapal 1 (3 sel)
        ship2_mask : out STD_LOGIC_VECTOR(63 downto 0); -- Posisi khusus Kapal 2 (3 sel)
        ship3_mask : out STD_LOGIC_VECTOR(63 downto 0); -- Posisi khusus Kapal 3 (2 sel)
        ship4_mask : out STD_LOGIC_VECTOR(63 downto 0)  -- Posisi khusus Kapal 4 (2 sel)
    );
end lfsr_map_gen;

architecture Behavioral of lfsr_map_gen is
    -- Register geser acak (LFSR) 16-bit yang muter terus setiap clock
    signal lfsr     : STD_LOGIC_VECTOR(15 downto 0) := "1010110011100001";
    signal feedback : STD_LOGIC;

    -- Penanda proses pemasangan kapal (urut dari kapal ke-0 sampai ke-4)
    signal lagi_acak   : STD_LOGIC := '0';
    signal nomor_kapal : integer range 0 to 5 := 0;

    -- Penyimpan peta sementara sebelum dikirim ke output
    signal peta_total : STD_LOGIC_VECTOR(63 downto 0) := (others => '0');
    signal k0_reg     : STD_LOGIC_VECTOR(63 downto 0) := (others => '0');
    signal k1_reg     : STD_LOGIC_VECTOR(63 downto 0) := (others => '0');
    signal k2_reg     : STD_LOGIC_VECTOR(63 downto 0) := (others => '0');
    signal k3_reg     : STD_LOGIC_VECTOR(63 downto 0) := (others => '0');
    signal k4_reg     : STD_LOGIC_VECTOR(63 downto 0) := (others => '0');
    signal selesai    : STD_LOGIC := '0';
begin

    -- Rumus XOR standar buat ngacak bit LFSR
    feedback <= lfsr(15) xor lfsr(13) xor lfsr(12) xor lfsr(10);

    process(clk)
        variable baris     : integer range 0 to 7;
        variable kolom     : integer range 0 to 7;
        variable mendatar  : STD_LOGIC;
        variable panjang   : integer range 2 to 4;
        variable i0, i1, i2, i3 : integer range 0 to 63;
        variable aman      : boolean;
        variable pola_baru : STD_LOGIC_VECTOR(63 downto 0);
    begin
        if rising_edge(clk) then
            -- Geser terus nilai LFSR biar hasilnya benar-benar acak pas tombol ditekan
            lfsr <= lfsr(14 downto 0) & feedback;

            if rst = '1' then
                lagi_acak   <= '0';
                nomor_kapal <= 0;
                selesai     <= '0';
                peta_total  <= (others => '0');
                k0_reg      <= (others => '0');
                k1_reg      <= (others => '0');
                k2_reg      <= (others => '0');
                k3_reg      <= (others => '0');
                k4_reg      <= (others => '0');

            elsif start_gen = '1' then
                -- Bersihkan peta lama dan mulai pasang kapal dari urutan ke-0
                lagi_acak   <= '1';
                nomor_kapal <= 0;
                selesai     <= '0';
                peta_total  <= (others => '0');
                k0_reg      <= (others => '0');
                k1_reg      <= (others => '0');
                k2_reg      <= (others => '0');
                k3_reg      <= (others => '0');
                k4_reg      <= (others => '0');

            elsif lagi_acak = '1' then
                -- Ambil 3 bit untuk baris (0..7), 3 bit untuk kolom (0..7), dan 1 bit arah
                baris    := to_integer(unsigned(lfsr(2 downto 0)));
                kolom    := to_integer(unsigned(lfsr(5 downto 3)));
                mendatar := lfsr(6);

                -- Tentukan panjang kapal sesuai urutannya
                if nomor_kapal = 0 then
                    panjang := 4;
                elsif nomor_kapal = 1 or nomor_kapal = 2 then
                    panjang := 3;
                else
                    panjang := 2;
                end if;

                aman      := false;
                pola_baru := (others => '0');

                -- Cek apakah posisi kapal muat di papan 8x8 dan tidak nabrak kapal lain
                if mendatar = '1' then
                    -- Arah mendatar (ke kanan)
                    if kolom + panjang <= 8 then
                        i0 := baris * 8 + kolom;
                        i1 := baris * 8 + kolom + 1;
                        if panjang = 2 then
                            if peta_total(i0) = '0' and peta_total(i1) = '0' then
                                aman := true;
                                pola_baru(i0) := '1';
                                pola_baru(i1) := '1';
                            end if;
                        elsif panjang = 3 then
                            i2 := baris * 8 + kolom + 2;
                            if peta_total(i0) = '0' and peta_total(i1) = '0' and peta_total(i2) = '0' then
                                aman := true;
                                pola_baru(i0) := '1';
                                pola_baru(i1) := '1';
                                pola_baru(i2) := '1';
                            end if;
                        else -- panjang = 4
                            i2 := baris * 8 + kolom + 2;
                            i3 := baris * 8 + kolom + 3;
                            if peta_total(i0) = '0' and peta_total(i1) = '0' and peta_total(i2) = '0' and peta_total(i3) = '0' then
                                aman := true;
                                pola_baru(i0) := '1';
                                pola_baru(i1) := '1';
                                pola_baru(i2) := '1';
                                pola_baru(i3) := '1';
                            end if;
                        end if;
                    end if;
                else
                    -- Arah tegak (ke bawah)
                    if baris + panjang <= 8 then
                        i0 := baris * 8 + kolom;
                        i1 := (baris + 1) * 8 + kolom;
                        if panjang = 2 then
                            if peta_total(i0) = '0' and peta_total(i1) = '0' then
                                aman := true;
                                pola_baru(i0) := '1';
                                pola_baru(i1) := '1';
                            end if;
                        elsif panjang = 3 then
                            i2 := (baris + 2) * 8 + kolom;
                            if peta_total(i0) = '0' and peta_total(i1) = '0' and peta_total(i2) = '0' then
                                aman := true;
                                pola_baru(i0) := '1';
                                pola_baru(i1) := '1';
                                pola_baru(i2) := '1';
                            end if;
                        else -- panjang = 4
                            i2 := (baris + 2) * 8 + kolom;
                            i3 := (baris + 3) * 8 + kolom;
                            if peta_total(i0) = '0' and peta_total(i1) = '0' and peta_total(i2) = '0' and peta_total(i3) = '0' then
                                aman := true;
                                pola_baru(i0) := '1';
                                pola_baru(i1) := '1';
                                pola_baru(i2) := '1';
                                pola_baru(i3) := '1';
                            end if;
                        end if;
                    end if;
                end if;

                -- Kalau posisinya valid, simpan kapal dan lanjut ke kapal berikutnya
                -- Kalau nabrak/keluar batas, biarkan saja supaya nyoba angka acak baru di clock depan
                if aman = true then
                    peta_total <= peta_total or pola_baru;
                    if nomor_kapal = 0 then
                        k0_reg <= pola_baru;
                    elsif nomor_kapal = 1 then
                        k1_reg <= pola_baru;
                    elsif nomor_kapal = 2 then
                        k2_reg <= pola_baru;
                    elsif nomor_kapal = 3 then
                        k3_reg <= pola_baru;
                    else
                        k4_reg <= pola_baru;
                    end if;

                    if nomor_kapal = 4 then
                        lagi_acak <= '0';
                        selesai   <= '1';
                    else
                        nomor_kapal <= nomor_kapal + 1;
                    end if;
                end if;
            end if;
        end if;
    end process;

    -- Hubungkan sinyal internal ke port output
    done_gen   <= selesai;
    ship_map   <= peta_total;
    ship0_mask <= k0_reg;
    ship1_mask <= k1_reg;
    ship2_mask <= k2_reg;
    ship3_mask <= k3_reg;
    ship4_mask <= k4_reg;

end Behavioral;