// device_2_security.ino — Firmware ESP32-S3 Device 2 (keamanan pintu, stok, dan sterilisasi UV-C)
// Membaca reed switch, PIR, dan HC-SR04; menjalankan safety interlock lokal untuk relay UV-C, LED RGB, dan buzzer.
#include <WiFi.h>
#include <PubSubClient.h>

// Konfigurasi Wi-Fi (isi sesuai SSID & password jaringan lokal sebelum upload)
const char* WIFI_SSID     = "YOUR_WIFI_SSID";
const char* WIFI_PASSWORD = "YOUR_WIFI_PASSWORD";

const char* MQTT_HOST      = "api.pharma.web.id";
const uint16_t MQTT_PORT   = 1883;
const char* MQTT_CLIENT_ID = "ESP32_DEVICE_2";

const char* TOPIC_SENSOR      = "pharma/sensor";
const char* TOPIC_STATUS_D2   = "pharma/device2/status";
const char* TOPIC_STATUS_D1   = "pharma/device1/status";
const char* TOPIC_CONTROL_D2  = "pharma/control/device_2";
const char* TOPIC_CONTROL_UV  = "pharma/control/uv";
const char* TOPIC_CONTROL_LED = "pharma/control/led";

// Pin PCB Device 2 (ESP32-S3)
#define UV_RELAY_PIN  17
#define DOOR_PIN      4
#define PIR_PIN       14
#define TRIG_PIN      2
#define ECHO_PIN      1
#define BUZZER_PIN    21
#define RGB_RED_PIN   42
#define RGB_GREEN_PIN 41
#define RGB_BLUE_PIN  40

#define RELAY_ACTIVE_LOW   true
#define RGB_COMMON_ANODE   true
#define SWAP_GREEN_BLUE    false
#define DOOR_CLOSED_LEVEL  LOW
#define BUZZER_ACTIVE_HIGH true

const unsigned long DOOR_STABLE_TIME    = 500UL;
const unsigned long PIR_DEBOUNCE_MS     = 80UL;
const unsigned long PIR_HOLD_MS         = 0UL;
const unsigned long UV_MAX_RUNTIME      = 300000UL;
const unsigned long ULTRASONIC_INTERVAL = 1000UL;
const unsigned long PUBLISH_INTERVAL    = 2000UL;

WiFiClient espClient;
PubSubClient mqtt(espClient);

bool uvRelayState = false;
bool uvRequested = true;
bool pernahBahaya = false;

bool rawDoorClosed = false;
bool doorClosed = false;
unsigned long doorChangeTime = 0;

bool motionDetected = false;
unsigned long pirHighSince = 0;
unsigned long lastPirMotionMs = 0;
float distanceCM = -1;

// Sinkronisasi suhu & kelembapan ruangan dari Device 1
float suhuRuang = 0.0;
float lembapRuang = 0.0;

bool buzzerState = false;
bool buzzerManualOn = false;
bool buzzerManualOff = false;

bool ledManualRed = false;
String ledStatus = "HIJAU";

unsigned long uvStartTime = 0;
unsigned long lastUltrasonicRead = 0;
unsigned long lastPublish = 0;
unsigned long lastWiFiAttempt = 0;
unsigned long lastMQTTAttempt = 0;
bool needPublish = false;

// Mengambil nilai angka (float) dari teks JSON berdasarkan nama key.
float parseJsonFloat(const String& json, const char* key, float fallback) {
  int idx = json.indexOf(key);
  if (idx < 0) return fallback;
  int colon = json.indexOf(':', idx);
  if (colon < 0) return fallback;
  String val = json.substring(colon + 1);
  val.trim();
  if (val.startsWith("null")) return fallback;
  return val.toFloat();
}

// Mengatur relay UV-C; saat mati pin diubah ke INPUT (high-impedance) agar relay 5V padam penuh dari logika 3,3V.
void setUVRelay(bool state) {
  if (uvRelayState == state) return;
  uvRelayState = state;
  if (state) uvStartTime = millis();

  if (RELAY_ACTIVE_LOW) {
    if (state) {
      pinMode(UV_RELAY_PIN, OUTPUT);
      digitalWrite(UV_RELAY_PIN, LOW);
    } else {
      pinMode(UV_RELAY_PIN, INPUT);
    }
  } else {
    pinMode(UV_RELAY_PIN, OUTPUT);
    digitalWrite(UV_RELAY_PIN, state ? HIGH : LOW);
  }
  Serial.printf("[RELAY UV] -> %s\n", state ? "ON" : "OFF");
}

