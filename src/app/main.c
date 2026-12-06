#include <stdio.h>
#include <stdint.h>
#include <ctype.h>
#include "xparameters.h"
#include "xil_io.h"
#include "xil_printf.h"
#include "xuartps_hw.h"
#include "sleep.h"

/* Alamat dasar AXI GPIO dan UART PS sesuai xparameters.h */
#define GPIO0_ADDR XPAR_XGPIO_0_BASEADDR
#define GPIO1_ADDR XPAR_XGPIO_1_BASEADDR
#define GPIO2_ADDR XPAR_XGPIO_2_BASEADDR
#define GPIO3_ADDR XPAR_XGPIO_3_BASEADDR
#define GPIO4_ADDR XPAR_XGPIO_4_BASEADDR
#define UART_ADDR  STDIN_BASEADDRESS

/* Offset channel 1 dan channel 2 */
#define CH1 0x0
#define CH2 0x8

/* Variabel status game yang dibaca dari hardware */
uint8_t state_code  = 0;
uint8_t sisa_peluru = 0;
uint8_t last_hit    = 0;
uint8_t last_miss   = 0;
uint8_t sonar_used  = 0;
uint8_t sonar_found = 0;
uint8_t debug_sw3   = 0;

/* Peta 64-bit (8x8 kotak) */
uint64_t hit_map  = 0;
uint64_t miss_map = 0;
uint64_t sunk_map = 0;
uint64_t ship_map = 0;

/* Kirim koordinat target (0..63) dan status siap (bit 6) ke VHDL */
void kirim_target(uint8_t idx, uint8_t siap) {
    uint32_t data = ((uint32_t)(siap & 0x01) << 6) | (uint32_t)(idx & 0x3F);
    Xil_Out32(GPIO0_ADDR + CH1, data);
}

/* Ambil data status dan semua peta dari AXI GPIO */
void baca_hardware(void) {
    uint32_t stat = Xil_In32(GPIO0_ADDR + CH2);

    state_code  = (uint8_t)(stat & 0x07);
    sisa_peluru = (uint8_t)((stat >> 3) & 0x3F);
    last_hit    = (uint8_t)((stat >> 9) & 0x01);
    last_miss   = (uint8_t)((stat >> 10) & 0x01);
    sonar_used  = (uint8_t)((stat >> 11) & 0x01);
    sonar_found = (uint8_t)((stat >> 12) & 0x01);
    debug_sw3   = (uint8_t)((stat >> 13) & 0x01);

    uint32_t hit_lo  = Xil_In32(GPIO1_ADDR + CH1);
    uint32_t hit_hi  = Xil_In32(GPIO1_ADDR + CH2);
    uint32_t miss_lo = Xil_In32(GPIO2_ADDR + CH1);
    uint32_t miss_hi = Xil_In32(GPIO2_ADDR + CH2);
    uint32_t sunk_lo = Xil_In32(GPIO3_ADDR + CH1);
    uint32_t sunk_hi = Xil_In32(GPIO3_ADDR + CH2);
    uint32_t ship_lo = Xil_In32(GPIO4_ADDR + CH1);
    uint32_t ship_hi = Xil_In32(GPIO4_ADDR + CH2);

    hit_map  = ((uint64_t)hit_hi  << 32) | hit_lo;
    miss_map = ((uint64_t)miss_hi << 32) | miss_lo;
    sunk_map = ((uint64_t)sunk_hi << 32) | sunk_lo;
    ship_map = ((uint64_t)ship_hi << 32) | ship_lo;
}

/* Ubah koordinat seperti A1..H8 menjadi angka 0..63 */
int ubah_koordinat(char *teks, uint8_t *hasil_idx) {
    if (teks[0] == '\0' || teks[1] == '\0' || teks[2] != '\0') {
        return 0;
    }

    char baris = (char)toupper((unsigned char)teks[0]);
    char kolom = teks[1];

    if (baris >= 'A' && baris <= 'H' && kolom >= '1' && kolom <= '8') {
        uint8_t r = (uint8_t)(baris - 'A');
        uint8_t c = (uint8_t)(kolom - '1');
        *hasil_idx = (uint8_t)(r * 8 + c);
        return 1;
    }
    return 0;
}

