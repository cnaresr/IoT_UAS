#include <WiFi.h>
#include <PubSubClient.h>
#include <DHT.h>

// 1. Konfigurasi WiFi
const char* ssid = "USERORG-21CRVLR";
const char* password = "1Hk58-15";

// 2. Konfigurasi MQTT
const char* mqtt_server = "10.228.242.153";
const int mqtt_port = 1883;
const char* mqtt_username = "uas25_cezar"; 
const char* mqtt_password = "uas25_cezar"; 

// 3. Topik MQTT
const char* topic_suhu = "UAS25-IOT/4.33.24.2.05/SUHU";
const char* topic_kelembapan = "UAS25-IOT/4.33.24.2.05/KELEMBAPAN";
const char* topic_lumen = "UAS25-IOT/4.33.24.2.05/LUMEN";
const char* topic_status = "UAS25-IOT/Status";

// 4. Konfigurasi Pin Sensor ESP32
#define DHT_PIN 4       
#define DHT_TYPE DHT11
#define LDR_PIN A0      

WiFiClient espClient;
PubSubClient client(espClient);
DHT dht(DHT_PIN, DHT_TYPE);

bool isSendingData = false;
unsigned long lastMsg = 0;

void setup_wifi() {
  delay(10);
  Serial.println("\n=== MENYAMBUNGKAN KE WIFI ===");
  Serial.print("SSID: ");
  Serial.println(ssid);
  
  WiFi.begin(ssid, password);
  
  int attempts = 0;
  while (WiFi.status() != WL_CONNECTED) {
    delay(500);
    Serial.print(".");
    attempts++;
    if (attempts > 30) {
      Serial.println("\nGagal connect WiFi, mereboot ESP32...");
      ESP.restart();
    }
  }
  Serial.println("\nWiFi Berhasil Terhubung!");
  Serial.print("IP Address: ");
  Serial.println(WiFi.localIP());
}

void callback(char* topic, byte* payload, unsigned int length) {
  String message;
  for (unsigned int i = 0; i < length; i++) {
    message += (char)payload[i];
  }
  
  Serial.println("\n=== PESAN MQTT DITERIMA ===");
  Serial.print("Topik: ");
  Serial.println(topic);
  Serial.print("Isi Pesan: ");
  Serial.println(message);

  if (String(topic) == topic_status) {
    if (message.indexOf("START") >= 0) {
      isSendingData = true;
      Serial.println("=> PERINTAH DITERIMA: MULAI MENGIRIM DATA");
    } else if (message.indexOf("STOP") >= 0) {
      isSendingData = false;
      Serial.println("=> PERINTAH DITERIMA: BERHENTI MENGIRIM DATA");
    } else {
      Serial.println("=> PERINTAH TIDAK DIKENAL");
    }
  }
}

void reconnect() {
  while (!client.connected()) {
    Serial.println("\n=== MENYAMBUNGKAN KE MQTT BROKER ===");
    // Membuat Client ID random agar tidak bentrok dengan alat lain
    String clientId = "esp32_client_" + String(random(0xffff), HEX);
    
    if (client.connect(clientId.c_str(), mqtt_username, mqtt_password)) {
      Serial.println("MQTT Berhasil Terhubung!");
      client.subscribe(topic_status); 
      Serial.print("Berlangganan (Subscribe) ke: ");
      Serial.println(topic_status);
    } else {
      Serial.print("Gagal terhubung MQTT, rc=");
      Serial.print(client.state());
      Serial.println(" -> Coba lagi dalam 5 detik...");
      delay(5000);
    }
  }
}

void check_sensors() {
  Serial.println("\n=== PENGECEKAN SENSOR AWAL ===");
  
  // Cek LDR
  int ldrValue = analogRead(LDR_PIN);
  Serial.print("[LDR] Pembacaan ADC awal: ");
  Serial.println(ldrValue);
  if (ldrValue == 0 || ldrValue == 4095) {
    Serial.println("  -> PERINGATAN: Nilai LDR ekstrem (0 atau 4095). Cek kabel LDR! Pastikan tidak terjadi short circuit.");
  } else {
    Serial.println("  -> LDR Terbaca Normal.");
  }

  // Cek DHT
  float t = dht.readTemperature();
  float h = dht.readHumidity();
  
  Serial.print("[DHT11] Suhu: ");
  Serial.print(t);
  Serial.print(" C, Kelembapan: ");
  Serial.print(h);
  Serial.println(" %");
  
  if (isnan(t) || isnan(h)) {
    Serial.println("  -> PERINGATAN: Gagal membaca sensor DHT11! Cek kabel Data (Pin 4), VCC (3.3V), dan GND.");
  } else {
    Serial.println("  -> DHT11 Terbaca Normal.");
  }
  Serial.println("==============================\n");
}

void setup() {
  Serial.begin(115200);
  delay(1000); // Tunggu Serial Monitor siap
  
  Serial.println("\n\n***********************************");
  Serial.println("   SISTEM ESP32 MULAI (BOOTING)    ");
  Serial.println("***********************************");

  dht.begin();
  
  // Tes sensor sebelum masuk WiFi
  check_sensors();
  
  setup_wifi();
  client.setServer(mqtt_server, mqtt_port);
  client.setCallback(callback);
}

void loop() {
  if (WiFi.status() != WL_CONNECTED) {
    Serial.println("WiFi Terputus! Mencoba reconnect...");
    setup_wifi();
  }

  if (!client.connected()) {
    reconnect();
  }
  client.loop();

  unsigned long now = millis();
  if (now - lastMsg > 2000) { 
    lastMsg = now;

    if (isSendingData) {
      float t = dht.readTemperature();
      float h = dht.readHumidity();
      int ldrValue = analogRead(LDR_PIN); 

      if (isnan(t) || isnan(h)) {
        Serial.println("ERROR: Gagal membaca sensor DHT saat loop!");
        // Tetap biarkan jalan, barangkali pembacaan selanjutnya berhasil
      } else {
        client.publish(topic_suhu, String(t).c_str());
        client.publish(topic_kelembapan, String(h).c_str());
        client.publish(topic_lumen, String(ldrValue).c_str());

        Serial.print("[MENGIRIM] Suhu: "); Serial.print(t);
        Serial.print(" | Kelembapan: "); Serial.print(h);
        Serial.print(" | Lumen: "); Serial.println(ldrValue);
      }
    }
  }
}
