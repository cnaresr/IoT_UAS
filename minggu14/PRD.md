# Product Requirements Document: MQTT Smart Dashboard

## 1. Ringkasan Eksekutif

Aplikasi Android berbasis Flutter yang bertindak sebagai _client_ MQTT untuk mengendalikan _node_ IoT (ESP32) dan memantau data lingkungan (_suhu_ dan _kelembapan_). Aplikasi ini terhubung ke _broker_ MQTT lokal, menampilkan visualisasi data secara _real-time_, menyimpan riwayat lokal untuk dianalisis, dan memberikan saran otomatis berdasarkan kondisi lingkungan.

## 2. Tech Stack

- **Frontend:** Flutter (Dart)
- **Local Storage:** SQLite
- **Protokol Komunikasi:** MQTT (menggunakan _package_ seperti `mqtt_client` di Flutter)
- **Hardware (Konteks):** ESP32 dengan sensor DHT (Suhu/Kelembapan) dan aktuator LED.

## 3. Fitur Utama

1. **Otentikasi Kustom:** Form _login_ dinamis untuk memasukkan alamat Server MQTT (IP/Domain), Username, dan Password.
2. **Kontrol Aktuator (Publish):** Tombol _toggle_ interaktif pada _dashboard_ untuk mengirimkan payload `1` (Menyala) atau `0` (Mati) ke topik `polines/data/aktuator/led`.
3. **Pemantauan Sensor (Subscribe):** Menerima dan memproses pesan dari topik `polines/data/sensor/suhu` dan `polines/data/sensor/humidity`.
4. **Visualisasi Data (Chart):** Grafik garis (_line chart_) interaktif yang selalu memperbarui tampilan untuk menunjukkan 10 data suhu dan kelembapan terakhir.
5. **Sistem Saran (Rule-based):** Indikator teks dinamis yang memberikan saran (misal: "Suhu ruangan terlalu panas, nyalakan pendingin") berdasarkan logika rentang data yang diterima dari _payload_.
6. **Riwayat Lokal:** Data sensor yang masuk disimpan secara otomatis ke dalam SQLite agar pengguna bisa melihat riwayat meskipun koneksi terputus.
7. **Manajemen Sesi:** Tombol _Logout_ untuk memutuskan koneksi secara aman (_graceful disconnect_) dari _broker_ dan mengembalikan pengguna ke layar _login_.

## 4. Alur Aplikasi (User Flow)

1. **Start:** Aplikasi dibuka, menampilkan layar `LoginScreen`.
2. **Koneksi:** Pengguna mengisi kredensial dan menekan "Connect". Aplikasi mencoba terhubung ke _Broker_ MQTT.

- _Gagal:_ Muncul pesan _error_.
- _Sukses:_ Aplikasi berpindah ke `DashboardScreen`.

3. **Inisialisasi Dashboard:**

- Aplikasi melakukan _subscribe_ ke topik sensor.
- Aplikasi membaca SQLite untuk menampilkan 10 data terakhir di _Chart_.

4. **Interaksi:**

- _Masukan Otomatis:_ Saat ESP32 mem-_publish_ data baru, grafik dan saran diperbarui, lalu data disimpan ke SQLite.
- _Aksi Pengguna:_ Pengguna menekan ikon LED, aplikasi mem-_publish_ `1` atau `0` ke topik aktuator.

5. **End:** Pengguna menekan "Logout", koneksi MQTT diputus, dan layar kembali ke form _login_.

---

## 5. Database Schema (SQLite)

Kita hanya membutuhkan satu tabel utama untuk menyimpan deret waktu (_time-series_) dari data sensor yang masuk agar grafik bisa dirender dengan baik.

```mermaid
erDiagram
    SENSOR_HISTORY {
        INTEGER id PK "Auto Increment"
        REAL temperature "Nilai dari payload suhu"
        REAL humidity "Nilai dari payload kelembapan"
        DATETIME created_at "Waktu data diterima di aplikasi"
    }

```

---

## 6. Sequence Diagram

Diagram ini memvisualisasikan bagaimana aplikasi Flutter berkomunikasi dengan MQTT Broker, SQLite, dan ESP32.

```mermaid
sequenceDiagram
    autonumber
    actor User
    participant App as Flutter App
    participant DB as SQLite (Local)
    participant Broker as Local MQTT Broker
    participant ESP as ESP32 (Hardware)

    %% Flow Login & Koneksi
    User->>App: Input Server, User, Pass & Klik Login
    App->>Broker: Connect Request
    Broker-->>App: Connection ACK (Success)
    App->>Broker: Subscribe: polines/data/sensor/suhu
    App->>Broker: Subscribe: polines/data/sensor/humidity
    App->>DB: Fetch 10 data terakhir
    DB-->>App: Return List<SensorData>
    App->>User: Render Dashboard & Chart

    %% Flow Menerima Data Sensor
    loop Setiap interval sensor
        ESP->>Broker: Publish (suhu & humidity)
        Broker->>App: Deliver Payload
        App->>DB: Insert Data Baru
        App->>App: Kalkulasi Saran (Recommendation Engine)
        App->>User: Update UI (Chart & Saran)
    end

    %% Flow Mengontrol LED
    User->>App: Klik Toggle LED
    App->>Broker: Publish: polines/data/aktuator/led (Payload: 1/0)
    Broker->>ESP: Deliver Payload
    ESP-->>ESP: Ubah Status LED Fisik

    %% Flow Logout
    User->>App: Klik Logout
    App->>Broker: Disconnect Request
    App->>User: Kembali ke Halaman Login

```

---

## 7. Class Diagram

Struktur arsitektur _codebase_ di Flutter, memisahkan logika UI, layanan komunikasi (MQTT), dan manajemen basis data.

```mermaid
classDiagram
    %% Models
    class SensorData {
        +int? id
        +double temperature
        +double humidity
        +DateTime createdAt
        +Map~String, dynamic~ toMap()
        +SensorData fromMap(Map)
    }

    %% Services
    class MqttService {
        -MqttServerClient client
        +String serverUrl
        +String username
        +String password
        +Future~bool~ connect()
        +void disconnect()
        +void subscribe(String topic)
        +void publish(String topic, String payload)
        +Stream~List<MqttReceivedMessage>~ get messageStream
    }

    class DatabaseHelper {
        -Database _db
        +Future~void~ initDb()
        +Future~int~ insertSensorData(SensorData data)
        +Future~List~SensorData~~ getLastTenData()
        +Future~void~ clearHistory()
    }

    class RecommendationEngine {
        +String getAdvice(double temp, double hum)
    }

    %% UI Controllers/Views
    class LoginScreen {
        -TextEditingController serverCtrl
        -TextEditingController userCtrl
        -TextEditingController passCtrl
        +void handleLogin()
    }

    class DashboardScreen {
        -bool isLedOn
        -List~SensorData~ chartData
        +void toggleLed()
        +void updateChart(SensorData newData)
        +void handleLogout()
    }

    %% Relationships
    LoginScreen --> MqttService : Inisialisasi Koneksi
    DashboardScreen --> MqttService : Publish & Subscribe
    DashboardScreen --> DatabaseHelper : CRUD Data Lokal
    DashboardScreen --> RecommendationEngine : Meminta Saran
    DatabaseHelper ..> SensorData : Mengelola

```
