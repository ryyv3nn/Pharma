// device_1_climate.ino — Firmware ESP32-S3 Device 1 (iklim, gas, dan cahaya)
// Membaca DHT22, MQ-2, dan LDR; mengendalikan kipas, pompa air mini, dan buzzer lewat MQTT.
#include <WiFi.h>
#include <PubSubClient.h>
#include <DHT.h>
#include <math.h>

// Konfigurasi Wi-Fi (isi sesuai SSID & password jaringan lokal sebelum upload)
const char* WIFI_SSID     = "YOUR_WIFI_SSID";
const char* WIFI_PASSWORD = "YOUR_WIFI_PASSWORD";

const char* MQTT_HOST      = "api.pharma.web.id";
const uint16_t MQTT_PORT   = 1883;
const char* MQTT_CLIENT_ID = "ESP32_DEVICE_1";

const char* TOPIC_SENSOR         = "pharma/sensor";
const char* TOPIC_STATUS         = "pharma/device1/status";
const char* TOPIC_DEVICE2_STATUS = "pharma/device2/status";
const char* TOPIC_CONTROL        = "pharma/control/device_1";
const char* TOPIC_BUZZER         = "pharma/control/buzzer";
const char* TOPIC_FAN            = "pharma/control/fan";
const char* TOPIC_PUMP           = "pharma/control/pump";
const char* TOPIC_THRESHOLDS     = "pharma/config/thresholds";

// Pin PCB Device 1 (ESP32-S3)
#define MQ2_PIN        1
#define LDR_PIN        2
#define BUZZER_PIN     21
#define FAN_RELAY_PIN  16
#define PUMP_RELAY_PIN 8
#define DHT_PIN        7
#define DHT_TYPE       DHT22

#define RELAY_ON   LOW
#define RELAY_OFF  HIGH
#define BUZZER_ON  HIGH
#define BUZZER_OFF LOW

// Threshold dinamis (otomatis sinkron dengan Mobile & Backend via MQTT retained)
float TEMP_MIN    = 2.0;
float TEMP_MAX    = 8.0;
float HUM_MIN     = 35.0;
float HUM_MAX     = 60.0;
float GAS_MAX_PPM = 50.0;
const float LUX_MAX = 300.0;

const bool LDR_INVERT = false;

DHT dht(DHT_PIN, DHT_TYPE);
WiFiClient espClient;
PubSubClient mqtt(espClient);

float temperature = NAN;
float humidity = NAN;
float gasPPM = 0;
float lux = 0;
int mq2Raw = 0;
int ldrRaw = 0;
bool dhtValid = false;

bool alarmTemperature = false;
bool alarmHumidity = false;
bool alarmGas = false;
bool alarmLight = false;
bool alarmDevice2 = false;
bool alarmActive = false;

// -1 = AUTO, 0 = OFF manual sementara, 1 = ON manual
int fanMode = -1;
int pumpMode = -1;
int buzzerMode = -1;
bool alarmMuted = false;

bool fanState = false;
bool pumpState = false;
bool buzzerState = false;
bool needPublish = false;

unsigned long lastSensorRead = 0;
unsigned long lastPublish = 0;
unsigned long lastMqttTry = 0;
unsigned long gasWarmupStart = 0;
unsigned long gasConfirmStart = 0;
unsigned long pumpStartTime = 0;

const unsigned long SENSOR_INTERVAL  = 2500;
const unsigned long PUBLISH_INTERVAL = 2000;
const unsigned long GAS_WARMUP_TIME  = 20000;
const unsigned long GAS_CONFIRM_TIME = 1500;  // Gas > GAS_MAX_PPM tahan 1,5 detik -> Kipas ON
const unsigned long PUMP_MAX_RUNTIME = 10000; // Pompa max 10 detik

bool gasWarmupComplete = false;
bool gasDetectionPending = false;
bool pumpTimedOut = false;
bool prevAlarmGas = false;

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

// Memperbarui status alarm suhu, kelembapan, gas, cahaya, dan alarm gabungan.
void updateAlarmFlags() {
  alarmTemperature = dhtValid && (temperature < TEMP_MIN || temperature > TEMP_MAX);
  alarmHumidity    = dhtValid && (humidity < HUM_MIN || humidity > HUM_MAX);
  if (gasWarmupComplete && gasPPM <= GAS_MAX_PPM) {
    gasDetectionPending = false;
    alarmGas = false;
  }
  alarmLight  = lux > LUX_MAX;
  alarmActive = alarmTemperature || alarmHumidity || alarmGas || alarmLight || alarmDevice2;
}

// Mengatur relay kipas DC (active-low: LOW menyala, HIGH mati).
void setFan(bool state) {
  fanState = state;
  digitalWrite(FAN_RELAY_PIN, state ? RELAY_ON : RELAY_OFF);
}

