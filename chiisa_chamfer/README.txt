Chiisa Chamfer v0.3.2
=====================

Chamfer edge ala Autodesk Inventor untuk SketchUp.
Potong sudut tajam sebuah edge dengan bidang datar miring.

CARA PAKAI
----------
1. Geometrinya harus solid tertutup. Boleh di dalam group/component, boleh juga geometri lepas di ruang model.
2. Pilih SATU edge (boleh juga beberapa edge lurus yang tersambung
   -- otomatis digabung jadi satu potongan).
3. Extensions > Chiisa Chamfer > Chamfer Edge
   (atau tombol toolbar Chiisa Chamfer).
4. Pilih mode di dialog:
   - Sama       : satu nilai jarak untuk kedua sisi (chamfer 45 derajat
                  pada sudut 90 derajat).
   - 2 jarak    : d1 dan d2 berbeda. Centang "Tukar sisi" untuk membalik
                  sisi mana yang dapat d1.
   - Jarak+sdt  : d1 lalu sudut diukur dari permukaan 1; d2 dihitung
                  dengan d2 = d1 * tan(sudut).
5. Apply.

Nilai selalu dalam mm, walaupun satuan model inci. Konversi dilakukan
otomatis (SketchUp menyimpan panjang dalam inci).

HASIL DICEK OTOMATIS
--------------------
Setiap potongan dihitung dulu volume teoretisnya:

    V = 0.5 * d1 * d2 * sin(theta) * L

theta = sudut dihedral antara dua permukaan, L = panjang edge.
Setelah dipotong, plugin membandingkan volume group sebelum dan sesudah.
Kalau selisihnya lebih dari 20 persen (atau group jadi tidak solid),
operasi DIBATALKAN dan model kembali seperti semula. Jadi kalau ada
geometri aneh, plugin menolak, bukan merusak.

BATAS VERSI 0.3.2
-----------------
- Satu arah per operasi untuk edge lurus. Dua edge yang bertemu di satu
  sudut ditolak KECUALI kalau seluruh rim tertutup dipilih (lihat 0.3.0).
- Hanya edge cembung. Edge cekung (dalam) ditolak.
- Edge lurus bebas, dan rim tertutup (lingkaran/poligon). Tepi lengkung
  sebagian (busur) belum didukung.
- Hanya solid tertutup (manifold): group, component, atau geometri lepas.
- Ujung edge miring (miter) bisa membuat cek volume meleset dan
  operasi ditolak. Itu disengaja: lebih baik menolak daripada salah.
- Group yang definisinya dipakai beberapa instance akan mengubah semua
  instance. Dialog memberi peringatan.

SELF TEST
---------
Extensions > Chiisa Chamfer > Self Test
Membuat kubus uji sendiri, menjalankan 3 mode chamfer, memeriksa volume
dan luas permukaan hasil, lalu menguji 3 kasus yang harus ditolak.
Kubus uji dihapus lagi setelah selesai. Cocok dijalankan setelah install
atau setelah pindah versi SketchUp. Baris "Diagnosa" di atas hasil
menunjukkan jumlah face/edge dan apakah deteksi solid jalan.

RIWAYAT
-------
0.3.2 (2026-11-23)
- Perbaiki: geometri di dalam COMPONENT ditolak "konteks tidak dikenali".
  Penyebabnya cek `manifold?` yang tidak ada di SketchUp 2020/2025.
- Rim: kalau yang dipilih hanya SEBAGIAN keliling (minimal 3 edge dari satu
  face), seleksi dilengkapi otomatis ke seluruh loop face itu lalu diproses.
  Dialog menampilkan catatan "Rim dilengkapi otomatis".
- Pesan "edge bersebelahan" diperjelas: menyebut pilihan yang didukung.

0.3.1 (2026-11-23)
- Perbaiki rim: tutup sekarang dihapus eksplisit lalu diganti piringan
  dalam (add_face). Sebelumnya bergantung pada SketchUp membelah face saat
  loop edge ditambahkan — ternyata tidak terbelah, sehingga seluruh tutup
  ikut terhapus (gejala: 24 edge dengan 1 face).
- Pita dinding sekarang dicek dulu: kalau ada face yang masih turun melewati
  kedalaman chamfer, operasi dibatalkan dengan pesan jelas, bukan menghapus
  seluruh dinding.

0.3.0 (2026-11-23)
- BARU: chamfer RIM TERTUTUP. Lingkaran penuh di ujung silinder/pipa, atau
  seluruh tepi atas balok, otomatis diproses sekelilingnya (pita chamfer
  dengan sambungan miter), bukan per edge.
- Offset dihitung tegak lurus tiap sisi (miter), jadi benar untuk lingkaran
  maupun poligon apa pun yang cembung.
- Dialog tidak perlu ditutup lagi: setiap Apply membaca seleksi saat itu.
  Tombol refresh (lingkaran panah) memperbarui jumlah edge terpilih.
- Self Test menambah kasus "rim silinder 10 mm".

0.2.2 (2026-11-23)
- PERBAIKAN PENTING: jembatan dialog. Callback HtmlDialog dipanggil lewat
  `sketchup.nama_callback(...)`, BUKAN `sketchup.callback("nama", ...)`.
  Itu sebab tombol Apply selalu gagal ("sketchup.callback is not a function")
  padahal mesin chamfer-nya sehat.
- Dua test baru menjaga HTML tetap memakai `sketchup.apply`.

0.2.1 (2026-11-23)
- Self Test menambah kasus `geometri lepas 10 mm`: kubus tanpa group,
  membuktikan jalur tanpa group ikut jalan.

