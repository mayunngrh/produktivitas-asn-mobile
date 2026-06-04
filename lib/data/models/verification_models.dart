class SubordinateModel {
  final String id;
  final String name;
  final String jobTitle;
  final String score; // e.g., "90.1%"
  final String imageUrl;
  final List<VerificationActivity> recentActivities;

  SubordinateModel({
    required this.id,
    required this.name,
    required this.jobTitle,
    required this.score,
    required this.imageUrl,
    this.recentActivities = const [],
  });
}

class VerificationActivity {
  final String id;
  final String title;
  final String date; // e.g., "30 Sept 2025"
  final String status; // "pending", "approved", "rejected"

  // Details for the Detail Screen
  final String? rhk;
  final String? workPlanId; // Add workPlanId to resolve RHK
  final String? description;
  final String? evidenceUrl;

  VerificationActivity({
    required this.id,
    required this.title,
    required this.date,
    required this.status,
    this.rhk,
    this.workPlanId,
    this.description,
    this.evidenceUrl,
  });
}