// Mengatur relay pompa air mini dan mencatat waktu mulai nyala untuk batas 10 detik.
void setPump(bool state) {
  if (state && !pumpState) pumpStartTime = millis();
  pumpState = state;
  digitalWrite(PUMP_RELAY_PIN, state ? RELAY_ON : RELAY_OFF);
}

// Mengatur buzzer alarm (active-high: HIGH berbunyi, LOW mati).
void setBuzzer(bool state) {
  buzzerState = state;
  digitalWrite(BUZZER_PIN, state ? BUZZER_ON : BUZZER_OFF);
}

// Menghubungkan ESP32 ke jaringan Wi-Fi dengan batas tunggu 15 detik.
void connectWiFi() {
  if (WiFi.status() == WL_CONNECTED) return;
  WiFi.mode(WIFI_STA);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  Serial.print("WiFi...");
  unsigned long t0 = millis();
  while (WiFi.status() != WL_CONNECTED && millis() - t0 < 15000) {
    delay(400);
    Serial.print(".");
  }
  Serial.println(WiFi.status() == WL_CONNECTED ? " OK (" + WiFi.localIP().toString() + ")" : " GAGAL");
}

// Menerima pesan MQTT: sinkron threshold retained, alarm Device 2, dan perintah kontrol aktuator.
void mqttCallback(char* topic, byte* payload, unsigned int length) {
  String msg;
  for (unsigned int i = 0; i < length; i++) msg += (char)payload[i];
  msg.trim();
  String up = msg;
  up.toUpperCase();
  String t = String(topic);

  if (t == TOPIC_THRESHOLDS) {
    float tMin = parseJsonFloat(msg, "\"temp_min\"", TEMP_MIN);
    float tMax = parseJsonFloat(msg, "\"temp_max\"", TEMP_MAX);
    float hMin = parseJsonFloat(msg, "\"hum_min\"", HUM_MIN);
    float hMax = parseJsonFloat(msg, "\"hum_max\"", HUM_MAX);
    float gMax = parseJsonFloat(msg, "\"gas_max\"", GAS_MAX_PPM);
    if (tMin < tMax) { TEMP_MIN = tMin; TEMP_MAX = tMax; }
    if (hMin < hMax) { HUM_MIN = hMin; HUM_MAX = hMax; }
    if (gMax > 0.0f) { GAS_MAX_PPM = gMax; }
    Serial.printf("[THRESHOLD] T:%.1f-%.1fC | RH:%.0f-%.0f%% | Gas:%.0fppm\n",
                  TEMP_MIN, TEMP_MAX, HUM_MIN, HUM_MAX, GAS_MAX_PPM);
    updateAlarmFlags();
    needPublish = true;
    return;
  }

  if (t == TOPIC_DEVICE2_STATUS) {
    alarmDevice2 =
      up.indexOf("\"ALARM\":TRUE") >= 0 ||
      up.indexOf("\"ALARM\":\"ACTIVE\"") >= 0 ||
      up.indexOf("\"STATUS\":\"ALARM\"") >= 0;
    updateAlarmFlags();
    return;
  }

  bool isOn   = up.indexOf(":1") >= 0 || up.indexOf(": 1") >= 0 || up.indexOf("TRUE") >= 0 || up.endsWith("_ON") || up == "ON";
  bool isOff  = up.indexOf(":0") >= 0 || up.indexOf(": 0") >= 0 || up.indexOf("FALSE") >= 0 || up.endsWith("_OFF") || up == "OFF";
  bool isAuto = up.indexOf("AUTO") >= 0;

  if (up.indexOf("AUTO_CLIMATE") >= 0 || up.indexOf("AUTO_MODE") >= 0) {
    if (isOn) {
      fanMode = -1; pumpMode = -1; buzzerMode = -1;
      alarmMuted = false; pumpTimedOut = false;
      Serial.println("[CMD] AUTO_CLIMATE -> AUTO");
    }
  } else if (up == "ALL_ON") {
    fanMode = 1; pumpMode = 1; buzzerMode = 1; alarmMuted = false; pumpTimedOut = false;
    Serial.println("[CMD] ALL -> ON");
  } else if (up == "ALL_OFF") {
    fanMode = 0; pumpMode = 0; buzzerMode = 0; alarmMuted = true;
    Serial.println("[CMD] ALL -> OFF");
  } else if (up == "ALL_AUTO") {
    fanMode = -1; pumpMode = -1; buzzerMode = -1; alarmMuted = false; pumpTimedOut = false;
    Serial.println("[CMD] ALL -> AUTO");
  } else if (t == TOPIC_FAN || up.indexOf("\"FAN\"") >= 0 || up.indexOf("\"KIPAS\"") >= 0 || up.indexOf("FAN_") >= 0) {
    if (isAuto) fanMode = -1;
    else if (isOn) fanMode = 1;
    else if (isOff) fanMode = 0;
    Serial.printf("[CMD] Fan -> %s\n", fanMode == 1 ? "ON" : (fanMode == 0 ? "OFF" : "AUTO"));
  } else if (t == TOPIC_PUMP || up.indexOf("\"PUMP\"") >= 0 || up.indexOf("\"POMPA\"") >= 0 || up.indexOf("PUMP_") >= 0) {
    if (isAuto) { pumpMode = -1; pumpTimedOut = false; }
    else if (isOn) { pumpMode = 1; pumpTimedOut = false; }
    else if (isOff) pumpMode = 0;
    Serial.printf("[CMD] Pump -> %s\n", pumpMode == 1 ? "ON" : (pumpMode == 0 ? "OFF" : "AUTO"));
  } else if (t == TOPIC_BUZZER || up.indexOf("\"BUZZER\"") >= 0 || up.indexOf("BUZZER_") >= 0) {
    if (isAuto) { buzzerMode = -1; alarmMuted = false; }
    else if (isOn) { buzzerMode = 1; alarmMuted = false; }
    else if (isOff) { buzzerMode = 0; alarmMuted = true; }
    Serial.printf("[CMD] Buzzer -> %s\n", buzzerMode == 1 ? "ON" : (buzzerMode == 0 ? "OFF" : "AUTO"));
  }

  needPublish = true;
}

