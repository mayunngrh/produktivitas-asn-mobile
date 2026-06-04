class RankingModel {
  final String asnId;
  final String asnName;
  final int productivityRanking;
  final int activityRanking;
  final int totalAsn;

  RankingModel({
    required this.asnId,
    required this.asnName,
    required this.productivityRanking,
    required this.activityRanking,
    required this.totalAsn,
  });

  factory RankingModel.fromJson(Map<String, dynamic> json) {
    return RankingModel(
      asnId: json['asnId'] ?? json['userId'] ?? '',
      asnName: json['asnName'] ?? json['name'] ?? '-',
      productivityRanking: _parseInt(json['productivityRanking']) ?? 0,
      activityRanking: _parseInt(json['activityRanking']) ?? 0,
      totalAsn: _parseInt(json['totalAsn']) ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'asnId': asnId,
      'asnName': asnName,
      'productivityRanking': productivityRanking,
      'activityRanking': activityRanking,
      'totalAsn': totalAsn,
    };
  }

  static int? _parseInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is double) return value.toInt();
    return int.tryParse(value.toString());
  }
}

class RankingResponse {
  final bool success;
  final String? period;
  final String? startDate;
  final List<RankingModel> data;

  RankingResponse({
    required this.success,
    this.period,
    this.startDate,
    required this.data,
  });

  factory RankingResponse.fromJson(Map<String, dynamic> json) {
    List<RankingModel> dataList = [];

    final dataJson = json['data'];
    if (dataJson != null) {
      if (dataJson is List) {
        // data is a list
        dataList = dataJson
            .map((item) => RankingModel.fromJson(item as Map<String, dynamic>))
            .toList();
      } else if (dataJson is Map<String, dynamic>) {
        // data is a single object (wrap it in a list)
        dataList = [RankingModel.fromJson(dataJson)];
      }
    }

    return RankingResponse(
      success: json['success'] ?? false,
      period: json['period'],
      startDate: json['startDate'],
      data: dataList,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'success': success,
      'period': period,
      'startDate': startDate,
      'data': data.map((item) => item.toJson()).toList(),
    };
  }

  /// Get current user's ranking from the list
  RankingModel? getCurrentUserRanking(String currentAsnId) {
    try {
      return data.firstWhere((item) => item.asnId == currentAsnId);
    } catch (e) {
      return null;
    }
  }
}

class RankingParams {
  final String? instansiId;
  final String? startDate;
  final String? endDate;
  final String? role;

  RankingParams({
    this.instansiId,
    this.startDate,
    this.endDate,
    this.role,
  });

  factory RankingParams.fromJson(Map<String, dynamic> json) {
    return RankingParams(
      instansiId: json['instansiId'],
      startDate: json['startDate'],
      endDate: json['endDate'],
      role: json['role'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'instansiId': instansiId,
      'startDate': startDate,
      'endDate': endDate,
      'role': role,
    };
  }
}

class RankingPagination {
  final int total;
  final int limit;
  final int offset;
  final bool hasNext;

  RankingPagination({
    required this.total,
    required this.limit,
    required this.offset,
    required this.hasNext,
  });

  factory RankingPagination.fromJson(Map<String, dynamic> json) {
    return RankingPagination(
      total: json['total'] ?? 0,
      limit: json['limit'] ?? 10,
      offset: json['offset'] ?? 0,
      hasNext: json['hasNext'] ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'total': total,
      'limit': limit,
      'offset': offset,
      'hasNext': hasNext,
    };
  }
}
