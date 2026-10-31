import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import '../../../../core/models/app_image_file.dart';
import '../../../../core/utils/file_utils.dart';
import '../models/compressor_config.dart';

class CompressParams {
  final String inputPath;
  final String outputPath;
  final CompressorConfig config;

  const CompressParams({
    required this.inputPath,
    required this.outputPath,
    required this.config,
  });
}

class CompressionResult {
  final String inputPath;
  final String outputPath;
  final int originalBytes;
  final int compressedBytes;
  final int? targetBytes;
  final bool targetAchieved;
  final bool isSuccess;
  final String message;
  final Duration duration;

  const CompressionResult({
    required this.inputPath,
    required this.outputPath,
    required this.originalBytes,
    required this.compressedBytes,
    this.targetBytes,
    required this.targetAchieved,
    required this.isSuccess,
    required this.message,
    required this.duration,
  });

  double get reductionPercentage {
    if (originalBytes <= 0 || compressedBytes <= 0) return 0.0;
    return ((originalBytes - compressedBytes) / originalBytes) * 100.0;
  }
}

class ImageCompressorService {
  static Future<CompressionResult> compressImage({
    required AppImageFile imageFile,
    required CompressorConfig config,
    required String outputDirectory,
  }) async {
    final startTime = DateTime.now();

    final baseName = FileUtils.getFileNameWithoutExtension(imageFile.path);
    final ext = config.convertToJpeg
        ? 'jpg'
        : FileUtils.getFileExtension(imageFile.path);

    final safePath = FileUtils.getSafeUniquePath(
      outputDirectory,
      '${baseName}_compressed',
      ext.isEmpty ? 'jpg' : ext,
    );

    final params = CompressParams(
      inputPath: imageFile.path,
      outputPath: safePath,
      config: config,
    );

    try {
      final res = await compute(_runCompressIsolate, params);
      final duration = DateTime.now().difference(startTime);

      return CompressionResult(
        inputPath: imageFile.path,
        outputPath: safePath,
        originalBytes: imageFile.sizeBytes,
        compressedBytes: res.compressedBytes,
        targetBytes: config.mode == CompressMode.targetFileSize
            ? config.targetSizeKb * 1024
            : null,
        targetAchieved: res.targetAchieved,
        isSuccess: res.isSuccess,
        message: res.message,
        duration: duration,
      );
    } catch (e) {
      return CompressionResult(
        inputPath: imageFile.path,
        outputPath: safePath,
        originalBytes: imageFile.sizeBytes,
        compressedBytes: 0,
        targetAchieved: false,
        isSuccess: false,
        message: 'Compression failed: $e',
        duration: DateTime.now().difference(startTime),
      );
    }
  }

  // -------------------------------------------------------------
  // ISOLATE COMPRESSION
  // -------------------------------------------------------------

  static _IsolateCompressOutput _runCompressIsolate(CompressParams params) {
    try {
      final fileBytes = File(params.inputPath).readAsBytesSync();
      var originalImg = img.decodeImage(fileBytes);

      if (originalImg == null) {
        return _IsolateCompressOutput(
          compressedBytes: 0,
          targetAchieved: false,
          isSuccess: false,
          message: 'Failed to decode image.',
        );
      }

      originalImg = img.bakeOrientation(originalImg);
      final config = params.config;

      if (config.mode == CompressMode.targetFileSize) {
        final targetBytes = config.targetSizeKb * 1024;
        return _iterativeTargetCompress(
          originalImg,
          params.outputPath,
          targetBytes,
        );
      } else {
        // Direct Quality Slider Mode
        var image = originalImg;
        if (config.maxResolutionScale < 0.98) {
          final nw = (image.width * config.maxResolutionScale).round();
          final nh = (image.height * config.maxResolutionScale).round();
          image = img.copyResize(
            image,
            width: nw,
            height: nh,
            interpolation: img.Interpolation.linear,
          );
        }

        final encoded = Uint8List.fromList(
          img.encodeJpg(image, quality: config.quality),
        );
        final outFile = File(params.outputPath);
        outFile.writeAsBytesSync(encoded, flush: true);
        final size = outFile.lengthSync();

        return _IsolateCompressOutput(
          compressedBytes: size,
          targetAchieved: true,
          isSuccess: true,
          message:
              'Compressed to ${FileUtils.formatBytes(size)} at ${config.quality}% quality.',
        );
      }
    } catch (e) {
      return _IsolateCompressOutput(
        compressedBytes: 0,
        targetAchieved: false,
        isSuccess: false,
        message: e.toString(),
      );
    }
  }