// Menyambung ke broker MQTT setiap 4 detik bila terputus, lengkap dengan Last Will OFFLINE.
void connectMQTT() {
  if (mqtt.connected() || WiFi.status() != WL_CONNECTED) return;
  if (millis() - lastMqttTry < 4000) return;
  lastMqttTry = millis();

  if (mqtt.connect(MQTT_CLIENT_ID, "", "", TOPIC_STATUS, 1, true,
                   "{\"device_id\":\"device_1\",\"status\":\"OFFLINE\",\"alarm\":false}")) {
    Serial.println("MQTT OK");
    mqtt.subscribe(TOPIC_CONTROL);
    mqtt.subscribe(TOPIC_BUZZER);
    mqtt.subscribe(TOPIC_FAN);
    mqtt.subscribe(TOPIC_PUMP);
    mqtt.subscribe(TOPIC_DEVICE2_STATUS);
    mqtt.subscribe(TOPIC_THRESHOLDS);
    needPublish = true;
  } else {
    Serial.printf("MQTT GAGAL rc=%d\n", mqtt.state());
  }
}

// Membaca DHT22, MQ-2 (pemanasan awal 20 detik + konfirmasi 1,5 detik), dan LDR.
void readSensors() {
  float tempRead = dht.readTemperature();
  float humRead = dht.readHumidity();
  if (!isnan(tempRead) && !isnan(humRead)) {
    temperature = tempRead;
    humidity = humRead;
    dhtValid = true;
  } else {
    dhtValid = false;
  }

  // MQ-2: ADC 12-bit (0-4095) -> 0-100 PPM
  mq2Raw = analogRead(MQ2_PIN);
  gasPPM = (mq2Raw / 4095.0) * 100.0;

  // LDR: kurva kuadrat pow(ratio, 2)*500 Lux (ambang Mobile: > 300 Lux)
  ldrRaw = analogRead(LDR_PIN);
  float ratio = LDR_INVERT ? (1.0f - (ldrRaw / 4095.0f)) : (ldrRaw / 4095.0f);
  if (ratio < 0.0f) ratio = 0.0f;
  lux = powf(ratio, 2.0f) * 500.0f;

  if (!gasWarmupComplete && millis() - gasWarmupStart >= GAS_WARMUP_TIME) {
    gasWarmupComplete = true;
  }

  if (gasWarmupComplete) {
    if (gasPPM > GAS_MAX_PPM) {
      if (!gasDetectionPending) {
        gasDetectionPending = true;
        gasConfirmStart = millis();
      }
      if (millis() - gasConfirmStart >= GAS_CONFIRM_TIME) alarmGas = true;
    } else {
      gasDetectionPending = false;
      alarmGas = false;
    }
  }

  updateAlarmFlags();
}

