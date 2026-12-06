# Firmware Hardware ESP32-S3 — Pharma Medic

Folder ini berisi source code firmware fisik untuk kedua node mikrokontroler **ESP32-S3** pada satu ruangan penyimpanan vaksin/farmasi.

> **Keamanan:** Isi `WIFI_SSID` dan `WIFI_PASSWORD` lokal sebelum upload melalui Arduino IDE. Jangan commit kredensial Wi-Fi asli ke repositori publik.

## Struktur Folder
- `device_1_climate/device_1_climate.ino` — Node 1 (Pemantauan suhu, kelembapan, gas/asap, cahaya, kontrol kipas, pompa air mini, buzzer, serta sinkronisasi threshold retained MQTT).
- `device_2_security/device_2_security.ino` — Node 2 (Keamanan pintu reed switch, sensor gerak PIR, sensor stok ultrasonik HC-SR04, kontrol relay lampu UV-C dengan *safety interlock*, LED RGB status, dan buzzer).

## Pustaka Arduino IDE
- Board: **ESP32S3 Dev Module** (`esp32` by Espressif Systems)
- Library:
  - `PubSubClient` (by Nick O'Leary)
  - `DHT sensor library` (by Adafruit) — khusus Device 1

## Pemetaan Pin GPIO

### Device 1 (`device_1_climate`)
| Komponen | Pin GPIO | Catatan |
|---|---|---|
| Sensor Gas MQ-2 | `GPIO 1` (ADC1) | Warmup 20 detik, konfirmasi 1,5 detik |
| Sensor Cahaya LDR | `GPIO 2` (ADC1) | Kurva kuadrat ke skala Lux (`LDR_INVERT = false`) |
| Sensor Suhu & RH DHT22 | `GPIO 7` | Pembacaan suhu (`2–8 °C`) & kelembapan (`35–60%`) |
| Relay Pompa Air Mini | `GPIO 8` | Active-low, ON `< HUM_MIN`, OFF `>= HUM_MIN + 5`, maks 10 dtk |
| Relay Kipas DC 5V | `GPIO 16` | Active-low, ON saat alarm gas (`> GAS_MAX_PPM`) |
| Buzzer Alarm | `GPIO 21` | Active-high, mendukung mute jarak jauh (`alarmMuted`) |

### Device 2 (`device_2_security`)
| Komponen | Pin GPIO | Catatan |
|---|---|---|
| Ultrasonik HC-SR04 | `GPIO 2` (TRIG), `GPIO 1` (ECHO) | Jarak tumpukan stok obat (`2–400 cm`) |
| Reed Switch Pintu (LM393) | `GPIO 4` | `INPUT_PULLUP`, `DOOR_CLOSED_LEVEL = LOW` |
| Sensor Gerak PIR HC-SR501 | `GPIO 14` | `INPUT_PULLDOWN`, debounce 80 ms |
| Relay Lampu UV-C | `GPIO 17` | Active-low + 2× dioda `1N4148` seri; `pinMode(INPUT)` saat OFF |
| Buzzer Interlock | `GPIO 21` | Active-high |
| LED RGB (Common Anode) | `GPIO 42` (R), `41` (G), `40` (B) | `SWAP_GREEN_BLUE = false`; Hijau aman, Merah bahaya/UV |