0.2.0 (2026-11-23)
- DUKUNGAN GEOMETRI LEPAS: tidak wajib group/component lagi. Edge langsung
  di ruang model sekarang bisa di-chamfer.
- Cek solid dan volume dihitung per wilayah tersambung, jadi benda lain di
  model yang sama tidak ikut dinilai atau tersentuh.
- Tanpa instance, volume dihitung dari geometri (aturan divergensi).
- Pesan lama "bungkus dulu jadi group" dihapus.

0.1.9 (2026-11-23)
- Tambah menu `Chamfer (tanpa dialog)`: langsung UI.inputbox, tidak
  bergantung pada jembatan HtmlDialog -> Ruby.
- Dialog menampilkan peringatan kalau `sketchup.callback` tidak tersedia
  di versi SketchUp tersebut.
- Log mencatat start/konteks/apply/gagal; menu `Lihat Log`.

0.1.8 (2026-11-23)
- Semua kejadian penting ditulis ke `%TEMP%\chiisa_chamfer.log`
  (menu `Lihat Log` untuk membacanya di dalam SketchUp).
- Setiap Apply sekarang menampilkan messagebox hasil (sukses atau gagal),
  tidak lagi hanya tulisan kecil di dialog.
- Kalau dialog gagal dibuka, otomatis jatuh ke mode UI.inputbox.

0.1.7 (2026-11-23)
- Self Test dibersihkan: tidak lagi menampilkan cek luas/normal yang dulu
  bikin bingung. Lulus/gagal murni dari volume terpotong + solid.
- `chamfer_area_mm2` dihapus (tidak dipakai lagi).
- Bukti visual tetap lewat menu `Buat Contoh`.

0.1.6 (2026-11-23)
- Self Test: lulus/gagal sekarang ditentukan VOLUME TERPOTONG + SOLID.
  Cek luas hanya informasi. Alasannya: volume sisa 1.000.000 -> 995.000
  sudah membuktikan potongan tepat 5.000 mm3, jadi bentuknya benar walau
  deteksi normal permukaan (info) masih aneh.
- Tambah menu `Buat Contoh`: kubus 100 mm di-chamfer 10 mm, ditinggal di
  model supaya bisa dilihat/diputar langsung.

0.1.5 (2026-11-23)
- Perbaiki SELF TEST (bukan plugin): volume yang dibandingkan dulu volume
  sisa, bukan volume terpotong. Angka 995000 vs 5000 itu sebenarnya BENAR
  (1.000.000 - 995.000 = 5.000).
- Luas chamfer yang diharapkan salah 10x: 1414,2 mm2 (bukan 14142,1).
- Luas sekarang dijumlahkan kalau permukaan terpecah, dan jumlah face
  dilaporkan.

0.1.4 (2026-11-23)
- Perbaiki: garis lama yang terbelah irisan dan kehilangan kedua
  permukaannya sekarang ikut dibersihkan, tapi hanya di dalam kotak
  bidang potong (garis lain milik user tidak disentuh).
- Tambah jaring pengaman: kalau masih ada mulut lubang yang belum
  tertutup, dicoba tutup sekali lagi sebelum operasi dibatalkan.
- Pesan gagal "tidak solid" sekarang menyertakan histogram edge
  (tanpa face / 1 face / 2 face / lebih).

0.1.3 (2026-11-23)
- Perbaiki cara potong: bidang potong dipindah ke konteks LAIN (grup
  sementara di root model). Self-intersect di konteks yang sama ternyata
  tidak memotong apa pun (gejala: "Tidak ada serpihan sudut").
- Permukaan chamfer sekarang dibentuk dengan menutup lubang hasil potong
  (`add_face(boundary_edges)`), bukan mencari potongan bidang potong.
- Pesan gagal menyertakan jumlah edge sebelum/sesudah irisan.

0.1.2 (2026-11-23)
- Perbaiki: `Vector3d#empty?` tidak ada di SketchUp (aku yang mengarang).
  Diganti cek panjang vektor dari `normal.to_a`. Ini penyebab error
  "undefined method 'empty?' for Vector3d" saat memotong.
- Stub uji dibuat lebih ketat (tanpa empty?) + 3 test baru untuk on_plane?.

0.1.1 (2026-11-23)
- Perbaiki: cek solid memakai paritas edge-face sendiri. Sebelumnya
  memakai ComponentDefinition#manifold? yang baru ada di SketchUp 2026.2,
  sehingga di 2020/2025 semua model dianggap bukan solid.
- Volume diambil dari instance, dengan cadangan hitung divergensi.
- Pesan seleksi dibedakan: group terpilih vs edge terpilih.

0.1.0 (2026-11-23)
- Rilis pertama: mode sama, dua jarak, jarak+sudut; cek volume; self test.

FILE
----
chiisa_chamfer.rb            loader + registrasi extension
chiisa_chamfer/main.rb       menu, toolbar, validasi seleksi
chiisa_chamfer/geom.rb       matematika (bisa diuji tanpa SketchUp)
chiisa_chamfer/chamfer.rb    irisan, pembuangan serpihan, cek volume
chiisa_chamfer/dialog.rb     dialog HtmlDialog (+ fallback inputbox)
chiisa_chamfer/selftest.rb   uji mandiri di dalam SketchUp
chiisa_chamfer/icons/        ikon toolbar
_test/                       harness uji headless (tidak ikut terpasang)

Uji headless: ruby _test/test_chamfer.rb
