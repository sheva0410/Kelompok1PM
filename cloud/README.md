# Cloud SMART-TPS

Compose untuk sisi *cloud* pada arsitektur Pi-lab v2 (gerbang MQTT, pemroses aliran, penyimpanan, *dashboard*, model). Saat ini sampai **tahap 7**: EMQX (TLS + login), Node-RED sebagai pemroses data, PostgreSQL untuk data panas, MinIO untuk data mentah, Grafana untuk *dashboard* serta *alert* Telegram, dan latih ulang model dengan MLflow.

| *Service* | *Image* | Port di komputer | Fungsi |
| --- | --- | --- | --- |
| `emqx` | `emqx/Dockerfile` (`emqx/emqx:6.3.3`) | 8883 (MQTT TLS), 127.0.0.1:18083 (*dashboard*), 127.0.0.1:11883 (MQTT tanpa TLS, uji lokal) | Gerbang MQTT, tujuan *bridge* dari Mosquitto di Pi |
| `postgres` | `postgres/Dockerfile` (`postgres:18.7-alpine` + skema) | 127.0.0.1:15432 | *Database* pusat (data panas) |
| `nodered` | dibangun dari `nodered/Dockerfile` (`nodered/node-red:5.0.10` + `pg`, `minio`) | 127.0.0.1:11880 (editor) | Memeriksa pesan sensor, menyimpan ke PostgreSQL dan MinIO |
| `minio` | `minio/Dockerfile` (`cgr.dev/chainguard/minio`, dipatok *digest*, RELEASE.2026-11-16) | 127.0.0.1:19001 (konsol) | Arsip pesan mentah, bahan latih ulang model |
| `grafana` | `grafana/Dockerfile` (`grafana/grafana:13.3.1` + *provisioning*) | 127.0.0.1:13000 | *Dashboard* dan *alert* ke Telegram |
| `mlflow` | `mlflow/Dockerfile` (`ghcr.io/mlflow/mlflow:v3.18.0`) | 127.0.0.1:15000 (UI) | Catatan setiap latih ulang dan daftar versi model |
| `retrain` | dibangun dari `retrain/Dockerfile` | - | Latih ulang terjadwal dari data mentah MinIO |

EMQX 6.x berlisensi BSL 1.1 dan gratis untuk satu *node* (lisensi *community*). MinIO berhenti merilis *image* Docker resmi sejak Oktober 2025, jadi dipakai *image* Chainguard yang dibangun dari kode sumber MinIO; hanya tag `latest` yang gratis, sehingga dipatok dengan *digest*.

## Menjalankan

Dari Ubuntu (WSL) atau VPS:

```bash
cd cloud
bash setup.sh            # .env, sertifikat, akun MQTT awal, bahan untuk edge/
docker compose up -d
docker compose ps        # tunggu sampai emqx dan postgres (healthy)
```

`setup.sh` hanya membuat yang belum ada. Untuk VPS, tambahkan alamatnya ke sertifikat: `EXTRA_SAN="DNS:nama.domain,IP:1.2.3.4" bash setup.sh` (hapus `certs/` dulu bila sertifikat sudah pernah dibuat).

## MQTT

| Akun | Dipakai oleh |
| --- | --- |
| `pi-bridge` | *Bridge* Mosquitto di Pi |
| `nodered` | Node-RED *cloud* |

Akun dimuat dari `emqx/accounts.csv` saat database akun EMQX masih kosong (volume baru). Akun berikutnya ditambah lewat *dashboard* EMQX. Klien tanpa akun ditolak.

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

Model *candidate* belum dipasang ke Pi. Persetujuan lewat Telegram dan pemasangannya oleh model-manager ada di tahap 8.

**`train()` adalah bagian tim AI.** Kontraknya ada di awal `retrain/train.py`: masukan tabel 11 fitur, keluaran *scaler*, KMeans, *label map*, dan metrik. Isinya sementara meniru model V2 (StandardScaler, KMeans k=3), dengan penamaan *cluster* berdasarkan jarak *centroid* ke titik udara bersih (ln(Rs/R0) = 0). Aturan penamaan ini perlu dikonfirmasi tim AI, karena notebook memakai rata-rata menit 1-60 yang tidak ada di data lapangan.

Latih ulang manual: `docker compose run --rm retrain python -u retrain.py --once`.

UI MLflow: http://localhost:15000 (tanpa login, hanya dari komputer ini). Metadata MLflow di SQLite dan file model di volume `mlflow_data`.

## Database

`postgres/init.sql` membuat tabel `monitor_node` dan `monitor_reading`, sama persis dengan migrasi Django #11, lalu mendaftarkan N1-N4. Skrip ini hanya berjalan saat volume `pg_data` masih kosong. Untuk mengulang dari nol: `docker compose down -v` (seluruh data ikut terhapus).

Masuk ke psql: `docker compose exec postgres psql -U smarttps -d smarttps`.

## Deploy ke Railway

Railway tidak menjalankan `docker-compose.yml`: setiap layanan menjadi satu *service*, maksimal satu volume per *service*, dan file tidak bisa dipasang dari laptop. Karena itu pengaturan tiap layanan ada di Dockerfile-nya, dan sertifikat serta akun EMQX dikirim sebagai variabel base64.

Perkiraan biaya: RAM sekitar 1,9 GiB (lihat Catatan), Railway menagih sekitar $10/GB/bulan, jadi sekitar $20/bulan di paket Hobby. Tanpa `mlflow` dan `retrain` sekitar $14/bulan.