  static _IsolateCompressOutput _iterativeTargetCompress(
    img.Image source,
    String outputPath,
    int targetBytes,
  ) {
    int iterations = 0;
    Uint8List? bestBytes;
    int bestSize = 0;

    double low = 0.0; // scale 0.25, quality 15
    double high = 1.0; // scale 1.0, quality 95
    double current = 0.8;

    while (iterations < 5) {
      iterations++;

      final scale = 0.25 + (0.75 * current);
      final quality = (15 + (80 * current)).round().clamp(15, 95);

      img.Image trialImg = source;
      if (scale < 0.98) {
        final nw = (source.width * scale).round();
        final nh = (source.height * scale).round();
        trialImg = img.copyResize(
          source,
          width: nw,
          height: nh,
          interpolation: img.Interpolation.linear,
        );
      }

      final encoded = Uint8List.fromList(
        img.encodeJpg(trialImg, quality: quality),
      );
      final size = encoded.lengthInBytes;

      if (size <= targetBytes) {
        if (size > bestSize) {
          bestBytes = encoded;
          bestSize = size;
        }

        if ((targetBytes - size) / targetBytes < 0.10) {
          break; // Within 10% of target
        }
        low = current;
        current = (low + high) / 2;
      } else {
        high = current;
        current = (low + high) / 2;
      }

      if ((high - low) < 0.08) break;
    }

    if (bestBytes == null) {
      // Fallback: maximum downscale and lowest quality
      final nw = (source.width * 0.20).round();
      final nh = (source.height * 0.20).round();
      final lowestImg = img.copyResize(
        source,
        width: nw,
        height: nh,
        interpolation: img.Interpolation.linear,
      );
      final lowestEncoded = Uint8List.fromList(
        img.encodeJpg(lowestImg, quality: 15),
      );

      final outFile = File(outputPath);
      outFile.writeAsBytesSync(lowestEncoded, flush: true);
      final actualSize = outFile.lengthSync();

      return _IsolateCompressOutput(
        compressedBytes: actualSize,
        targetAchieved: actualSize <= targetBytes,
        isSuccess: true,
        message: actualSize <= targetBytes
            ? 'Target achieved: ${FileUtils.formatBytes(actualSize)}'
            : 'Target ${FileUtils.formatBytes(targetBytes)} could not be achieved. Minimum reached: ${FileUtils.formatBytes(actualSize)}.',
      );
    }

    final outFile = File(outputPath);
    outFile.writeAsBytesSync(bestBytes, flush: true);
    final verifiedSize = outFile.lengthSync();

    return _IsolateCompressOutput(
      compressedBytes: verifiedSize,
      targetAchieved: verifiedSize <= targetBytes,
      isSuccess: true,
      message:
          'Target achieved: Final size ${FileUtils.formatBytes(verifiedSize)} <= ${FileUtils.formatBytes(targetBytes)}.',
    );
  }
}

class _IsolateCompressOutput {
  final int compressedBytes;
  final bool targetAchieved;
  final bool isSuccess;
  final String message;

  _IsolateCompressOutput({
    required this.compressedBytes,
    required this.targetAchieved,
    required this.isSuccess,
    required this.message,
  });
}