/* Tampilkan papan 8x8 ke terminal serial sesuai skenario dokumen */
void tampilkan_papan(int target_terkunci, char *pesan_info) {
    int ungkap_kapal = (state_code == 2 && debug_sw3 == 1) || (state_code == 4);

    xil_printf("\r\n========================================\r\n");
    xil_printf("        HARDWARE BATTLESHIP ENGINE      \r\n");
    xil_printf("========================================\r\n");

    if (state_code == 0) {
        xil_printf("Status : KONDISI AWAL (MENU)\r\n");
        xil_printf("Atur SW1:SW0 -> 00=40 | 01=32 | 10=25 | 11=18 peluru\r\n");
        xil_printf("Tekan BTN2 (OK / Start Game) untuk mulai.\r\n");
    } else if (state_code == 1) {
        xil_printf("Status : MENGACAK ARMADA KAPAL (LFSR)...\r\n");
    } else if (state_code == 2) {
        if (debug_sw3) {
            xil_printf("Status : MODE DEBUG (BTN0/BTN1 Terkunci | SW3=OFF untuk lanjut)\r\n");
        } else {
            xil_printf("Status : BERMAIN (BTN0=Tembak | BTN1=Sonar 1x | BTN3=Restart)\r\n");
        }
    } else if (state_code == 3) {
        xil_printf("Status : VICTORY! Seluruh kapal musuh tenggelam!\r\n");
        xil_printf("Tekan BTN3 (Restart Game) untuk main lagi.\r\n");
    } else if (state_code == 4) {
        xil_printf("Status : GAME OVER! Peluru habis.\r\n");
        xil_printf("Tekan BTN3 (Restart Game) untuk main lagi.\r\n");
    }

    if (state_code != 0) {
        xil_printf("Peluru : %d | Sonar : %s | Debug (SW3) : %s\r\n",
                   sisa_peluru,
                   sonar_used ? "Sudah dipakai" : "Tersedia (1x)",
                   (state_code == 2 && debug_sw3) ? "ON" : "OFF");
    }

    if (pesan_info != NULL && pesan_info[0] != '\0') {
        xil_printf("Info   : %s\r\n", pesan_info);
    }

    if (target_terkunci >= 0 && state_code == 2) {
        if (debug_sw3) {
            xil_printf("Target Terkunci: [ %c%d ] -> Matikan SW3 (OFF) untuk tembak/sonar\r\n",
                       'A' + (target_terkunci / 8),
                       1 + (target_terkunci % 8));
        } else {
            xil_printf("Target Terkunci: [ %c%d ] -> Silakan tekan BTN0 / BTN1\r\n",
                       'A' + (target_terkunci / 8),
                       1 + (target_terkunci % 8));
        }
    }

    xil_printf("\r\n    1  2  3  4  5  6  7  8\r\n");
    for (int r = 0; r < 8; r++) {
        xil_printf(" %c ", 'A' + r);
        for (int c = 0; c < 8; c++) {
            int idx = r * 8 + c;
            uint64_t bit = (1ULL << idx);
            char simbol = '.';

            if (sunk_map & bit) {
                simbol = 'X';
            } else if (hit_map & bit) {
                simbol = 'H';
            } else if (miss_map & bit) {
                simbol = 'O';
            } else if (ungkap_kapal && (ship_map & bit)) {
                simbol = 'S';
            }

            if (idx == target_terkunci && state_code == 2) {
                xil_printf("[%c]", simbol);
            } else {
                xil_printf(" %c ", simbol);
            }
        }
        xil_printf("\r\n");
    }

    xil_printf("Ket: . tertutup | O miss | H hit | X sunk | S kapal\r\n");
    if (state_code == 2) {
        xil_printf("Ketik koordinat (A1-H8) lalu Enter: ");
    }
}

