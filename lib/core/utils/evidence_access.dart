import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../config/app_config.dart';

Uri? privateEvidenceUri(String source, {String? baseUrl}) {
  final base = Uri.tryParse(baseUrl ?? AppConfig.baseUrl);
  if (base == null || !base.hasScheme || base.host.isEmpty) return null;
  final normalizedBase = base.toString().replaceAll(RegExp(r'/+$'), '');
  final uri = Uri.tryParse(source.startsWith('/activity/') ? '$normalizedBase$source' : source);
  final prefix = '${base.path.replaceAll(RegExp(r'/+$'), '')}/activity/';
  if (uri == null || uri.origin != base.origin || uri.userInfo.isNotEmpty ||
      uri.hasQuery || uri.hasFragment || !uri.path.startsWith(prefix)) {
    return null;
  }
  final suffix = uri.path.substring(prefix.length);
  if (!RegExp(r'^[0-9a-fA-F-]{36}/evidence/evidence\.(jpg|jpeg|png|pdf|doc|docx|xls|xlsx)$', caseSensitive: false).hasMatch(suffix)) return null;
  return uri;
}

Future<Uint8List> loadPrivateEvidence(String source, {String? baseUrl, Future<String?> Function()? readToken}) async {
  final uri = privateEvidenceUri(source, baseUrl: baseUrl);
  if (uri == null) throw Exception('Alamat bukti tidak aman. Muat ulang aktivitas.');
  final token = readToken == null
      ? await const FlutterSecureStorage().read(key: 'auth_token')
      : await readToken();
  if (token == null || token.isEmpty) throw Exception('Silakan login kembali.');
  final dio = Dio(BaseOptions(
    responseType: ResponseType.bytes,
    followRedirects: false,
    validateStatus: (status) => status == 200,
    headers: {'Authorization': 'Bearer $token'},
  ));
  final response = await dio.getUri<List<int>>(uri);
  return Uint8List.fromList(response.data ?? <int>[]);
}
