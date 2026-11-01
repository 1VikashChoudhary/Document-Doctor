import 'dart:io';
import 'dart:math' as math;
import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../../../../core/services/file_service.dart';
import '../models/document_quad_corners.dart';
import '../models/scanned_document_page.dart';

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

enum DocumentPageExportFormat {
  auto('Auto / Natural', 'Preserves original document proportions', PdfPageFormat.undefined),
  a4('A4 Document', 'Standard 210 × 297 mm paper format', PdfPageFormat.a4),
  letter('US Letter', 'Standard 8.5 × 11 in paper format', PdfPageFormat.letter),
  legal('US Legal', 'Extended 8.5 × 14 in legal paper format', PdfPageFormat.legal);

  final String label;
  final String description;
  final PdfPageFormat pdfFormat;

  const DocumentPageExportFormat(this.label, this.description, this.pdfFormat);
}

class DocumentScannerParams {
  final String inputPath;
  final String outputPath;
  final Offset topLeft;
  final Offset topRight;
  final Offset bottomRight;
  final Offset bottomLeft;
  final DocumentScanFilter filter;
  final bool exportAsPdf;
  final int rotationDegrees;

  const DocumentScannerParams({
    required this.inputPath,
    required this.outputPath,
    this.topLeft = const Offset(0.05, 0.05),
    this.topRight = const Offset(0.95, 0.05),
    this.bottomRight = const Offset(0.95, 0.95),
    this.bottomLeft = const Offset(0.05, 0.95),
    this.filter = DocumentScanFilter.magicColor,
    this.exportAsPdf = true,
    this.rotationDegrees = 0,
  });

  factory DocumentScannerParams.fromCorners({
    required String inputPath,
    required String outputPath,
    required DocumentQuadCorners corners,
    DocumentScanFilter filter = DocumentScanFilter.magicColor,
    bool exportAsPdf = true,
    int rotationDegrees = 0,
  }) {
    return DocumentScannerParams(
      inputPath: inputPath,
      outputPath: outputPath,
      topLeft: corners.topLeft,
      topRight: corners.topRight,
      bottomRight: corners.bottomRight,
      bottomLeft: corners.bottomLeft,
      filter: filter,
      exportAsPdf: exportAsPdf,
      rotationDegrees: rotationDegrees,
    );
  }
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

class BatchDocumentScanParams {
  final List<ScannedDocumentPage> pages;
  final String outputPath;
  final bool exportAsPdf;
  final DocumentPageExportFormat pageFormat;
  final int targetDpi; // 150, 300

  const BatchDocumentScanParams({
    required this.pages,
    required this.outputPath,
    this.exportAsPdf = true,
    this.pageFormat = DocumentPageExportFormat.a4,
    this.targetDpi = 300,
  });
}

class BatchDocumentScanResult {
  final bool isSuccess;
  final String? errorMessage;
  final String outputPath;
  final List<String> generatedImagePaths;
  final int pageCount;
  final Duration duration;

  const BatchDocumentScanResult({
    required this.isSuccess,
    this.errorMessage,
    required this.outputPath,
    this.generatedImagePaths = const [],
    this.pageCount = 0,
    required this.duration,
  });
}

class DocumentScannerService {
  /// Captures documents using modern auto-capture camera on mobile (Google ML Kit Document Scanner on Android / VisionKit on iOS)
  /// with live real-time border tracking and automatic steady capture without clicking shutter.
  /// Falls back cleanly on desktop to the camera capture service.
  static Future<List<String>> captureLiveDocuments({int maxPages = 50}) async {
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      try {
        final pictures = await CunningDocumentScanner.getPictures(
          noOfPages: maxPages,
          scannerSource: ScannerSource.camera,
          androidScannerMode: AndroidScannerMode.full,
        );
        if (pictures != null && pictures.isNotEmpty) {
          return pictures.where((p) => File(p).existsSync()).toList();
        }
        return [];
      } catch (e) {
        debugPrint('Native ML Kit document scanner failed: $e, falling back to camera');
      }
    }

    // Fallback for Desktop or if native scanner is cancelled/unavailable
    final photoPath = await FileService.captureImageFromCamera();
    if (photoPath != null && File(photoPath).existsSync()) {
      return [photoPath];
    }
    return [];
  }

