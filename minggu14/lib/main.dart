import 'package:flutter/material.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Remidi IoT Dashboard',
      theme: ThemeData(
        primarySwatch: Colors.teal,
        visualDensity: VisualDensity.adaptivePlatformDensity,
        scaffoldBackgroundColor: Colors.grey[100],
      ),
      home: const DashboardPage(),
    );
  }
}

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  _DashboardPageState createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  MqttServerClient? client;
  bool isConnected = false;
  String connectionStatus = 'Disconnected';

  // Config State
  String clientId = 'flutter_client_';

  // Controllers
  TextEditingController brokerController = TextEditingController();
  TextEditingController usernameController = TextEditingController();
  TextEditingController passwordController = TextEditingController();
  TextEditingController nimController = TextEditingController();
  TextEditingController firebaseController = TextEditingController();

  // Topics
  String get topicSuhu => 'REMIDI24-IOT/${nimController.text}/SUHU';
  String get topicKelembapan => 'REMIDI24-IOT/${nimController.text}/KELEMBAPAN';

  // Data State
  String temperature = '0.0';
  String humidity = '0.0';
  bool isPublishing = false; // Status Firebase lokal

  @override
  void initState() {
    super.initState();
    clientId = 'flutter_client_${DateTime.now().millisecondsSinceEpoch}';
    
    // Default values as per your ID
    brokerController.text = 'YOUR_MQTT_SERVER_IP';
    firebaseController.text = 'http://YOUR_FIREBASE_URL/REMIDI24-IOT/Status.json';
    usernameController.text = 'remidi25_cezar'; 
    passwordController.text = 'remidi25_cezar';
    nimController.text = '4.33.24.2.05';
  }

  void setupMqttClient() {
    client = MqttServerClient(brokerController.text, clientId);
    client!.port = 1883;
    client!.logging(on: true);
    client!.keepAlivePeriod = 30;
    client!.onDisconnected = onDisconnected;
    client!.onSubscribed = onSubscribed;

    final connMess = MqttConnectMessage()
        .withClientIdentifier(clientId)
        .startClean()
        .withWillQos(MqttQos.atLeastOnce);

    client!.connectionMessage = connMess;
  }

  Future<void> connectToMqtt() async {
    if (nimController.text.isEmpty ||
        usernameController.text.isEmpty ||
        passwordController.text.isEmpty ||
        brokerController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Semua field MQTT harus diisi!')),
      );
      return;
    }

    setState(() {
      connectionStatus = 'Connecting...';
    });

    setupMqttClient();

    try {
      final status = await client!.connect(
        usernameController.text,
        passwordController.text,
      );

      if (status?.state == MqttConnectionState.connected) {
        setState(() {
          connectionStatus = 'Connected';
          isConnected = true;
        });

        // Listen for updates
        client!.updates!.listen((List<MqttReceivedMessage<MqttMessage?>>? c) {
          final recMess = c![0].payload as MqttPublishMessage;
          final message = MqttPublishPayload.bytesToStringAsString(
            recMess.payload.message,
          );

          handleIncomingMessage(c[0].topic, message);
        });

        // Subscribe to topics
        client!.subscribe(topicSuhu, MqttQos.atMostOnce);
        client!.subscribe(topicKelembapan, MqttQos.atMostOnce);

        print('Connected to MQTT broker and Subscribed to topics!');
      } else {
        client!.disconnect();
        setState(() {
          connectionStatus = 'Connection failed';
          isConnected = false;
        });
      }
    } catch (e) {
      print('Exception: $e');
      client!.disconnect();
      setState(() {
        connectionStatus = 'Connection failed';
        isConnected = false;
      });
    }
  }

  void onDisconnected() {
    setState(() {
      connectionStatus = 'Disconnected';
      isConnected = false;
    });
    print('Disconnected from MQTT broker');
  }

  void onSubscribed(String topic) {
    print('Subscribed to topic: $topic');
  }

  void handleIncomingMessage(String topic, String message) {
    print('Received message: $message from topic: $topic');

    setState(() {
      if (topic == topicSuhu) {
        temperature = message;
      } else if (topic == topicKelembapan) {
        humidity = message;
      }
    });
  }

  // Update status ke Firebase menggunakan HTTP PUT
  Future<void> updateFirebaseStatus(int status) async {
    if (firebaseController.text.isEmpty || firebaseController.text == 'http://YOUR_FIREBASE_URL/REMIDI24-IOT/Status.json') {
       ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Silakan isi URL Firebase terlebih dahulu!')),
      );
      return;
    }

    try {
      final response = await http.put(
        Uri.parse(firebaseController.text),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(status),
      );

      if (response.statusCode == 200) {
        setState(() {
          isPublishing = (status == 1);
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(status == 1 ? 'Data NodeMCU Dihidupkan (1)' : 'Data NodeMCU Dimatikan (0)'),
            backgroundColor: status == 1 ? Colors.green : Colors.red,
          ),
        );
      } else {
        print('Error Firebase: ${response.statusCode}');
      }
    } catch (e) {
      print('Error HTTP Firebase: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menghubungi Firebase: $e')),
      );
    }
  }

  void disconnect() {
    client?.disconnect();
  }

  @override
  void dispose() {
    client?.disconnect();
    brokerController.dispose();
    usernameController.dispose();
    passwordController.dispose();
    nimController.dispose();
    firebaseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Remidi 2025-3 Dashboard',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        centerTitle: true,
        flexibleSpace: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [Colors.teal, Colors.teal[800]!]),
          ),
        ),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Connection Status Card
              Card(
                elevation: 4,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(
                        isConnected ? Icons.cloud_done : Icons.cloud_off,
                        color: isConnected ? Colors.green : Colors.red,
                        size: 32,
                      ),
                      const SizedBox(width: 16),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Status MQTT Broker',
                            style: TextStyle(color: Colors.grey[600]),
                          ),
                          Text(
                            connectionStatus,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: isConnected ? Colors.green : Colors.red,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Configuration Form
              Card(
                elevation: 4,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Konfigurasi MQTT & Identitas',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: brokerController,
                        decoration: const InputDecoration(
                          labelText: 'MQTT Broker IP',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.router),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: nimController,
                              decoration: const InputDecoration(
                                labelText: 'NIM',
                                border: OutlineInputBorder(),
                                prefixIcon: Icon(Icons.badge),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: usernameController,
                              decoration: const InputDecoration(
                                labelText: 'Username MQTT',
                                border: OutlineInputBorder(),
                                prefixIcon: Icon(Icons.person),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: passwordController,
                              obscureText: true,
                              decoration: const InputDecoration(
                                labelText: 'Password MQTT',
                                border: OutlineInputBorder(),
                                prefixIcon: Icon(Icons.lock),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton(
                              onPressed: isConnected ? null : connectToMqtt,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.teal,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 16,
                                ),
                              ),
                              child: const Text(
                                'CONNECT',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: isConnected ? disconnect : null,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.redAccent,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 16,
                                ),
                              ),
                              child: const Text(
                                'DISCONNECT',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Sensor Data Grid
              Text(
                'Data Sensor dari MQTT',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey[800],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _buildDataCard(
                      'Suhu',
                      temperature,
                      '°C',
                      Icons.thermostat,
                      Colors.orange,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildDataCard(
                      'Kelembapan',
                      humidity,
                      '%',
                      Icons.water_drop,
                      Colors.blue,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Control Panel
              Text(
                'Kontrol Data Firebase (REMIDI24-IOT/Status)',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey[800],
                ),
              ),
              const SizedBox(height: 8),
              Card(
                elevation: 4,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      TextField(
                        controller: firebaseController,
                        decoration: const InputDecoration(
                          labelText: 'Firebase Realtime Database URL',
                          hintText: 'http://project.firebaseio.com/REMIDI24-IOT/Status.json',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.link),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              icon: const Icon(Icons.play_arrow, color: Colors.white),
                              label: const Text('START (Kirim 1)', style: TextStyle(color: Colors.white)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.green,
                                padding: const EdgeInsets.symmetric(vertical: 16),
                              ),
                              onPressed: () => updateFirebaseStatus(1),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: ElevatedButton.icon(
                              icon: const Icon(Icons.stop, color: Colors.white),
                              label: const Text('STOP (Kirim 0)', style: TextStyle(color: Colors.white)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.red,
                                padding: const EdgeInsets.symmetric(vertical: 16),
                              ),
                              onPressed: () => updateFirebaseStatus(0),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Status saat ini di Aplikasi: ${isPublishing ? "START (1)" : "STOP (0)"}',
                        style: TextStyle(
                          color: isPublishing ? Colors.green : Colors.red,
                          fontWeight: FontWeight.bold,
                        ),
                      )
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDataCard(
    String title,
    String value,
    String unit,
    IconData icon,
    Color color,
  ) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(15),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [color.withOpacity(0.8), color],
          ),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.white, size: 40),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(color: Colors.white, fontSize: 14),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  unit,
                  style: const TextStyle(color: Colors.white70, fontSize: 16),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
