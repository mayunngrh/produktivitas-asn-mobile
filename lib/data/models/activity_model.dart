// Dart
enum ActivityStatus { inProgress, inVerification, done, rejected, cancelled }
enum ActivityType { fieldWork, officeWork, meeting, other }

enum ShiftType {
  reguler('REGULER', 'Reguler'),
  pagi('PAGI', 'Pagi'),
  siang('SIANG', 'Siang'),
  malam('MALAM', 'Malam');

  const ShiftType(this.apiValue, this.label);
  final String apiValue;
  final String label;

  static ShiftType fromJson(Object? value) => ShiftType.values.firstWhere(
    (shift) => shift.apiValue == value?.toString().toUpperCase(),
    orElse: () => ShiftType.reguler,
  );
}

class ActivityModel {
  final String id; // local id (may be timestamp or server uuid)
  final String? serverId; // explicit server uuid mapping
  final String? workPlanId;
  final ShiftType shiftType;
  final String title;
  final String rhk;
  final String description;
  final ActivityType? activityType;
  final DateTime startTime;
  final DateTime workDate;
  final DateTime createdAt;
  final DateTime? endTime;
  final String? evidencePath;
  final String? evidenceUrl;
  final ActivityStatus status;
  final String? location;
  final String? notes;
  final int? duration;
  final String? lateReason;
  final DateTime? scheduledShiftEnd;
  final String? rejectionReason; // new: store server-provided rejection reason
  /// Server-computed deadline for verifier action. Set when the activity
  /// transitions to inVerification (clock-out + 7 business days, accounting
  /// for Indonesian public holidays — computed on the backend). When this
  /// passes, the backend cron flips status to cancelled.
  final DateTime? expiresAt;
  /// Timestamp the verifier approved this activity. Captured client-side at
  /// the moment of approval; the backend will also start returning this once
  /// the field is added there (parsed from common key variants below).
  final DateTime? verifiedAt;

  ActivityModel({
    required this.id,
    this.serverId,
    this.workPlanId,
    required this.title,
    this.shiftType = ShiftType.reguler,
    required this.rhk,
    required this.description,
    this.activityType,
    required this.startTime,
    DateTime? workDate,
    required this.createdAt,
    this.endTime,
    this.evidencePath,
    this.evidenceUrl,
    this.status = ActivityStatus.inProgress,
    this.location,
    this.notes,
    this.duration,
    this.rejectionReason,
    this.lateReason,
    this.scheduledShiftEnd,
    this.expiresAt,
    this.verifiedAt,
  }) : workDate = workDate ?? witaWorkDate(startTime);

  static DateTime witaWorkDate(DateTime timestamp) {
    final wita = timestamp.toUtc().add(const Duration(hours: 8));
    return DateTime.utc(wita.year, wita.month, wita.day);
  }

  static DateTime? parseWorkDate(Map<String, dynamic> json) {
    final cached = DateTime.tryParse(json['work_date']?.toString() ?? '');
    if (cached != null) {
      return DateTime.utc(cached.year, cached.month, cached.day);
    }
    final raw = json['date']?.toString();
    final timestamp = raw == null ? null : DateTime.tryParse(raw);
    if (timestamp == null) return null;
    if (raw!.length == 10) {
      return DateTime.utc(timestamp.year, timestamp.month, timestamp.day);
    }
    return witaWorkDate(timestamp);
  }

  String get activityTypeString {
    switch (activityType) {
      case ActivityType.fieldWork:
        return 'Field Work';
      case ActivityType.officeWork:
        return 'Office Work';
      case ActivityType.meeting:
        return 'Meeting';
      case ActivityType.other:
        return 'Other';
      default:
        return 'Unknown';
    }
  }

  Duration get getDuration {
    if (endTime == null) return Duration.zero;
    return endTime!.difference(startTime);
  }

  bool get isLate => lateReason?.trim().isNotEmpty == true ||
      (status == ActivityStatus.inProgress &&
          scheduledShiftEnd != null &&
          DateTime.now().isAfter(scheduledShiftEnd!.add(const Duration(hours: 4))));

  /// Calendar days remaining until `expiresAt`. Rounded up so a deadline
  /// 30 minutes from now still reads as "1 day left". Returns null when the
  /// activity is not pending verification or no deadline is set. Returns 0
  /// once the deadline has passed.
  int? get verificationDaysRemaining {
    if (expiresAt == null) return null;
    if (status != ActivityStatus.inVerification) return null;
    final now = DateTime.now();
    if (!expiresAt!.isAfter(now)) return 0;
    final diff = expiresAt!.difference(now);
    // Ceil to whole days so partial days round up.
    return (diff.inMinutes / (60 * 24)).ceil();
  }

