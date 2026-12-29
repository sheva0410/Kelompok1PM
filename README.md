<div align="center">

# 🗑️ SMART-TPS V2

**Pengembangan Sistem Monitoring dan Peringatan Dini Tingkat Bau di Tempat Pembuangan Sampah Menggunakan Sensor Gas Cerdas Berbasis Kecerdasan Buatan**

![ESP32](https://img.shields.io/badge/ESP32-Arduino-00979D?style=flat-square&logo=arduino&logoColor=white)
![MQTT](https://img.shields.io/badge/MQTT-QoS_1-660066?style=flat-square&logo=mqtt&logoColor=white)
![K-Means](https://img.shields.io/badge/AI-K--Means-f7931e?style=flat-square)
![n8n](https://img.shields.io/badge/notifikasi-n8n-EA4B71?style=flat-square&logo=n8n&logoColor=white)

*Proyek capstone Kelompok 1 · Politeknik Negeri Lampung*

</div>

---

## 📖 Deskripsi

SMART-TPS V2 adalah pengembangan dari SMART-TPS versi sebelumnya yang hanya memakai satu *node*. Pada versi ini, **empat *node*** dipasang di titik berbeda di sekitar TPS.

Setiap *node* membaca **9 sensor gas MQ** serta **suhu dan kelembapan** (DHT22), lalu mengirim datanya ke *server* melalui **MQTT**. *Server* menentukan tingkat bau tiap *node* (**rendah / sedang / tinggi**) berdasarkan *centroid* **K-Means** terdekat. Hasilnya ditampilkan di *dashboard web* dan aplikasi *mobile*, sementara peringatan dikirim melalui **n8n**.

## ⚙️ Alur sistem

```mermaid
flowchart LR
    N["📟 4 node sensor<br/>(ESP32 + 9 MQ + DHT22)"] -- "MQTT" --> S["🖥️ Server"]
    S --> AI["🧠 Klasifikasi K-Means<br/>rendah / sedang / tinggi"]
    AI --> W["🌐 Dashboard web"]
    AI --> M["📱 Aplikasi mobile"]
    AI --> A["🔔 Notifikasi n8n"]
```

## 📂 Struktur repositori

```text
Kelompok1PM/
├── README.md
└── IoT/                                         # Perangkat keras & firmware
    ├── README IOT.md                            # Dokumentasi lengkap alat
    ├── Panduan Penggunaan Alat SMART-TPS V2.pdf # Panduan pengguna
    ├── arsitektur wiring/                       # Gambar pengkabelan
    └── kode alat/
        └── smart_tps_node.txt                   # Firmware ESP32
```

## 📚 Dokumentasi

| Bagian | Dokumen |
| --- | --- |
| Perangkat keras & firmware | [IoT/README IOT.md](IoT/README%20IOT.md) |
| Panduan penggunaan alat | [Panduan Penggunaan Alat SMART-TPS V2.pdf](IoT/Panduan%20Penggunaan%20Alat%20SMART-TPS%20V2.pdf) |
| Pengkabelan | [Arsitektur kabel](IoT/arsitektur%20wiring/Arsitektur%20kabel.png) · [Wiring di dalam kotak](IoT/arsitektur%20wiring/arsitektur%20wiring%20di%20dalam%20kotak.png) |
| Firmware ESP32 | [smart_tps_node.txt](IoT/kode%20alat/smart_tps_node.txt) |

## 👥 Tim

| Nama | Peran |
| --- | --- |
| Intan Nabila | Project Manager |
| Wahyu Tirta Wardana | Hardware & Firmware |
| Naufal Alfathan Hafizh | Backend & Cloud |
| Ragil Afda Tripradana | AI / Data |
| Arya Sheva Putra Wijaya | Frontend Web & Mobile |
