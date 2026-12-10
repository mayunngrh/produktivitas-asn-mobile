import '../../core/utils/phone_number.dart';

/// ASN (Aparatur Sipil Negara) Model
/// Represents employee/civil servant information
class AsnModel {
  final String id;
  final String? nip;
  final String name;
  final String? email;
  final String? phone;
  final String? photo;
  final String? address;
  final DateTime? birthDate;
  final String? birthPlace;
  final String? gender;
  final String? education;
  final String? rank; // Pangkat/Golongan
  final String? position; // Jabatan
  final String? unit; // Unit Kerja
  final String? instansiId;
  final String? jabatanId;
  final DateTime? joinDate;
  final String? status; // Active, Inactive, Retired
  final Map<String, dynamic>? jabatan; // Related jabatan data
  final Map<String, dynamic>? instansi; // Related instansi data
  final Map<String, dynamic>? metadata; // Additional fields
  final double? nilaiTpp; // Base TPP value
  final String? assessmentType; // assess, assess_and_assessed, assessed

  AsnModel({
    required this.id,
    this.nip,
    required this.name,
    this.email,
    this.phone,
    this.photo,
    this.address,
    this.birthDate,
    this.birthPlace,
    this.gender,
    this.education,
    this.rank,
    this.position,
    this.unit,
    this.instansiId,
    this.jabatanId,
    this.joinDate,
    this.status,
    this.jabatan,
    this.instansi,
    this.metadata,
    this.nilaiTpp,
    this.assessmentType,
  });

  /// Create ASN from JSON
  factory AsnModel.fromJson(Map<String, dynamic> json) {
    return AsnModel(
      id: json['id']?.toString() ?? '',
      nip: json['nip']?.toString(),
      name: json['name'] ?? json['fullName'] ?? json['nama'] ?? '',
      email: json['email'],
      phone: normalizeIndonesianPhone(json['phoneNumber'] ?? json['phone'] ?? json['telepon']),
      photo: json['photo'] ?? json['photoUrl'] ?? json['avatar'],
      address: json['address'] ?? json['alamat'],
      birthDate: json['birthDate'] != null
          ? DateTime.tryParse(json['birthDate'].toString())
          : (json['tanggalLahir'] != null
              ? DateTime.tryParse(json['tanggalLahir'].toString())
              : null),
      birthPlace: json['birthPlace'] ?? json['tempatLahir'],
      gender: json['gender'] ?? json['jenisKelamin'],
      education: json['education'] ?? json['pendidikan'],
      rank: json['rank'] ?? json['pangkat'] ?? json['golongan'],
      position: json['position'] ?? json['jabatan']?['nama'],
      unit: json['unit'] ?? json['unitKerja'],
      instansiId: json['instansiId']?.toString(),
      jabatanId: json['jabatanId']?.toString(),
      joinDate: json['joinDate'] != null
          ? DateTime.tryParse(json['joinDate'].toString())
          : (json['tanggalBergabung'] != null
              ? DateTime.tryParse(json['tanggalBergabung'].toString())
              : null),
      status: json['status'] ?? 'active',
      jabatan: json['jabatan'] is Map ? Map<String, dynamic>.from(json['jabatan']) : null,
      instansi: json['instansi'] is Map ? Map<String, dynamic>.from(json['instansi']) : null,
      metadata: json,
      nilaiTpp: _parseDouble(json['nilaiTpp'] ?? json['tpp'] ?? json['baseTpp']),
      assessmentType: json['assessmentType'] ?? json['assessType'] ?? json['assess_type'] ?? json['role'],
    );
  }

