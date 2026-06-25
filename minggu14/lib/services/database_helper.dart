import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/sensor_data.dart';

class DatabaseHelper {
  static final DatabaseHelper _instance = DatabaseHelper._internal();
  factory DatabaseHelper() => _instance;
  DatabaseHelper._internal();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await initDb();
    return _db!;
  }

  Future<Database> initDb() async {
    String path = join(await getDatabasesPath(), 'sensor_history.db');
    return await openDatabase(
      path,
      version: 1,
      onCreate: (Database db, int version) async {
        await db.execute('''
          CREATE TABLE SENSOR_HISTORY (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            temperature REAL,
            humidity REAL,
            created_at DATETIME
          )
        ''');
      },
    );
  }

  Future<int> insertSensorData(SensorData data) async {
    final db = await database;
    return await db.insert('SENSOR_HISTORY', data.toMap());
  }

  Future<List<SensorData>> getLastTenData() async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'SENSOR_HISTORY',
      orderBy: 'created_at DESC',
      limit: 10,
    );
    // Reverse so the oldest of the last 10 is first, and newest is last.
    return List.generate(maps.length, (i) {
      return SensorData.fromMap(maps[i]);
    }).reversed.toList();
  }

  Future<void> clearHistory() async {
    final db = await database;
    await db.delete('SENSOR_HISTORY');
  }
}
