class SensorData {
  final int? id;
  final double temperature;
  final double humidity;
  final DateTime createdAt;

  SensorData({
    this.id,
    required this.temperature,
    required this.humidity,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'temperature': temperature,
      'humidity': humidity,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory SensorData.fromMap(Map<String, dynamic> map) {
    return SensorData(
      id: map['id'],
      temperature: map['temperature'],
      humidity: map['humidity'],
      createdAt: DateTime.parse(map['created_at']),
    );
  }
}
