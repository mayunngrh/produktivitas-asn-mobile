import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/activity_model.dart';

class LocalDatabaseService {
  static final LocalDatabaseService instance = LocalDatabaseService._init();
  static Database? _database;

  LocalDatabaseService._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('activity_local.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(path, version: 1, onCreate: _createDB);
  }

  Future<void> _createDB(Database db, int version) async {
    // We store all fields plus 'is_synced'
    await db.execute('''
      CREATE TABLE activities (
        id TEXT PRIMARY KEY,
        workPlanId TEXT,
        title TEXT,
        rhk TEXT,
        description TEXT,
        activityType TEXT,
        start_time TEXT,
        clockInAt TEXT,
        end_time TEXT,
        clockOutAt TEXT,
        evidence_path TEXT,
        evidenceUrl TEXT,
        status TEXT,
        location TEXT,
        notes TEXT,
        duration INTEGER,
        is_synced INTEGER
      )
    ''');
  }

  // 1. Insert or Update Activity
  Future<void> saveActivity(ActivityModel activity, {bool isSynced = false}) async {
    final db = await instance.database;
    final data = <String, dynamic>{
      'id': activity.id,
      'workPlanId': activity.workPlanId,
      'title': activity.title,
      'rhk': activity.rhk,
      'description': activity.description,
      'activityType': activity.activityType?.toString(),
      'start_time': activity.startTime.toIso8601String(),
      'clockInAt': activity.startTime.toIso8601String(),
      'end_time': activity.endTime?.toIso8601String(),
      'clockOutAt': activity.endTime?.toIso8601String(),
      'evidence_path': activity.evidencePath,
      'evidenceUrl': activity.evidenceUrl,
      'status': activity.status.toString().split('.').last,
      'location': activity.location,
      'notes': activity.notes,
      'duration': activity.duration,
      'is_synced': isSynced ? 1 : 0,
    };

    await db.insert(
      'activities',
      data,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // 2. Get All Activities (For UI display)
  Future<List<ActivityModel>> getAllActivities() async {
    final db = await instance.database;
    final result = await db.query('activities', orderBy: 'start_time DESC');

    return result.map((json) => ActivityModel.fromJson(json)).toList();
  }

  // 3. Get Unsynced Activities (For Background Sync)
  Future<List<ActivityModel>> getUnsyncedActivities() async {
    final db = await instance.database;
    final result = await db.query('activities', where: 'is_synced = ?', whereArgs: [0]);

    return result.map((json) => ActivityModel.fromJson(json)).toList();
  }
}