  /// True when the verifier can no longer act: deadline has passed but the
  /// server cron may not have flipped the status yet, OR the server already
  /// flipped to cancelled. UI must defensively block approve/reject in both.
  bool get isVerificationExpired {
    if (expiresAt == null) return false;
    if (status != ActivityStatus.inVerification) return false;
    return !expiresAt!.isAfter(DateTime.now());
  }

  /// Human-readable label for the verification deadline. Null when no
  /// deadline is set or the activity is not pending verification.
  String? get verificationExpiryLabel {
    if (isVerificationExpired) return 'Kedaluwarsa';
    final days = verificationDaysRemaining;
    if (days == null) return null;
    return 'Sisa $days hari';
  }

  factory ActivityModel.fromJson(Map<String, dynamic> json) {
    try {
      print('DEBUG ActivityModel.fromJson: Parsing activity ${json['id'] ?? json['uuid'] ?? json['server_id']}');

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

      ActivityStatus status = ActivityStatus.inProgress;
      if (json['status'] != null) {
        final statusStr = json['status'].toString().toLowerCase();
        print('DEBUG ActivityModel.fromJson: Status string: $statusStr');
        if (statusStr.contains('done') || statusStr.contains('completed')) {
          status = ActivityStatus.done;
        } else if (statusStr.contains('verification')) {
          status = ActivityStatus.inVerification;
        } else if (statusStr.contains('rejected')) {
          status = ActivityStatus.rejected;
        } else if (statusStr.contains('cancel') || statusStr.contains('cancelled') || statusStr.contains('canceled')) {
          // handle server variants: 'cancelled', 'canceled', 'CANCELLED'
          status = ActivityStatus.cancelled;
        } else if (statusStr.contains('progress') || statusStr.contains('in_progress')) {
          status = ActivityStatus.inProgress;
        }
      }

      // Parse startTime
      DateTime startTime;
      try {
        final clockInTime = json['clockInTime'] ??
                          json['clockInAt'] ??
                          json['start_time'] ??
                          json['startTime'];
        print('DEBUG ActivityModel.fromJson: clockInTime value: $clockInTime');
        // .toLocal(): the server returns UTC (or +07:00) timestamps which
        // DateTime.parse() yields as isUtc==true; without this the verificator
        // form renders the raw UTC wall-clock (e.g. 06:24 instead of 13:24 WIB).
        startTime = DateTime.parse(clockInTime ?? DateTime.now().toIso8601String()).toLocal();
      } catch (e) {
        print('ERROR ActivityModel.fromJson: Failed to parse startTime: $e');
        startTime = DateTime.now();
      }

      // Parse endTime
      DateTime? endTime;
      try {
        // DEBUG: Log all available keys related to clockOutTime
        final clockOutKeys = ['clockOutTime', 'clockOutAt', 'end_time', 'endTime', 'completedAt', 'completed_at', 'finishedAt', 'finished_at'];
        final availableKeys = clockOutKeys.where((key) => json[key] != null).toList();
        print('DEBUG ActivityModel.fromJson: Available clockOutTime keys: $availableKeys');
        if (availableKeys.isEmpty) {
          print('DEBUG ActivityModel.fromJson: ⚠️ No clockOutTime found! All JSON keys: ${json.keys.toList()}');
        }
        
        final rawClockOut = json['clockOutTime'] ??
            json['clockOutAt'] ??
            json['end_time'] ??
            json['endTime'] ??
            json['completedAt'] ??
            json['completed_at'] ??
            json['finishedAt'] ??
            json['finished_at'];
        if (rawClockOut != null) {
          // .toLocal(): convert the server's UTC timestamp to device-local time.
          endTime = DateTime.parse(rawClockOut.toString()).toLocal();
        }
      } catch (e) {
        print('ERROR ActivityModel.fromJson: Failed to parse endTime: $e');
        endTime = null;
      }

      // Determine id and serverId: server may return 'id' as uuid or numeric local id may exist; also support 'uuid' or 'server_id'
      String rawId = '';
      String? serverId;
      if (json['server_id'] != null) {
        serverId = json['server_id']?.toString();
      }
      if (json['uuid'] != null) {
        serverId = serverId ?? json['uuid']?.toString();
      }

      if (json['id'] != null) {
        rawId = json['id'].toString();
      } else if (serverId != null) {
        rawId = serverId;
      } else {
        rawId = DateTime.now().millisecondsSinceEpoch.toString();
      }

      // parse rejection reason from several possible keys
      String? rejectionReason;
      rejectionReason = json['rejection_reason'] ?? json['reason'] ?? json['rejected_reason'] ?? json['rejectionReason'];

      // Verification deadline (server-computed). Accept several key variants
      // and SQLite's snake_case column. Silently null when unparseable so an
      // unexpected payload shape doesn't crash the whole list fetch.
      // Verification deadline. The server nests this inside
      // `verificationStatus.expiresAt` on /activity/:id; some other endpoints
      // may surface it at top-level under various names. Check both.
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

      // Verifier-approved timestamp. Mirrors the expiresAt extraction: check
      // common top-level variants and the nested verificationStatus envelope.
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
          verifiedAt = DateTime.parse(rawVerifiedAt.toString()).toLocal();
        } catch (_) {}
      }

