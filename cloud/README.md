# Cloud SMART-TPS

Compose untuk sisi *cloud* pada arsitektur Pi-lab v2 (gerbang MQTT, pemroses aliran, penyimpanan, *dashboard*, model). Saat ini sampai **tahap 8**: EMQX (TLS + login), Node-RED sebagai pemroses data, PostgreSQL untuk data panas, MinIO untuk data mentah, Grafana untuk *dashboard* serta *alert* Telegram, latih ulang model dengan MLflow, dan persetujuan model baru lewat Telegram sebelum dipasang ke Pi.

| *Service* | *Image* | Port di komputer | Fungsi |
| --- | --- | --- | --- |
| `emqx` | `emqx/emqx:6.3.3` | 8883 (MQTT TLS), 127.0.0.1:18083 (*dashboard*), 127.0.0.1:11883 (MQTT tanpa TLS, uji lokal) | Gerbang MQTT, tujuan *bridge* dari Mosquitto di Pi |
| `postgres` | `postgres:18.7-alpine` | 127.0.0.1:15432 | *Database* pusat (data panas) |
| `nodered` | dibangun dari `nodered/Dockerfile` (`nodered/node-red:5.0.10` + `pg`, `minio`) | 127.0.0.1:11880 (editor) | Memeriksa pesan sensor, menyimpan ke PostgreSQL dan MinIO |
| `minio` | `cgr.dev/chainguard/minio` (dipatok *digest*, RELEASE.2026-11-16) | 127.0.0.1:19001 (konsol) | Arsip pesan mentah, bahan latih ulang model |
| `grafana` | `grafana/grafana:13.3.1` | 127.0.0.1:13000 | *Dashboard* dan *alert* ke Telegram |
| `web` | dibangun dari `../web/backend/Dockerfile` (Django + gunicorn) | - (lewat `caddy`) | API dashboard web, pemilik tabel database |
| `caddy` | `caddy:2.10-alpine` | 80 dan 443 | Menyajikan `web/frontend`, meneruskan `/api` dan `/media` ke `web`, HTTPS otomatis bila `SITE_ADDRESS` berisi domain |
| `mlflow` | `ghcr.io/mlflow/mlflow:v3.18.0` | 127.0.0.1:15000 (UI) | Catatan setiap latih ulang dan daftar versi model |
| `retrain` | dibangun dari `retrain/Dockerfile` | - | Latih ulang terjadwal dari data mentah MinIO |
| `model-manager` | dibangun dari `model-manager/Dockerfile` | - | Bot Telegram: persetujuan model *candidate*, lalu kirim ke Pi lewat MQTT |

EMQX 6.x berlisensi BSL 1.1 dan gratis untuk satu *node* (lisensi *community*). MinIO berhenti merilis *image* Docker resmi sejak Oktober 2025, jadi dipakai *image* Chainguard yang dibangun dari kode sumber MinIO; hanya tag `latest` yang gratis, sehingga dipatok dengan *digest*.

## Menjalankan

Dari Ubuntu (WSL) atau VPS:

```bash
cd cloud
bash setup.sh            # .env, sertifikat, akun MQTT awal, bahan untuk edge/
docker compose up -d
docker compose ps        # tunggu sampai emqx dan postgres (healthy)
```

Setelah `ps` menunjukkan `web` (healthy), buka `http://localhost` (alamat server bila di VPS) dan masuk sebagai `admin` dengan `WEB_ADMIN_PASSWORD` dari `.env`. Bila port 80 terpakai, isi `HTTP_PORT` dan `HTTPS_PORT` di `.env`. Untuk HTTPS di server, arahkan sebuah nama domain ke alamat server, isi `SITE_ADDRESS` di `.env` (lihat `.env.example`), lalu buka port 80 dan 443.

`setup.sh` hanya membuat yang belum ada. Untuk VPS, tambahkan alamatnya ke sertifikat: `EXTRA_SAN="DNS:nama.domain,IP:1.2.3.4" bash setup.sh` (hapus `certs/` dulu bila sertifikat sudah pernah dibuat).

## MQTT

| Akun | Dipakai oleh |
| --- | --- |
| `pi-bridge` | *Bridge* Mosquitto di Pi |
| `nodered` | Node-RED *cloud* |
| `model-manager` | Pengirim model ke Pi (tahap 8) |

