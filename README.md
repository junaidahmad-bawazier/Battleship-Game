# Battleship-Game (Zybo Z7-10)

Final Project Perancangan Sistem Digital (PSD) — Game Battleship berbasis FPGA Digilent Zybo Z7-10.

## Struktur Folder
- `constraints/` : Konfigurasi pin fisik papan Zybo Z7-10 (`battleship.xdc`)
- `sim/` : File testbench simulasi VHDL (`tb_battleship_top.vhd`)
- `src/bd/` : Desain blok Zynq-7000 dan AXI GPIO (`design_1.bd`)
- `src/rtl/` : Kode hardware VHDL (`battleship_top`, `battleship_fsm`, `lfsr_map_gen`, `grid_evaluator`, `debouncer`)
- `src/app/` : Kode program C untuk Zynq PS (`main.c`)
