import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

enum DocumentScanFilter {
  magicColor('Magic Color', 'Deepens text ink and brightens paper white', Icons.auto_fix_high_rounded),
  blackAndWhite('B&W Clean', 'High-contrast clean threshold for document text', Icons.filter_b_and_w_rounded),
  grayscale('Grayscale', 'Balanced smooth tone document reproduction', Icons.monochrome_photos_rounded),
  original('Original', 'Preserves unmodified original document colors', Icons.image_outlined);

  final String label;
  final String description;
  final IconData icon;

  const DocumentScanFilter(this.label, this.description, this.icon);
}

class DocumentScannerParams {
  final String inputPath;
  final String outputPath;
  final Offset topLeft; // Normalized (0.0 to 1.0)
  final Offset topRight;
  final Offset bottomRight;
  final Offset bottomLeft;
  final DocumentScanFilter filter;
  final bool exportAsPdf;

  const DocumentScannerParams({
    required this.inputPath,
    required this.outputPath,
    this.topLeft = const Offset(0.05, 0.05),
    this.topRight = const Offset(0.95, 0.05),
    this.bottomRight = const Offset(0.95, 0.95),
    this.bottomLeft = const Offset(0.05, 0.95),
    this.filter = DocumentScanFilter.magicColor,
    this.exportAsPdf = true,
  });
}

class DocumentScannerResult {
  final bool isSuccess;
  final String? errorMessage;
  final String outputPath;
  final int widthPx;
  final int heightPx;
  final Duration duration;

  const DocumentScannerResult({
    required this.isSuccess,
    this.errorMessage,
    required this.outputPath,
    this.widthPx = 0,
    this.heightPx = 0,
    required this.duration,
  });
}

class DocumentScannerService {
  /// Rectifies quad perspective and applies document enhancement filter in background isolate.
  static Future<DocumentScannerResult> scanAndEnhanceDocument(
    DocumentScannerParams params,
  ) async {
    return await compute(_runScannerIsolate, params);
  }
}

