import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:produktivitas_asn_mobile/core/utils/evidence_access.dart';

void main() {
  const base = 'https://example.invalid/api';
  const id = '00000000-0000-4000-8000-000000000001';
  const source = '/activity/$id/evidence/evidence.jpg';

  test('private evidence uses the configured API including its base path', () {
    expect(privateEvidenceUri(source, baseUrl: base).toString(), '$base$source');
    expect(privateEvidenceUri('$base$source', baseUrl: base).toString(), '$base$source');
  });

  test('private evidence rejects other hosts, routes and redirects', () {
    expect(privateEvidenceUri('https://other.invalid/api$source', baseUrl: base), isNull);
    expect(privateEvidenceUri('https://example.invalid/other$source', baseUrl: base), isNull);
    expect(privateEvidenceUri('$source?redirect=1', baseUrl: base), isNull);
    expect(privateEvidenceUri('/activity/not-a-uuid/evidence/evidence.jpg', baseUrl: base), isNull);
    expect(privateEvidenceUri('https://user@example.invalid/api$source', baseUrl: base), isNull);
  });

  test('private download does not follow redirects or send token to another host', () async {
    final destination = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final api = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var destinationRequests = 0;
    String? authorization;
    destination.listen((request) async {
      destinationRequests++;
      request.response.statusCode = 200;
      await request.response.close();
    });
    api.listen((request) async {
      authorization = request.headers.value('authorization');
      request.response.statusCode = 302;
      request.response.headers.set('location', 'http://127.0.0.1:${destination.port}/');
      await request.response.close();
    });
    try {
      await expectLater(
        loadPrivateEvidence(source, baseUrl: 'http://127.0.0.1:${api.port}', readToken: () async => 'synthetic-token'),
        throwsA(isA<Exception>()),
      );
      expect(authorization, 'Bearer synthetic-token');
      expect(destinationRequests, 0);
    } finally {
      await api.close(force: true);
      await destination.close(force: true);
    }
  });

  test('private download returns bytes from the authorized API', () async {
    final api = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    api.listen((request) async {
      expect(request.headers.value('authorization'), 'Bearer synthetic-token');
      request.response.add([1, 2, 3]);
      await request.response.close();
    });
    try {
      final bytes = await loadPrivateEvidence(source,
        baseUrl: 'http://127.0.0.1:${api.port}', readToken: () async => 'synthetic-token');
      expect(bytes, [1, 2, 3]);
    } finally {
      await api.close(force: true);
    }
  });
}

