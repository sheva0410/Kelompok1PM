<div align="center">

# 🗑️ SMART-TPS V2

### Perangkat Keras dan Firmware

**Alat pemantau bau Tempat Pembuangan Sampah (TPS) bertenaga surya**

<br>

![ESP32](https://img.shields.io/badge/ESP32-Arduino-00979D?style=for-the-badge&logo=arduino&logoColor=white)
![MQTT](https://img.shields.io/badge/MQTT-QoS_1-660066?style=for-the-badge&logo=mqtt&logoColor=white)
![Cloudflare](https://img.shields.io/badge/Cloudflare-HTTPS-F38020?style=for-the-badge&logo=cloudflare&logoColor=white)
![Google Sheets](https://img.shields.io/badge/Google_Sheets-Log-34A853?style=for-the-badge&logo=googlesheets&logoColor=white)
![Raspberry Pi](https://img.shields.io/badge/Raspberry_Pi_3-Edge-A22846?style=for-the-badge&logo=raspberrypi&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-Kontainer-2496ED?style=for-the-badge&logo=docker&logoColor=white)
![Node-RED](https://img.shields.io/badge/Node--RED-Alur_data-8F0000?style=for-the-badge&logo=nodered&logoColor=white)

![Sensor](https://img.shields.io/badge/sensor_gas-9_MQ-00785a?style=flat-square)
![DHT22](https://img.shields.io/badge/suhu_%26_kelembapan-DHT22-0072b2?style=flat-square)
![Interval](https://img.shields.io/badge/kirim_data-tiap_60_detik-17212b?style=flat-square)
![Daya](https://img.shields.io/badge/daya-surya_100_Wp-f4b400?style=flat-square)

<br>

*Proyek capstone Politeknik Negeri Lampung*

</div>

---

> [!NOTE]
> Branch ini berisi bagian **perangkat keras dan firmware ESP32**. Raspberry Pi 3 dijelaskan sebatas perannya di dalam alat.

## 📑 Daftar isi

| | | |
|---|---|---|
| ⚙️ [Cara kerja](#️-cara-kerja) | 🔩 [Perangkat keras](#-perangkat-keras) | 🍓 [Edge computing](#-edge-computing-raspberry-pi-3) |
| 👃 [Sensor gas](#-sensor-gas) | 🔋 [Sistem daya](#-sistem-daya) | 🔌 [Pengkabelan](#-pengkabelan) |
| 💾 [Firmware](#-firmware) | 🛠️ [Konfigurasi](#️-konfigurasi) | 📦 [Format data](#-format-data) |
| 🎯 [Kalibrasi R0](#-kalibrasi-r0) | ⌨️ [Perintah Serial](#️-perintah-serial-monitor) | ▶️ [Menyalakan alat](#️-menyalakan-dan-mematikan-alat) |
| 🩺 [Masalah umum](#-masalah-umum) | 🧰 [Perawatan](#-perawatan-dan-keselamatan) | 👤 [Penanggung jawab](#-penanggung-jawab) |

---

## ⚙️ Cara kerja

```mermaid
flowchart LR
    subgraph BACA["📟 Pembacaan"]
        MQ["9 sensor MQ<br/>menonjol di bawah kotak"] --> MUX["Multiplekser<br/>CD74HC4067"]
        MUX --> ADS["ADS1115<br/>(I2C)"]
        DHT["DHT22"]
    end
    subgraph OTAK["🧠 ESP32"]
        E["Hitung Rs<br/>dan Rs/R0"]
    end
    subgraph EDGE["🍓 Raspberry Pi 3 · Docker"]
        H["Hotspot WiFi"] --> NR["Node-RED"]
        NR --> DB["Database lokal"]
        NR --> ML["Machine learning"]
    end
    CLOUD["☁️ Cloud"]
    ADS --> E
    DHT --> E
    E -- "WiFi, tiap 60 detik" --> H
    NR --> CLOUD
```

1. Sembilan sensor MQ yang menonjol di bawah kotak mencium udara TPS.
2. ESP32 memilih satu sensor lewat multiplekser, lalu ADS1115 membaca tegangannya, bergantian untuk kesembilan sensor.
3. Firmware menghitung hambatan sensor (**Rs**) dan rasio **Rs/R0**.
4. Setiap **60 detik** ESP32 mengirim data lewat hotspot WiFi milik Raspberry Pi 3.
5. Raspberry Pi 3 mengolah data di tepi (edge), menyimpannya, lalu mengirimnya ke cloud.

## 🔩 Perangkat keras

| Komponen | Fungsi |
|---|---|
| 🧱 Kotak baja berkunci | Tempat semua elektronik |
| ☀️ Panel surya 100 Wp | Sumber daya, di luar kotak |
| 🔵 Solar charge controller | Mengisi aki, menampilkan tegangan, memberi daya lewat terminal LOAD |
| 🔋 Aki 12 V 8 Ah (sealed) | Menyimpan daya |
| 🔘 Dua MCB | Kiri untuk panel, tengah untuk aki |
| ⬇️ Stepdown 12 V → 5 V | Daya 5 V untuk elektronik, punya layar angka |
| 🧠 ESP32 | Membaca sensor dan mengirim data lewat WiFi |
| 🔀 Multiplekser CD74HC4067 | Memilih satu dari sembilan sensor |
| 📏 ADS1115 | ADC 16-bit, membaca tegangan sensor lewat I2C |
| 👃 9 sensor gas MQ | Mengukur gas |
| 🌡️ DHT22 | Suhu dan kelembapan |
| 🌀 Dua kipas | Mendinginkan komponen di dalam kotak |
| 🍓 Raspberry Pi 3 | Edge computing dan hotspot WiFi untuk ESP32 |

## 🍓 Edge computing (Raspberry Pi 3)

Raspberry Pi 3 di dalam kotak adalah pusat pengolahan lokal alat. Semua layanannya dibungkus dalam kontainer **Docker**.

| Tugas | Keterangan |
|---|---|
| 📶 Hotspot WiFi | Jaringan tempat ESP32 tersambung |
| 🔴 Node-RED | Menerima dan mengalirkan data dari ESP32 |
| 🗄️ Database lokal | Menyimpan data di dalam alat |
| 🤖 Machine learning | Mengolah data sensor di tepi (edge) |
| ☁️ Kirim ke cloud | Meneruskan data ke cloud |

## 👃 Sensor gas

| Sensor | Kanal mux | Gas utama |
|:---:|:---:|---|
| **MQ-2** | C9 | LPG, asap |
| **MQ-3** | C1 | Alkohol |
| **MQ-4** | C2 | Metana |
| **MQ-5** | C3 | LPG, gas alam |
| **MQ-6** | C4 | LPG, butana |
| **MQ-8** | C5 | Hidrogen |
| **MQ-9** | C6 | Karbon monoksida (CO) |
| **MQ-135** | C7 | Amonia, kualitas udara |
| **MQ-136** | C8 | Hidrogen sulfida (H₂S) |

> [!TIP]
> Keluaran analog (AO) tiap sensor melewati pembagi tegangan **11 kΩ** (10 kΩ + 1 kΩ) dan **20 kΩ** sebelum masuk multiplekser, supaya tegangan ke ADS1115 tetap aman.

## 🔋 Sistem daya

```mermaid
flowchart TB
    P["☀️ Panel surya 100 Wp"] -- "MCB kiri" --> C["🔵 Solar charge controller"]
    A["🔋 Aki 12 V 8 Ah"] -- "MCB tengah" --> C
    C -- "terminal LOAD (tanpa MCB)" --> S["⬇️ Stepdown 12 V → 5 V"]
    S --> E["🧠 ESP32"]
    S --> M["🔀 Mux + ADS1115"]
    S --> Q["👃 9 sensor MQ"]
    S --> F["🌀 Dua kipas"]
    E -- "GPIO 33" --> D["🌡️ DHT22"]
```

<table>
<tr>
<td valign="top">

**Pengaturan controller**

| Parameter | Nilai |
|---|---|
| Jenis aki | Sealed |
| Float | 13,7 V |
| Beban putus | 10,7 V |
| Beban sambung lagi | 12,5 V |
| Mode beban | 24H |

</td>
<td valign="top">

**Arti angka di layar**

| Tampilan | Arti |
|---|---|
| 🟢 13,3 V, ikon panel → aki | Panel mengisi aki |
| 🟡 12,1–12,2 V | Alat memakai daya aki |
| 🔴 mendekati 10,7 V | Alat akan diputus |
| ⚫ layar kosong | Cek MCB dan kabel aki |

</td>
</tr>
</table>

MCB: tuas **turun** = daya putus, tuas **naik** = tersambung.

## 🔌 Pengkabelan

| Bagian | Pin ESP32 |
|---|---|
| Multiplekser S0 · S1 · S2 · S3 | `GPIO 25` · `GPIO 26` · `GPIO 27` · `GPIO 14` |
| Keluaran mux (SIG) | ADS1115 kanal `A0` |
| ADS1115 SDA / SCL | `GPIO 21` / `GPIO 22` |
| Alamat ADS1115 | `0x48`, gain ±4,096 V |
| DHT22 data | `GPIO 32` |
| DHT22 VCC | `GPIO 33` |
| ADC cadangan (tanpa ADS1115) | `GPIO 34` |

## 💾 Firmware

File utama: **`smarttps_backend.ino`**

### Kebutuhan

- Arduino IDE dengan board package **ESP32**
- Pustaka dari Library Manager:

| Pustaka | Untuk |
|---|---|
| DHT sensor library + Adafruit Unified Sensor | DHT22 |
| Adafruit ADS1X15 (+ Adafruit BusIO) | ADS1115 |
| MQTT oleh Joel Gaehwiler | MQTT dengan QoS 1 dan Last Will |

### Upload

```text
1. Buka smarttps_backend.ino di Arduino IDE
2. Isi konfigurasi (lihat bagian Konfigurasi)
3. Pilih board ESP32 dan port COM
4. Upload
5. Buka Serial Monitor: 115200 baud, Newline
6. Pastikan muncul: Smart TPS siap (boot #N)
```

<details>
<summary>❗ Upload gagal: <code>Could not open COMx, the port is busy or doesn't exist</code></summary>

<br>

- Pakai kabel USB **data**, bukan kabel khusus charging.
- Cek port di Device Manager, lalu pilih port yang sama di Arduino IDE.
- Pasang driver USB-serial (CP210x atau CH340) bila port tidak muncul.
- Tutup Serial Monitor atau aplikasi lain yang memakai port itu.
- Bila masih gagal, tahan tombol **BOOT** di ESP32 saat muncul `Connecting...`.

</details>

## 🛠️ Konfigurasi

| Konstanta | Keterangan |
|---|---|
| `NODE_ID` | ID node, saat ini `N1` |
| `PAKAI_CLOUDFLARE` | Kirim ke Cloudflare Worker lewat HTTPS |
| `PAKAI_MQTT` | Kirim ke broker MQTT |
| `PAKAI_SHEET` | Kirim ke Google Sheets |
| Nama dan sandi WiFi | Hotspot Raspberry Pi 3 |
| `MQTT_HOST` · `MQTT_PORT` · `MQTT_TLS` | Alamat broker MQTT di jaringan hotspot |
| `CF_URL` · `SHEET_URL` | Alamat tujuan HTTPS |
| `JEDA_KIRIM_MS` | Jeda kirim, `60000` ms |

> [!TIP]
> Tanpa internet, matikan `PAKAI_CLOUDFLARE` dan `PAKAI_SHEET`. Kalau tidak, tiap pengiriman HTTPS menunggu batas waktu 10 detik.

> [!CAUTION]
> **Jangan unggah sandi dan kunci.** Sketch berisi sandi WiFi, kunci kirim Cloudflare, dan kunci Google Sheets. Ganti nilainya dengan placeholder seperti `"ISI_SANDI_WIFI"` sebelum commit, atau pindahkan ke file terpisah yang masuk `.gitignore`. Bila kunci pernah terunggah, buat kunci baru.

## 📦 Format data

### MQTT

| Topik | Isi | QoS | Retained |
|---|---|:---:|:---:|
| `smarttps/N1/data` | Data sensor (JSON) | 1 | ❌ |
| `smarttps/N1/status` | `online` / `offline` (Last Will) | 1 | ✅ |

<details open>
<summary>Contoh pesan <code>smarttps/N1/data</code></summary>

```json
{
  "node": "N1",
  "seq": 128,
  "ts": "2026-12-05T00:00:00Z",
  "rsr0": {
    "mq2": 0.982, "mq3": 1.015, "mq4": 0.997,
    "mq5": 1.003, "mq6": 0.991, "mq8": 1.008,
    "mq9": 0.986, "mq135": 0.874, "mq136": 0.912
  },
  "suhu": 31.4,
  "kelembapan": 72.5
}
```

*Angka di atas hanya contoh.*

</details>

| Kolom | Arti |
|---|---|
| `rsr0` | Rasio Rs/R0. Sekitar **1,0** = udara bersih, **di bawah 1** = ada gas |
| `ts` | `null` bila waktu NTP belum sinkron |
| sensor / DHT22 gagal baca | `null` |

> [!IMPORTANT]
> Pesan MQTT hanya dikirim bila **kesembilan R0** sudah terkalibrasi.

<details>
<summary>Cloudflare (HTTPS)</summary>

<br>

JSON berisi `node`, `boot`, `seq`, `detik`, `ts`, `rssi`, `label`, `t` (suhu), `h` (kelembapan), `v` (9 tegangan AO, volt), dan `rs` (9 nilai Rs, kΩ).

</details>

<details>
<summary>Google Sheets</summary>

<br>

```text
waktu | boot | detik | label | suhu | RH | 9 kolom AO (V) | 9 kolom Rs (kΩ)
```

`boot` = nomor boot, `detik` = detik sejak menyala. Rs kosong berarti AO sensor itu di bawah 0,02 V.

</details>

## 🎯 Kalibrasi R0

R0 adalah hambatan sensor di udara bersih, acuan untuk rasio Rs/R0.

```mermaid
flowchart LR
    A["⏱️ Nyalakan<br/>10 menit"] --> B["🌿 Udara bersih<br/>tanpa alkohol, asap, parfum"]
    B --> C["⌨️ Ketik c"]
    C --> D["📊 120 sampel<br/>± 60 detik"]
    D --> E["✅ 9 R0 tersimpan"]
```

- Hasil benar bila kesembilan sensor punya R0 dan tidak ada tulisan `GAGAL`.
- Baris `TIDAK STABIL` tetap tersimpan, jadi ulangi `c` setelah sensor lebih panas.
- R0 disimpan di memori ESP32 dan tetap ada setelah restart.

## ⌨️ Perintah Serial Monitor

`115200 baud` · `Newline` · ketik satu perintah lalu Enter

| Perintah | Fungsi | |
|:---:|---|:---:|
| `s` | Status WiFi, IP, jumlah kirim berhasil/gagal, waktu NTP, seq, sinyal | 🟢 |
| `i` | Cek ADS1115 (pindai I2C `0x48`–`0x4B`) | 🟢 |
| `t` | Uji multiplekser (bila `PAKAI_UJI_MUX = true`) | 🟢 |
| `l` | Matikan / nyalakan pengiriman | 🟢 |
| `m nama_tes` | Beri label data tes dan kirim satu data. `m` saja = kembali ke udara | 🟢 |
| `c` | Kalibrasi R0, butuh pemanasan 10 menit | 🟠 |
| `C` | Kalibrasi paksa tanpa pemanasan, hanya untuk uji alur data | 🟠 |
| `x` | Hapus semua R0, MQTT berhenti sampai kalibrasi ulang | 🔴 |

🟢 aman kapan saja · 🟠 mengubah kalibrasi · 🔴 menghapus kalibrasi

## ▶️ Menyalakan dan mematikan alat

> [!IMPORTANT]
> Menyalakan selalu **aki dulu, lalu panel surya**.

<table>
<tr>
<td valign="top" width="50%">

**▶️ Menyalakan**

1. Buka pintu kotak dengan kunci
2. Cek kabel, aki, dan bau terbakar
3. Pastikan kedua MCB turun
4. Sambungkan kabel aki bila lepas
5. Naikkan **MCB tengah** (aki)
6. Naikkan **MCB kiri** (panel)
7. Tunggu stepdown dan ESP32 hidup
8. Tunggu **10 menit** sebelum memercayai data
9. Tutup dan kunci pintu

</td>
<td valign="top" width="50%">

**⏹️ Mematikan**

1. Turunkan **MCB kiri** (panel)
2. Turunkan **MCB tengah** (aki)

**🔧 Membongkar kabel**

1. Lepas beban dari terminal LOAD
2. Lepas panel
3. Lepas aki

</td>
</tr>
</table>

Setiap kali alat restart, abaikan data 10 menit pertama.

## 🩺 Masalah umum

<details open>
<summary><b>⚡ Daya dan controller</b></summary>

<br>

| Gejala | Sebab | Tindakan |
|---|---|---|
| Layar controller kosong | MCB aki turun atau kabel aki lepas | Cek MCB dan kabel aki, ukur tegangan |
| Layar menyala, alat mati | Aki pernah turun ke 10,7 V dan belum naik ke 12,5 V, atau mode beban bukan 24H | Tunggu panel mengisi, cek mode beban |
| Nomor boot naik sendiri | Aki rendah atau kabel stepdown longgar | Cek tegangan aki dan kabel |

</details>

<details open>
<summary><b>💬 Pesan di Serial Monitor</b></summary>

<br>

| Pesan | Sebab | Tindakan |
|---|---|---|
| `MQTT: dilewati, R0 belum lengkap` | Belum dikalibrasi atau R0 terhapus | Tunggu 10 menit, lalu `c` |
| `CLOUDFLARE:` / `SHEETS: gagal (kode ...)` | Tidak ada internet atau alamat salah | Cek WiFi, `CF_URL`, `SHEET_URL` |

</details>

<details open>
<summary><b>🔌 Sensor dan kabel</b></summary>

<br>

| Gejala | Sebab | Tindakan |
|---|---|---|
| `DHT22: gagal membaca` | Kabel data atau daya DHT22 | Cek `GPIO 32` dan `GPIO 33` |
| `ADS1115 belum terdeteksi` | Kabel I2C atau alamat | Cek SDA `GPIO 21`, SCL `GPIO 22`, alamat `0x48`, lalu `i` |
| `PERINGATAN: semua kanal 0 V` | Kabel A0, SDA, atau SCL lepas | Periksa kabel, data tidak dikirim selama ini |
| Kolom Rs kosong | Sensor dingin atau AO < 0,02 V | Tunggu pemanasan, cek sensor bila berulang |

</details>

## 🧰 Perawatan dan keselamatan

**Setiap kunjungan**

- [ ] Baca tegangan aki di layar controller dan catat jamnya
- [ ] Periksa kabel longgar, terkelupas, atau bau terbakar
- [ ] Pastikan aki tidak menggembung dan tidak panas
- [ ] Pastikan kedua kipas berputar dan lubang udara terbuka
- [ ] Bersihkan panel surya bila berdebu

> [!WARNING]
> **🔋 Aki**: jangan menghubung singkat terminalnya. Bila aki panas, menggembung, atau berbau, matikan alat dan lepas aki.
>
> **👃 Sensor MQ**: elemen pemanas panas saat menyala, jangan disentuh. Jangan menyemprotkan alkohol atau gas pekat berulang kali kecuali untuk uji.
>
> **🔑 Kunci rahasia**: jangan unggah sandi WiFi dan kunci kirim ke GitHub.

---

## 👤 Penanggung jawab

<div align="center">

**Wahyu**
Perangkat keras dan firmware

Tim SMART-TPS · Politeknik Negeri Lampung

</div>