// Mengatur warna LED RGB common anode (LOW menyala, HIGH padam).
void setRGB(bool red, bool green, bool blue) {
  if (SWAP_GREEN_BLUE) { bool tmp = green; green = blue; blue = tmp; }
  if (RGB_COMMON_ANODE) {
    digitalWrite(RGB_RED_PIN,   red   ? LOW : HIGH);
    digitalWrite(RGB_GREEN_PIN, green ? LOW : HIGH);
    digitalWrite(RGB_BLUE_PIN,  blue  ? LOW : HIGH);
  } else {
    digitalWrite(RGB_RED_PIN,   red   ? HIGH : LOW);
    digitalWrite(RGB_GREEN_PIN, green ? HIGH : LOW);
    digitalWrite(RGB_BLUE_PIN,  blue  ? HIGH : LOW);
  }
}

// Mengatur buzzer interlock (active-high: HIGH berbunyi, LOW mati).
void setBuzzer(bool state) {
  if (buzzerState == state) return;
  buzzerState = state;
  digitalWrite(BUZZER_PIN, BUZZER_ACTIVE_HIGH ? state : !state);
}

// Membaca sensor pintu reed switch dengan debounce 500 ms saat pintu kembali tertutup.
void readDoorSensor() {
  unsigned long nowMs = millis();
  bool reading = (digitalRead(DOOR_PIN) == DOOR_CLOSED_LEVEL);
  if (reading != rawDoorClosed) {
    rawDoorClosed = reading;
    doorChangeTime = nowMs;
  }
  if (!rawDoorClosed) {
    if (doorClosed) Serial.println("PINTU: TERBUKA");
    doorClosed = false;
  } else if (nowMs - doorChangeTime >= DOOR_STABLE_TIME) {
    if (!doorClosed) Serial.println("PINTU: TERTUTUP");
    doorClosed = true;
  }
}

// Membaca sensor gerak PIR dengan debounce 80 ms untuk mencegah pemicu palsu.
void readPIRSensor() {
  unsigned long nowMs = millis();
  if (digitalRead(PIR_PIN) == HIGH) {
    if (pirHighSince == 0) pirHighSince = nowMs;
    if (nowMs - pirHighSince >= PIR_DEBOUNCE_MS) {
      if (!motionDetected) Serial.println("PIR: GERAKAN TERDETEKSI");
      motionDetected = true;
      lastPirMotionMs = nowMs;
    }
  } else {
    pirHighSince = 0;
    if (motionDetected && (nowMs - lastPirMotionMs >= PIR_HOLD_MS)) {
      motionDetected = false;
      Serial.println("PIR: KOSONG");
    }
  }
}

// Mengukur jarak tumpukan obat (2-400 cm) memakai ultrasonik HC-SR04 tiap 1 detik.
void readUltrasonicSensor() {
  if (millis() - lastUltrasonicRead < ULTRASONIC_INTERVAL) return;
  lastUltrasonicRead = millis();
  digitalWrite(TRIG_PIN, LOW);  delayMicroseconds(2);
  digitalWrite(TRIG_PIN, HIGH); delayMicroseconds(10);
  digitalWrite(TRIG_PIN, LOW);
  unsigned long dur = pulseIn(ECHO_PIN, HIGH, 25000UL);
  if (dur > 0) {
    float cm = dur * 0.0343f / 2.0f;
    if (cm >= 2.0f && cm <= 400.0f) distanceCM = cm;
  }
}

// Menjalankan safety interlock lokal: pintu terbuka atau ada gerakan langsung mematikan UV-C.
void updateOutputs() {
  bool bahaya = !doorClosed || motionDetected;

  if (bahaya) {
    pernahBahaya = true;
    if (uvRelayState) Serial.println("[INTERLOCK] UV MATI OTOMATIS!");
    uvRequested = false;
    setUVRelay(false);
    setRGB(true, false, false);
    ledStatus = "MERAH";
    setBuzzer(!buzzerManualOff);
    return;
  }

  if (pernahBahaya) {
    pernahBahaya = false;
    uvRequested = true;
  }

  setBuzzer(buzzerManualOn);

  if (uvRelayState && millis() - uvStartTime >= UV_MAX_RUNTIME) {
    uvRequested = false;
    Serial.println("[UV] Batas 5 menit selesai -> OFF");
  }

  setUVRelay(uvRequested && !ledManualRed);

  if (ledManualRed) {
    setRGB(true, false, false);
    ledStatus = "MERAH";
  } else {
    setRGB(false, true, false);
    ledStatus = "HIJAU";
  }
}

