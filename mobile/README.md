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

| File | Isi | Status |
|---|---|---|
| `pages/login_page.dart` | Masuk, tombol akun contoh | Selesai |
| `pages/dashboard_page.dart` | Pengelola/admin: status TPS, notifikasi terbaru, denah, kartu node, laporan terbaru. Warga: kondisi bau, denah, kartu node, laporan saya. Diperbarui tiap 60 detik, tarik ke bawah untuk memuat ulang | Selesai |
| `pages/node_page.dart` | Tingkat bau, tren, suhu, kelembapan, grafik 1/6/24 jam, nilai 9 sensor | Dasar |
| `pages/laporan_page.dart` | Daftar laporan, saring status (pengelola) | Dasar |
| `pages/notifikasi_page.dart` | Riwayat notifikasi 24 jam | Selesai |
| `pages/profil_page.dart` | Data akun, tema terang/gelap, keluar | Dasar |

### Belum dibuat

- Formulir kirim laporan untuk warga (tombol **Laporkan bau** masih menampilkan pesan "belum dibuat").
- Ubah status laporan oleh pengelola.
- Halaman daftar akun warga.
- Ganti password dan ubah email.
- Grafik per sensor MQ dan grafik suhu/kelembapan di detail node.

Fitur admin (kelola node, akun, R0) dan rekap kuesioner SUS cukup di web.

## Struktur

```
lib/
├── main.dart            titik awal: tema, pilih halaman masuk atau menu utama
├── app_state.dart       pengguna yang login, pilihan tema, penanganan sesi habis
├── data/
│   ├── api.dart         interface SmartTpsApi + variabel `api` (ganti di sini saat pindah ke backend)
│   ├── mock_api.dart    data contoh, logika sama dengan web/frontend/js/mock-api.js
│   └── models.dart      NodeStatus, TpsStatus, Reading, Report, AppNotification, ApiException
├── theme/
│   ├── app_colors.dart  warna dari web/frontend/css/style.css (terang & gelap)
│   └── app_theme.dart   ThemeData dan huruf IBM Plex
├── util/format.dart     format jam, angka, "x mnt lalu"
├── widgets/             deck (pita gelap), denah 2D, grafik tingkat bau, pill, skeleton, error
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
