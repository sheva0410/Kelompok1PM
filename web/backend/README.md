# Backend SMART-TPS

*Backend* SMART-TPS menerima data dari empat *node* lewat MQTT, menentukan tingkat bau tiap *node* dengan K-Means, menyimpan hasilnya ke *database*, dan menyediakan REST API untuk *dashboard web* dan aplikasi *mobile*. Notifikasi ke pengelola dikirim lewat n8n.

> **Status:** rancangan. Kode *backend* baru belum ada di folder ini. Dokumen ini adalah hasil issue #10 dan menjadi acuan issue BE berikutnya. Kode lama (SMART-TPS satu *node*) dipakai sebagai titik awal.

## Arsitektur

![Alur data backend](../../dokumentasi/backend/Diagram_Alur_Backend_1_Umum.png)

| Diagram | Isi |
| --- | --- |
| [Diagram 1](../../dokumentasi/backend/Diagram_Alur_Backend_1_Umum.png) | Alur data dari *node* sampai *dashboard* |
| [Diagram 2](../../dokumentasi/backend/Diagram_Alur_Backend_2_Listener.png) | Langkah *listener* untuk tiap pesan MQTT |
| [Diagram 3](../../dokumentasi/backend/Diagram_Alur_Backend_3_Node_Offline.png) | Deteksi *node offline* |

Daftar perbedaan dengan kode lama ada di [Daftar_Perubahan_Backend_SMART-TPS.txt](../../dokumentasi/backend/Daftar_Perubahan_Backend_SMART-TPS.txt).

## Teknologi

| Bagian | Teknologi |
| --- | --- |
| *Framework* | Django 5, Django REST Framework (*token authentication*) |
| *Database* | PostgreSQL 15 |
| MQTT *client* | paho-mqtt 2.2, dijalankan sebagai *management command* `run_listener` |
| MQTT *broker* | Mosquitto (Docker Compose), TLS port 8883 |
| Model AI | K-Means k=3 dan *scaler* dari tim AI (V2), scikit-learn 1.9.1 (sama dengan versi pelatihan), dimuat dengan joblib |
| *Deployment* | Docker Compose di VPS Azure for Students: `mosquitto`, `db`, `web` (gunicorn), `listener`, `nginx`, `n8n` |
| Notifikasi | *Webhook* ke n8n |

## Data sensor

