import 'dart:async';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';
import 'dart:math';

class MqttService {
  static final MqttService _instance = MqttService._internal();
  factory MqttService() => _instance;
  MqttService._internal();

  MqttServerClient? _client;
  
  // Expose stream for incoming messages
  final StreamController<Map<String, dynamic>> _messageStreamController = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get messageStream => _messageStreamController.stream;

  String? serverUrl;
  String? username;
  String? password;

  Future<bool> connect(String server, String user, String pass) async {
    serverUrl = server;
    username = user;
    password = pass;

    final clientId = 'flutter_client_${Random().nextInt(100000)}';
    _client = MqttServerClient(serverUrl!, clientId);

    _client!.port = 1883;
    _client!.logging(on: false);
    _client!.keepAlivePeriod = 20;
    _client!.onDisconnected = onDisconnected;
    _client!.onConnected = onConnected;

    final connMess = MqttConnectMessage()
        .withClientIdentifier(clientId)
        .startClean()
        .withWillQos(MqttQos.atLeastOnce);

    _client!.connectionMessage = connMess;

    try {
      if (username != null && username!.isNotEmpty && password != null && password!.isNotEmpty) {
        await _client!.connect(username, password);
      } else {
        await _client!.connect();
      }
    } catch (e) {
      print('MQTT Exception: $e');
      _client!.disconnect();
      return false;
    }

    if (_client!.connectionStatus!.state == MqttConnectionState.connected) {
      print('MQTT Connected');
      _client!.updates!.listen((List<MqttReceivedMessage<MqttMessage>> c) {
        final MqttPublishMessage recMess = c[0].payload as MqttPublishMessage;
        final String pt = MqttPublishPayload.bytesToStringAsString(recMess.payload.message);
        
        _messageStreamController.add({
          'topic': c[0].topic,
          'payload': pt,
        });
      });
      return true;
    } else {
      _client!.disconnect();
      return false;
    }
  }

  void disconnect() {
    _client?.disconnect();
  }

  void subscribe(String topic) {
    if (_client?.connectionStatus?.state == MqttConnectionState.connected) {
      _client!.subscribe(topic, MqttQos.atMostOnce);
    }
  }

  void publish(String topic, String payload) {
    if (_client?.connectionStatus?.state == MqttConnectionState.connected) {
      final builder = MqttClientPayloadBuilder();
      builder.addString(payload);
      _client!.publishMessage(topic, MqttQos.atLeastOnce, builder.payload!);
    }
  }

  void onConnected() {}
  void onDisconnected() {}
}
