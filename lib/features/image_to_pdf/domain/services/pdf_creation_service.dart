import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../../../../core/models/app_image_file.dart';
import '../../../../core/services/ocr_service.dart';
import '../../../../core/utils/file_utils.dart';
import '../models/pdf_creation_config.dart';
import '../models/pdf_optimization_result.dart';

class PdfCreationParams {
  final List<String> imagePaths;
  final List<int> rotationAngles;
  final PdfCreationConfig config;
  final String outputPath;
  final int totalOriginalBytes;
  final List<String> ocrTexts;

  const PdfCreationParams({
    required this.imagePaths,
    required this.rotationAngles,
    required this.config,
    required this.outputPath,
    required this.totalOriginalBytes,
    this.ocrTexts = const [],
  });
}

class PdfCreationService {
  /// Entry point to create PDF with optional target-size optimization
  static Future<PdfOptimizationResult> createPdf({
    required List<AppImageFile> images,
    required PdfCreationConfig config,
    required String outputPath,
  }) async {
    final startTime = DateTime.now();
    final validImages = images
        .where((img) => img.isValid && File(img.path).existsSync())
        .toList();

    if (validImages.isEmpty) {
      return PdfOptimizationResult(
        originalSizeBytes: 0,
        finalSizeBytes: 0,
        qualityLevelUsed: 'None',
        duration: Duration.zero,
        targetAchieved: false,
        isSuccess: false,
        message: 'No valid images found to convert.',
        outputPath: outputPath,
      );
    }

    final totalOriginalBytes = validImages.fold<int>(
      0,
      (sum, f) => sum + f.sizeBytes,
    );

    final List<String> ocrTexts = [];
    if (config.searchablePdf) {
      for (final img in validImages) {
        final text = await OcrService.extractTextFromImage(img.path);
        ocrTexts.add(text);
      }
    }

    final params = PdfCreationParams(
      imagePaths: validImages.map((e) => e.path).toList(),
      rotationAngles: validImages.map((e) => e.rotationDegrees).toList(),
      config: config,
      outputPath: outputPath,
      totalOriginalBytes: totalOriginalBytes,
      ocrTexts: ocrTexts,
    );

    // Run isolate for CPU-intensive processing
    final result = await compute(_runPdfGenerationIsolate, params);
    final totalDuration = DateTime.now().difference(startTime);

    return PdfOptimizationResult(
      originalSizeBytes: totalOriginalBytes,
      finalSizeBytes: result.finalSizeBytes,
      targetSizeBytes: config.compressionMode == PdfCompressionMode.targetSize
          ? config.targetSizeKb * 1024
          : null,
      qualityLevelUsed: result.qualityLevelUsed,
      duration: totalDuration,
      targetAchieved: result.targetAchieved,
      isSuccess: result.isSuccess,
      message: result.message,
      outputPath: result.outputPath,
      iterationsCount: result.iterationsCount,
    );
  }