1. Buat *project* di railway.com, lalu buat *service* dari repo GitHub ini. Nama *service* harus sama dengan tabel, karena alamat internalnya `<nama>.railway.internal`.

   | *Service* | Root Directory | Volume | Variabel |
   | --- | --- | --- | --- |
   | `postgres` | `cloud/postgres` | `/var/lib/postgresql` | `POSTGRES_PASSWORD`, `GRAFANA_DB_PASSWORD` |
   | `emqx` | `cloud/emqx` | `/opt/emqx/data` | `EMQX_DASHBOARD__DEFAULT_PASSWORD`, `EMQX_CA_CRT_B64`, `EMQX_SERVER_CRT_B64`, `EMQX_SERVER_KEY_B64`, `EMQX_ACCOUNTS_B64`, `RAILWAY_RUN_UID=0` |
   | `minio` | `cloud/minio` | `/data` | `MINIO_ROOT_PASSWORD`, `RAILWAY_RUN_UID=0` |
   | `nodered` | `cloud/nodered` | - | `NODERED_PASSWORD`, `POSTGRES_PASSWORD`, `MINIO_ROOT_USER=smarttps`, `MINIO_ROOT_PASSWORD`, `TZ=Asia/Jakarta`, `POSTGRES_HOST=postgres.railway.internal`, `MINIO_HOST=minio.railway.internal`, `EMQX_HOST=emqx.railway.internal` |
   | `grafana` | `cloud/grafana` | `/var/lib/grafana` | `GF_SECURITY_ADMIN_PASSWORD`, `GRAFANA_DB_PASSWORD`, `POSTGRES_HOST=postgres.railway.internal`, `TELEGRAM_BOT_TOKEN`, `TELEGRAM_CHAT_ID`, `RAILWAY_RUN_UID=0` |
   | `mlflow` | `cloud/mlflow` | `/mlflow` | `MLFLOW_ALLOWED_HOSTS=mlflow.railway.internal:5000` |
   | `retrain` | (kosong, akar repo) | - | `RAILWAY_DOCKERFILE_PATH=cloud/retrain/Dockerfile`, `MINIO_ROOT_USER=smarttps`, `MINIO_ROOT_PASSWORD`, `MINIO_HOST=minio.railway.internal`, `MLFLOW_TRACKING_URI=http://mlflow.railway.internal:5000` |

   `RAILWAY_RUN_UID=0` dibutuhkan karena volume Railway milik root, sedangkan *image* itu berjalan sebagai user biasa. Nilai kata sandi diambil dari `cloud/.env`.

2. Di *service* `emqx`: Settings, Networking, TCP Proxy ke port `8883`. Catat alamatnya, misalnya `xxxx.proxy.rlwy.net:12345`.

3. Buat sertifikat yang memuat alamat itu, lalu ubah ke base64 untuk variabel `emqx` (Git Bash di Windows perlu `MSYS_NO_PATHCONV=1`):

   ```bash
   cd cloud
   rm -rf certs        # CA baru: ca.crt di Pi juga harus diganti
   MSYS_NO_PATHCONV=1 EXTRA_SAN="DNS:xxxx.proxy.rlwy.net" bash setup.sh
   for f in ca.crt server.crt server.key; do echo "$f: $(base64 -w0 certs/$f)"; done
   echo "accounts.csv: $(base64 -w0 emqx/accounts.csv)"
   ```

4. Di *service* `grafana`: Settings, Networking, Generate Domain ke port `3000`. Hanya Grafana yang diberi domain publik. MLflow tidak punya login, dan editor Node-RED, konsol MinIO, serta *dashboard* EMQX cukup di jaringan privat Railway.

5. Di Pi, isi `edge/.env` lalu salin `cloud/certs/ca.crt` yang baru ke `edge/certs/ca.crt`:

   ```
   CLOUD_HOST=xxxx.proxy.rlwy.net
   CLOUD_PORT=12345
   BRIDGE_PASSWORD=<BRIDGE_PASSWORD dari cloud/.env>
   ```

   Lalu `docker compose up -d` di folder `edge`. Bila berhasil, log Mosquitto menampilkan `Connecting bridge cloud` tanpa galat TLS, dan klien `pi-tps-1` muncul di EMQX.

Mengubah flow Node-RED di Railway: ubah `nodered/flows.json` di repo lalu *push*, karena *service* `nodered` tidak memakai volume dan perubahan dari editor hilang saat *redeploy*.

## Catatan

- Port 15432 dan 11883 dipakai karena 5432 dan 1883 sudah dipakai PostgreSQL dan Mosquitto di Windows.
- Listener TLS 8883 memakai sertifikat dari CA sendiri (`certs/`, dibuat `setup.sh`), dengan SAN `host.docker.internal`, `localhost`, `emqx`, `127.0.0.1`.
- Pemakaian memori setelah uji (24 Nov): Grafana sekitar 525 MiB, EMQX sekitar 445 MiB, MLflow sekitar 365 MiB, MinIO sekitar 245 MiB, retrain sekitar 200 MiB, Node-RED sekitar 70 MiB, PostgreSQL sekitar 45 MiB (total sekitar 1,9 GiB).
- MLflow dijalankan dengan `MLFLOW_SERVER_ENABLE_JOB_EXECUTION=false` dan `--workers 1`. Pengaturan bawaannya memakan sekitar 2,4 GiB RAM.
- Di WSL, distro Ubuntu mati sendiri bila tidak ada terminal Ubuntu yang terbuka, dan semua container ikut berhenti. Biarkan satu terminal Ubuntu terbuka selama menguji. Di Pi dan VPS hal ini tidak terjadi.
