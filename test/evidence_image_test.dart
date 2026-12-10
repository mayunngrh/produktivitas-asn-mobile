import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:produktivitas_asn_mobile/core/utils/evidence_image.dart';
import 'package:produktivitas_asn_mobile/data/services/api_service.dart';

image.Image texturedImage(int width, int height, {bool transparent = false}) {
  final random = Random(73);
  final photo = image.Image(
      width: width, height: height, numChannels: transparent ? 4 : 3);
  for (final pixel in photo) {
    pixel
      ..r = random.nextInt(256)
      ..g = random.nextInt(256)
      ..b = random.nextInt(256);
    if (transparent) pixel.a = random.nextInt(256);
  }
  return photo;
}

Future<Uint8List> readPart(MultipartFile part) async {
  final builder = BytesBuilder();
  await for (final bytes in part.finalize()) {
    builder.add(bytes);
  }
  return builder.takeBytes();
}

void main() {
  test('activity upload compresses a large portrait at its original dimensions',
      () async {
    final folder = await Directory.systemTemp.createTemp('evidence-upload-');
    addTearDown(() => folder.delete(recursive: true));
    final portrait = texturedImage(1200, 1600);
    final original = image.encodeJpg(portrait, quality: 98);
    expect(original.length, greaterThan(evidenceImageTargetBytes));
    final photo =
        await File('${folder.path}/portrait.jpg').writeAsBytes(original);
    final thumbnail = await File('${folder.path}/thumbnail.jpg')
        .writeAsBytes(image.encodeJpg(texturedImage(64, 80), quality: 98));
    final document = await File('${folder.path}/evidence.pdf')
        .writeAsString('%PDF test evidence');

    final api = ApiService();
    late MultipartFile sent;
    api.client.interceptors
      ..clear()
      ..add(InterceptorsWrapper(onRequest: (options, handler) {
        final body = options.data as FormData;
        sent = body.files.single.value;
        handler.resolve(Response(
            requestOptions: options,
            statusCode: 201,
            data: {'id': 'activity'}));
      }));
    addTearDown(() => api.client.close(force: true));

    await api.uploadEvidence('activity', photo);
    expect(sent.filename, 'portrait.jpg');
    expect(sent.contentType?.mimeType, 'image/jpeg');
    expect(sent.length, lessThanOrEqualTo(evidenceImageTargetBytes));
    final uploaded = image.decodeJpg(await readPart(sent))!;
    expect(uploaded.width, portrait.width);
    expect(uploaded.height, portrait.height);
    expect(await photo.readAsBytes(), original);

    await api.uploadEvidence('activity', thumbnail);
    expect(await readPart(sent), await thumbnail.readAsBytes());

    await api.uploadEvidence('activity', document);
    expect(sent.contentType?.mimeType, 'application/pdf');
    expect(await readPart(sent), await document.readAsBytes());
  });

  test('a JPEG retains the camera orientation when recompressed', () {
    final photo = texturedImage(160, 120);
    photo.exif.imageIfd.orientation = 6;
    final source = image.encodeJpg(photo);
    expect(image.decodeJpgExif(source)?.imageIfd.orientation, 6);

    final result = compressEvidenceImage(source);
    final decoded = image.decodeJpg(result.bytes)!;
    expect(decoded.width, photo.height);
    expect(decoded.height, photo.width);
    expect(decoded.exif.imageIfd.hasOrientation, isFalse);
  });

  test('a transparent PNG is resized proportionally when necessary', () {
    final photo = texturedImage(1600, 1000, transparent: true);
    final source = image.encodePng(photo);
    expect(source.length, greaterThan(evidenceImageTargetBytes));
    final result = compressEvidenceImage(source);
    final decoded = image.decodePng(result.bytes)!;
    expect(result.extension, '.png');
    expect(result.bytes.length, lessThanOrEqualTo(evidenceImageTargetBytes));
    expect(decoded.width, lessThan(photo.width));
    expect(decoded.width / decoded.height,
        closeTo(photo.width / photo.height, 0.005));
    expect(decoded.any((pixel) => pixel.aNormalized < 1), isTrue);
  });
}