      // Robust evidence URL extraction
      String? evidenceUrl;
      final tryKeys = [
        'evidenceUrl', 'evidence_url', 'url', 'secure_url', 'secureUrl'
      ];
      for (final k in tryKeys) {
        final v = json[k];
        if (v is String && v.trim().isNotEmpty) {
          evidenceUrl = v;
          break;
        }
      }
      if (evidenceUrl == null) {
        // Try nested objects such as { file: { url: .., secure_url: .. } } or { data: { ... } }
        final nestedMaps = <Map<String, dynamic>>[];
        final fileMap = json['file'];
        if (fileMap is Map) nestedMaps.add(Map<String, dynamic>.from(fileMap));
        final dataMap = json['data'];
        if (dataMap is Map) nestedMaps.add(Map<String, dynamic>.from(dataMap));
        for (final m in nestedMaps) {
          for (final k in tryKeys) {
            final v = m[k];
            if (v is String && v.trim().isNotEmpty) {
              evidenceUrl = v;
              break;
            }
          }
          if (evidenceUrl != null) break;
        }
      }

      final activity = ActivityModel(
        id: rawId,
        serverId: serverId,
        workPlanId: (
          json['workPlanId'] ??
          json['work_plan_id'] ??
          json['workplan_id'] ??
          json['workplanId'] ??
          json['workplan'] ??
          (json['workPlan'] is Map ? (json['workPlan'] as Map)['id'] : null)
        )?.toString(),
        shiftType: ShiftType.fromJson(json['shiftType']),
        title: json['title'] ?? json['description'] ?? '',
        rhk: _extractRhk(json),
        description: json['description'] ?? '',
        activityType: activityType,
        createdAt: _parseDateTime(json['createdAt'] ?? json['created_at']),
        startTime: startTime,
        workDate: parseWorkDate(json),
        endTime: endTime,
        evidencePath: json['evidence_path'],
        evidenceUrl: evidenceUrl,
        status: status,
        location: json['location'],
        notes: json['notes'],
        duration: _parseDuration(
          json['duration'] ??
          json['durationInSeconds'] ??
          json['duration_in_seconds'] ??
          json['activityDuration'] ??
          json['activity_duration'] ??
          json['totalDuration'] ??
          json['total_duration']
        ),
        rejectionReason: rejectionReason,
        lateReason: json['lateReason'] as String?,
        scheduledShiftEnd: DateTime.tryParse(json['scheduledShiftEnd']?.toString() ?? ''),
        expiresAt: expiresAt,
        verifiedAt: verifiedAt,
      );

