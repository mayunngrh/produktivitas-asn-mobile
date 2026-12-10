import 'activity_model.dart';
import 'workplan_model.dart';

class ValidatorActivityUser {
  final String fullName;
  final String nip;
  final String instansi;

  ValidatorActivityUser({
    required this.fullName,
    required this.nip,
    required this.instansi,
  });

  factory ValidatorActivityUser.fromJson(Map<String, dynamic> json) {
    return ValidatorActivityUser(
      fullName: json['fullName'] ?? '',
      nip: json['nip'] ?? '',
      instansi: json['instansi'] ?? '',
    );
  }
}

class ValidatorActivityModel extends ActivityModel {
  final String? activityUserId; // top-level userId from the activity owner
  final ValidatorActivityUser? user;
  final WorkPlanModel? workPlan;
  final Map<String, dynamic>? verificationStatus;

  ValidatorActivityModel({
    required super.id,
    super.workPlanId,
    required super.title,
    required super.rhk,
    required super.description,
    super.activityType,
    required super.startTime,
    super.workDate,
    required super.createdAt,
    super.endTime,
    super.evidencePath,
    super.evidenceUrl,
    super.status,
    super.location,
    super.notes,
    super.duration,
    super.rejectionReason,
    super.lateReason,
    super.scheduledShiftEnd,
    super.expiresAt,
    super.verifiedAt,
    this.activityUserId,
    this.user,
    this.workPlan,
    this.verificationStatus,
  });

