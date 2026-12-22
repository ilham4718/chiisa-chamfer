# Chiisa Chamfer

Chamfer edge ala Inventor: potong sudut tajam dengan bidang datar miring, plus rim tertutup untuk tepi berlubang.

| Item | Isi |
| --- | --- |
| Versi | 0.3.2 |
| SketchUp | 2020 |
| Paket | `dist/chiisa_chamfer_v0.3.2.rbz` |

## Fungsi

- Mode Sama: satu jarak untuk kedua sisi (45 derajat pada sudut 90).
- Mode 2 jarak: d1 dan d2 berbeda, ada opsi Tukar sisi.
- Mode Jarak+sudut: d2 = d1 x tan(sudut).
- Beberapa edge lurus tersambung otomatis digabung jadi satu potongan.
- Rim tertutup untuk chamfer pada tepi lubang, tanpa boolean.
- Dialog bisa diulang tanpa menutup SketchUp.

## Cara pakai

1. Geometri harus solid tertutup (boleh di dalam group/component).
2. Pilih satu atau beberapa edge lurus tersambung.
3. Extensions > Chiisa Chamfer > Chamfer Edge.
4. Pilih mode, isi nilai, lalu Apply.

## Instalasi

1. Tutup SketchUp.
2. Extension Manager > Install Extension -> pilih `dist/chiisa_chamfer_v0.3.2.rbz`.
3. Atau salin manual: `chiisa_chamfer.rb` dan folder `chiisa_chamfer/` ke `%APPDATA%\SketchUp\SketchUp 20XX\SketchUp\Plugins\`.

## Struktur

```text
chiisa_chamfer.rb           # loader extension
chiisa_chamfer/          # modul plugin + ikon
_test/                     # uji headless (tanpa SketchUp)
dist/                      # riwayat rbz
```

## Catatan

- Ada self-test bawaan dan log diagnosa di dialog.
- Wajib solid tertutup - geometri terbuka ditolak dengan pesan.

## Lisensi

MIT, lihat [LICENSE](LICENSE). Bebas dipakai, diubah, dan dibagikan asal atribusi dipertahankan.

Plugin ini tidak resmi dan tidak berafiliasi dengan Trimble Inc. atau SketchUp. Merek dan data katalog yang disebut adalah milik pemiliknya masing-masing.