// Menerima pesan MQTT: salinan suhu/RH dari Device 1 serta perintah kontrol UV, LED, dan buzzer.
void mqttCallback(char* topic, byte* payload, unsigned int length) {
  String t = String(topic);
  String msg;
  for (unsigned int i = 0; i < length; i++) msg += (char)payload[i];
  msg.trim();

  // Ambil suhu & kelembapan dari Device 1 tanpa cetak log spam
  if (t == TOPIC_STATUS_D1) {
    suhuRuang   = parseJsonFloat(msg, "\"suhu\"", suhuRuang);
    lembapRuang = parseJsonFloat(msg, "\"kelembapan\"", lembapRuang);
    return;
  }

  String up = msg;
  up.toUpperCase();

  Serial.printf("[MQTT IN] %s -> %s\n", t.c_str(), msg.c_str());

  bool isOn  = up.indexOf(":1") >= 0 || up.indexOf(": 1") >= 0 || up.indexOf("TRUE") >= 0 ||
               up.endsWith("_ON") || up == "ON" || up == "START";
  bool isOff = up.indexOf(":0") >= 0 || up.indexOf(": 0") >= 0 || up.indexOf("FALSE") >= 0 ||
               up.endsWith("_OFF") || up == "OFF" || up == "STOP";

  bool isUV     = (t == TOPIC_CONTROL_UV)  || up.indexOf("\"UV\"") >= 0  || up.indexOf("UV_") >= 0  || up.indexOf("STERILISASI") >= 0 || up == "START" || up == "STOP";
  bool isLED    = (t == TOPIC_CONTROL_LED) || up.indexOf("\"LED\"") >= 0 || up.indexOf("LED_") >= 0;
  bool isBuzzer = up.indexOf("\"BUZZER\"") >= 0 || up.indexOf("BUZZER_") >= 0;

  if (isUV) {
    if (isOn) {
      if (!doorClosed || motionDetected) {
        uvRequested = false;
        Serial.println("[CMD] UV DITOLAK: Pintu buka / PIR gerak");
      } else if (!uvRequested) {
        uvRequested = true;
        Serial.println("[CMD] UV -> ON");
      }
    } else if (isOff && uvRequested) {
      uvRequested = false;
      Serial.println("[CMD] UV -> OFF");
    }
    needPublish = true;
  } else if (isLED) {
    if (isOn) ledManualRed = true;
    else if (isOff) ledManualRed = false;
    needPublish = true;
  } else if (isBuzzer) {
    if (up.indexOf("AUTO") >= 0) { buzzerManualOn = false; buzzerManualOff = false; }
    else if (isOn)  { buzzerManualOn = true;  buzzerManualOff = false; }
    else if (isOff) { buzzerManualOn = false; buzzerManualOff = true;  }
    needPublish = true;
  }
}

// Menghubungkan ulang Wi-Fi secara non-blocking setiap 15 detik bila terputus.
void connectWiFi() {
  if (WiFi.status() == WL_CONNECTED) return;
  if (millis() - lastWiFiAttempt < 15000UL) return;
  lastWiFiAttempt = millis();
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
}

// Menyambung ke broker MQTT setiap 4 detik dan berlangganan topik kontrol serta status Device 1.
void connectMQTT() {
  if (WiFi.status() != WL_CONNECTED || mqtt.connected()) return;
  if (millis() - lastMQTTAttempt < 4000UL) return;
  lastMQTTAttempt = millis();

  if (mqtt.connect(MQTT_CLIENT_ID)) {
    Serial.println("MQTT TERHUBUNG");
    mqtt.subscribe(TOPIC_CONTROL_D2);
    mqtt.subscribe(TOPIC_CONTROL_UV);
    mqtt.subscribe(TOPIC_CONTROL_LED);
    mqtt.subscribe(TOPIC_STATUS_D1);
    needPublish = true;
  } else {
    Serial.printf("MQTT GAGAL rc=%d\n", mqtt.state());
  }
}