  /// Smart AI-grade automatic detection of document sheet boundaries and corners.
  /// Identifies the paper quadrilateral against background tables/surfaces using
  /// fast inward multi-slice edge gradient detection in background isolate.
  static Future<DocumentQuadCorners> autoDetectEdges(String imagePath) async {
    try {
      return await compute(_runAutoDetectIsolate, imagePath);
    } catch (e) {
      debugPrint('Auto-detect edges failed: $e');
      return DocumentQuadCorners.defaultInset;
    }
  }

  /// Rectifies quad perspective and applies document enhancement filter in background isolate.
  static Future<DocumentScannerResult> scanAndEnhanceDocument(
    DocumentScannerParams params,
  ) async {
    return await compute(_runScannerIsolate, params);
  }

  /// Processes multiple document pages, deskews each according to its quad & rotation,
  /// applies individual filters, and compiles them into a unified multi-page PDF or image set.
  static Future<BatchDocumentScanResult> batchProcessMultiPageDocument(
    BatchDocumentScanParams params,
  ) async {
    return await compute(_runBatchScannerIsolate, params);
  }
}

// ============================================================================
// ISOLATE IMPLEMENTATIONS
// ============================================================================

Future<DocumentQuadCorners> _runAutoDetectIsolate(String imagePath) async {
  try {
    final rawBytes = await File(imagePath).readAsBytes();
    final src = img.decodeImage(rawBytes);
    if (src == null) return DocumentQuadCorners.defaultInset;

    // 1. Downscale to fast thumbnail for rapid analysis (sub-15ms)
    const maxDim = 360;
    final scale = maxDim / math.max(src.width, src.height);
    final targetW = (src.width * scale).round().clamp(50, maxDim);
    final targetH = (src.height * scale).round().clamp(50, maxDim);
    final thumb = img.copyResize(
      src,
      width: targetW,
      height: targetH,
      interpolation: img.Interpolation.linear,
    );

    final w = thumb.width;
    final h = thumb.height;
    final lums = List<int>.filled(w * h, 0);

    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final p = thumb.getPixel(x, y);
        lums[y * w + x] = (0.299 * p.r + 0.587 * p.g + 0.114 * p.b).round().clamp(0, 255);
      }
    }

    // 2. Sample center document paper luminance vs corner desk surface luminance
    int centerSum = 0, centerCount = 0;
    for (int y = (h * 0.40).round(); y < (h * 0.60).round(); y++) {
      for (int x = (w * 0.40).round(); x < (w * 0.60).round(); x++) {
        centerSum += lums[y * w + x];
        centerCount++;
      }
    }
    final paperLum = centerSum / math.max(1, centerCount);

    int borderSum = 0, borderCount = 0;
    for (int y = 0; y < (h * 0.08).round(); y++) {
      for (int x = 0; x < (w * 0.08).round(); x++) {
        borderSum += lums[y * w + x];
        borderCount++;
      }
    }
    final deskLum = borderSum / math.max(1, borderCount);

    final isLightPaper = paperLum >= deskLum;
    final thresh = (paperLum + deskLum) / 2.0;

    bool isPaper(int lum) => isLightPaper ? (lum >= thresh) : (lum <= thresh);

    // 3. Scan inward from 4 sides across multiple slices
    final List<double> leftPoints = [];
    final List<double> rightPoints = [];

    for (double yf in [0.25, 0.35, 0.50, 0.65, 0.75]) {
      final y = (h * yf).round().clamp(0, h - 1);
      for (int x = 2; x < w * 0.45; x++) {
        if (isPaper(lums[y * w + x]) && isPaper(lums[y * w + (x + 2)])) {
          leftPoints.add(x / w);
          break;
        }
      }
      for (int x = w - 3; x > w * 0.55; x--) {
        if (isPaper(lums[y * w + x]) && isPaper(lums[y * w + (x - 2)])) {
          rightPoints.add(x / w);
          break;
        }
      }
    }

    final List<double> topPoints = [];
    final List<double> botPoints = [];

    for (double xf in [0.25, 0.35, 0.50, 0.65, 0.75]) {
      final x = (w * xf).round().clamp(0, w - 1);
      for (int y = 2; y < h * 0.45; y++) {
        if (isPaper(lums[y * w + x]) && isPaper(lums[(y + 2) * w + x])) {
          topPoints.add(y / h);
          break;
        }
      }
      for (int y = h - 3; y > h * 0.55; y--) {
        if (isPaper(lums[y * w + x]) && isPaper(lums[(y - 2) * w + x])) {
          botPoints.add(y / h);
          break;
        }
      }
    }

    double median(List<double> list, double fallback) {
      if (list.isEmpty) return fallback;
      list.sort();
      return list[list.length ~/ 2];
    }

    final l = median(leftPoints, 0.05).clamp(0.0, 0.45);
    final r = median(rightPoints, 0.95).clamp(0.55, 1.0);
    final t = median(topPoints, 0.05).clamp(0.0, 0.45);
    final b = median(botPoints, 0.95).clamp(0.55, 1.0);

    final detected = DocumentQuadCorners(
      topLeft: Offset(l, t),
      topRight: Offset(r, t),
      bottomRight: Offset(r, b),
      bottomLeft: Offset(l, b),
    );

    if (detected.isConvex &&
        detected.normalizedArea >= 0.15 &&
        detected.normalizedArea <= 0.98) {
      return detected;
    }

    return DocumentQuadCorners.defaultInset;
  } catch (e) {
    debugPrint('Auto detect isolate error: $e');
    return DocumentQuadCorners.defaultInset;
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

    final warped = _warpQuadPerspective(
      srcImg,
      params.topLeft,
      params.topRight,
      params.bottomRight,
      params.bottomLeft,
    );

    img.Image processed = warped;
    if (params.rotationDegrees % 360 != 0) {
      processed = img.copyRotate(processed, angle: params.rotationDegrees);
    }

    final filtered = _applyDocumentFilter(processed, params.filter);

    // Export as PDF or Image
    if (params.exportAsPdf) {
      final pdf = pw.Document();
      final pngBytes = Uint8List.fromList(img.encodePng(filtered));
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
        encoded = Uint8List.fromList(img.encodePng(filtered));
      } else {
        encoded = Uint8List.fromList(img.encodeJpg(filtered, quality: 95));
      }
      await File(params.outputPath).writeAsBytes(encoded);
    }

    return DocumentScannerResult(
      isSuccess: true,
      outputPath: params.outputPath,
      widthPx: filtered.width,
      heightPx: filtered.height,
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

Future<BatchDocumentScanResult> _runBatchScannerIsolate(
  BatchDocumentScanParams params,
) async {
  final startTime = DateTime.now();
  try {
    if (params.pages.isEmpty) {
      return BatchDocumentScanResult(
        isSuccess: false,
        errorMessage: 'No pages provided to batch scanner',
        outputPath: '',
        duration: DateTime.now().difference(startTime),
      );
    }

    final List<img.Image> processedImages = [];
    final List<String> generatedImagePaths = [];

    for (int i = 0; i < params.pages.length; i++) {
      final page = params.pages[i];
      final rawBytes = await File(page.originalImagePath).readAsBytes();
      final srcImg = img.decodeImage(rawBytes);
      if (srcImg == null) continue;

      final warped = _warpQuadPerspective(
        srcImg,
        page.corners.topLeft,
        page.corners.topRight,
        page.corners.bottomRight,
        page.corners.bottomLeft,
      );

      img.Image processed = warped;
      if (page.rotationDegrees % 360 != 0) {
        processed = img.copyRotate(processed, angle: page.rotationDegrees);
      }

      final filtered = _applyDocumentFilter(processed, page.filter);
      processedImages.add(filtered);
    }

    if (processedImages.isEmpty) {
      return BatchDocumentScanResult(
        isSuccess: false,
        errorMessage: 'Unable to process any scanned document pages',
        outputPath: '',
        duration: DateTime.now().difference(startTime),
      );
    }

    if (params.exportAsPdf) {
      final pdf = pw.Document();

      for (final image in processedImages) {
        final pngBytes = Uint8List.fromList(img.encodePng(image));
        final pwImg = pw.MemoryImage(pngBytes);

        // Determine page format
        late PdfPageFormat pageFormat;
        if (params.pageFormat == DocumentPageExportFormat.auto) {
          // Fit exact aspect ratio of document page
          final aspect = image.width / image.height;
          pageFormat = PdfPageFormat(
            PdfPageFormat.a4.width,
            PdfPageFormat.a4.width / aspect,
            marginAll: 0,
          );
        } else {
          pageFormat = params.pageFormat.pdfFormat;
        }

        pdf.addPage(
          pw.Page(
            pageFormat: pageFormat,
            margin: pw.EdgeInsets.zero,
            build: (context) {
              return pw.Center(
                child: pw.Image(pwImg, fit: pw.BoxFit.contain),
              );
            },
          ),
        );
      }

      final pdfBytes = await pdf.save();
      await File(params.outputPath).writeAsBytes(pdfBytes);
    } else {
      // Export as JPG or PNG images in output directory
      final baseDir = File(params.outputPath).parent.path;
      final baseName = File(params.outputPath).path.replaceAll(RegExp(r'\.[^.]+$'), '');

      for (int i = 0; i < processedImages.length; i++) {
        final pageImg = processedImages[i];
        final pagePath = '$baseDir/${File(baseName).uri.pathSegments.last}_page_${i + 1}.jpg';
        final jpgBytes = img.encodeJpg(pageImg, quality: 95);
        await File(pagePath).writeAsBytes(jpgBytes);
        generatedImagePaths.add(pagePath);
      }
    }

    return BatchDocumentScanResult(
      isSuccess: true,
      outputPath: params.outputPath,
      generatedImagePaths: generatedImagePaths,
      pageCount: processedImages.length,
      duration: DateTime.now().difference(startTime),
    );
  } catch (e, stack) {
    debugPrint('Batch scanner isolate error: $e\n$stack');
    return BatchDocumentScanResult(
      isSuccess: false,
      errorMessage: e.toString(),
      outputPath: '',
      duration: DateTime.now().difference(startTime),
    );
  }
}

/// Perspective warp engine using closed-form 3x3 homography matrix projection
img.Image _warpQuadPerspective(
  img.Image srcImg,
  Offset topLeft,
  Offset topRight,
  Offset bottomRight,
  Offset bottomLeft,
) {
  final srcW = srcImg.width.toDouble();
  final srcH = srcImg.height.toDouble();

  final p0x = (topLeft.dx * srcW).clamp(0.0, srcW);
  final p0y = (topLeft.dy * srcH).clamp(0.0, srcH);

  final p1x = (topRight.dx * srcW).clamp(0.0, srcW);
  final p1y = (topRight.dy * srcH).clamp(0.0, srcH);

  final p2x = (bottomRight.dx * srcW).clamp(0.0, srcW);
  final p2y = (bottomRight.dy * srcH).clamp(0.0, srcH);

  final p3x = (bottomLeft.dx * srcW).clamp(0.0, srcW);
  final p3y = (bottomLeft.dy * srcH).clamp(0.0, srcH);

  final topW = math.sqrt(math.pow(p1x - p0x, 2) + math.pow(p1y - p0y, 2));
  final botW = math.sqrt(math.pow(p2x - p3x, 2) + math.pow(p2y - p3y, 2));
  final leftH = math.sqrt(math.pow(p3x - p0x, 2) + math.pow(p3y - p0y, 2));
  final rightH = math.sqrt(math.pow(p2x - p1x, 2) + math.pow(p2y - p1y, 2));

  final targetW = math.max(topW, botW).round().clamp(100, 4000);
  final targetH = math.max(leftH, rightH).round().clamp(100, 4000);

  final dx1 = p1x - p2x;
  final dx2 = p3x - p2x;
  final dx3 = p0x - p1x + p2x - p3x;
  final dy1 = p1y - p2y;
  final dy2 = p3y - p2y;
  final dy3 = p0y - p1y + p2y - p3y;

  double h00, h01, h02, h10, h11, h12, h20, h21, h22;

  if (dx3.abs() < 1e-7 && dy3.abs() < 1e-7) {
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

  return outputImg;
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
          double r = p.r.toDouble();
          double g = p.g.toDouble();
          double b = p.b.toDouble();

          if (lum > 140) {
            final factor = (lum - 140) / 115.0;
            r = r + (255 - r) * factor * 0.9;
            g = g + (255 - g) * factor * 0.9;
            b = b + (255 - b) * factor * 0.9;
          } else {
            final factor = 1.0 - (lum / 140.0) * 0.25;
            r = r * factor;
            g = g * factor;
            b = b * factor;
          }
          output.setPixelRgb(
            x,
            y,
            r.round().clamp(0, 255),
            g.round().clamp(0, 255),
            b.round().clamp(0, 255),
          );
          break;

        case DocumentScanFilter.blackAndWhite:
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