Akun dibuat `setup.sh` di `emqx/accounts.csv`. Saat EMQX mulai, akun di file itu yang belum ada di database EMQX ikut ditambahkan (diuji untuk `model-manager` pada EMQX yang sudah berisi akun). Klien tanpa akun ditolak.

ACL (`emqx/acl.conf`, menggantikan `acl.conf` bawaan): hanya `model-manager` yang boleh mengirim ke `smarttps/cmd/#`, dan hanya `pi-bridge` yang boleh mengirim ke `smarttps/ack/#`. Topik lain mengikuti aturan bawaan EMQX.

Pesan yang tiba saat tidak ada *subscriber* dibuang EMQX. Karena itu Node-RED memakai sesi persisten (*client id* `smarttps-nodered`, `clean_session` false), dan EMQX memakai *durable session* supaya sesi itu tetap ada walau EMQX di-*restart*. Selama Node-RED mati, EMQX menahan sampai 10.000 pesan (sekitar 41 jam untuk 4 *node*), paling lama 2 hari.

*Dashboard* EMQX: http://localhost:18083, login `admin` dengan `EMQX_DASHBOARD_PASSWORD`.

## Node-RED

Flow `Data sensor` (`nodered/flows.json`):

1. `mqtt in` berlangganan `smarttps/+/data` (QoS 1) dari EMQX dengan akun `nodered`.
2. **periksa pesan**: aturan sama dengan listener Django #12, kodenya di `nodered/reading.js` (juga dipakai Node-RED *edge* di Pi). Pesan yang ditolak dicatat di log (`Ditolak ...`).
3. **simpan ke PostgreSQL**: menolak *node* yang tidak terdaftar atau nonaktif, lalu `INSERT ... ON CONFLICT (node_id, seq) DO NOTHING` ke `monitor_reading`, jadi pesan ganda QoS 1 dilewati. Kolom `level` diisi oleh flow berikutnya.
4. **arsip mentah ke MinIO**: setiap pesan, termasuk yang ditolak, disimpan apa adanya ke *bucket* `smarttps-raw` dengan nama `<node>/<tanggal UTC>/<jam UTC>-<id pesan>.json`. *Bucket* dibuat otomatis saat pesan pertama.

Flow `Tingkat bau`: `mqtt in` berlangganan `smarttps/+/level` dari model-ai di Pi, memeriksa pesan (`parseLevel` di `reading.js`), lalu `UPDATE monitor_reading SET level, model_ver` untuk `node` dan `seq` yang sama. Bila reading-nya belum tersimpan (level tiba lebih cepat dari INSERT data), flow mencoba lagi tiap detik sampai 10 kali.

Editor: http://localhost:11880 (tanpa login, hanya bisa dibuka dari komputer ini; di VPS lewat SSH *tunnel*). Perubahan yang di-*deploy* dari editor tersimpan ke `nodered/flows.json`. Kata sandi tidak ada di repo: `flows_cred.json` hanya berisi `${NODERED_PASSWORD}`, dan `settings.js` membaca kata sandi PostgreSQL dan MinIO dari `.env`.

Uji aturan pemeriksaan pesan:

```bash
docker compose run --rm --no-deps --entrypoint node nodered /data/reading.test.js
```

Log: `docker compose logs -f nodered`.

## MinIO

Konsol: http://localhost:19001, login `smarttps` dengan `MINIO_ROOT_PASSWORD`. Node-RED juga memakai akun ini.

## Grafana

http://localhost:13000, login `admin` dengan `GRAFANA_ADMIN_PASSWORD`. Semua isi dipasang dari file (`grafana/`), jadi perubahan di tampilan Grafana tidak tersimpan; ubah file lalu `docker compose restart grafana`.

- **Data source** PostgreSQL memakai akun `grafana` yang hanya boleh `SELECT` (`postgres/02-grafana-user.sh`).
- ***Dashboard* SMART-TPS** (`grafana/dashboards/smarttps.json`): tabel status node (data terakhir, menit sejak data terakhir, tingkat bau, suhu, kelembapan), grafik tingkat bau per node, grafik Rs/R0 sembilan sensor, dan grafik suhu-kelembapan untuk node yang dipilih.
- ***Alert*** (`grafana/provisioning/alerting/telegram.yml`), dievaluasi tiap menit dan dikirim ke Telegram:

| *Alert* | Menyala bila |
| --- | --- |
| Node tidak mengirim data | data terakhir node aktif lebih dari 5 menit lalu (atau belum pernah ada) |
| Tingkat bau Tinggi | level terakhir node dalam 10 menit terakhir adalah 2 (Tinggi) |

Supaya *alert* sampai ke Telegram:

1. Buat bot lewat @BotFather, salin tokennya.
2. Kirim pesan apa saja ke bot (atau masukkan bot ke grup), lalu buka `https://api.telegram.org/bot<TOKEN>/getUpdates` dan salin `chat.id`.
3. Isi `TELEGRAM_BOT_TOKEN` dan `TELEGRAM_CHAT_ID` di `.env`, lalu `docker compose up -d grafana`.

Tanpa token, *alert* tetap dievaluasi dan terlihat di Grafana, tetapi pengirimannya gagal (log: `webhook response status 404`).

PostgreSQL dengan volume lama (dibuat sebelum tahap 4) belum punya akun `grafana`. Buat sekali: `docker compose up -d postgres && docker compose exec postgres sh /docker-entrypoint-initdb.d/02-grafana-user.sh`.

## Latih ulang model

`retrain/retrain.py` berjalan terus dan melatih ulang model seminggu sekali (`RETRAIN_INTERVAL_HOURS`, dihitung dari run terakhir di MLflow, jadi tidak ikut ter-*reset* saat container restart):

1. Ambil pesan mentah `RETRAIN_DAYS` hari terakhir (bawaan 30) dari *bucket* MinIO `smarttps-raw`.
2. Buang pesan rusak, pesan tanpa suhu/kelembapan, dan duplikat (`node`, `seq`), lalu susun 11 fitur seperti model V2. Bila kurang dari `RETRAIN_MIN_SAMPLES` baris (bawaan 1.000), latih ulang dilewati.
3. Jalankan `train()` di `retrain/train.py`.
4. Ubah ke ONNX dengan `edge/model-ai/export_onnx.py` (sama dengan model yang terpasang di Pi), lalu pastikan ONNX memilih *cluster* yang sama dengan scikit-learn.
5. Catat ke MLflow (eksperimen `smarttps-retrain`): parameter, metrik, file `ml_models/` (format sama dengan Django), dan model ONNX. Model didaftarkan sebagai versi baru `smarttps-kmeans` dengan alias `candidate`.

Model *candidate* tidak langsung dipasang ke Pi; pemasangannya menunggu persetujuan lewat Telegram (bagian berikut).

**`train()` adalah bagian tim AI.** Kontraknya ada di awal `retrain/train.py`: masukan tabel 11 fitur, keluaran *scaler*, KMeans, *label map*, dan metrik. Isinya sementara meniru model V2 (StandardScaler, KMeans k=3), dengan penamaan *cluster* berdasarkan jarak *centroid* ke titik udara bersih (ln(Rs/R0) = 0). Aturan penamaan ini perlu dikonfirmasi tim AI, karena notebook memakai rata-rata menit 1-60 yang tidak ada di data lapangan.

Latih ulang manual: `docker compose run --rm retrain python -u retrain.py --once`.

UI MLflow: http://localhost:15000 (tanpa login, hanya dari komputer ini). Metadata MLflow di SQLite dan file model di volume `mlflow_data`.

## Persetujuan dan pemasangan model (tahap 8)

`model-manager/manager.py` memakai bot Telegram yang sama dengan *alert* Grafana (`TELEGRAM_BOT_TOKEN`, `TELEGRAM_CHAT_ID`):

1. Setiap 5 menit memeriksa versi `smarttps-kmeans` beralias `candidate` di MLflow. Versi yang belum pernah ditanyakan dikirim ke Telegram beserta jumlah data, *silhouette*, Davies-Bouldin, dan jumlah tiap tingkat, dengan tombol **Setujui** dan **Tolak**.
2. **Setujui**: ONNX diunduh dari MLflow lalu dikirim ke `smarttps/cmd/model` (QoS 1, *retained*) berisi versi, sha256, tanda tangan HMAC-SHA256 dengan `MODEL_SIGNING_KEY`, dan ONNX (base64). Alias `production` dipindah ke versi itu.
3. model-ai di Pi memeriksa sha256 dan tanda tangan, mencoba memuat model dan menjalankan satu prediksi, baru menggantinya. Bila gagal, model lama tetap dipakai. Hasilnya dikirim ke `smarttps/ack/model` dan diteruskan ke Telegram.