// Mengirim status pintu, PIR, jarak stok, UV-C, dan LED ke pharma/sensor dan pharma/device2/status.
void publishStatus() {
  if (!mqtt.connected()) return;
  int doorOpenVal = doorClosed ? 0 : 1;
  int pirVal      = motionDetected ? 1 : 0;
  int uvVal       = uvRelayState ? 1 : 0;
  int ledVal      = (ledStatus == "MERAH" || ledStatus == "UNGU") ? 1 : 0;

  String payload = "{";
  payload += "\"device_id\":\"device_2\",";
  payload += "\"status\":\"ONLINE\",";
  if (suhuRuang > 0.0) {
    payload += "\"suhu\":" + String(suhuRuang, 1) + ",";
    payload += "\"kelembapan\":" + String(lembapRuang, 1) + ",";
  }
  payload += "\"status_pintu\":" + String(doorOpenVal) + ",";
  payload += "\"deteksi_gerak\":" + String(pirVal) + ",";
  payload += "\"gerakan\":" + String(pirVal) + ",";
  payload += "\"jarak_stok\":" + (distanceCM >= 0 ? String(distanceCM, 1) : String("0.0")) + ",";
  payload += "\"status_uv\":" + String(uvVal) + ",";
  payload += "\"status_led\":" + String(ledVal) + ",";
  payload += "\"status_buzzer\":" + String(buzzerState ? 1 : 0) + ",";
  payload += "\"warna_led\":\"" + ledStatus + "\",";
  payload += "\"alarm\":" + String((!doorClosed || motionDetected) ? "true" : "false");
  payload += "}";

  mqtt.publish(TOPIC_SENSOR, payload.c_str());
  mqtt.publish(TOPIC_STATUS_D2, payload.c_str(), true);

  Serial.printf("[D2] Pin4:%d | Pintu:%s | PIR:%s | UV:%s | LED:%s | Jarak:%.1fcm\n",
                digitalRead(DOOR_PIN),
                doorClosed ? "TUTUP" : "BUKA",
                motionDetected ? "GERAK" : "KOSONG",
                uvRelayState ? "ON" : "OFF",
                ledStatus.c_str(),
                distanceCM);
}

// Inisialisasi pin dalam kondisi aman (UV mati, LED hijau) lalu mulai koneksi Wi-Fi dan MQTT.
void setup() {
  Serial.begin(115200);
  uvRelayState = true;
  setUVRelay(false);

  pinMode(DOOR_PIN, INPUT_PULLUP);
  pinMode(PIR_PIN, INPUT_PULLDOWN);
  pinMode(TRIG_PIN, OUTPUT);
  pinMode(ECHO_PIN, INPUT);
  pinMode(BUZZER_PIN, OUTPUT);
  pinMode(RGB_RED_PIN, OUTPUT);
  pinMode(RGB_GREEN_PIN, OUTPUT);
  pinMode(RGB_BLUE_PIN, OUTPUT);

  digitalWrite(TRIG_PIN, LOW);
  digitalWrite(BUZZER_PIN, BUZZER_ACTIVE_HIGH ? LOW : HIGH);
  setRGB(false, true, false);

  WiFi.mode(WIFI_STA);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);

  mqtt.setServer(MQTT_HOST, MQTT_PORT);
  mqtt.setCallback(mqttCallback);
  mqtt.setBufferSize(768);
}

// Loop utama tiap 20 ms: baca sensor, jalankan interlock, lalu publish instan bila ada perubahan.
void loop() {
  connectWiFi();
  connectMQTT();
  if (mqtt.connected()) mqtt.loop();

  bool prevDoor = doorClosed;
  bool prevPir  = motionDetected;
  bool prevUv   = uvRelayState;

  readDoorSensor();
  readPIRSensor();
  readUltrasonicSensor();
  updateOutputs();

  if (needPublish || doorClosed != prevDoor || motionDetected != prevPir || uvRelayState != prevUv) {
    needPublish = false;
    lastPublish = millis();
    publishStatus();
  } else if (millis() - lastPublish >= PUBLISH_INTERVAL) {
    lastPublish = millis();
    publishStatus();
  }

  delay(20);
}
