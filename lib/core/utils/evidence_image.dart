import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as image;
import 'package:path/path.dart' as path;

const evidenceImageTargetBytes = 1000000;

bool isEvidencePhoto(String filePath) => const {'.jpg', '.jpeg', '.png'}
    .contains(path.extension(filePath).toLowerCase());

({Uint8List bytes, String extension}) compressEvidenceImage(Uint8List source) {
  var photo = image.decodeImage(source, frame: 0) ??
      (throw const FormatException('Gambar tidak bisa dibaca.'));
  if (photo.exif.imageIfd.hasOrientation &&
      photo.exif.imageIfd.orientation != 1) {
    photo = image.bakeOrientation(photo);
  }

  final isPng = image.findFormatForData(source) == image.ImageFormat.png;
  final transparent =
      photo.hasAlpha && photo.any((pixel) => pixel.aNormalized < 1);
  var encoded = source;
  if (isPng || transparent) {
    if (transparent && photo.hasPalette) photo = photo.convert(numChannels: 4);
    encoded = image.encodePng(photo, singleFrame: true);
    if (encoded.length <= evidenceImageTargetBytes) {
      return (bytes: encoded, extension: '.png');
    }
  }

  final chroma = isPng ? image.JpegChroma.yuv444 : image.JpegChroma.yuv420;
  while (true) {
    if (!transparent) {
      for (final quality in const [85, 72, 58, 45]) {
        encoded = image.encodeJpg(photo, quality: quality, chroma: chroma);
        if (encoded.length <= evidenceImageTargetBytes) {
          return (bytes: encoded, extension: '.jpg');
        }
      }
    }

    final scale = (math.sqrt(evidenceImageTargetBytes / encoded.length) * 0.94)
        .clamp(0.35, 0.88);
    final width = math.max(1, (photo.width * scale).floor());
    final height = math.max(1, (photo.height * scale).floor());
    if (width == photo.width && height == photo.height) {
      throw const FormatException('Gambar tidak bisa dikompres ke 1 MB.');
    }
    photo = image.copyResize(photo,
        width: width,
        height: height,
        interpolation: image.Interpolation.average);

    if (transparent) {
      encoded = image.encodePng(photo, singleFrame: true);
      if (encoded.length <= evidenceImageTargetBytes) {
        return (bytes: encoded, extension: '.png');
      }
    }
  }
}