Karena pesannya *retained*, Pi yang baru tersambung atau baru dipasang ulang langsung mendapat model terakhir yang disetujui. Status tersimpan sebagai tag versi model di MLflow (`approval`: pending, approved, rejected; `pi_status`: ok, gagal), jadi aman bila container *restart*.

- Hanya pesan dan tombol dari `TELEGRAM_CHAT_ID` yang dilayani. Bila itu grup, semua anggota grup bisa menyetujui.
- Perintah `/status` menampilkan versi `production` dan `candidate` beserta statusnya.
- Tombol hanya berlaku untuk *candidate* terbaru; versi lama yang belum diputuskan tidak bisa dipasang.
- Bot tidak boleh punya *webhook* atau dibaca program lain dengan `getUpdates`, karena Telegram hanya mengizinkan satu pembaca (log: `Conflict`). Alert Grafana tidak membaca pesan, jadi boleh memakai bot yang sama.
- Tanpa token, chat id, atau `MODEL_SIGNING_KEY`, model-manager tidak aktif (log: `model-manager tidak aktif`).
- `MODEL_SIGNING_KEY` di Pi (`edge/.env`) harus sama dengan di `cloud/.env`. `setup.sh` menyalinnya ke `../edge/.env`; untuk Pi asli, salin manual.

Memperbarui server yang sudah berjalan: `git pull`, `bash setup.sh` (menambah `MODEL_MANAGER_PASSWORD` dan `MODEL_SIGNING_KEY`, sertifikat lama tidak diganti), isi token dan chat id di `.env`, lalu `docker compose up -d --build`. EMQX ikut dibuat ulang sehingga akun `model-manager` dan ACL dimuat.

Log: `docker compose logs -f model-manager`.

## Database

Tabel dibuat oleh Django saat `web` mulai (`migrate`, lalu `bootstrap` yang mengisi node N1-N4, akun `admin`, dan izin baca untuk Grafana).
Node-RED, Grafana, dan latih ulang memakai tabel `monitor_node` dan `monitor_reading` yang sama. `postgres/init.sql` tidak dipakai di cloud lagi;
file itu hanya dipakai `edge/` di Pi, yang tidak menjalankan Django.

Volume `pg_data` dari versi lama (tabel dibuat `init.sql`) tidak bisa dipakai `migrate`, karena tabelnya sudah ada. Di laptop uji, hapus dulu:
`docker compose down -v` (seluruh data ikut terhapus).

Masuk ke psql: `docker compose exec postgres psql -U smarttps -d smarttps`.

## Catatan

- Port 15432 dan 11883 dipakai karena 5432 dan 1883 sudah dipakai PostgreSQL dan Mosquitto di Windows.
- Listener TLS 8883 memakai sertifikat dari CA sendiri (`certs/`, dibuat `setup.sh`), dengan SAN `host.docker.internal`, `localhost`, `emqx`, `127.0.0.1`.
- Pemakaian memori setelah uji (24 Nov): Grafana sekitar 525 MiB, EMQX sekitar 445 MiB, MLflow sekitar 365 MiB, MinIO sekitar 245 MiB, retrain sekitar 200 MiB, Node-RED sekitar 70 MiB, PostgreSQL sekitar 45 MiB (total sekitar 1,9 GiB). model-manager sekitar 70 MiB (uji 11 Des).
- MLflow dijalankan dengan `MLFLOW_SERVER_ENABLE_JOB_EXECUTION=false` dan `--workers 1`. Pengaturan bawaannya memakan sekitar 2,4 GiB RAM.
- Di WSL, distro Ubuntu mati sendiri bila tidak ada terminal Ubuntu yang terbuka, dan semua container ikut berhenti. Biarkan satu terminal Ubuntu terbuka selama menguji. Di Pi dan VPS hal ini tidak terjadi.
