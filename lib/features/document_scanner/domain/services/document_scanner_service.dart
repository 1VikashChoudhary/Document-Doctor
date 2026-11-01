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

class DetectedDocumentInfo {
  final DocumentQuadCorners corners;
  final int imageWidth;
  final int imageHeight;

  const DetectedDocumentInfo({
    required this.corners,
    required this.imageWidth,
    required this.imageHeight,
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
  /// fast Otsu binarization and convex hull contour tracking.
  static Future<DocumentQuadCorners> autoDetectEdges(String imagePath) async {
    final info = await autoDetectDocument(imagePath);
    return info.corners;
  }

  /// Returns both detected corners and natural image dimensions.
  static Future<DetectedDocumentInfo> autoDetectDocument(String imagePath) async {
    try {
      return await compute(_runAutoDetectIsolate, imagePath);
    } catch (e) {
      debugPrint('Auto-detect edges failed: $e');
      return const DetectedDocumentInfo(
        corners: DocumentQuadCorners.defaultInset,
        imageWidth: 0,
        imageHeight: 0,
      );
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

class _PointD {
  final double x;
  final double y;
  const _PointD(this.x, this.y);

  _PointD operator -(_PointD other) => _PointD(x - other.x, y - other.y);
  double cross(_PointD other) => x * other.y - y * other.x;
}

List<_PointD> _computeConvexHull(List<_PointD> points) {
  if (points.length <= 3) return points;
  final sorted = List<_PointD>.from(points)
    ..sort((a, b) => a.x != b.x ? a.x.compareTo(b.x) : a.y.compareTo(b.y));

  final lower = <_PointD>[];
  for (final p in sorted) {
    while (lower.length >= 2 &&
        (lower[lower.length - 1] - lower[lower.length - 2]).cross(p - lower[lower.length - 1]) <= 0) {
      lower.removeLast();
    }
    lower.add(p);
  }

  final upper = <_PointD>[];
  for (final p in sorted.reversed) {
    while (upper.length >= 2 &&
        (upper[upper.length - 1] - upper[upper.length - 2]).cross(p - upper[upper.length - 1]) <= 0) {
      upper.removeLast();
    }
    upper.add(p);
  }

  lower.removeLast();
  upper.removeLast();
  return lower..addAll(upper);
}

Future<DetectedDocumentInfo> _runAutoDetectIsolate(String imagePath) async {
  try {
    final rawBytes = await File(imagePath).readAsBytes();
    final src = img.decodeImage(rawBytes);
    if (src == null) {
      return const DetectedDocumentInfo(
        corners: DocumentQuadCorners.defaultInset,
        imageWidth: 0,
        imageHeight: 0,
      );
    }

    final origW = src.width;
    final origH = src.height;

    // 1. Downscale to fast thumbnail for rapid sub-20ms analysis
    const maxDim = 320;
    final scale = maxDim / math.max(origW, origH);
    final w = (origW * scale).round().clamp(50, maxDim);
    final h = (origH * scale).round().clamp(50, maxDim);
    final thumb = img.copyResize(
      src,
      width: w,
      height: h,
      interpolation: img.Interpolation.linear,
    );

    final hist = List<int>.filled(256, 0);
    final lums = List<int>.filled(w * h, 0);

    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final p = thumb.getPixel(x, y);
        final lum = (0.299 * p.r + 0.587 * p.g + 0.114 * p.b).round().clamp(0, 255);
        lums[y * w + x] = lum;
        hist[lum]++;
      }
    }

    // 2. Otsu's optimal global binarization threshold
    final total = w * h;
    double sum = 0;
    for (int t = 0; t < 256; t++) {
      sum += t * hist[t];
    }

    double sumB = 0;
    int wB = 0;
    double varMax = 0;
    int threshold = 128;

    for (int t = 0; t < 256; t++) {
      wB += hist[t];
      if (wB == 0) continue;
      final wF = total - wB;
      if (wF == 0) break;

      sumB += t * hist[t];
      final mB = sumB / wB;
      final mF = (sum - sumB) / wF;
      final varBetween = wB.toDouble() * wF.toDouble() * (mB - mF) * (mB - mF);
      if (varBetween > varMax) {
        varMax = varBetween;
        threshold = t;
      }
    }

    // 3. Find center-most paper seed point
    int seedX = w ~/ 2;
    int seedY = h ~/ 2;
    bool foundSeed = false;

    for (int r = 0; r <= math.min(w, h) ~/ 3; r += 2) {
      for (int dy = -r; dy <= r; dy += (r == 0 ? 1 : r * 2)) {
        for (int dx = -r; dx <= r; dx += (r == 0 ? 1 : r * 2)) {
          final sx = (w ~/ 2 + dx).clamp(0, w - 1);
          final sy = (h ~/ 2 + dy).clamp(0, h - 1);
          if (lums[sy * w + sx] >= threshold) {
            seedX = sx;
            seedY = sy;
            foundSeed = true;
            break;
          }
        }
        if (foundSeed) break;
      }
      if (foundSeed) break;
    }

    // 4. Flood-fill document connected component and collect boundary pixels
    final visited = List<bool>.filled(w * h, false);
    final queueX = <int>[seedX];
    final queueY = <int>[seedY];
    visited[seedY * w + seedX] = true;

    final perimeterPoints = <_PointD>[];
    int head = 0;
    final paperCutoff = math.max(35, threshold - 15);

    while (head < queueX.length) {
      final cx = queueX[head];
      final cy = queueY[head];
      head++;

      bool isEdge = false;
      for (final (dx, dy) in const [(0, 1), (0, -1), (1, 0), (-1, 0)]) {
        final nx = cx + dx;
        final ny = cy + dy;
        if (nx >= 0 && nx < w && ny >= 0 && ny < h) {
          final idx = ny * w + nx;
          if (lums[idx] < paperCutoff) {
            isEdge = true;
          } else if (!visited[idx]) {
            visited[idx] = true;
            queueX.add(nx);
            queueY.add(ny);
          }
        } else {
          isEdge = true;
        }
      }
      if (isEdge) {
        perimeterPoints.add(_PointD(cx / w, cy / h));
      }
    }

    if (perimeterPoints.length < 10) {
      return DetectedDocumentInfo(
        corners: DocumentQuadCorners.defaultInset,
        imageWidth: origW,
        imageHeight: origH,
      );
    }

    // 5. Compute convex hull
    final hull = _computeConvexHull(perimeterPoints);

    // 6. Find 4 extremal corners of quadrilateral
    _PointD? tl, tr, br, bl;
    double minSum = double.infinity, maxSum = -double.infinity;
    double minDiff = double.infinity, maxDiff = -double.infinity;

    for (final p in hull) {
      final sum = p.x + p.y;
      final diff = p.x - p.y;
      if (sum < minSum) { minSum = sum; tl = p; }
      if (sum > maxSum) { maxSum = sum; br = p; }
      if (diff > maxDiff) { maxDiff = diff; tr = p; }
      if (diff < minDiff) { minDiff = diff; bl = p; }
    }

    if (tl != null && tr != null && br != null && bl != null) {
      final detected = DocumentQuadCorners(
        topLeft: Offset(tl.x.clamp(0.0, 1.0), tl.y.clamp(0.0, 1.0)),
        topRight: Offset(tr.x.clamp(0.0, 1.0), tr.y.clamp(0.0, 1.0)),
        bottomRight: Offset(br.x.clamp(0.0, 1.0), br.y.clamp(0.0, 1.0)),
        bottomLeft: Offset(bl.x.clamp(0.0, 1.0), bl.y.clamp(0.0, 1.0)),
      );

      if (detected.isConvex &&
          detected.normalizedArea >= 0.10 &&
          detected.normalizedArea <= 0.98) {
        return DetectedDocumentInfo(
          corners: detected,
          imageWidth: origW,
          imageHeight: origH,
        );
      }
    }

    return DetectedDocumentInfo(
      corners: DocumentQuadCorners.defaultInset,
      imageWidth: origW,
      imageHeight: origH,
    );
  } catch (e) {
    debugPrint('Auto detect isolate error: $e');
    return const DetectedDocumentInfo(
      corners: DocumentQuadCorners.defaultInset,
      imageWidth: 0,
      imageHeight: 0,
    );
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
      // Export as JPG images in output directory
      final baseDir = File(params.outputPath).parent.path;
      final fileObj = File(params.outputPath);
      final rawName = fileObj.uri.pathSegments.last.replaceAll(RegExp(r'\.[^.]+$'), '');

      if (processedImages.length == 1) {
        // Single page: write directly to params.outputPath so file matches exact name
        final jpgBytes = img.encodeJpg(processedImages[0], quality: 95);
        await File(params.outputPath).writeAsBytes(jpgBytes);
        generatedImagePaths.add(params.outputPath);
      } else {
        // Multi-page: write each page with _page_N suffix
        for (int i = 0; i < processedImages.length; i++) {
          final pageImg = processedImages[i];
          final pagePath = '$baseDir/${rawName}_page_${i + 1}.jpg';
          final jpgBytes = img.encodeJpg(pageImg, quality: 95);
          await File(pagePath).writeAsBytes(jpgBytes);
          generatedImagePaths.add(pagePath);
        }
      }
    }

    final effectiveOutputPath = generatedImagePaths.isNotEmpty
        ? generatedImagePaths.first
        : params.outputPath;

    return BatchDocumentScanResult(
      isSuccess: true,
      outputPath: effectiveOutputPath,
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

          if (lum > 135) {
            final factor = ((lum - 135) / 120.0).clamp(0.0, 1.0);
            r = r + (255 - r) * factor * 0.95;
            g = g + (255 - g) * factor * 0.95;
            b = b + (255 - b) * factor * 0.95;
          } else {
            final factor = (1.0 - (lum / 135.0) * 0.28).clamp(0.0, 1.0);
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
          // Smooth Hermite high-contrast curve:
          // Whitens paper highlights (lum >= 165) to crisp white
          // Deepens text ink (lum <= 75) to rich dark charcoal
          // Smoothly renders intermediate tones (stamps, fonts, lines) to prevent jagged deformations
          double val;
          if (lum >= 165) {
            val = 255.0;
          } else if (lum <= 75) {
            val = (lum * 0.35).clamp(0.0, 255.0);
          } else {
            final t = (lum - 75.0) / 90.0;
            final smoothT = t * t * (3 - 2 * t);
            val = 24.0 + smoothT * (255.0 - 24.0);
          }
          final bVal = val.round().clamp(0, 255);
          output.setPixelRgb(x, y, bVal, bVal, bVal);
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