int main(void) {
    char input[16];
    int len_input = 0;
    int esc_seq   = 0;
    char prev_eol = '\0';
    uint8_t idx_target = 0;
    int terkunci = -1;

    uint8_t state_lama  = 255;
    uint8_t peluru_lama = 255;
    uint8_t sonar_lama  = 255;
    uint8_t debug_lama  = 255;
    char pesan[64] = "";

    /* Pastikan target_siap mati saat awal jalan */
    kirim_target(0, 0);
    usleep(10000);

    baca_hardware();
    state_lama  = state_code;
    peluru_lama = sisa_peluru;
    sonar_lama  = sonar_used;
    debug_lama  = debug_sw3;
    tampilkan_papan(terkunci, pesan);

    while (1) {
        baca_hardware();

        /* 1. Cek apakah tombol fisik di board baru saja ditekan */
        if (state_code != state_lama) {
            len_input = 0;
            esc_seq   = 0;
            input[0]  = '\0';
            terkunci  = -1;
            kirim_target(0, 0);

            if (state_code == 0) {
                snprintf(pesan, sizeof(pesan), "Sistem di-reset ke kondisi awal.");
            } else if (state_code == 2) {
                snprintf(pesan, sizeof(pesan), "Permainan dimulai! Pilih koordinat A1-H8.");
            } else if (state_code == 3) {
                snprintf(pesan, sizeof(pesan), "VICTORY! Semua 5 kapal tenggelam.");
            } else if (state_code == 4) {
                snprintf(pesan, sizeof(pesan), "GAME OVER! Posisi sisa kapal terungkap.");
            } else {
                pesan[0] = '\0';
            }

            state_lama  = state_code;
            peluru_lama = sisa_peluru;
            sonar_lama  = sonar_used;
            debug_lama  = debug_sw3;
            tampilkan_papan(terkunci, pesan);
        }
        else if (state_code == 2 && sisa_peluru != peluru_lama) {
            /* BTN0 ditekan: tembakan dieksekusi */
            terkunci = -1;
            kirim_target(idx_target, 0);

            if (last_hit) {
                snprintf(pesan, sizeof(pesan), "TEMBAKAN HIT! Mengenai badan kapal.");
            } else if (last_miss) {
                snprintf(pesan, sizeof(pesan), "TEMBAKAN MISS! Meleset ke laut.");
            }

            peluru_lama = sisa_peluru;
            debug_lama  = debug_sw3;
            tampilkan_papan(terkunci, pesan);
        }
        else if (state_code == 2 && sonar_used && !sonar_lama) {
            /* BTN1 ditekan: sonar 2x2 dipindai (target tetap terkunci untuk ditembak) */
            if (sonar_found) {
                snprintf(pesan, sizeof(pesan), "SONAR 2x2: TERDETEKSI ada kapal di area ini!");
            } else {
                snprintf(pesan, sizeof(pesan), "SONAR 2x2: Area kosong, tidak ada kapal.");
            }

            sonar_lama = sonar_used;
            debug_lama = debug_sw3;
            tampilkan_papan(terkunci, pesan);
        }
        else if (state_code == 2 && len_input == 0 && debug_sw3 != debug_lama) {
            /* Pembaruan SW3 hanya aktif saat BERMAIN (MAIN) dan tidak sedang mengetik */
            snprintf(pesan, sizeof(pesan), "Mode Debug (SW3) %s.", debug_sw3 ? "AKTIF" : "NONAKTIF");
            debug_lama = debug_sw3;
            tampilkan_papan(terkunci, pesan);
        }

        /* 2. Cek apakah ada karakter diketik dari keyboard terminal (non-blocking) */
        while (XUartPs_IsReceiveData(UART_ADDR)) {
            char ch = (char)XUartPs_ReadReg(UART_ADDR, XUARTPS_FIFO_OFFSET);

            /* Hanya proses ketikan saat sedang dalam status BERMAIN (state_code == 2) */
            if (state_code == 2) {
                /* Abaikan urutan tombol khusus (panah / Delete: ESC [ ...) */
                if (ch == 27) {
                    esc_seq = 1;
                    continue;
                }
                if (esc_seq > 0) {
                    if (esc_seq == 1 && (ch == '[' || ch == 'O')) {
                        esc_seq = 2;
                    } else if (esc_seq == 2 && ch >= '0' && ch <= '9') {
                        /* Tetap tunggu huruf penutup sequence seperti '~' */
                    } else {
                        esc_seq = 0;
                    }
                    continue;
                }

                if (ch == '\r' || ch == '\n') {
                    /* Abaikan pasangan CRLF kedua (\n tepat setelah \r) */
                    if (ch == '\n' && prev_eol == '\r') {
                        prev_eol = '\0';
                        continue;
                    }
                    prev_eol = ch;

                    /* Jika Enter ditekan saat input kosong setelah dihapus semua, tampilkan ulang prompt */
                    if (len_input == 0) {
                        xil_printf("\r\nKetik koordinat (A1-H8) lalu Enter: ");
                        continue;
                    }

                    xil_printf("\r\n");
                    input[len_input] = '\0';

                    if (ubah_koordinat(input, &idx_target)) {
                        uint64_t bit_cek = (1ULL << idx_target);
                        if ((hit_map | miss_map | sunk_map) & bit_cek) {
                            xil_printf("Koordinat %c%d sudah pernah ditembak! Pilih titik lain: ",
                                       'A' + (idx_target / 8), 1 + (idx_target % 8));
                        } else {
                            terkunci = (int)idx_target;
                            kirim_target(idx_target, 1);
                            if (debug_sw3) {
                                snprintf(pesan, sizeof(pesan), "Target %c%d terkunci. Matikan SW3 untuk tembak.",
                                         'A' + (idx_target / 8), 1 + (idx_target % 8));
                            } else {
                                snprintf(pesan, sizeof(pesan), "Target %c%d terkunci. Tekan BTN0 atau BTN1.",
                                         'A' + (idx_target / 8), 1 + (idx_target % 8));
                            }
                            tampilkan_papan(terkunci, pesan);
                        }
                    } else {
                        xil_printf("Koordinat tidak valid! Masukkan A1 sampai H8: ");
                    }

                    len_input = 0;
                    input[0]  = '\0';
                }
                else if (ch == '\b' || ch == 127) {
                    prev_eol = '\0';
                    if (len_input > 0) {
                        len_input--;
                        input[len_input] = '\0';
                    }
                }
                else if (ch > 32 && ch <= 126 && len_input < (int)(sizeof(input) - 1)) {
                    prev_eol = '\0';
                    /* Saat mulai mengetik koordinat baru, kunci sementara BTN0/BTN1 */
                    if (len_input == 0 && terkunci >= 0) {
                        terkunci = -1;
                        kirim_target(0, 0);
                    }
                    input[len_input++] = ch;
                    input[len_input]   = '\0';
                }
            }
        }

        usleep(10000); /* Jeda 10 ms agar polling ringan */
    }

    return 0;
}