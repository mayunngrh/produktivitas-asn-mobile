class WorkPlanModel {
  final String id;
  final String workPlan;
  final String? description;
  final String? target;
  final DateTime? startDate;
  final DateTime? endDate;
  final String? status;

  WorkPlanModel({
    required this.id,
    required this.workPlan,
    this.description,
    this.target,
    this.startDate,
    this.endDate,
    this.status,
  });

  factory WorkPlanModel.fromJson(Map<String, dynamic> json) {
    return WorkPlanModel(
      id: json['id']?.toString() ?? '',
      workPlan: json['workPlan'] ?? json['name'] ?? '',
      description: json['description'],
      target: json['target'],
      startDate: json['startDate'] != null ? DateTime.parse(json['startDate'].toString()) : null,
      endDate: json['endDate'] != null ? DateTime.parse(json['endDate'].toString()) : null,
      status: json['status'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': workPlan,
      'description': description,
      'target': target,
      'startDate': startDate?.toIso8601String(),
      'endDate': endDate?.toIso8601String(),
      'status': status,
    };
  }

  @override
  String toString() => workPlan;
}