  static double? _parseDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString());
  }

  /// Convert ASN to JSON
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      if (nip != null) 'nip': nip,
      'name': name,
      if (email != null) 'email': email,
      if (phone != null) 'phoneNumber': normalizeIndonesianPhone(phone),
      if (photo != null) 'photo': photo,
      if (address != null) 'address': address,
      if (birthDate != null) 'birthDate': birthDate!.toIso8601String(),
      if (birthPlace != null) 'birthPlace': birthPlace,
      if (gender != null) 'gender': gender,
      if (education != null) 'education': education,
      if (rank != null) 'rank': rank,
      if (position != null) 'position': position,
      if (unit != null) 'unit': unit,
      if (instansiId != null) 'instansiId': instansiId,
      if (jabatanId != null) 'jabatanId': jabatanId,
      if (joinDate != null) 'joinDate': joinDate!.toIso8601String(),
      if (status != null) 'status': status,
      if (jabatan != null) 'jabatan': jabatan,
      if (instansi != null) 'instansi': instansi,
    };
  }

  /// Get display name for position
  String get positionName {
    if (position != null && position!.isNotEmpty) return position!;
    if (jabatan != null && jabatan!['nama'] != null) return jabatan!['nama'];
    return '-';
  }

  /// Get display name for instansi/OPD
  String get instansiName {
    if (unit != null && unit!.isNotEmpty) return unit!;
    if (instansi != null && instansi!['nama'] != null) return instansi!['nama'];
    if (instansiId != null) return instansiId!;
    return '-';
  }

  /// Check if ASN is active
  bool get isActive {
    return status?.toLowerCase() == 'active' || status?.toLowerCase() == 'aktif';
  }

  /// Get formatted NIP with dashes
  String get formattedNip {
    if (nip == null) return '-';
    // Format: 198001012005011001 -> 19800101 200501 1 001
    if (nip!.length == 18) {
      return '${nip!.substring(0, 8)} ${nip!.substring(8, 14)} ${nip!.substring(14, 15)} ${nip!.substring(15)}';
    }
    return nip!;
  }

  /// Get age from birth date
  int? get age {
    if (birthDate == null) return null;
    final now = DateTime.now();
    int age = now.year - birthDate!.year;
    if (now.month < birthDate!.month ||
        (now.month == birthDate!.month && now.day < birthDate!.day)) {
      age--;
    }
    return age;
  }

  /// Get years of service
  int? get yearsOfService {
    if (joinDate == null) return null;
    final now = DateTime.now();
    int years = now.year - joinDate!.year;
    if (now.month < joinDate!.month ||
        (now.month == joinDate!.month && now.day < joinDate!.day)) {
      years--;
    }
    return years;
  }

  /// Copy with method for updating fields
  AsnModel copyWith({
    String? id,
    String? nip,
    String? name,
    String? email,
    String? phone,
    String? photo,
    String? address,
    DateTime? birthDate,
    String? birthPlace,
    String? gender,
    String? education,
    String? rank,
    String? position,
    String? unit,
    String? instansiId,
    String? jabatanId,
    DateTime? joinDate,
    String? status,
    Map<String, dynamic>? jabatan,
    Map<String, dynamic>? instansi,
    Map<String, dynamic>? metadata,
    double? nilaiTpp,
    String? assessmentType,
  }) {
    return AsnModel(
      id: id ?? this.id,
      nip: nip ?? this.nip,
      name: name ?? this.name,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      photo: photo ?? this.photo,
      address: address ?? this.address,
      birthDate: birthDate ?? this.birthDate,
      birthPlace: birthPlace ?? this.birthPlace,
      gender: gender ?? this.gender,
      education: education ?? this.education,
      rank: rank ?? this.rank,
      position: position ?? this.position,
      unit: unit ?? this.unit,
      instansiId: instansiId ?? this.instansiId,
      jabatanId: jabatanId ?? this.jabatanId,
      joinDate: joinDate ?? this.joinDate,
      status: status ?? this.status,
      jabatan: jabatan ?? this.jabatan,
      instansi: instansi ?? this.instansi,
      metadata: metadata ?? this.metadata,
      nilaiTpp: nilaiTpp ?? this.nilaiTpp,
      assessmentType: assessmentType ?? this.assessmentType,
    );
  }

  @override
  String toString() {
    return 'AsnModel(id: $id, name: $name, nip: $nip, position: $position)';
  }
}
