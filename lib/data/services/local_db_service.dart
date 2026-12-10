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

    return await openDatabase(path, version: 9, onCreate: _createDB, onUpgrade: _upgradeDB);
  }

  Future<void> _createDB(Database db, int version) async {
    // We store all fields plus 'is_synced' and a server_id mapping
    await db.execute('''
      CREATE TABLE activities (
        id TEXT PRIMARY KEY,
        server_id TEXT,
        workPlanId TEXT,
        title TEXT,
        shiftType TEXT NOT NULL DEFAULT 'REGULER',
        rhk TEXT,
        description TEXT,
        activityType TEXT,
        start_time TEXT,
        work_date TEXT,
        clockInAt TEXT,
        end_time TEXT,
        clockOutAt TEXT,
        evidence_path TEXT,
        evidenceUrl TEXT,
        status TEXT,
        location TEXT,
        notes TEXT,
        duration INTEGER,
        is_synced INTEGER,
        rejection_reason TEXT,
        lateReason TEXT,
        scheduledShiftEnd TEXT,
        expires_at TEXT
      )
    ''');
    // Create indexes for common query patterns
    await db.execute('CREATE INDEX idx_synced ON activities(is_synced)');
    await db.execute('CREATE INDEX idx_start_time ON activities(start_time DESC)');
  }

  // Handle DB upgrades (v1 -> v2: add server_id), (v2 -> v3: add rejection_reason), (v3 -> v4: add indexes)
  Future<void> _upgradeDB(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 9) {
      await db.execute('ALTER TABLE activities ADD COLUMN scheduledShiftEnd TEXT');
    }
    if (oldVersion < 8) {
      await db.execute('ALTER TABLE activities ADD COLUMN work_date TEXT');
    }
    if (oldVersion < 7) {
      await db.execute('ALTER TABLE activities ADD COLUMN lateReason TEXT');
    }
    if (oldVersion < 6) {
      await db.execute("ALTER TABLE activities ADD COLUMN shiftType TEXT NOT NULL DEFAULT 'REGULER'");
    }
    if (oldVersion < 2) {
      try {
        await db.execute('ALTER TABLE activities ADD COLUMN server_id TEXT;');
      } catch (e) {
        print('LocalDB upgrade v1->v2: $e');
      }
    }
    if (oldVersion < 3) {
      try {
        await db.execute('ALTER TABLE activities ADD COLUMN rejection_reason TEXT;');
      } catch (e) {
        print('LocalDB upgrade v2->v3: $e');
      }
    }
    if (oldVersion < 4) {
      try {
        await db.execute('CREATE INDEX IF NOT EXISTS idx_synced ON activities(is_synced)');
        await db.execute('CREATE INDEX IF NOT EXISTS idx_start_time ON activities(start_time DESC)');
      } catch (e) {
        print('LocalDB upgrade v3->v4 (indexes): $e');
      }
    }
    if (oldVersion < 5) {
      try {
        await db.execute('ALTER TABLE activities ADD COLUMN expires_at TEXT;');
      } catch (e) {
        print('LocalDB upgrade v4->v5 (expires_at): $e');
      }
    }
  }

  // 1. Insert or Update Activity
  Future<void> saveActivity(ActivityModel activity, {bool isSynced = false}) async {
    final db = await instance.database;
    final data = <String, dynamic>{
      'id': activity.id,
      // Persist server_id if available
      'server_id': activity.serverId,
      'workPlanId': activity.workPlanId,
      'title': activity.title,
      'shiftType': activity.shiftType.apiValue,
      'rhk': activity.rhk,
      'description': activity.description,
      'activityType': activity.activityType?.toString(),
      'start_time': activity.startTime.toIso8601String(),
      'work_date': activity.workDate.toIso8601String(),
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
      'rejection_reason': activity.rejectionReason,
      'lateReason': activity.lateReason,
      'scheduledShiftEnd': activity.scheduledShiftEnd?.toIso8601String(),
      'expires_at': activity.expiresAt?.toIso8601String(),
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

  // 4. Delete activity by id
  Future<void> deleteActivity(String id) async {
    final db = await instance.database;
    await db.delete('activities', where: 'id = ?', whereArgs: [id]);
  }

  // 5. Delete all activities (useful for tests or logout)
  Future<void> deleteAllActivities() async {
    final db = await instance.database;
    await db.delete('activities');
  }
}
