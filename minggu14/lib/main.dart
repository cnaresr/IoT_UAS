import 'package:flutter/material.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';
import 'dart:convert';
import 'dart:async';

void main() {
  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'IoT MQTT Controller',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        visualDensity: VisualDensity.adaptivePlatformDensity,
      ),
      home: IoTControllerPage(),
    );
  }
}

class IoTControllerPage extends StatefulWidget {
  @override
  _IoTControllerPageState createState() => _IoTControllerPageState();
}

class _IoTControllerPageState extends State<IoTControllerPage> {
  MqttServerClient? client;
  bool isConnected = false;
  String connectionStatus = 'Disconnected';

  // MQTT Configuration
  String broker = '10.228.242.153'; // Ganti dengan broker Anda
  int port = 1883;
  String clientId = 'flutter_client_${DateTime.now().millisecondsSinceEpoch}';

  // Topics
  String ledTopic = 'esp32/led';
  String led2Topic = 'esp32/led2';
  String sensorTopic = 'esp32/sensor';
  String statusTopic = 'esp32/status';

  // Device States
  bool ledState = false;
  bool led2State = false;
  double temperature = 0.0;
  double humidity = 0.0;
  String deviceStatus = 'Offline';

  // Controllers
  TextEditingController brokerController = TextEditingController();
  TextEditingController topicController = TextEditingController();

  @override
  void initState() {
    super.initState();
    brokerController.text = broker;
    setupMqttClient();
  }

  void setupMqttClient() {
    client = MqttServerClient(broker, clientId);
    client!.port = port;
    client!.logging(
      on: true,
    ); // Mengaktifkan log MQTT di console untuk debugging
    client!.keepAlivePeriod = 30;
    client!.onDisconnected = onDisconnected;
    client!.onSubscribed = onSubscribed;

    final connMess = MqttConnectMessage()
        .withClientIdentifier(clientId)
        .withWillTopic('clients/flutter')
        .withWillMessage('Flutter client disconnected')
        .startClean()
        .withWillQos(MqttQos.atLeastOnce);

    client!.connectionMessage = connMess;
  }

  Future<void> connectToMqtt() async {
    setState(() {
      connectionStatus = 'Connecting...';
    });

    // Selalu setup ulang client saat tombol connect ditekan agar IP terbaru dari TextField digunakan
    setupMqttClient();

    try {
      // Tambahkan username dan password agar diizinkan subscribe oleh Mosquitto broker
      final status = await client!.connect('cedar', '12345678');

      if (status?.state == MqttConnectionState.connected) {
        setState(() {
          connectionStatus = 'Connected';
          isConnected = true;
        });

        // Harus Listen terlebih dahulu sebelum Subscribe agar tidak ada pesan yang terlewat
        client!.updates!.listen((List<MqttReceivedMessage<MqttMessage?>>? c) {
          final recMess = c![0].payload as MqttPublishMessage;
          final message = MqttPublishPayload.bytesToStringAsString(
            recMess.payload.message,
          );

          handleIncomingMessage(c[0].topic, message);
        });

        // Setelah Listen terpasang, barulah Subscribe ke topik
        client!.subscribe(sensorTopic, MqttQos.atMostOnce);
        client!.subscribe(statusTopic, MqttQos.atMostOnce);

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
      deviceStatus = 'Offline';
    });
    print('Disconnected from MQTT broker');
  }

  void onSubscribed(String topic) {
    print('Subscribed to topic: $topic');
  }

  void handleIncomingMessage(String topic, String message) {
    print('Received message: $message from topic: $topic');

    setState(() {
      if (topic == sensorTopic) {
        try {
          final data = json.decode(message);
          temperature = (data['temperature'] as num?)?.toDouble() ?? 0.0;
          humidity = (data['humidity'] as num?)?.toDouble() ?? 0.0;
        } catch (e) {
          print('Error parsing sensor data: $e');
        }
      } else if (topic == statusTopic) {
        try {
          final data = json.decode(message);
          deviceStatus = data['status'] ?? message;
        } catch (e) {
          deviceStatus = message;
        }

        // Memastikan format huruf (misal "online" menjadi "Online") agar UI mendeteksinya dengan benar
        if (deviceStatus.isNotEmpty) {
          deviceStatus =
              deviceStatus[0].toUpperCase() +
              deviceStatus.substring(1).toLowerCase();
        }
      }
    });
  }

  void publishMessage(String topic, String message) {
    if (isConnected) {
      final builder = MqttClientPayloadBuilder();
      builder.addString(message);
      client!.publishMessage(topic, MqttQos.exactlyOnce, builder.payload!);
      print('Published message: $message to topic: $topic');
    }
  }

  void toggleLED() {
    ledState = !ledState;
    final message = json.encode({'led': ledState});
    publishMessage(ledTopic, message);
    setState(() {});
  }

  void toggleLED2() {
    led2State = !led2State;
    final message = json.encode({'led2': led2State});
    publishMessage(led2Topic, message);
    setState(() {});
  }

  void disconnect() {
    client!.disconnect();
  }

  @override
  void dispose() {
    client?.disconnect();
    brokerController.dispose();
    topicController.dispose();
    super.dispose();
  }

