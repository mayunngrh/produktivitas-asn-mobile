import 'package:flutter/material.dart';
import '../data/models/verification_models.dart';
import '../data/services/api_service.dart';

class VerificationProvider extends ChangeNotifier {
  final ApiService _apiService;

  VerificationProvider(this._apiService);

  List<SubordinateModel> _subordinates = [];
  bool _isLoading = false;

  List<SubordinateModel> get subordinates => _subordinates;
  bool get isLoading => _isLoading;

  List<Map<String, dynamic>> get pendingVerifications {
    List<Map<String, dynamic>> list = [];

    for (var sub in _subordinates) {
      for (var act in sub.recentActivities) {
        if (act.status == 'pending') {
          list.add({
            'subordinateName': sub.name,
            'subordinateImage': sub.imageUrl,
            'activity': act,
          });
        }
      }
    }
    return list;
  }

  // --- ACTIONS ---

  // 1. Fetch list of subordinates for the dashboard
  Future<void> fetchSubordinates() async {
    _isLoading = true;
    notifyListeners();

    try {
      // MOCK DATA (Replace with: final response = await _apiService.getSubordinates();)
      await Future.delayed(const Duration(seconds: 1)); // Simulate delay

      _subordinates = [
        SubordinateModel(
          id: "1",
          name: "Wayan Dharma",
          jobTitle: "Pranata Komputer",
          score: "90.1%",
          imageUrl: "https://i.pravatar.cc/150?img=11",
          recentActivities: [
            VerificationActivity(id: "101", title: "Mengikuti Rapat Internal", date: "30 Sept 2025", status: "approved"),
            VerificationActivity(id: "102", title: "Menyusun Konsep Naskah", date: "30 Sept 2025", status: "rejected"),
            VerificationActivity(id: "103", title: "Melakukan Coding", date: "30 Sept 2025", status: "pending", rhk: "Terlaksananya coding", description: "Membuat modul login", evidenceUrl: "path/to/image"),
          ],
        ),
        SubordinateModel(
          id: "2",
          name: "Ludy Osama",
          jobTitle: "Analis Kebijakan",
          score: "87.4%",
          imageUrl: "https://i.pravatar.cc/150?img=12",
          recentActivities: [
            VerificationActivity(id: "201", title: "Analisis Data", date: "30 Sept 2025", status: "approved"),
            VerificationActivity(id: "202", title: "Drafting Policy", date: "30 Sept 2025", status: "pending", rhk: "Dokumen Policy", description: "Drafting bab 1", evidenceUrl: "path/to/image"),
          ],
        ),
      ];
    } catch (e) {
      print("Error fetching subordinates: $e");
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // 2. Verify an Activity (Approve/Reject)
  Future<bool> verifyActivity(String activityId, bool isApproved) async {
    try {
      // Replace with: await _apiService.verifyActivity(activityId, isApproved ? 'approved' : 'rejected');
      await Future.delayed(const Duration(milliseconds: 500));

      // Update local state to reflect change immediately
      for (var sub in _subordinates) {
        final index = sub.recentActivities.indexWhere((a) => a.id == activityId);
        if (index != -1) {
          // Create a new activity object with updated status (since fields are final)
          final old = sub.recentActivities[index];
          final updated = VerificationActivity(
            id: old.id,
            title: old.title,
            date: old.date,
            status: isApproved ? "approved" : "rejected",
            rhk: old.rhk,
            description: old.description,
            evidenceUrl: old.evidenceUrl,
          );
          sub.recentActivities[index] = updated;
        }
      }

      notifyListeners();
      return true;
    } catch (e) {
      return false;
    }
  }
}