Future<DocumentScannerResult> _runScannerIsolate(
  DocumentScannerParams params,
) async {
  final startTime = DateTime.now();
  try {
    final rawBytes = await File(params.inputPath).readAsBytes();
    final srcImg = img.decodeImage(rawBytes);
    if (srcImg == null) {
      return DocumentScannerResult(
        isSuccess: false,
        errorMessage: 'Unable to decode input image file',
        outputPath: '',
        duration: DateTime.now().difference(startTime),
      );
    }

    final srcW = srcImg.width.toDouble();
    final srcH = srcImg.height.toDouble();

    // Convert normalized quad corners to source pixel space
    final p0x = (params.topLeft.dx * srcW).clamp(0.0, srcW);
    final p0y = (params.topLeft.dy * srcH).clamp(0.0, srcH);

    final p1x = (params.topRight.dx * srcW).clamp(0.0, srcW);
    final p1y = (params.topRight.dy * srcH).clamp(0.0, srcH);

    final p2x = (params.bottomRight.dx * srcW).clamp(0.0, srcW);
    final p2y = (params.bottomRight.dy * srcH).clamp(0.0, srcH);

    final p3x = (params.bottomLeft.dx * srcW).clamp(0.0, srcW);
    final p3y = (params.bottomLeft.dy * srcH).clamp(0.0, srcH);

    // Calculate rectified output dimensions
    final topW = math.sqrt(math.pow(p1x - p0x, 2) + math.pow(p1y - p0y, 2));
    final botW = math.sqrt(math.pow(p2x - p3x, 2) + math.pow(p2y - p3y, 2));
    final leftH = math.sqrt(math.pow(p3x - p0x, 2) + math.pow(p3y - p0y, 2));
    final rightH = math.sqrt(math.pow(p2x - p1x, 2) + math.pow(p2y - p1y, 2));

    final targetW = math.max(topW, botW).round().clamp(100, 4000);
    final targetH = math.max(leftH, rightH).round().clamp(100, 4000);

    // 1. Compute Perspective Homography Matrix (Square to Quad)
    final dx1 = p1x - p2x;
    final dx2 = p3x - p2x;
    final dx3 = p0x - p1x + p2x - p3x;
    final dy1 = p1y - p2y;
    final dy2 = p3y - p2y;
    final dy3 = p0y - p1y + p2y - p3y;

    double h00, h01, h02, h10, h11, h12, h20, h21, h22;

    if (dx3.abs() < 1e-7 && dy3.abs() < 1e-7) {
      // Affine mapping
      h00 = p1x - p0x;
      h01 = p3x - p0x;
      h02 = p0x;
      h10 = p1y - p0y;
      h11 = p3y - p0y;
      h12 = p0y;
      h20 = 0.0;
      h21 = 0.0;
      h22 = 1.0;
    } else {
      final det = dx1 * dy2 - dx2 * dy1;
      final safeDet = det.abs() < 1e-7 ? 1e-7 : det;
      h20 = (dx3 * dy2 - dx2 * dy3) / safeDet;
      h21 = (dx1 * dy3 - dx3 * dy1) / safeDet;
      h00 = p1x - p0x + h20 * p1x;
      h01 = p3x - p0x + h21 * p3x;
      h02 = p0x;
      h10 = p1y - p0y + h20 * p1y;
      h11 = p3y - p0y + h21 * p3y;
      h12 = p0y;
      h22 = 1.0;
    }

    // 2. Warp image with bilinear interpolation
    final outputImg = img.Image(width: targetW, height: targetH);
    final imgW = srcImg.width;
    final imgH = srcImg.height;

    for (int y = 0; y < targetH; y++) {
      final v = y / targetH.toDouble();
      for (int x = 0; x < targetW; x++) {
        final u = x / targetW.toDouble();

        final wPrime = h20 * u + h21 * v + h22;
        final safeWPrime = wPrime.abs() < 1e-7 ? 1e-7 : wPrime;

        final srcX = (h00 * u + h01 * v + h02) / safeWPrime;
        final srcY = (h10 * u + h11 * v + h12) / safeWPrime;

        // Bilinear interpolation
        final xFloor = srcX.floor();
        final yFloor = srcY.floor();
        final xCeil = xFloor + 1;
        final yCeil = yFloor + 1;

        final fx = srcX - xFloor;
        final fy = srcY - yFloor;

        final p00 = srcImg.getPixel(xFloor.clamp(0, imgW - 1), yFloor.clamp(0, imgH - 1));
        final p10 = srcImg.getPixel(xCeil.clamp(0, imgW - 1), yFloor.clamp(0, imgH - 1));
        final p01 = srcImg.getPixel(xFloor.clamp(0, imgW - 1), yCeil.clamp(0, imgH - 1));
        final p11 = srcImg.getPixel(xCeil.clamp(0, imgW - 1), yCeil.clamp(0, imgH - 1));

        final r = (p00.r * (1 - fx) * (1 - fy) +
                p10.r * fx * (1 - fy) +
                p01.r * (1 - fx) * fy +
                p11.r * fx * fy)
            .round()
            .clamp(0, 255);

        final g = (p00.g * (1 - fx) * (1 - fy) +
                p10.g * fx * (1 - fy) +
                p01.g * (1 - fx) * fy +
                p11.g * fx * fy)
            .round()
            .clamp(0, 255);

        final b = (p00.b * (1 - fx) * (1 - fy) +
                p10.b * fx * (1 - fy) +
                p01.b * (1 - fx) * fy +
                p11.b * fx * fy)
            .round()
            .clamp(0, 255);

        outputImg.setPixelRgb(x, y, r, g, b);
      }
    }

    // 3. Apply Professional Document Filter
    final filteredImg = _applyDocumentFilter(outputImg, params.filter);

    // 4. Export as PDF or Image
    if (params.exportAsPdf) {
      final pdf = pw.Document();
      final pngBytes = Uint8List.fromList(img.encodePng(filteredImg));
      final pwImg = pw.MemoryImage(pngBytes);

      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: pw.EdgeInsets.zero,
          build: (context) {
            return pw.Center(
              child: pw.Image(pwImg, fit: pw.BoxFit.contain),
            );
          },
        ),
      );

      final pdfBytes = await pdf.save();
      await File(params.outputPath).writeAsBytes(pdfBytes);
    } else {
      final ext = params.outputPath.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
      late Uint8List encoded;
      if (ext == 'png') {
        encoded = Uint8List.fromList(img.encodePng(filteredImg));
      } else {
        encoded = Uint8List.fromList(img.encodeJpg(filteredImg, quality: 95));
      }
      await File(params.outputPath).writeAsBytes(encoded);
    }

    return DocumentScannerResult(
      isSuccess: true,
      outputPath: params.outputPath,
      widthPx: targetW,
      heightPx: targetH,
      duration: DateTime.now().difference(startTime),
    );
  } catch (e, stack) {
    debugPrint('Document scanner isolate error: $e\n$stack');
    return DocumentScannerResult(
      isSuccess: false,
      errorMessage: e.toString(),
      outputPath: '',
      duration: DateTime.now().difference(startTime),
    );
  }
}

/// Applies document color enhancement filter
img.Image _applyDocumentFilter(img.Image input, DocumentScanFilter filter) {
  if (filter == DocumentScanFilter.original) return input;

  final output = img.Image.from(input);
  final w = output.width;
  final h = output.height;

  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      final p = output.getPixel(x, y);
      final lum = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;

      switch (filter) {
        case DocumentScanFilter.magicColor:
          // Boost paper white background while deepening ink text
          double r = p.r.toDouble();
          double g = p.g.toDouble();
          double b = p.b.toDouble();

          if (lum > 140) {
            // Brighten background paper
            final factor = (lum - 140) / 115.0;
            r = r + (255 - r) * factor * 0.9;
            g = g + (255 - g) * factor * 0.9;
            b = b + (255 - b) * factor * 0.9;
          } else {
            // Deepen text ink
            final factor = 1.0 - (lum / 140.0) * 0.25;
            r = r * factor;
            g = g * factor;
            b = b * factor;
          }
          output.setPixelRgb(x, y, r.round().clamp(0, 255), g.round().clamp(0, 255), b.round().clamp(0, 255));
          break;

        case DocumentScanFilter.blackAndWhite:
          // Crisp high-contrast clean document threshold
          final isInk = lum < 135;
          final val = isInk ? 0 : 255;
          output.setPixelRgb(x, y, val, val, val);
          break;

        case DocumentScanFilter.grayscale:
          final gray = lum.round().clamp(0, 255);
          output.setPixelRgb(x, y, gray, gray, gray);
          break;

        case DocumentScanFilter.original:
          break;
      }
    }
  }

  return output;
}