  @override
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        flexibleSpace: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Colors.blue[800]!, Colors.blue[400]!],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.only(
              bottomLeft: Radius.circular(30),
              bottomRight: Radius.circular(30),
            ),
          ),
        ),
        title: Text(
          'IoT Smart Home',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        physics: BouncingScrollPhysics(),
        child: Padding(
          padding: EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // --- Status Banner ---
              AnimatedContainer(
                duration: Duration(milliseconds: 300),
                padding: EdgeInsets.symmetric(vertical: 12, horizontal: 20),
                decoration: BoxDecoration(
                  color: isConnected ? Colors.green[50] : Colors.red[50],
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isConnected ? Colors.green[200]! : Colors.red[200]!,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      isConnected ? Icons.wifi : Icons.wifi_off,
                      color: isConnected ? Colors.green[600] : Colors.red[600],
                    ),
                    SizedBox(width: 15),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Broker Status',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey[600],
                            ),
                          ),
                          Text(
                            connectionStatus,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: isConnected ? Colors.green[700] : Colors.red[700],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: deviceStatus == 'Online' ? Colors.green[500] : Colors.red[500],
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.memory, size: 14, color: Colors.white),
                          SizedBox(width: 5),
                          Text(
                            deviceStatus.isEmpty ? 'Offline' : deviceStatus,
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    )
                  ],
                ),
              ),
              SizedBox(height: 25),

              // --- Connection Config ---
              _buildSectionTitle('Network Config'),
              SizedBox(height: 10),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 10,
                      offset: Offset(0, 5),
                    )
                  ],
                ),
                padding: EdgeInsets.all(20),
                child: Column(
                  children: [
                    TextField(
                      controller: brokerController,
                      decoration: InputDecoration(
                        labelText: 'MQTT Broker IP',
                        prefixIcon: Icon(Icons.dns, color: Colors.blue[300]),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(15),
                          borderSide: BorderSide(color: Colors.grey[300]!),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(15),
                          borderSide: BorderSide(color: Colors.grey[300]!),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(15),
                          borderSide: BorderSide(color: Colors.blue),
                        ),
                        filled: true,
                        fillColor: Colors.grey[50],
                      ),
                      onChanged: (value) => broker = value,
                    ),
                    SizedBox(height: 15),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: isConnected ? null : connectToMqtt,
                            icon: Icon(Icons.link),
                            label: Text('Connect'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.blue[600],
                              padding: EdgeInsets.symmetric(vertical: 15),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(15),
                              ),
                              elevation: 0,
                            ),
                          ),
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: isConnected ? disconnect : null,
                            icon: Icon(Icons.link_off),
                            label: Text('Disconnect'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.red[400],
                              padding: EdgeInsets.symmetric(vertical: 15),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(15),
                              ),
                              elevation: 0,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              SizedBox(height: 25),

              // --- Sensor Data ---
              _buildSectionTitle('Live Environment'),
              SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _buildSensorCard(
                      title: 'Temperature',
                      value: '${temperature.toStringAsFixed(1)}',
                      unit: '°C',
                      icon: Icons.thermostat,
                      gradientColors: [Colors.orange[400]!, Colors.red[400]!],
                    ),
                  ),
                  SizedBox(width: 15),
                  Expanded(
                    child: _buildSensorCard(
                      title: 'Humidity',
                      value: '${humidity.toStringAsFixed(1)}',
                      unit: '%',
                      icon: Icons.water_drop,
                      gradientColors: [Colors.blue[400]!, Colors.cyan[400]!],
                    ),
                  ),
                ],
              ),

              SizedBox(height: 25),

              // --- Control Section ---
              _buildSectionTitle('Device Controls'),
              SizedBox(height: 10),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 10,
                      offset: Offset(0, 5),
                    )
                  ],
                ),
                child: Column(
                  children: [
                    _buildDeviceTile(
                      title: 'Main Light (LED 1)',
                      state: ledState,
                      onChanged: isConnected ? (val) => toggleLED() : null,
                      activeColor: Colors.amber,
                    ),
                    Divider(height: 1, indent: 20, endIndent: 20),
                    _buildDeviceTile(
                      title: 'Accent Light (LED 2)',
                      state: led2State,
                      onChanged: isConnected ? (val) => toggleLED2() : null,
                      activeColor: Colors.purple[400]!,
                    ),
                  ],
                ),
              ),
              SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.bold,
        color: Colors.blueGrey[800],
        letterSpacing: 0.5,
      ),
    );
  }

  Widget _buildSensorCard({
    required String title,
    required String value,
    required String unit,
    required IconData icon,
    required List<Color> gradientColors,
  }) {
    return Container(
      padding: EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: gradientColors[1].withOpacity(0.3),
            blurRadius: 8,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Colors.white.withOpacity(0.8), size: 30),
          SizedBox(height: 15),
          Text(
            title,
            style: TextStyle(
              color: Colors.white.withOpacity(0.9),
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
          SizedBox(height: 5),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(width: 5),
              Text(
                unit,
                style: TextStyle(
                  color: Colors.white.withOpacity(0.8),
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDeviceTile({
    required String title,
    required bool state,
    required Function(bool)? onChanged,
    required Color activeColor,
  }) {
    return ListTile(
      contentPadding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      leading: Container(
        padding: EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: state ? activeColor.withOpacity(0.1) : Colors.grey[100],
          shape: BoxShape.circle,
        ),
        child: Icon(
          Icons.lightbulb,
          color: state ? activeColor : Colors.grey[400],
          size: 28,
        ),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color: Colors.grey[800],
        ),
      ),
      subtitle: Text(
        state ? 'Powered ON' : 'Powered OFF',
        style: TextStyle(
          color: state ? activeColor : Colors.grey[500],
          fontWeight: FontWeight.w500,
        ),
      ),
      trailing: Switch.adaptive(
        value: state,
        onChanged: onChanged,
        activeColor: activeColor,
        activeTrackColor: activeColor.withOpacity(0.3),
      ),
    );
  }
}