      print('DEBUG ActivityModel.fromJson: ✅ Successfully created ActivityModel: ${activity.id} (serverId=${activity.serverId})');
      print('DEBUG ActivityModel.fromJson: duration=${activity.duration}, endTime=${activity.endTime}');
      return activity;
    } catch (e, stackTrace) {
      print('ERROR ActivityModel.fromJson: Failed to parse activity: $e');
      print('ERROR ActivityModel.fromJson: Stack trace: $stackTrace');
      print('ERROR ActivityModel.fromJson: JSON data: $json');
      rethrow;
    }
  }

  /// Extract RHK from JSON, checking both direct field and workPlan object
  static String _extractRhk(Map<String, dynamic> json) {
    // First check direct rhk field
    if (json['rhk'] != null && json['rhk'].toString().isNotEmpty) {
      return json['rhk'].toString();
    }
    
    // Then check workPlan object
    if (json['workPlan'] != null && json['workPlan'] is Map) {
      try {
        final workPlan = json['workPlan'] as Map<String, dynamic>;
        final workPlanValue = workPlan['workPlan'] ?? workPlan['work_plan'] ?? workPlan['title'] ?? workPlan['name'];
        if (workPlanValue != null && workPlanValue.toString().isNotEmpty) {
          print('DEBUG ActivityModel: Extracted RHK from workPlan object: $workPlanValue');
          return workPlanValue.toString();
        }
      } catch (e) {
        print('DEBUG ActivityModel: Failed to extract RHK from workPlan: $e');
      }
    }
    
    // Fallback to empty string
    return '';
  }

  static DateTime _parseDateTime(dynamic dateValue) {
    if (dateValue == null) return DateTime.now();
    try {
      return DateTime.parse(dateValue.toString()).toLocal();
    } catch (e) {
      return DateTime.now();
    }
  }

  /// Parse duration value from various formats (int, string, double)
  static int? _parseDuration(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is double) return value.toInt();
    if (value is num) return value.toInt();
    return int.tryParse(value.toString());
  }

  Map<String, dynamic> toJson() {
    String? activityTypeStr;
    switch (activityType) {
      case ActivityType.fieldWork:
        activityTypeStr = 'fieldWork';
        break;
      case ActivityType.officeWork:
        activityTypeStr = 'officeWork';
        break;
      case ActivityType.meeting:
        activityTypeStr = 'meeting';
        break;
      case ActivityType.other:
        activityTypeStr = 'other';
        break;
      default:
        activityTypeStr = null;
    }

    String statusStr = 'inProgress';
    switch (status) {
      case ActivityStatus.done:
        statusStr = 'done';
        break;
      case ActivityStatus.rejected:
        statusStr = 'rejected';
        break;
      case ActivityStatus.inProgress:
        statusStr = 'inProgress';
        break;
      case ActivityStatus.inVerification:
        statusStr = 'inVerification';
        break;
      case ActivityStatus.cancelled:
        statusStr = 'cancelled';
        break;
    }

    return {
      // Keep 'id' to match server expectations when available
      'id': id,
      if (workPlanId != null) 'workPlanId': workPlanId,
      'title': title,
      'shiftType': shiftType.apiValue,
      'rhk': rhk,
      'description': description,
      if (activityTypeStr != null) 'activityType': activityTypeStr,
      'clockInAt': startTime.toIso8601String(),
      'start_time': startTime.toIso8601String(),
      'work_date': workDate.toIso8601String(),
      if (endTime != null) 'clockOutAt': endTime!.toIso8601String(),
      if (endTime != null) 'end_time': endTime!.toIso8601String(),
      if (evidencePath != null) 'evidence_path': evidencePath,
      if (evidenceUrl != null) 'evidenceUrl': evidenceUrl,
      'status': statusStr,
      if (location != null) 'location': location,
      if (notes != null) 'notes': notes,
      if (duration != null) 'duration': duration,
      if (rejectionReason != null) 'rejection_reason': rejectionReason,
      if (lateReason != null) 'lateReason': lateReason,
      if (scheduledShiftEnd != null) 'scheduledShiftEnd': scheduledShiftEnd!.toIso8601String(),
      if (expiresAt != null) 'expires_at': expiresAt!.toIso8601String(),
      if (verifiedAt != null) 'verifiedAt': verifiedAt!.toIso8601String(),
      if (verifiedAt != null) 'verified_at': verifiedAt!.toIso8601String(),
    };
  }

  ActivityModel copyWith({
    ShiftType? shiftType,
    String? workPlanId,
    String? title,
    String? rhk,
    String? description,
    ActivityType? activityType,
    DateTime? startTime,
    DateTime? endTime,
    String? evidencePath,
    String? evidenceUrl,
    ActivityStatus? status,
    String? location,
    String? notes,
    int? duration,
    String? rejectionReason,
    DateTime? expiresAt,
    DateTime? verifiedAt,
  }) {
    return ActivityModel(
      id: id,
      serverId: serverId,
      workPlanId: workPlanId ?? this.workPlanId,
      title: title ?? this.title,
      shiftType: shiftType ?? this.shiftType,
      rhk: rhk ?? this.rhk,
      description: description ?? this.description,
      activityType: activityType ?? this.activityType,
      startTime: startTime ?? this.startTime,
      workDate: workDate,
      createdAt: createdAt,
      endTime: endTime ?? this.endTime,
      evidencePath: evidencePath ?? this.evidencePath,
      evidenceUrl: evidenceUrl ?? this.evidenceUrl,
      status: status ?? this.status,
      location: location ?? this.location,
      notes: notes ?? this.notes,
      duration: duration ?? this.duration,
      rejectionReason: rejectionReason ?? this.rejectionReason,
      lateReason: lateReason,
      scheduledShiftEnd: scheduledShiftEnd,
      expiresAt: expiresAt ?? this.expiresAt,
      verifiedAt: verifiedAt ?? this.verifiedAt,
    );
  }
}
