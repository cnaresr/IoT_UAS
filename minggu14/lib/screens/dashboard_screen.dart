import 'dart:async';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../models/sensor_data.dart';
import '../services/mqtt_service.dart';
import '../services/database_helper.dart';
import '../services/recommendation_engine.dart';
import 'login_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final MqttService _mqttService = MqttService();
  final DatabaseHelper _dbHelper = DatabaseHelper();
  
  StreamSubscription? _mqttSubscription;
  
  bool _isLedOn = false;
  List<SensorData> _chartData = [];
  String _advice = "Menunggu data sensor...";
  double _currentTemp = 0.0;
  double _currentHum = 0.0;

  @override
  void initState() {
    super.initState();
    _initDashboard();
  }

  Future<void> _initDashboard() async {
    // 1. Load local history
    final history = await _dbHelper.getLastTenData();
    setState(() {
      _chartData = history;
      if (_chartData.isNotEmpty) {
        _currentTemp = _chartData.last.temperature;
        _currentHum = _chartData.last.humidity;
        _advice = RecommendationEngine.getAdvice(_currentTemp, _currentHum);
      }
    });

    // 2. Subscribe to topics
    _mqttService.subscribe('polines/data/sensor/suhu');
    _mqttService.subscribe('polines/data/sensor/humidity');

    // 3. Listen to incoming messages
    _mqttSubscription = _mqttService.messageStream.listen((message) {
      _processMessage(message['topic'], message['payload']);
    });
  }

  double? _tempBuffer;
  double? _humBuffer;

  void _processMessage(String topic, String payload) async {
    final value = double.tryParse(payload);
    if (value == null) return;

    if (topic == 'polines/data/sensor/suhu') {
      _tempBuffer = value;
    } else if (topic == 'polines/data/sensor/humidity') {
      _humBuffer = value;
    }

    if (_tempBuffer != null || _humBuffer != null) {
      final newData = SensorData(
        temperature: _tempBuffer ?? _currentTemp,
        humidity: _humBuffer ?? _currentHum,
        createdAt: DateTime.now(),
      );

      await _dbHelper.insertSensorData(newData);
      final history = await _dbHelper.getLastTenData();

      setState(() {
        _chartData = history;
        _currentTemp = newData.temperature;
        _currentHum = newData.humidity;
        _advice = RecommendationEngine.getAdvice(_currentTemp, _currentHum);
      });
      
      if (_tempBuffer != null && _humBuffer != null) {
        _tempBuffer = null;
        _humBuffer = null;
      }
    }
  }

  void _toggleLed() {
    setState(() {
      _isLedOn = !_isLedOn;
    });
    _mqttService.publish('polines/data/aktuator/led', _isLedOn ? '1' : '0');
  }

  void _handleLogout() {
    _mqttService.disconnect();
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const LoginScreen()),
    );
  }

  @override
  void dispose() {
    _mqttSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Smart Dashboard'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: _handleLogout,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Actuator Card
            Card(
              elevation: 4,
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  children: [
                    const Text('Kontrol LED', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 16),
                    IconButton(
                      iconSize: 64,
                      color: _isLedOn ? Colors.tealAccent : Colors.grey,
                      icon: Icon(_isLedOn ? Icons.lightbulb : Icons.lightbulb_outline),
                      onPressed: _toggleLed,
                    ),
                    Text(_isLedOn ? 'ON' : 'OFF', style: const TextStyle(fontSize: 16)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            
            // Sensor Status Cards
            Row(
              children: [
                Expanded(
                  child: Card(
                    color: Colors.redAccent.withOpacity(0.2),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        children: [
                          const Icon(Icons.thermostat, color: Colors.redAccent, size: 32),
                          const SizedBox(height: 8),
                          Text('${_currentTemp.toStringAsFixed(1)} °C', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                          const Text('Suhu'),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Card(
                    color: Colors.blueAccent.withOpacity(0.2),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        children: [
                          const Icon(Icons.water_drop, color: Colors.blueAccent, size: 32),
                          const SizedBox(height: 8),
                          Text('${_currentHum.toStringAsFixed(1)} %', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                          const Text('Kelembapan'),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Advice Card
            Card(
              color: Colors.teal.withOpacity(0.2),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline, color: Colors.tealAccent),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        _advice,
                        style: const TextStyle(fontSize: 14),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Chart Card
            const Text('Grafik Riwayat (10 Data Terakhir)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            SizedBox(
              height: 250,
              child: _chartData.isEmpty
                  ? const Center(child: Text('Belum ada data'))
                  : LineChart(
                      LineChartData(
                        gridData: const FlGridData(show: true),
                        titlesData: FlTitlesData(
                          bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                          topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                          rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                          leftTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 40,
                            ),
                          ),
                        ),
                        borderData: FlBorderData(show: true),
                        lineBarsData: [
                          LineChartBarData(
                            spots: _chartData.asMap().entries.map((e) => FlSpot(e.key.toDouble(), e.value.temperature)).toList(),
                            isCurved: true,
                            color: Colors.redAccent,
                            dotData: const FlDotData(show: true),
                            belowBarData: BarAreaData(show: false),
                          ),
                          LineChartBarData(
                            spots: _chartData.asMap().entries.map((e) => FlSpot(e.key.toDouble(), e.value.humidity)).toList(),
                            isCurved: true,
                            color: Colors.blueAccent,
                            dotData: const FlDotData(show: true),
                            belowBarData: BarAreaData(show: false),
                          ),
                        ],
                      ),
                    ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(width: 12, height: 12, color: Colors.redAccent),
                const SizedBox(width: 8),
                const Text('Suhu'),
                const SizedBox(width: 24),
                Container(width: 12, height: 12, color: Colors.blueAccent),
                const SizedBox(width: 8),
                const Text('Kelembapan'),
              ],
            )
          ],
        ),
      ),
    );
  }
}
