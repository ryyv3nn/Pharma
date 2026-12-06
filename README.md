# Pharma Medic

> **Smart Pharmaceutical & Vaccine Cold Storage IoT Monitoring**  
> Sistem pemantauan telemetri cold chain dan sterilisasi ruang UV-C gudang farmasi berbasis Internet of Things (IoT).

[![Release](https://img.shields.io/github/v/release/ryyv3nn/Pharma?style=flat-square&color=0E555A)](https://github.com/ryyv3nn/Pharma/releases/latest)
[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?style=flat-square&logo=flutter)](https://flutter.dev)
[![FastAPI](https://img.shields.io/badge/FastAPI-Python-009688?style=flat-square&logo=fastapi)](https://fastapi.tiangolo.com)
[![ESP32-S3](https://img.shields.io/badge/Hardware-ESP32--S3-E7352C?style=flat-square&logo=espressif)](./hardware)

---

## Ringkasan Proyek

**Pharma Medic** memantau kestabilan satu ruang penyimpanan vaksin/farmasi (*cold storage* `2–8 °C`, kelembapan `35–60 %`, kadar gas `< 50 ppm`, pencahayaan `< 300 Lux`) serta keamanan sterilisasi sinar UV-C. Sensor dibagi ke dua mikrokontroler **ESP32-S3** (**Device 1** untuk iklim/gas/cahaya dan **Device 2** untuk pintu/PIR/stok/UV-C) yang berkomunikasi melalui **MQTT (Mosquitto)** menuju **FastAPI + MySQL** pada Azure Cloud VPS (4-Node Docker), lalu dipantau secara *real-time* dari **Aplikasi Android (Flutter)** dan **Web Admin Dashboard**.

---

## Fitur Utama

- **Real-time Telemetry & Alarm**: Twin Climate Gauges suhu & kelembapan, deteksi gas/asap (MQ-2), intensitas cahaya (LDR), status pintu (*reed switch*), gerak manusia (PIR), estimasi stok (HC-SR04), serta kontrol aktuator dua arah (Kipas, Pompa Air Mini, Sirine Buzzer + Mute, Lampu UV-C dengan *Safety Interlock*, LED RGB).
- **Sinkronisasi Ambang Batas Dinamis**: Perubahan batas suhu, kelembapan, dan gas di Pengaturan tersimpan di MySQL dan dipublikasikan lewat MQTT *retained* (`pharma/config/thresholds`) ke seluruh HP dan ESP32 Device 1.
- **Digital Twin 3D & Denah 2D**: Model 3D gudang (`model_3d_v3.glb`, 3 rak 2 alas + pintu ganda solid) dan tampilan Denah 2D.
- **Web Admin Dashboard & Cloud 4-Node**: Pemantauan cluster 4-Node Docker (FastAPI + Caddy SSL, MySQL 8.0, Mosquitto MQTT, Auto-Backup/Restore Watcher), kartu live in-memory (`/sensor/latest`), manajemen operator, simulator perangkat, API Tester, serta ekspor CSV.
- **Riwayat Log & Smart Throttling**: Simpan riwayat ke MySQL tiap 60 detik saat stabil dan instan saat terjadi perubahan status/lonjakan sensor, dilengkapi grafik tren serta ekspor `.csv`.
- **Keamanan Login & OTA Update**: Hashing PBKDF2-HMAC-SHA256 (200.000 iterasi), token HMAC-SHA256 di *Android Keystore*, rate-limit anti brute-force, login biometrik sidik jari, dan OTA Update APK dari GitHub Releases.

---

## Tech Stack

| Komponen | Teknologi |
|---|---|
| **Mobile App** | Flutter (Dart ^3.13), `provider`, `mqtt_client`, `syncfusion_flutter_gauges`, `fl_chart`, `model_viewer_plus`, `flutter_secure_storage`, `local_auth` |
| **Backend & Web** | FastAPI (Python), MySQL 8.0, Eclipse Mosquitto MQTT (`:1883` TCP & `:9001` WSS), Caddy SSL, Cloudflare DNS Only, HTML/JS Dashboard |
| **Hardware (IoT)** | Dual ESP32-S3 (`DHT22`, `MQ-2`, `LDR`, `PIR HC-SR501`, `Reed Switch LM393`, `HC-SR04`, Relay Kipas/Pompa/UV-C, Buzzer, LED RGB) |
| **Cloud / Infra** | Azure VPS Docker-in-Docker 4-Node (Node 1 FastAPI + Caddy + Portainer, Node 2 MySQL, Node 3 Mosquitto, Node 4 Auto-Backup Watcher) |

---

## Struktur Proyek

```text
Pharma/
├── assets/
│   ├── fonts/                       # Font lokal Plus Jakarta Sans & subset Phosphor Icons
│   ├── images/                      # Denah ruang vaksin & aset gambar
│   └── models/                      # Model 3D gudang (model_3d_v3.glb)
├── backend/
│   ├── .env.example                 # Contoh konfigurasi environment backend
│   ├── dashboard.html               # Web Admin Panel & Live Dashboard
│   └── main.py                      # REST API FastAPI & MQTT-MySQL bridge
├── docs/
│   └── diagrams/                    # Diagram arsitektur, activity & flowchart (.drawio/.png)
├── hardware/
│   ├── README.md                    # Pemetaan pin GPIO & daftar library Arduino
│   ├── device_1_climate/            # Firmware ESP32-S3 Device 1 (DHT22, MQ-2, LDR, Kipas, Pompa)
│   │   └── device_1_climate.ino
│   └── device_2_security/           # Firmware ESP32-S3 Device 2 (Reed, PIR, HC-SR04, UV-C Interlock)
│       └── device_2_security.ino
├── lib/                             # Source code aplikasi Flutter
│   ├── models/                      # Model data sensor & payload
│   ├── providers/                   # State management (MQTT + REST + thresholds + history)
│   ├── services/                    # Klien HTTP, MQTT, storage terenkripsi, OTA updater
│   ├── theme/                       # Token warna & tipografi
│   ├── views/                       # Layar dashboard, realtime, riwayat, 3D, pengaturan
│   └── widgets/                     # Grafik, toast, shimmer, dekorasi UI
├── scripts/
│   ├── generate_denah.py            # Generator aset denah ruang vaksin 2D
│   └── simulator.py                 # Simulator telemetri MQTT dua node
├── test/                            # Unit & widget tests Flutter
└── pubspec.yaml                     # Manifest & dependensi Flutter
```

Alur data singkat:

```text
ESP32 (D1 & D2) ──MQTT (:1883)──▶ Mosquitto ──▶ FastAPI ──(60s throttle)──▶ MySQL 8.0
        │                              │             └─(RAM /sensor/latest)──▶ Web Dashboard
        └─────────MQTT stream──────────┴──▶ Flutter App ◀────REST HTTPS───────┘
                                               │
                             perintah aktuator ┴──▶ pharma/control/...
```

---

## Panduan Instalasi & Menjalankan

### 1. Firmware Hardware (ESP32-S3)
1. Buka `hardware/device_1_climate/device_1_climate.ino` atau `hardware/device_2_security/device_2_security.ino` di Arduino IDE.
2. Instal board **ESP32S3 Dev Module** serta pustaka `PubSubClient` dan `DHT sensor library`.
3. Ubah `WIFI_SSID` dan `WIFI_PASSWORD` sesuai jaringan lokal, lalu upload ke board (lihat detail pinout di [`hardware/README.md`](./hardware/README.md)).

### 2. Aplikasi Mobile (Flutter)
```bash
git clone https://github.com/ryyv3nn/Pharma.git
cd Pharma
flutter pub get
flutter run
```
Aplikasi secara bawaan terhubung ke server cloud (`api.pharma.web.id` dengan fallback IP VPS). Untuk pengujian lokal via USB:
```bash
adb reverse tcp:8001 tcp:8001
adb reverse tcp:1883 tcp:1883
```

### 3. Backend FastAPI
Salin `backend/.env.example` menjadi `backend/.env` (isi `DB_HOST`, `DB_USER`, `DB_PASS`, `DB_NAME`, `MQTT_HOST`, `PHARMA_SECRET_KEY`), lalu jalankan:
```bash
uvicorn backend.main:app --host 0.0.0.0 --port 8001
```

### 4. Simulator Perangkat (Opsional)
```bash
uv run --with paho-mqtt python scripts/simulator.py
```

---

## Pengembang

- **Pengembang**: Fabian Hendriyansah (Kelompok 3 — Teknik Komputer, Politeknik Negeri Jember)
- **Repositori**: [https://github.com/ryyv3nn/Pharma](https://github.com/ryyv3nn/Pharma)
