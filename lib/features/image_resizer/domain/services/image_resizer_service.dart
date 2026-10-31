import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import '../../../../core/models/app_image_file.dart';
import '../../../../core/utils/file_utils.dart';
import '../models/resizer_config.dart';

class ResizeParams {
  final String inputPath;
  final String outputPath;
  final ResizerConfig config;

  const ResizeParams({
    required this.inputPath,
    required this.outputPath,
    required this.config,
  });
}

class ResizeResult {
  final String inputPath;
  final String outputPath;
  final int originalWidth;
  final int originalHeight;
  final int newWidth;
  final int newHeight;
  final int originalBytes;
  final int resizedBytes;
  final bool isSuccess;
  final String? errorMessage;
  final Duration duration;

  const ResizeResult({
    required this.inputPath,
    required this.outputPath,
    required this.originalWidth,
    required this.originalHeight,
    required this.newWidth,
    required this.newHeight,
    required this.originalBytes,
    required this.resizedBytes,
    required this.isSuccess,
    this.errorMessage,
    required this.duration,
  });
}

class ImageResizerService {
  static Future<ResizeResult> resizeImage({
    required AppImageFile imageFile,
    required ResizerConfig config,
    required String outputDirectory,
  }) async {
    final startTime = DateTime.now();

    final baseName = FileUtils.getFileNameWithoutExtension(imageFile.path);
    final ext = FileUtils.getFileExtension(imageFile.path);
    final dims = config.calculateDimensions(imageFile.width, imageFile.height);
    final suffix = '_${dims.width}x${dims.height}';

    final safePath = FileUtils.getSafeUniquePath(
      outputDirectory,
      '$baseName$suffix',
      ext.isEmpty ? 'jpg' : ext,
    );

    final params = ResizeParams(
      inputPath: imageFile.path,
      outputPath: safePath,
      config: config,
    );

    try {
      final res = await compute(_runResizeIsolate, params);
      final duration = DateTime.now().difference(startTime);

      return ResizeResult(
        inputPath: imageFile.path,
        outputPath: safePath,
        originalWidth: imageFile.width,
        originalHeight: imageFile.height,
        newWidth: res.newWidth,
        newHeight: res.newHeight,
        originalBytes: imageFile.sizeBytes,
        resizedBytes: res.resizedBytes,
        isSuccess: res.isSuccess,
        errorMessage: res.errorMessage,
        duration: duration,
      );
    } catch (e) {
      return ResizeResult(
        inputPath: imageFile.path,
        outputPath: safePath,
        originalWidth: imageFile.width,
        originalHeight: imageFile.height,
        newWidth: 0,
        newHeight: 0,
        originalBytes: imageFile.sizeBytes,
        resizedBytes: 0,
        isSuccess: false,
        errorMessage: e.toString(),
        duration: DateTime.now().difference(startTime),
      );
    }
  }

  // -------------------------------------------------------------
  // ISOLATE RESIZE
  // -------------------------------------------------------------

  static _IsolateResizeOutput _runResizeIsolate(ResizeParams params) {
    try {
      final fileBytes = File(params.inputPath).readAsBytesSync();
      var image = img.decodeImage(fileBytes);

      if (image == null) {
        return _IsolateResizeOutput(
          newWidth: 0,
          newHeight: 0,
          resizedBytes: 0,
          isSuccess: false,
          errorMessage: 'Failed to decode image file.',
        );
      }

      image = img.bakeOrientation(image);

      final config = params.config;
      final targetDims = config.calculateDimensions(image.width, image.height);

      img.Interpolation interpolation;
      switch (config.interpolation) {
        case InterpolationType.cubic:
          interpolation = img.Interpolation.cubic;
          break;
        case InterpolationType.linear:
          interpolation = img.Interpolation.linear;
          break;
        case InterpolationType.nearest:
          interpolation = img.Interpolation.nearest;
          break;
      }

      img.Image processed;

      if (config.fitMode == FitMode.fillAndCrop) {
        processed = img.copyResizeCropSquare(
          image,
          size: targetDims.width < targetDims.height
              ? targetDims.width
              : targetDims.height,
        );
        if (processed.width != targetDims.width ||
            processed.height != targetDims.height) {
          processed = img.copyResize(
            processed,
            width: targetDims.width,
            height: targetDims.height,
            interpolation: interpolation,
          );
        }
      } else {
        processed = img.copyResize(
          image,
          width: targetDims.width,
          height: targetDims.height,
          interpolation: interpolation,
        );
      }

      // Optional sharpening filter
      if (config.sharpenAfterResize) {
        processed = img.convolution(
          processed,
          filter: [0, -1, 0, -1, 5, -1, 0, -1, 0],
          div: 1,
        );
      }

      final ext = FileUtils.getFileExtension(params.outputPath).toLowerCase();
      Uint8List encoded;

      if (ext == 'png') {
        encoded = Uint8List.fromList(img.encodePng(processed));
      } else if (ext == 'webp') {
        encoded = Uint8List.fromList(
          img.WebPEncoder(quality: config.outputQuality).encode(processed),
        );
      } else if (ext == 'bmp') {
        encoded = Uint8List.fromList(img.encodeBmp(processed));
      } else if (ext == 'tiff' || ext == 'tif') {
        encoded = Uint8List.fromList(img.encodeTiff(processed));
      } else {
        encoded = Uint8List.fromList(
          img.encodeJpg(processed, quality: config.outputQuality),
        );
      }

      final outFile = File(params.outputPath);
      outFile.writeAsBytesSync(encoded, flush: true);
      final size = outFile.lengthSync();

      return _IsolateResizeOutput(
        newWidth: processed.width,
        newHeight: processed.height,
        resizedBytes: size,
        isSuccess: true,
      );
    } catch (e) {
      return _IsolateResizeOutput(
        newWidth: 0,
        newHeight: 0,
        resizedBytes: 0,
        isSuccess: false,
        errorMessage: e.toString(),
      );
    }
  }
}

class _IsolateResizeOutput {
  final int newWidth;
  final int newHeight;
  final int resizedBytes;
  final bool isSuccess;
  final String? errorMessage;

  _IsolateResizeOutput({
    required this.newWidth,
    required this.newHeight,
    required this.resizedBytes,
    required this.isSuccess,
    this.errorMessage,
  });
}
