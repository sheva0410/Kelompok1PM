# SMART-TPS — Aplikasi Mobile

Aplikasi Flutter untuk SMART-TPS. Tampilan dan alurnya mengikuti frontend web (`web/frontend`): warna, huruf, denah, dan kartu node sama.

Saat ini semua data masih **data contoh** dari `lib/data/mock_api.dart`, belum terhubung ke backend.

## Menjalankan

Syarat: Flutter SDK dan Android SDK (cek dengan `flutter doctor`).

```bash
cd mobile
flutter pub get
flutter run            # HP Android tersambung USB (USB debugging aktif) atau emulator
```

Membuat APK untuk dibagikan:

```bash
flutter build apk --release
```

Hasilnya ada di `build/app/outputs/flutter-apk/app-release.apk`.

Aplikasi iOS hanya bisa di-build dari Mac dengan Xcode.

Akun contoh:

| Username | Password | Peran |
|---|---|---|
| `pengelola` | `pengelola123` | Pengelola TPS |
| `admin` | `admin123` | Administrator |
| `warga` | `warga123` | Warga |

## Halaman

Fitur dan menu sama dengan web/frontend per peran:

| Peran | Menu bawah |
|---|---|
| Warga | Beranda · Laporkan bau · Kuesioner |
| Pengelola | Beranda · Laporan (jumlah laporan baru) · Notifikasi · Kuesioner |
| Admin | Beranda · Laporan · Notifikasi · Kelola node · Kuesioner |

Profil dibuka dari lingkaran inisial di pojok kanan atas, seperti nama pengguna di navbar web.

| File | Isi (padanan di web) |
|---|---|
| `pages/login_page.dart` | Masuk, tombol akun contoh, tautan Daftar (`index.html`) |
| `pages/register_page.dart` | Daftar akun warga (`register.html`) |
| `pages/dashboard_page.dart` | Status TPS / kondisi bau, denah, kartu node, laporan terbaru, pemberitahuan (warga), panduan pengguna baru (`dashboard.html`) |
| `pages/node_page.dart` | Pindah node, tingkat bau, tren, grafik tingkat bau / 9 sensor / suhu / kelembapan, rentang 1/6/24 jam atau tanggal (maks. 7 hari), histori. Warga: Laporkan bau. Pengelola/admin: Ekspor CSV. Admin: Hapus histori (`node.html`) |
| `pages/lapor_page.dart` | Formulir laporan warga dengan foto, kotak "Laporan terkirim", daftar Laporan saya (`lapor.html`) |
| `pages/laporan_page.dart` | Laporan warga: saring status, 5 per halaman, sensor saat itu, foto, tombol Proses / Selesai / Buka lagi (`laporan.html`) |
| `pages/notifikasi_page.dart` | Ringkasan, saring jenis / 24 jam–7 hari / node, kanal dan status kirim, 10 per halaman (`notifikasi.html`) |
| `pages/admin_page.dart` | Geser posisi node di denah, daftarkan node, data contoh (skenario, reset, simulasi server mati), node dan R0, akun (`admin.html`) |
| `pages/sus_page.dart` | Isi kuesioner SUS. Admin: tab Rekap hasil (rata-rata, per partisipan, per pernyataan, Ekspor CSV, hapus jawaban) (`sus.html`) |
| `pages/profil_page.dart` | Ganti password, email, tema, putar ulang panduan, keluar (`profil.html`) |
| `pages/akun_pages.dart` | Halaman ganti password dan ubah email |

Ekspor CSV memakai menu bagikan HP (simpan ke Files/Drive, kirim lewat WhatsApp, dan seterusnya), padanan tombol unduh di web.

Yang tidak dibawa dari web: denah 3D (aplikasi memakai denah 2D) dan pita "koneksi internet terputus" (aplikasi menampilkan kotak error dengan tombol Coba lagi).

Catatan data contoh: node, akun baru, laporan, R0, dan jawaban SUS hanya tersimpan di HP itu sendiri. Foto laporan disimpan sebagai path file di HP; setelah tersambung ke backend, foto diunggah ke server.

## Struktur

```
lib/
├── main.dart            titik awal: tema, pilih halaman masuk atau menu utama
├── app_state.dart       pengguna yang login, pilihan tema, penanganan sesi habis
├── data/
│   ├── api.dart         interface SmartTpsApi + variabel `api` (ganti di sini saat pindah ke backend)
│   ├── mock_api.dart    data contoh, logika sama dengan web/frontend/js/mock-api.js
│   └── models.dart      NodeStatus, TpsStatus, Reading, Report, AppNotification, ApiException, data SUS
├── theme/
│   ├── app_colors.dart  warna dari web/frontend/css/style.css (terang & gelap)
│   └── app_theme.dart   ThemeData dan huruf IBM Plex
├── util/
│   ├── format.dart      format jam, tanggal, angka, "x mnt lalu"
│   └── series.dart      ringkas data panjang (24 jam, 7 hari) supaya grafik ringan
├── widgets/             deck (pita gelap), denah 2D (bisa digeser untuk admin), grafik, pill, pager, panduan, tombol profil
├── util/share.dart      bagikan berkas CSV
└── pages/               satu file per halaman
```

Flutter 3.50 memindahkan widget Material ke package `material_ui`, jadi file memakai `import 'package:material_ui/material_ui.dart';`, bukan `package:flutter/material.dart`.

## Menghubungkan ke backend

Halaman hanya memanggil fungsi di `SmartTpsApi` (`lib/data/api.dart`). Saat endpoint backend siap:

1. Tambah package `http`: `flutter pub add http`.
2. Buat `lib/data/http_api.dart` berisi class `HttpApi implements SmartTpsApi`. Setiap fungsi memanggil endpoint yang tertulis di komentarnya, dengan header `Authorization: Token <token>`.
3. Sesuaikan nama field di `fromJson` (`models.dart`). Contoh: backend memakai `node_id`, `pos_x`, `waktu`, `tingkat_dirasakan`, `description`.
4. Ganti `final SmartTpsApi api = MockApi();` menjadi `HttpApi(...)`.

Syarat dari backend: bisa diakses dari internet (bukan `localhost`), memakai HTTPS, dan login memakai token.

## Uji

```bash
flutter analyze
flutter test
```

`test/widget_test.dart` menguji logika data contoh (login, daftar, laporan, password, SUS, rentang 7 hari, node, R0, akun, CSV, skenario, simulasi server mati). `test/pages_smoke_test.dart` membuka setiap halaman di layar 360×740 untuk menangkap teks yang terpotong. Pesan "google_fonts was unable to load font" saat tes itu wajar: tes berjalan tanpa internet.

## Ikon, splash screen, dan huruf

- Ikon dan splash dibuat dari `assets/icon/` (denah TPS dengan 4 node, N4 menyala, latar `#0A1424` seperti pita gelap web). Setelah gambar diganti, jalankan:
  ```
  dart run flutter_launcher_icons
  dart run flutter_native_splash:create
  ```
- Huruf IBM Plex Sans dan Plex Mono (400–700) ada di `assets/fonts/` dengan lisensi `OFL.txt`. `google_fonts` memakai berkas ini lebih dulu, jadi aplikasi tidak perlu internet untuk huruf. Berat huruf lain yang belum dibawa tetap diunduh saat dibutuhkan.
