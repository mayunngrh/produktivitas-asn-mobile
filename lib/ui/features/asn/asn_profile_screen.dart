import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../../logic/asn_provider.dart';
import '../../../data/models/asn_model.dart';
import '../../../core/theme/app_colors.dart';
import '../../shared/widgets/indonesian_phone_text.dart';

class AsnProfileScreen extends StatefulWidget {
  final String? asnId;

  const AsnProfileScreen({
    super.key,
    this.asnId,
  });

  @override
  State<AsnProfileScreen> createState() => _AsnProfileScreenState();
}

class _AsnProfileScreenState extends State<AsnProfileScreen> {
  @override
  void initState() {
    super.initState();
    _loadAsnProfile();
  }

  Future<void> _loadAsnProfile() async {
    final provider = context.read<AsnProvider>();
    if (widget.asnId != null) {
      await provider.loadAsnProfile(widget.asnId!);
    } else {
      await provider.loadCurrentUserAsn();
    }
  }

  Future<void> _refreshProfile() async {
    final provider = context.read<AsnProvider>();
    await provider.refreshAsnProfile();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AsnProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profil ASN'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: provider.isLoading ? null : _refreshProfile,
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refreshProfile,
        child: _buildBody(provider),
      ),
    );
  }

  Widget _buildBody(AsnProvider provider) {
    if (provider.isLoading && !provider.hasAsn) {
      return const Center(child: CircularProgressIndicator());
    }

    if (provider.error != null && !provider.hasAsn) {
      return _buildErrorState(provider.error!);
    }

    if (!provider.hasAsn) {
      return _buildEmptyState();
    }

    return _buildProfileContent(provider.currentAsn!);
  }

  Widget _buildErrorState(String error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 80, color: Colors.red[300]),
            const SizedBox(height: 16),
            Text(
              'Gagal Memuat Profil',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w500,
                color: Colors.grey[700],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              error,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _loadAsnProfile,
              icon: const Icon(Icons.refresh),
              label: const Text('Coba Lagi'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.person_off_outlined, size: 80, color: Colors.grey[400]),
          const SizedBox(height: 16),
          Text(
            'Data ASN Tidak Ditemukan',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w500,
              color: Colors.grey[600],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileContent(AsnModel asn) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Profile Header
          _buildProfileHeader(asn),
          const SizedBox(height: 24),

          // Personal Information
          _buildSection(
            title: 'Informasi Pribadi',
            icon: Icons.person,
            children: [
              _buildInfoRow('NIP', asn.formattedNip),
              _buildInfoRow('Nama Lengkap', asn.name),
              if (asn.email != null) _buildInfoRow('Email', asn.email!),
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    SizedBox(width: 140, child: Text('No. Telepon', style: TextStyle(fontSize: 14, color: Colors.grey[700], fontWeight: FontWeight.w500))),
                    Expanded(child: IndonesianPhoneText(phone: asn.phone, style: const TextStyle(fontSize: 14, color: Colors.black87))),
                  ],
                ),
              ),
              if (asn.birthPlace != null || asn.birthDate != null)
                _buildInfoRow(
                  'Tempat/Tanggal Lahir',
                  '${asn.birthPlace ?? '-'}, ${asn.birthDate != null ? DateFormat('dd MMMM yyyy').format(asn.birthDate!) : '-'}',
                ),
              if (asn.age != null) _buildInfoRow('Usia', '${asn.age} tahun'),
              if (asn.gender != null) _buildInfoRow('Jenis Kelamin', asn.gender!),
              if (asn.address != null) _buildInfoRow('Alamat', asn.address!),
            ],
          ),
          const SizedBox(height: 16),

          // Employment Information
          _buildSection(
            title: 'Informasi Kepegawaian',
            icon: Icons.work,
            children: [
              _buildInfoRow('Jabatan', asn.positionName),
              _buildInfoRow('Instansi/OPD', asn.instansiName),
              if (asn.rank != null) _buildInfoRow('Pangkat/Golongan', asn.rank!),
              if (asn.education != null) _buildInfoRow('Pendidikan', asn.education!),
              if (asn.joinDate != null)
                _buildInfoRow(
                  'Tanggal Bergabung',
                  DateFormat('dd MMMM yyyy').format(asn.joinDate!),
                ),
              if (asn.yearsOfService != null)
                _buildInfoRow('Masa Kerja', '${asn.yearsOfService} tahun'),
              _buildInfoRow(
                'Status',
                asn.status ?? 'Aktif',
                valueColor: asn.isActive ? Colors.green : Colors.red,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildProfileHeader(AsnModel asn) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [AppColors.primaryGradientStart, AppColors.primaryDark],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            // Avatar
            CircleAvatar(
              radius: 50,
              backgroundColor: Colors.white,
              backgroundImage: asn.photo != null ? NetworkImage(asn.photo!) : null,
              child: asn.photo == null
                  ? Text(
                      asn.name.isNotEmpty ? asn.name[0].toUpperCase() : '?',
                      style: const TextStyle(
                        fontSize: 40,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    )
                  : null,
            ),
            const SizedBox(height: 16),
            // Name
            Text(
              asn.name,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            // Position
            Text(
              asn.positionName,
              style: const TextStyle(
                fontSize: 16,
                color: Colors.white70,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            // Instansi
            Text(
              asn.instansiName,
              style: const TextStyle(
                fontSize: 14,
                color: Colors.white60,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSection({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: AppColors.primary, size: 24),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey[700],
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 14,
                color: valueColor ?? Colors.black87,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