// Menjalankan logika otomatis dan manual untuk kipas, pompa, serta buzzer.
void controlActuators() {
  bool fanTrigger  = alarmGas;
  bool pumpTrigger = (dhtValid && humidity < HUM_MIN);

  if (alarmGas && !prevAlarmGas) {
    if (fanMode == 0) fanMode = -1;
    if (buzzerMode == 0) { buzzerMode = -1; alarmMuted = false; }
  }
  prevAlarmGas = alarmGas;

  // KIPAS
  if (!fanTrigger && fanMode == 0) fanMode = -1;
  if (fanMode == 1) setFan(true);
  else if (fanMode == 0) setFan(false);
  else setFan(fanTrigger);

  // POMPA (histeresis < HUM_MIN ON, >= HUM_MIN+5 OFF + batas max 10 detik)
  if (dhtValid && humidity >= HUM_MIN + 5.0f) {
    pumpTimedOut = false;
    if (pumpMode == 0) pumpMode = -1;
  }
  if (pumpMode == 1) {
    setPump(true);
  } else if (pumpMode == 0) {
    setPump(false);
  } else {
    if (pumpTrigger && !pumpTimedOut) setPump(true);
    else setPump(false);
  }

  if (pumpState && millis() - pumpStartTime >= PUMP_MAX_RUNTIME) {
    setPump(false);
    if (pumpMode == 1) pumpMode = 0;
    else pumpTimedOut = true;
  }

  // BUZZER
  if (!alarmActive && buzzerMode == 0) {
    buzzerMode = -1;
    alarmMuted = false;
  }
  if (buzzerMode == 1) setBuzzer(true);
  else if (buzzerMode == 0 || alarmMuted) setBuzzer(false);
  else setBuzzer(alarmActive);
}

// Menampilkan ringkasan pembacaan sensor dan status aktuator ke Serial Monitor.
void printSerial() {
  Serial.printf("[D1] T:%s | RH:%s | Gas:%.1fppm | Lux:%.0f(raw:%d) | Fan:%s Pump:%s Buz:%s\n",
                dhtValid ? (String(temperature, 1) + "C").c_str() : "null",
                dhtValid ? (String(humidity, 0) + "%").c_str() : "null",
                gasPPM, lux, ldrRaw,
                fanState ? "ON" : "OFF",
                pumpState ? "ON" : "OFF",
                buzzerState ? "ON" : "OFF");
}

// Mengirim data telemetri JSON ke pharma/sensor dan status retained ke pharma/device1/status.
void publishData() {
  if (!mqtt.connected()) return;

  String payload = "{";
  payload += "\"device_id\":\"device_1\",";
  payload += "\"suhu\":" + (dhtValid ? String(temperature, 1) : String("null")) + ",";
  payload += "\"kelembapan\":" + (dhtValid ? String(humidity, 1) : String("null")) + ",";
  payload += "\"kadar_gas\":" + String(gasPPM, 1) + ",";
  payload += "\"cahaya\":" + String(lux, 0) + ",";
  payload += "\"status_kipas\":" + String(fanState ? 1 : 0) + ",";
  payload += "\"status_pompa\":" + String(pumpState ? 1 : 0) + ",";
  payload += "\"status_buzzer\":" + String(buzzerState ? 1 : 0) + ",";
  payload += "\"status_pintu\":0,";
  payload += "\"status_uv\":0,";
  payload += "\"mq2_raw\":" + String(mq2Raw) + ",";
  payload += "\"ldr_raw\":" + String(ldrRaw) + ",";
  payload += "\"alarm\":" + String(alarmActive ? "true" : "false") + ",";
  payload += "\"status\":\"ONLINE\"";
  payload += "}";

  mqtt.publish(TOPIC_SENSOR, payload.c_str());
  mqtt.publish(TOPIC_STATUS, payload.c_str(), true);
}

// Inisialisasi pin, ADC 12-bit, DHT22, timer pemanasan MQ-2, MQTT, dan Wi-Fi.
void setup() {
  Serial.begin(115200);
  pinMode(MQ2_PIN, INPUT);
  pinMode(LDR_PIN, INPUT);
  pinMode(BUZZER_PIN, OUTPUT);
  pinMode(FAN_RELAY_PIN, OUTPUT);
  pinMode(PUMP_RELAY_PIN, OUTPUT);

  setBuzzer(false);
  setFan(false);
  setPump(false);

  analogReadResolution(12);
  dht.begin();
  gasWarmupStart = millis();

  mqtt.setServer(MQTT_HOST, MQTT_PORT);
  mqtt.setCallback(mqttCallback);
  mqtt.setBufferSize(1024);

  connectWiFi();
}

// Loop utama non-blocking: menjaga koneksi, membaca sensor tiap 2,5 detik, dan publish tiap 2 detik.
void loop() {
  if (WiFi.status() != WL_CONNECTED) connectWiFi();
  connectMQTT();
  if (mqtt.connected()) mqtt.loop();

  if (needPublish) {
    needPublish = false;
    controlActuators();
    lastPublish = millis();
    publishData();
    printSerial();
  }

  unsigned long now = millis();
  if (now - lastSensorRead >= SENSOR_INTERVAL) {
    lastSensorRead = now;
    readSensors();
    controlActuators();
    printSerial();
  }
  if (now - lastPublish >= PUBLISH_INTERVAL) {
    lastPublish = now;
    publishData();
  }
}
