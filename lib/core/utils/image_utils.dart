import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:uuid/uuid.dart';
import '../models/app_image_file.dart';
import 'file_utils.dart';

class ImageUtils {
  static const _uuid = Uuid();

  /// Loads image file metadata and creates a small thumbnail in a background isolate
  static Future<AppImageFile> inspectAndLoadImage(String filePath) async {
    final file = File(filePath);
    if (!file.existsSync()) {
      return AppImageFile(
        id: _uuid.v4(),
        path: filePath,
        name: FileUtils.getFileName(filePath),
        sizeBytes: 0,
        format: FileUtils.getFileExtension(filePath),
        isValid: false,
        errorMessage: 'File not found on disk',
      );
    }

    final sizeBytes = await file.length();
    final ext = FileUtils.getFileExtension(filePath).toLowerCase();

    try {
      // Run decoding in isolate to keep UI butter smooth
      final result = await compute(_parseImageInIsolate, filePath);
      return AppImageFile(
        id: _uuid.v4(),
        path: filePath,
        name: FileUtils.getFileName(filePath),
        sizeBytes: sizeBytes,
        width: result.width,
        height: result.height,
        format: result.format,
        thumbnailBytes: result.thumbnailBytes,
        isValid: result.isValid,
        errorMessage: result.errorMessage,
      );
    } catch (e) {
      return AppImageFile(
        id: _uuid.v4(),
        path: filePath,
        name: FileUtils.getFileName(filePath),
        sizeBytes: sizeBytes,
        format: ext,
        isValid: false,
        errorMessage: 'Decoding failed: ${e.toString()}',
      );
    }
  }

  /// Isolate computation to read image, extract dimensions, and generate a small thumbnail
  static _ImageParseResult _parseImageInIsolate(String filePath) {
    try {
      final bytes = File(filePath).readAsBytesSync();
      final decoder = img.findDecoderForData(bytes);
      final ext = FileUtils.getFileExtension(filePath).toLowerCase();

      if (decoder == null) {
        return _ImageParseResult(
          width: 0,
          height: 0,
          format: ext,
          thumbnailBytes: null,
          isValid: false,
          errorMessage: 'Unsupported or unreadable image format (.$ext)',
        );
      }

      final image = decoder.decode(bytes);
      if (image == null) {
        return _ImageParseResult(
          width: 0,
          height: 0,
          format: ext,
          thumbnailBytes: null,
          isValid: false,
          errorMessage: 'Could not decode image data',
        );
      }

      // Generate a small thumbnail (max 180x180) to keep memory footprint minimal
      final thumb = img.copyResize(
        image,
        width: image.width >= image.height ? 180 : null,
        height: image.height > image.width ? 180 : null,
        interpolation: img.Interpolation.linear,
      );
      final thumbBytes = Uint8List.fromList(img.encodeJpg(thumb, quality: 75));

      return _ImageParseResult(
        width: image.width,
        height: image.height,
        format: ext.isEmpty ? 'jpg' : ext,
        thumbnailBytes: thumbBytes,
        isValid: true,
      );
    } catch (e) {
      return _ImageParseResult(
        width: 0,
        height: 0,
        format: FileUtils.getFileExtension(filePath),
        thumbnailBytes: null,
        isValid: false,
        errorMessage: e.toString(),
      );
    }
  }
}

class _ImageParseResult {
  final int width;
  final int height;
  final String format;
  final Uint8List? thumbnailBytes;
  final bool isValid;
  final String? errorMessage;

  _ImageParseResult({
    required this.width,
    required this.height,
    required this.format,
    required this.thumbnailBytes,
    required this.isValid,
    this.errorMessage,
  });
}
