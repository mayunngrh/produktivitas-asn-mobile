enum ActivityStatus { inProgress, done, pending }
enum ActivityType { fieldWork, officeWork, meeting, other }

class ActivityModel {
  final String id;
  final String? workPlanId; // Link to WorkPlan
  final String title;
  final String rhk; // Rencana Hasil Kerja
  final String description;
  final ActivityType? activityType;
  final DateTime startTime; // clockInAt
  final DateTime? endTime; // clockOutAt
  final String? evidencePath; // Can be local path (offline)
  final String? evidenceUrl; // Server URL for uploaded evidence
  final ActivityStatus status;
  final String? location; // Location coordinates or address
  final String? notes; // Additional notes
  final int? duration; // Duration in seconds

  ActivityModel({
    required this.id,
    this.workPlanId,
    required this.title,
    required this.rhk,
    required this.description,
    this.activityType,
    required this.startTime,
    this.endTime,
    this.evidencePath,
    this.evidenceUrl,
    this.status = ActivityStatus.inProgress,
    this.location,
    this.notes,
    this.duration,
  });

  // Helper method to get activity type string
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

  // Calculate duration
  Duration get getDuration {
    if (duration != null) {
      return Duration(seconds: duration!);
    }
    final end = endTime ?? DateTime.now();
    return end.difference(startTime);
  }

  // --- NEW: Factory to convert JSON (Server/DB) to Object ---
  factory ActivityModel.fromJson(Map<String, dynamic> json) {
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
      } else if (statusStr.contains('pending')) {
        status = ActivityStatus.pending;
      }
    }

    return ActivityModel(
      // Ensure 'id' is converted to String even if server sends int
      id: json['id'].toString(),
      workPlanId: json['workPlanId']?.toString(),
      title: json['title'] ?? json['description'] ?? '',
      rhk: json['rhk'] ?? '',
      description: json['description'] ?? '',
      activityType: activityType,

      // Parse dates safely - support multiple field names
      startTime: DateTime.parse(
          json['clockInAt'] ?? json['start_time'] ?? json['startTime'] ?? DateTime.now().toIso8601String()),
      endTime: json['clockOutAt'] != null
          ? DateTime.parse(json['clockOutAt'])
          : (json['end_time'] != null ? DateTime.parse(json['end_time']) : null),

      // Map 'evidence_url' (from server) or 'evidence_path' (local)
      evidencePath: json['evidence_path'],
      evidenceUrl: json['evidenceUrl'] ?? json['evidence_url'],

      status: status,
      location: json['location'],
      notes: json['notes'],
      duration: json['duration'] != null ? int.tryParse(json['duration'].toString()) : null,
    );
  }

  // --- NEW: Method to convert Object to JSON (for API/DB) ---
  Map<String, dynamic> toJson() {
    String? activityTypeStr;
    if (activityType != null) {
      switch (activityType!) {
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
      }
    }

    String statusStr = 'inProgress';
    switch (status) {
      case ActivityStatus.done:
        statusStr = 'done';
        break;
      case ActivityStatus.pending:
        statusStr = 'pending';
        break;
      case ActivityStatus.inProgress:
        statusStr = 'inProgress';
        break;
    }

    return {
      'id': id,
      if (workPlanId != null) 'workPlanId': workPlanId,
      'title': title,
      'rhk': rhk,
      'description': description,
      if (activityTypeStr != null) 'activityType': activityTypeStr,
      'clockInAt': startTime.toIso8601String(),
      'start_time': startTime.toIso8601String(),
      if (endTime != null) 'clockOutAt': endTime!.toIso8601String(),
      if (endTime != null) 'end_time': endTime!.toIso8601String(),
      if (evidencePath != null) 'evidence_path': evidencePath,
      if (evidenceUrl != null) 'evidenceUrl': evidenceUrl,
      'status': statusStr,
      if (location != null) 'location': location,
      if (notes != null) 'notes': notes,
      if (duration != null) 'duration': duration,
    };
  }

  // CopyWith Helper (for updating state immutably)
  ActivityModel copyWith({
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
  }) {
    return ActivityModel(
      id: id,
      workPlanId: workPlanId ?? this.workPlanId,
      title: title ?? this.title,
      rhk: rhk ?? this.rhk,
      description: description ?? this.description,
      activityType: activityType ?? this.activityType,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      evidencePath: evidencePath ?? this.evidencePath,
      evidenceUrl: evidenceUrl ?? this.evidenceUrl,
      status: status ?? this.status,
      location: location ?? this.location,
      notes: notes ?? this.notes,
      duration: duration ?? this.duration,
    );
  }
}