  /// Live preview generator (creates single page or subset in memory)
  static Future<Uint8List> generatePreviewBytes({
    required List<AppImageFile> images,
    required PdfCreationConfig config,
  }) async {
    final validImages = images
        .where((i) => i.isValid && File(i.path).existsSync())
        .toList();
    if (validImages.isEmpty) {
      final doc = pw.Document();
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          build: (ctx) => pw.Center(
            child: pw.Text(
              'No images selected',
              style: const pw.TextStyle(fontSize: 18),
            ),
          ),
        ),
      );
      return doc.save();
    }

    final params = PdfCreationParams(
      imagePaths: validImages.map((e) => e.path).toList(),
      rotationAngles: validImages.map((e) => e.rotationDegrees).toList(),
      config: config,
      outputPath: '',
      totalOriginalBytes: 0,
    );

    return await compute(_generatePreviewInIsolate, params);
  }

  // -------------------------------------------------------------
  // ISOLATE IMPLEMENTATIONS
  // -------------------------------------------------------------

  static Future<_IsolateResult> _runPdfGenerationIsolate(
    PdfCreationParams params,
  ) async {
    try {
      final config = params.config;
      final targetBytes = config.targetSizeKb * 1024;

      if (config.compressionMode == PdfCompressionMode.targetSize) {
        return await _runIterativeTargetSizeOptimization(params, targetBytes);
      } else {
        // Standard quality modes: Best Quality (92), Balanced (80), Smallest (55)
        final quality = config.compressionMode.defaultQuality;
        final scale = config.compressionMode == PdfCompressionMode.smallestSize
            ? 0.75
            : 1.0;

        final pdfBytes = await _buildPdfBytes(
          params: params,
          quality: quality,
          scale: scale,
          grayscale: config.grayscale,
        );

        final outFile = File(params.outputPath);
        outFile.writeAsBytesSync(pdfBytes, flush: true);
        final actualSize = outFile.lengthSync();

        return _IsolateResult(
          finalSizeBytes: actualSize,
          qualityLevelUsed: '${config.compressionMode.label} ($quality%)',
          targetAchieved: true,
          isSuccess: true,
          message:
              'PDF generated successfully with ${config.compressionMode.label}.',
          outputPath: params.outputPath,
          iterationsCount: 1,
        );
      }
    } catch (e) {
      return _IsolateResult(
        finalSizeBytes: 0,
        qualityLevelUsed: 'Failed',
        targetAchieved: false,
        isSuccess: false,
        message: 'Error generating PDF: $e',
        outputPath: params.outputPath,
        iterationsCount: 0,
      );
    }
  }

  /// Iterative Binary Search Optimization to strictly guarantee target output size
  static Future<_IsolateResult> _runIterativeTargetSizeOptimization(
    PdfCreationParams params,
    int targetBytes,
  ) async {
    int iterations = 0;
    Uint8List? bestBytes;
    int bestSize = 0;
    String bestQualityDesc = '';

    // Parameters for search:
    // Scale ranges from 0.20 to 1.0
    // Quality ranges from 15 to 90
    double lowParam = 0.0; // Corresponds to scale=0.20, quality=18
    double highParam = 1.0; // Corresponds to scale=1.0, quality=90
    double currentParam = 0.85;

    const maxIterations = 5;

    while (iterations < maxIterations) {
      iterations++;

      // Map param [0.0..1.0] to (scale, quality)
      final scale = 0.20 + (0.80 * currentParam);
      final quality = (18 + (72 * currentParam)).round().clamp(15, 92);

      final trialBytes = await _buildPdfBytes(
        params: params,
        quality: quality,
        scale: scale,
        grayscale: params.config.grayscale,
      );

      final trialSize = trialBytes.lengthInBytes;

      if (trialSize <= targetBytes) {
        // Target achieved! Record as best candidate so far
        if (trialSize > bestSize) {
          bestBytes = trialBytes;
          bestSize = trialSize;
          bestQualityDesc = '${(scale * 100).round()}% Res, $quality% Quality';
        }

        // If we are already within 10% of target, that's ideal
        final tolerance = (targetBytes - trialSize) / targetBytes;
        if (tolerance < 0.10) {
          break;
        }

        // Try higher quality
        lowParam = currentParam;
        currentParam = (lowParam + highParam) / 2;
      } else {
        // Exceeds target! Need more aggressive compression
        highParam = currentParam;
        currentParam = (lowParam + highParam) / 2;
      }

      if ((highParam - lowParam) < 0.08) {
        break;
      }
    }

    // If no candidate achieved target, test lowest fallback (scale 0.18, quality 15, grayscale)
    if (bestBytes == null) {
      final fallbackBytes = await _buildPdfBytes(
        params: params,
        quality: 15,
        scale: 0.18,
        grayscale: true,
      );
      final fallbackSize = fallbackBytes.lengthInBytes;
      if (fallbackSize <= targetBytes) {
        bestBytes = fallbackBytes;
        bestSize = fallbackSize;
        bestQualityDesc = 'Max Compression (Grayscale, 15% Quality)';
      } else {
        // Even maximum compression exceeded target. Write smallest achievable and report limitation!
        final outFile = File(params.outputPath);
        outFile.writeAsBytesSync(fallbackBytes, flush: true);
        final actualSize = outFile.lengthSync();

        return _IsolateResult(
          finalSizeBytes: actualSize,
          qualityLevelUsed: 'Max Compression Limit (15% Quality)',
          targetAchieved: false,
          isSuccess: true,
          message:
              'Target of ${FileUtils.formatBytes(targetBytes)} could not be reached for ${params.imagePaths.length} images. '
              'Smallest viable size achieved is ${FileUtils.formatBytes(actualSize)}. '
              'Consider increasing the target size or selecting fewer images.',
          outputPath: params.outputPath,
          iterationsCount: iterations,
        );
      }
    }

    // Write verified bestBytes to output file
    final outFile = File(params.outputPath);
    outFile.writeAsBytesSync(bestBytes, flush: true);
    final verifiedFinalSize = outFile.lengthSync();

    final targetReached = verifiedFinalSize <= targetBytes;

    return _IsolateResult(
      finalSizeBytes: verifiedFinalSize,
      qualityLevelUsed: bestQualityDesc,
      targetAchieved: targetReached,
      isSuccess: true,
      message: targetReached
          ? 'Target achieved: Final PDF size ${FileUtils.formatBytes(verifiedFinalSize)} is within ${FileUtils.formatBytes(targetBytes)} limit.'
          : 'Final PDF size ${FileUtils.formatBytes(verifiedFinalSize)} slightly exceeded target of ${FileUtils.formatBytes(targetBytes)}.',
      outputPath: params.outputPath,
      iterationsCount: iterations,
    );
  }

  /// Builds PDF byte buffer
  static Future<Uint8List> _buildPdfBytes({
    required PdfCreationParams params,
    required int quality,
    required double scale,
    required bool grayscale,
  }) async {
    final pdf = pw.Document(
      title: params.config.title,
      author: params.config.author,
      subject: params.config.subject,
      keywords: params.config.keywords,
      compress: true,
    );

    final config = params.config;
    final imagesPerPage = config.imagesPerPage;
    final marginVal = config.margins.value;

    // Process images into compressed MemoryImages
    final List<pw.MemoryImage> preparedImages = [];
    final List<String> preparedOcrTexts = [];

    for (int i = 0; i < params.imagePaths.length; i++) {
      final path = params.imagePaths[i];
      final rotation = params.rotationAngles[i];

      final fileBytes = File(path).readAsBytesSync();
      var image = img.decodeImage(fileBytes);
      if (image == null) continue;

      if (config.searchablePdf) {
        final text = i < params.ocrTexts.length && params.ocrTexts[i].trim().isNotEmpty
            ? params.ocrTexts[i].trim()
            : FileUtils.getFileNameWithoutExtension(path);
        preparedOcrTexts.add(text);
      } else {
        preparedOcrTexts.add('');
      }

      // Memory safeguard: Bound extreme resolutions (>2800px) to prevent OOM on mobile
      const maxDimension = 2800;
      if (image.width > maxDimension || image.height > maxDimension) {
        final scaleDown = maxDimension / max(image.width, image.height);
        image = img.copyResize(
          image,
          width: (image.width * scaleDown).round(),
          height: (image.height * scaleDown).round(),
          interpolation: img.Interpolation.linear,
        );
      }

      // Handle orientation / rotation
      if (rotation != 0) {
        image = img.copyRotate(image, angle: rotation);
      }

      // Handle grayscale
      if (grayscale) {
        image = img.grayscale(image);
      }

      // Handle scaling
      if (scale < 0.98) {
        final newW = (image.width * scale).round();
        final newH = (image.height * scale).round();
        if (newW > 10 && newH > 10) {
          image = img.copyResize(
            image,
            width: newW,
            height: newH,
            interpolation: img.Interpolation.linear,
          );
        }
      }

      // Encode as JPEG with selected quality
      final compressedJpg = Uint8List.fromList(
        img.encodeJpg(image, quality: quality),
      );
      preparedImages.add(pw.MemoryImage(compressedJpg));
    }

    if (preparedImages.isEmpty) {
      pdf.addPage(
        pw.Page(
          pageFormat: config.getPdfPageFormat(),
          build: (ctx) => pw.Center(child: pw.Text('No valid images')),
        ),
      );
      return await pdf.save();
    }

    final totalImages = preparedImages.length;
    final perPage = imagesPerPage.cols * imagesPerPage.rows;
    final totalPages = (totalImages / perPage).ceil();

    final pageFormat = config.getPdfPageFormat();

    for (int pageIdx = 0; pageIdx < totalPages; pageIdx++) {
      final startIndex = pageIdx * perPage;
      final endIndex = min(startIndex + perPage, totalImages);
      final pageItems = preparedImages.sublist(startIndex, endIndex);

      pdf.addPage(
        pw.Page(
          pageFormat: pageFormat,
          margin: pw.EdgeInsets.all(marginVal),
          build: (pw.Context context) {
            pw.Widget content;

            if (perPage == 1) {
              final imgWidget = pageItems.first;
              pw.BoxFit fit = pw.BoxFit.contain;
              if (config.imageFit == AppPdfImageFit.cover) {
                fit = pw.BoxFit.cover;
              } else if (config.imageFit == AppPdfImageFit.stretch) {
                fit = pw.BoxFit.fill;
              }

              content = pw.Center(child: pw.Image(imgWidget, fit: fit));
            } else {
              // Multi-image grid layout
              content = pw.GridView(
                crossAxisCount: imagesPerPage.cols,
                childAspectRatio: 1.0,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                children: pageItems.map((imgItem) {
                  return pw.Center(
                    child: pw.Image(imgItem, fit: pw.BoxFit.contain),
                  );
                }).toList(),
              );
            }

            final stackChildren = <pw.Widget>[content];

            if (config.searchablePdf) {
              final pageTexts = preparedOcrTexts
                  .sublist(startIndex, endIndex)
                  .where((t) => t.isNotEmpty)
                  .join('\n');
              if (pageTexts.isNotEmpty) {
                stackChildren.add(
                  pw.Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: pw.Opacity(
                      opacity: 0.01,
                      child: pw.Text(
                        pageTexts,
                        style: const pw.TextStyle(fontSize: 7),
                        maxLines: 150,
                      ),
                    ),
                  ),
                );
              }
            }

            if (config.showPageNumbers) {
              stackChildren.add(
                pw.Positioned(
                  bottom: 0,
                  right: 0,
                  left: 0,
                  child: pw.Container(
                    alignment: pw.Alignment.bottomCenter,
                    child: pw.Text(
                      'Page ${context.pageNumber} of ${context.pagesCount}',
                      style: const pw.TextStyle(
                        fontSize: 9,
                        color: PdfColors.grey700,
                      ),
                    ),
                  ),
                ),
              );
            }

            if (stackChildren.length == 1) {
              return content;
            }

            return pw.Stack(children: stackChildren);
          },
        ),
      );
    }

    return await pdf.save();
  }

  static Future<Uint8List> _generatePreviewInIsolate(
    PdfCreationParams params,
  ) async {
    return await _buildPdfBytes(
      params: params,
      quality: 75,
      scale: 0.65,
      grayscale: params.config.grayscale,
    );
  }
}

class _IsolateResult {
  final int finalSizeBytes;
  final String qualityLevelUsed;
  final bool targetAchieved;
  final bool isSuccess;
  final String message;
  final String outputPath;
  final int iterationsCount;

  _IsolateResult({
    required this.finalSizeBytes,
    required this.qualityLevelUsed,
    required this.targetAchieved,
    required this.isSuccess,
    required this.message,
    required this.outputPath,
    required this.iterationsCount,
  });
}
