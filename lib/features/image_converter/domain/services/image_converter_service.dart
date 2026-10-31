import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import '../../../../core/models/app_image_file.dart';
import '../../../../core/utils/file_utils.dart';
import '../models/converter_config.dart';

class SingleConvertParams {
  final String inputPath;
  final String outputPath;
  final ConverterConfig config;

  const SingleConvertParams({
    required this.inputPath,
    required this.outputPath,
    required this.config,
  });
}

class ConvertResult {
  final String inputPath;
  final String outputPath;
  final int originalBytes;
  final int convertedBytes;
  final bool isSuccess;
  final String? errorMessage;
  final Duration duration;

  const ConvertResult({
    required this.inputPath,
    required this.outputPath,
    required this.originalBytes,
    required this.convertedBytes,
    required this.isSuccess,
    this.errorMessage,
    required this.duration,
  });
}

class ImageConverterService {
  /// Converts a single image with given configuration
  static Future<ConvertResult> convertImage({
    required AppImageFile imageFile,
    required ConverterConfig config,
    required String outputDirectory,
  }) async {
    final startTime = DateTime.now();

    final baseName = FileUtils.getFileNameWithoutExtension(imageFile.path);
    final prefix = config.customPrefix ?? '';
    final suffix = config.customSuffix ?? '';
    final newName = '$prefix$baseName$suffix';

    final safePath = FileUtils.getSafeUniquePath(
      outputDirectory,
      newName,
      config.targetFormat.extension,
    );

    final params = SingleConvertParams(
      inputPath: imageFile.path,
      outputPath: safePath,
      config: config,
    );

    try {
      final res = await compute(_runConvertIsolate, params);
      final duration = DateTime.now().difference(startTime);

      return ConvertResult(
        inputPath: imageFile.path,
        outputPath: safePath,
        originalBytes: imageFile.sizeBytes,
        convertedBytes: res.convertedBytes,
        isSuccess: res.isSuccess,
        errorMessage: res.errorMessage,
        duration: duration,
      );
    } catch (e) {
      return ConvertResult(
        inputPath: imageFile.path,
        outputPath: safePath,
        originalBytes: imageFile.sizeBytes,
        convertedBytes: 0,
        isSuccess: false,
        errorMessage: e.toString(),
        duration: DateTime.now().difference(startTime),
      );
    }
  }

  // -------------------------------------------------------------
  // ISOLATE CONVERSION
  // -------------------------------------------------------------

  static _IsolateConvertOutput _runConvertIsolate(SingleConvertParams params) {
    try {
      final fileBytes = File(params.inputPath).readAsBytesSync();
      var image = img.decodeImage(fileBytes);

      if (image == null) {
        return _IsolateConvertOutput(
          convertedBytes: 0,
          isSuccess: false,
          errorMessage: 'Failed to decode input image.',
        );
      }

      // Handle EXIF orientation
      image = img.bakeOrientation(image);

      final config = params.config;
      Uint8List encodedBytes;

      switch (config.targetFormat) {
        case TargetImageFormat.jpg:
          // Flatten onto background color if has alpha
          if (image.hasAlpha) {
            final r = (config.backgroundColor.r * 255.0).round().clamp(0, 255);
            final g = (config.backgroundColor.g * 255.0).round().clamp(0, 255);
            final b = (config.backgroundColor.b * 255.0).round().clamp(0, 255);
            final bg = img.Image(
              width: image.width,
              height: image.height,
              numChannels: 3,
            );
            img.fill(bg, color: img.ColorRgb8(r, g, b));
            img.compositeImage(bg, image);
            image = bg;
          }
          encodedBytes = Uint8List.fromList(
            img.encodeJpg(image, quality: config.jpegQuality),
          );
          break;

        case TargetImageFormat.png:
          encodedBytes = Uint8List.fromList(
            img.encodePng(image, level: config.pngCompressionLevel),
          );
          break;

        case TargetImageFormat.webp:
          final encoder = img.WebPEncoder(
            lossless: config.webpLossless,
            quality: config.webpQuality,
          );
          encodedBytes = Uint8List.fromList(encoder.encode(image));
          break;

        case TargetImageFormat.bmp:
          encodedBytes = Uint8List.fromList(
            img.encodeBmp(image),
          );
          break;

        case TargetImageFormat.tiff:
          encodedBytes = Uint8List.fromList(
            img.encodeTiff(image),
          );
          break;

        case TargetImageFormat.gif:
          encodedBytes = Uint8List.fromList(
            img.encodeGif(image),
          );
          break;
      }

      final outFile = File(params.outputPath);
      outFile.writeAsBytesSync(encodedBytes, flush: true);
      final size = outFile.lengthSync();

      return _IsolateConvertOutput(
        convertedBytes: size,
        isSuccess: true,
      );
    } catch (e) {
      return _IsolateConvertOutput(
        convertedBytes: 0,
        isSuccess: false,
        errorMessage: e.toString(),
      );
    }
  }
}

class _IsolateConvertOutput {
  final int convertedBytes;
  final bool isSuccess;
  final String? errorMessage;

  _IsolateConvertOutput({
    required this.convertedBytes,
    required this.isSuccess,
    this.errorMessage,
  });
}