Tiap *node* mengirim **11 data sensor** per pembacaan. Kesebelas data ini disimpan. Model K-Means dari tim AI (#17, V2) memakai kesebelasnya.

| Data | Jumlah | Satuan |
| --- | --- | --- |
| Sensor MQ-2, MQ-3, MQ-4, MQ-5, MQ-6, MQ-8, MQ-9, MQ-135, MQ-136 | 9 | *resistance ratio* (Rs/R0) |
| Suhu (DHT22) | 1 | °C |
| Kelembapan (DHT22) | 1 | %RH |

*Resistance ratio* (Rs/R0) adalah hambatan sensor saat ini dibagi hambatan sensor yang sama pada kondisi acuan (R0). Nilai sekitar 1 berarti udara mendekati kondisi acuan. Makin kecil nilainya, makin banyak gas. Firmware menghitung rasio ini. R0 tiap sensor disimpan di tabel `R0_CONFIG`.

## MQTT

| Topik | Arah | QoS | Isi |
| --- | --- | --- | --- |
| `smarttps/{node}/data` | *node* ke *broker* | 1 | 11 data sensor (JSON) |
| `smarttps/{node}/status` | *broker* ke *listener* (LWT) | 1 | `offline` saat *node* terputus |

*Listener* berlangganan `smarttps/+/data` dan `smarttps/+/status`. Tiap *node* login ke *broker* dengan nama pengguna dan kata sandi sendiri.

Format *payload* sudah disetujui di issue #5 ([Format_Payload_MQTT_SMART-TPS.txt](../../dokumentasi/Format_Payload_MQTT_SMART-TPS.txt)). Angka di bawah hanya ilustrasi:

```json
{
  "node": "N1",
  "seq": 128,
  "ts": "2026-11-05T08:30:00+07:00",
  "rsr0": {
    "mq2": 0.91, "mq3": 0.88, "mq4": 0.95, "mq5": 0.90, "mq6": 0.93,
    "mq8": 0.97, "mq9": 0.89, "mq135": 0.84, "mq136": 0.86
  },
  "suhu": 31.2,
  "kelembapan": 74.5
}
```

| Kunci | Keterangan |
| --- | --- |
| `node` | Penanda *node* (N1-N4) |
| `seq` | Nomor urut pesan. Naik 1 tiap siklus dan dipakai menghitung *packet loss* |
| `ts` | Waktu pembacaan dari NTP (ISO 8601). Bila kosong, *server* memakai waktu terima |
| `rsr0` | Sembilan *resistance ratio* |
| `suhu`, `kelembapan` | Data DHT22 |

## Database

| Tabel | Kolom utama | Catatan |
| --- | --- | --- |
| `NODE` | node_id (PK, "N1"), nama, lokasi, pos_x, pos_y, aktif | pos_x dan pos_y adalah posisi *node* pada denah |
| `R0_CONFIG` | r0_id, node_id (FK), sensor, nilai_r0, diukur_pada | R0 aktif = baris terbaru per (*node*, sensor) |
| `READING` | reading_id, node_id (FK), seq, waktu, mq2 ... mq136, suhu, kelembapan | Kunci unik (node_id, seq), *index* (node_id, waktu) |
| `PREDICTION` | pred_id, reading_id (FK, unik), level, model_ver, waktu | Satu pembacaan, satu prediksi |
| `NOTIFICATION` | notif_id, node_id (FK), pred_id (FK, boleh kosong), jenis, pesan, waktu, status_kirim | jenis: tinggi atau offline |
| `CITIZEN_REPORT` | report_id, node_id (FK, boleh kosong), waktu, tingkat_dirasakan, deskripsi, status, handled_by (FK USER) | status: baru, diproses, selesai |
| `USER` | Model `AbstractUser` Django ditambah kolom peran | peran: pengelola atau admin |

Relasi: satu `NODE` punya banyak `READING`, `R0_CONFIG`, dan `NOTIFICATION`. Satu `READING` menghasilkan satu `PREDICTION`.

Yang sudah diimplementasikan menyimpang sedikit dari rancangan di atas: R0 disimpan di kolom `r0` dan `r0_at` pada `Node` (sekadar catatan admin), tingkat bau di kolom `level` dan `model_ver` pada `Reading`, kuesioner SUS di model `SusResponse`, dan notifikasi tidak punya tabel karena dihitung dari data (`/api/notifications`).

## REST API

| Metode | *Endpoint* | Pengguna | Fungsi |
| --- | --- | --- | --- |
| POST | `/api/auth/login`, `/api/auth/register`, `/api/auth/logout` | semua | Masuk (mengembalikan *token*), daftar akun warga, keluar |
| GET, PUT | `/api/auth/profile` | semua yang masuk | Profil dan ubah email |
| PUT | `/api/auth/password` | semua yang masuk | Ganti kata sandi |
| GET | `/api/status` | semua yang masuk | Status TPS gabungan, tingkat dan tren tiap *node* |
| GET | `/api/nodes/{id}/readings?from=&to=` | semua yang masuk | Riwayat pembacaan (Rs/R0, suhu, kelembapan, tingkat), maksimal 7 hari. Waktu dalam milidetik atau ISO 8601 |
| GET | `/api/notifications?hours=` | semua yang masuk | Kejadian Tinggi 3 kali berturut-turut dan *node* tidak aktif, dihitung dari data |
| GET, POST | `/api/reports` | warga (miliknya), pengelola dan admin (semua); POST hanya warga | Daftar dan kirim laporan bau, foto dikirim sebagai data URL JPEG atau PNG |
| PATCH | `/api/reports/{id}` | pengelola, admin | Ubah status laporan |
| GET | `/api/export?node=&from=&to=` | pengelola, admin | CSV pembacaan dan tingkat bau |
| GET | `/api/nodes` | semua yang masuk | Daftar *node* dengan posisi dan R0 |
| POST | `/api/nodes` | admin | Daftarkan *node* |
| PUT, DELETE | `/api/nodes/{id}` | admin | Ubah lokasi atau posisi, hapus *node* |
| PUT | `/api/nodes/{id}/r0` | admin | Catat sembilan nilai R0 dari Serial Monitor ESP32 |
| DELETE | `/api/nodes/{id}/readings` | admin | Hapus histori satu *node* |
| GET, POST, DELETE | `/api/accounts`, `/api/accounts/{username}` | admin | Kelola akun |
| GET, POST, DELETE | `/api/sus`, `/api/sus/{id}` | POST semua yang masuk, lainnya admin | Kuesioner SUS dan rekapnya |
| GET | `/api/health` | tanpa login | Pemeriksaan hidup untuk Docker |

Kesalahan berbentuk `{"detail": "...", "fields": {"isian": "pesan"}}`. Login salah memakai 400 (bukan 401), karena 401 berarti sesi habis.
Pembacaan tanpa tingkat (DHT22 gagal) tidak ikut `/api/status` maupun `/api/nodes/{id}/readings`.
Endpoint ini diperiksa oleh `monitor/test_api.py`.

`python manage.py bootstrap` (dijalankan otomatis oleh Dockerfile setelah `migrate`) membuat node N1 sampai N4, akun admin pertama
dari `WEB_ADMIN_PASSWORD`, dan memberi izin baca tabel sensor kepada akun Grafana.

## Aturan sistem

| Aturan | Isi |
| --- | --- |
| Tingkat bau | K-Means memilih Normal, Sedang, atau Tinggi dari 9 sensor MQ, suhu, dan kelembapan |
| Status TPS | Ikut *node* aktif yang tingkatnya paling tinggi |
| Tren | Dilihat dari 15 prediksi terakhir: naik, stabil, atau turun |
| *Node offline* | Tidak mengirim data lebih dari 3 menit |
| Notifikasi | Dikirim saat satu *node* tinggi 3 kali berturut-turut, atau saat *node offline*. Notifikasi tinggi untuk *node* yang sama tidak diulang dalam 30 menit |

Rumus tren (kode rendah = 0, sedang = 1, tinggi = 2, ambang kemiringan ±0,05) ada di proposal dan ditetapkan saat issue #27.

## *Environment variable*

Nilai rahasia disimpan di file `.env` yang tidak ikut di-*commit*. Jangan tulis kata sandi di kode atau di `docker-compose.yml`.

| Variabel | Fungsi | Keterangan |
| --- | --- | --- |
| `DJANGO_SECRET_KEY` | *Secret key* Django. Wajib bila `DEBUG=0` | Dari kode lama |
| `DEBUG` | `0` untuk *server*, `1` untuk lokal | Dari kode lama |
| `ALLOWED_HOSTS` | *Host* yang diizinkan, dipisah koma | Dari kode lama |
| `CSRF_TRUSTED_ORIGINS`, `CORS_ALLOWED_ORIGINS` | Origin *dashboard web* dan aplikasi, dipisah koma | Baru |
| `DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USER`, `DB_PASS` | Koneksi PostgreSQL. `DB_HOST` kosong berarti SQLite lokal | Dari kode lama |
| `MQTT_HOST`, `MQTT_PORT`, `MQTT_USER`, `MQTT_PASS` | Koneksi *broker* untuk *listener*. Port bawaan 8883 (`tcp`) atau 443 (`websockets`) | Baru (#12) |
| `MQTT_TRANSPORT` | `tcp` (bawaan) atau `websockets` (cadangan bila port 8883 tidak bisa dipakai) | Baru |
| `MQTT_WS_PATH` | Path WebSocket Mosquitto, bawaan `/mqtt` | Baru |
| `MQTT_TLS` | `1` untuk TLS atau `wss` (bawaan), `0` untuk *broker* lokal tanpa TLS | Baru (#12) |
| `N8N_WEBHOOK_URL` | URL *webhook* n8n | Baru |

Variabel MQTT sudah ditetapkan di issue #12. `N8N_WEBHOOK_URL` masih usulan dan ditetapkan di issue #29.

## Menjalankan

Perintah di bawah berlaku setelah kode dan `docker-compose.yml` tersedia.

```bash
cp .env.example .env          # isi nilai rahasia
docker compose up -d --build
docker compose exec web python manage.py migrate
docker compose exec web python manage.py createsuperuser
```

Menjalankan *listener* tanpa Docker:

```bash
pip install -r requirements.txt
python manage.py run_listener
```

Pesan yang ditolak dicatat sebagai `WARNING` beserta alasannya. Pesan dengan `seq` yang sudah tersimpan untuk *node* yang sama diabaikan sebagai duplikat.

## Model AI

*Listener* menentukan tingkat bau setiap pesan sebelum menyimpannya (#26). File model ada di `monitor/ml_models/`, berasal dari *branch* `ragil` (`AI/model_kmeansV2.zip`, commit 3121cfc). Notebook di *branch* itu masih versi 4 fitur; notebook yang menghasilkan V2 belum di-*commit*.

| File | Isi |
| --- | --- |
| `scaler.joblib` | StandardScaler untuk 11 fitur |
| `kmeans_model.joblib` | K-Means k=3 |
| `label_map.joblib` | Nomor *cluster* ke Normal, Sedang, Tinggi |

Langkahnya (`monitor/ai.py`):
1. Susun 11 fitur dengan urutan `FEATURE_NAMES`: `ln(Rs/R0)` untuk 9 sensor (MQ135, MQ136, MQ2, MQ3, MQ4, MQ5, MQ6, MQ8, MQ9), lalu suhu dan kelembapan apa adanya.
2. Standarisasi dengan rata-rata dan simpangan baku dari `scaler.joblib`.
3. Pilih *centroid* terdekat, lalu ubah ke tingkat dengan `label_map.joblib`: Normal = 0, Sedang = 1, Tinggi = 2.
4. Simpan tingkat di `Reading.level` dan versi model di `Reading.model_ver`, misalnya `kmeans-c3b1a99c` (8 karakter awal SHA-256 file model).

Pesan dengan `rsr0` 0 atau negatif ditolak, karena `ln` tidak terdefinisi. Pesan tanpa suhu atau kelembapan (DHT22 gagal baca) tetap disimpan, tetapi tanpa tingkat, karena model membutuhkan keduanya. Bila model gagal, pembacaan tetap disimpan tanpa tingkat dan galatnya dicatat di log.

Mengganti model: timpa ketiga file dengan versi baru dari tim AI, lalu jalankan ulang *listener*. Versi model berubah otomatis. Bila fitur model berubah, `LOG_FEATURES`, `FEATURE_NAMES`, dan `features()` di `monitor/ai.py` juga harus diubah, karena *listener* menolak berjalan bila nama fitur *scaler* tidak cocok.

Hasil uji V2 (24 Nov): 2.160 baris TS5 menghasilkan tingkat yang sama dengan `KMeans.predict` scikit-learn (918 Normal, 1.242 Sedang, 0 Tinggi), rata-rata 0,05 ms per data. Tidak ada satu pun baris TS5 yang menjadi Tinggi; ini perlu dicek tim AI. Model V1 (4 fitur) dulu menghasilkan 489 Normal, 1.118 Sedang, 553 Tinggi.

## Simulator

Simulator mengirim dataset TS5 sebagai pesan MQTT dari N1-N4, jadi *listener* bisa diuji tanpa alat. File `TS5.csv` tidak ada di repo. Simpan di komputer, lalu tunjuk dengan `--dataset` atau variabel `SIMULATOR_DATASET`.

Syarat: `MQTT_*` di `.env` terisi (sama dengan *listener*), *listener* sedang berjalan, dan N1-N4 sudah terdaftar di `/admin`.

```bash
# uji cepat: 1 detik antar siklus
python manage.py run_simulator --dataset D:/data/TS5.csv --interval 1

# uji normal: 60 detik antar siklus (bawaan)
python manage.py run_simulator --dataset D:/data/TS5.csv

# 100 pesan (25 siklus x 4 node) lalu berhenti
python manage.py run_simulator --dataset D:/data/TS5.csv --cycles 25 --interval 0.05

# matikan N3 setelah 10 siklus, untuk uji node offline
python manage.py run_simulator --dataset D:/data/TS5.csv --off N3 --off-after 10
```

| Opsi | Fungsi | Bawaan |
| --- | --- | --- |
| `--dataset` | Path `TS5.csv` | `SIMULATOR_DATASET`, atau `TS5.csv` di folder kerja |
| `--interval` | Detik antar siklus | 60 |
| `--cycles` | Jumlah siklus, 0 berarti tanpa batas | 0 |
| `--node` | *Node* yang disimulasikan | N1 N2 N3 N4 |
| `--off`, `--off-after` | *Node* yang berhenti mengirim, dan setelah berapa siklus | tidak ada, 5 |
| `--seq-start` | Nomor `seq` pertama tiap *node*. Ubah bila `seq` yang sama sudah tersimpan | 1 |

Cara kerja:
- Kolom dibaca menurut nama (`MQ2`, `MQ135`, `Temperature`, `Humidity`), karena urutan kolom antar file TS berbeda.
- Tiap *node* mulai dari baris yang berbeda (N1 baris 1, N2 baris 541, dan seterusnya), lalu berputar ke awal bila dataset habis.
- Setiap siklus tiap *node* mengirim satu baris ke `smarttps/{node}/data` dengan QoS 1, memakai format di `dokumentasi/Format_Payload_MQTT_SMART-TPS.txt`.
- Nilai sensor dibagi nilai acuan, yaitu median menit 1-60 dataset, lalu dikirim pada kunci `rsr0`. Ini sama dengan langkah *preprocessing* tim AI, jadi tingkat bau dari *backend* sama dengan hasil notebook.
- *Node* yang dimatikan hanya berhenti mengirim. Deteksi *offline* dikerjakan di #28.

## Keputusan yang masih terbuka

| No | Keputusan | Pilihan | Terkait |
| --- | --- | --- | --- |
| 1 | Nama tingkat bau | rendah/sedang/tinggi (proposal, README utama, label `Reading.Level` saat ini) atau Normal/Sedang/Tinggi (model AI, issue #17 dan #26). Nilai yang disimpan tetap 0, 1, 2 | #11, #26 |
| 2 | `seq` kembali ke 0 saat ESP32 *restart* | Firmware menyimpan `seq` di NVS, atau *payload* ditambah `boot_id` | #5, #11 |
| 3 | Data pelapor dan foto laporan warga | Warga anonim, atau warga punya akun (tambah peran warga) | #11 |
| 4 | Nilai acuan (R0) di firmware | Model dilatih dengan acuan = median menit 1-60 data segar. Di lapangan acuannya R0 udara bersih. Kesetaraannya perlu dicek tim AI dan HW | #24, #42 |
| 5 | Ukuran dan *region* VPS Azure for Students | Dipilih: Azure for Students. Ukuran VM dan *region* yang diizinkan perlu dicek | #37 |

## Issue backend

| Issue | Judul |
| --- | --- |
| #10 | Analisis dan dokumentasi arsitektur backend |
| #11 | Ubah model database: 9 sensor, suhu, dan kelembapan |
| #12 | Listener MQTT multi-node |
| #13 | Simulator data sensor dari dataset TS5 |
| #26 | Integrasi model K-Means ke listener |
| #27 | API status gabungan TPS dan tren |
| #28 | Deteksi node offline |
| #29 | Notifikasi n8n |
| #30 | Pengamanan backend dan broker MQTT |
| #40 | Uji integrasi end-to-end |
| #41 | Uji keamanan MQTT dan REST API |
