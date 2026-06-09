class VerificationStatusModel {
  final String id;
  final String activityId;
  final String? validatorId;
  final String? userId; // User ID for fetching activities (might be null)
  final String? asnId; // ASN ID - use this to fetch activities
  final String status;
  final String? reason;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? name;
  final String? jobTitle;
  final double? productivityRate;

  VerificationStatusModel({
    required this.id,
    required this.activityId,
    this.validatorId,
    this.userId,
    this.asnId,
    this.name,
    this.jobTitle,
    required this.status,
    this.reason,
    this.productivityRate,
    required this.createdAt,
    required this.updatedAt,
  });

  factory VerificationStatusModel.fromJson(Map<String, dynamic> json) {
    print('DEBUG VerificationStatusModel.fromJson: Raw JSON: $json');
    print('DEBUG VerificationStatusModel.fromJson: Available keys: ${json.keys.join(', ')}');

    final model = VerificationStatusModel(
      id: json['id'].toString(),
      activityId: json['activityId']?.toString() ?? '',
      validatorId: json['validatorId']?.toString(),
      userId: json['userId']?.toString() ?? json['user']?['id']?.toString(),
      asnId: json['asnId']?.toString() ?? json['id']?.toString(), // Use assignee's id as asnId
      name: json['name'] as String?,
      jobTitle: (json['jabatan'] as Map<String, dynamic>?)?['title'] as String?,
      productivityRate: (json['productivityRate'] as num?)?.toDouble(),
      status: json['status']?.toString() ?? 'pending',
      reason: json['reason']?.toString(),
      createdAt: _parseDateTime(json['createdAt']),
      updatedAt: _parseDateTime(json['updatedAt']),
    );

    print('DEBUG VerificationStatusModel.fromJson: Parsed userId: ${model.userId}, asnId: ${model.asnId}');
    return model;
  }

  static DateTime _parseDateTime(dynamic dateValue) {
    if (dateValue == null) return DateTime.now();
    try {
      // .toLocal(): these are UTC instants from the server; convert so any
      // time-of-day display matches device-local time (WIB), per app convention.
      return DateTime.parse(dateValue.toString()).toLocal();
    } catch (e) {
      return DateTime.now();
    }
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'activityId': activityId,
      'name': name,
      'jobTitle': jobTitle,
      'productivityRate': productivityRate,
      if (validatorId != null) 'validatorId': validatorId,
      if (userId != null) 'userId': userId,
      if (asnId != null) 'asnId': asnId,
      'status': status,
      if (reason != null) 'reason': reason,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  VerificationStatusModel copyWith({
    String? id,
    String? activityId,
    String? validatorId,
    String? status,
    String? reason,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return VerificationStatusModel(
      id: id ?? this.id,
      activityId: activityId ?? this.activityId,
      validatorId: validatorId ?? this.validatorId,
      status: status ?? this.status,
      reason: reason ?? this.reason,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}