  factory ValidatorActivityModel.fromJson(Map<String, dynamic> json) {
    // Parse activity type
    ActivityType? activityType;
    if (json['activityType'] != null) {
      final typeStr = json['activityType'].toString().toLowerCase();
      if (typeStr.contains('field')) {
        activityType = ActivityType.fieldWork;
      } else if (typeStr.contains('office')) {
        activityType = ActivityType.officeWork;
      } else if (typeStr.contains('meeting')) {
        activityType = ActivityType.meeting;
      } else {
        activityType = ActivityType.other;
      }
    }

    // Parse status
    ActivityStatus status = ActivityStatus.inProgress;
    if (json['status'] != null) {
      final statusStr = json['status'].toString().toLowerCase();
      if (statusStr.contains('done') || statusStr.contains('completed')) {
        status = ActivityStatus.done;
      } else if (statusStr.contains('verification')) {
        status = ActivityStatus.inVerification;
      } else if (statusStr.contains('rejected')) {
        status = ActivityStatus.rejected;
      } else if (statusStr.contains('cancel') || statusStr.contains('cancelled') || statusStr.contains('canceled')) {
        status = ActivityStatus.cancelled;
      } else if (statusStr.contains('progress') || statusStr.contains('in_progress')) {
        status = ActivityStatus.inProgress;
      }
    }

    // Parse user
    ValidatorActivityUser? user;
    if (json['user'] != null && json['user'] is Map) {
      user = ValidatorActivityUser.fromJson(Map<String, dynamic>.from(json['user']));
    }

    // Parse work plan
    WorkPlanModel? workPlan;
    if (json['workPlan'] != null && json['workPlan'] is Map) {
      workPlan = WorkPlanModel.fromJson(Map<String, dynamic>.from(json['workPlan']));
    }

    // parse rejection reason from common keys
    String? rejectionReason = json['rejection_reason'] ?? json['reason'] ?? json['rejected_reason'] ?? json['rejectionReason'];

    // Verification deadline. Nested under `verificationStatus.expiresAt` on
    // detail responses; check top-level variants too for list endpoints.
    DateTime? expiresAt;
    dynamic rawExpiresAt = json['expiresAt'] ??
        json['expires_at'] ??
        json['expiredAt'] ??
        json['expired_at'] ??
        json['verificationDeadline'] ??
        json['verification_deadline'];
    if (rawExpiresAt == null && json['verificationStatus'] is Map) {
      final vs = json['verificationStatus'] as Map;
      rawExpiresAt = vs['expiresAt'] ?? vs['expires_at'] ?? vs['expiredAt'] ?? vs['expired_at'];
    }
    if (rawExpiresAt != null) {
      try {
        expiresAt = DateTime.parse(rawExpiresAt.toString()).toLocal();
      } catch (_) {}
    }

    // Verifier-approved timestamp.
    DateTime? verifiedAt;
    dynamic rawVerifiedAt = json['verifiedAt'] ??
        json['verified_at'] ??
        json['verificationTime'] ??
        json['verification_time'] ??
        json['approvedAt'] ??
        json['approved_at'];
    if (rawVerifiedAt == null && json['verificationStatus'] is Map) {
      final vs = json['verificationStatus'] as Map;
      rawVerifiedAt = vs['verifiedAt'] ??
          vs['verified_at'] ??
          vs['approvedAt'] ??
          vs['approved_at'];
    }
    if (rawVerifiedAt != null) {
      try {
        // .toLocal(): server returns this in UTC; without it "Diverifikasi pada"
        // renders the raw UTC wall-clock (7h off for WIB, e.g. 12:19 vs 19:19).
        verifiedAt = DateTime.parse(rawVerifiedAt.toString()).toLocal();
      } catch (_) {}
    }

    // Debug: log the rhk parsing
    final rhkFromJson = json['rhk'];
    final workPlanValue = workPlan?.workPlan;
    final finalRhk = workPlanValue ?? rhkFromJson ?? '';
    
    if (finalRhk.isEmpty) {
      print('⚠️ ValidatorActivityModel: RHK is empty for activity "${json['title']}"');
      print('   - workPlan.workPlan: $workPlanValue');
      print('   - json[\'rhk\']: $rhkFromJson');
      print('   - workPlanId: ${json['workPlanId']}');
    }

    return ValidatorActivityModel(
      id: json['id'].toString(),
      workPlanId: json['workPlanId']?.toString(),
      title: json['title'] ?? json['description'] ?? '',
      rhk: finalRhk,
      description: json['description'] ?? '',
      activityType: activityType,
      createdAt: _parseDateTime(json['createdAt'] ?? json['created_at']),
      workDate: ActivityModel.parseWorkDate(json),
      startTime: DateTime.parse(
        json['clockInTime'] ??
        json['clockInAt'] ??
        json['start_time'] ??
        json['startTime'] ??
        json['date'] ??
        DateTime.now().toIso8601String()
      ).toLocal(),
      endTime: _parseNullableDateTime(
        json['clockOutTime'] ??
        json['clockOutAt'] ??
        json['end_time'] ??
        json['endTime'] ??
        json['completedAt'] ??
        json['completed_at'] ??
        json['finishedAt'] ??
        json['finished_at']
      ),
      evidencePath: json['evidence_path'],
      evidenceUrl: json['evidenceUrl'] ?? json['evidence_url'],
      status: status,
      location: json['location'],
      notes: json['notes'],
      duration: _parseDurationValue(
        json['duration'] ??
        json['durationInSeconds'] ??
        json['duration_in_seconds'] ??
        json['activityDuration'] ??
        json['activity_duration'] ??
        json['totalDuration'] ??
        json['total_duration']
      ),
      activityUserId: json['userId']?.toString(),
      user: user,
      workPlan: workPlan,
      verificationStatus: json['verificationStatus'] != null
        ? Map<String, dynamic>.from(json['verificationStatus'])
        : null,
      rejectionReason: rejectionReason,
      lateReason: json['lateReason'] as String?,
      scheduledShiftEnd: DateTime.tryParse(json['scheduledShiftEnd']?.toString() ?? ''),
      expiresAt: expiresAt,
      verifiedAt: verifiedAt,
    );
  }

  static DateTime _parseDateTime(dynamic dateValue) {
    if (dateValue == null) return DateTime.now();
    try {
      // .toLocal(): server timestamps are UTC; without this the verificator
      // would see the raw UTC wall-clock (7h off for WIB).
      return DateTime.parse(dateValue.toString()).toLocal();
    } catch (e) {
      return DateTime.now();
    }
  }

  static DateTime? _parseNullableDateTime(dynamic dateValue) {
    if (dateValue == null) return null;
    try {
      return DateTime.parse(dateValue.toString()).toLocal();
    } catch (e) {
      return null;
    }
  }

  /// Parse duration value from various formats (int, string, double)
  static int? _parseDurationValue(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is double) return value.toInt();
    if (value is num) return value.toInt();
    return int.tryParse(value.toString());
  }
}

