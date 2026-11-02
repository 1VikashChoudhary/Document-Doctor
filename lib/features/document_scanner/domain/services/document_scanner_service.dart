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
import 'document_edge_detector.dart';

enum DocumentScanFilter {
  magicColor('Magic Color', 'Eliminates shadows, whitens paper & deepens ink', Icons.auto_fix_high_rounded),
  blackAndWhite('B&W Clean', 'Shadow-free laser monochrome for crisp text', Icons.filter_b_and_w_rounded),
  grayscale('Grayscale', 'Illumination-balanced smooth tonal reproduction', Icons.monochrome_photos_rounded),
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
  final int targetDpi;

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
  final double confidence;
  final bool wasDetected;

  const DetectedDocumentInfo({
    required this.corners,
    required this.imageWidth,
    required this.imageHeight,
    this.confidence = 0.0,
    this.wasDetected = false,
  });
}

class LivePreviewRenderParams {
  final String inputPath;
  final DocumentQuadCorners corners;
  final DocumentScanFilter filter;
  final int rotationDegrees;
  final int maxDimension;

  const LivePreviewRenderParams({
    required this.inputPath,
    required this.corners,
    required this.filter,
    this.rotationDegrees = 0,
    this.maxDimension = 1150,
  });
}

class DocumentScannerService {
  /// Fallback external scanner helper for platforms without direct camera stream.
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

    final photoPath = await FileService.captureImageFromCamera();
    if (photoPath != null && File(photoPath).existsSync()) {
      return [photoPath];
    }
    return [];
  }

  /// Smart multi-cue automatic detection of document sheet boundaries and corners.
  static Future<DocumentQuadCorners> autoDetectEdges(String imagePath) async {
    final info = await autoDetectDocument(imagePath);
    return info.corners;
  }

  /// Returns detected corners, natural EXIF-baked image dimensions, and confidence.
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

  /// Renders a fast in-memory JPEG preview of the rectified & enhanced page
  /// so the studio workbench displays live flattened paper previews smoothly.
  static Future<Uint8List?> renderLiveDeskewPreview(
    LivePreviewRenderParams params,
  ) async {
    try {
      return await compute(_runLivePreviewIsolate, params);
    } catch (e) {
      debugPrint('Live deskew preview error: $e');
      return null;
    }
  }

  /// Rectifies quad perspective and applies document enhancement filter in background isolate.
  static Future<DocumentScannerResult> scanAndEnhanceDocument(
    DocumentScannerParams params,
  ) async {
    return await compute(_runScannerIsolate, params);
  }

  /// Processes multiple document pages, deskews each according to its quad & rotation,
  /// applies individual shadow-free filters, and compiles them into a multi-page PDF or JPG set.
  static Future<BatchDocumentScanResult> batchProcessMultiPageDocument(
    BatchDocumentScanParams params,
  ) async {
    return await compute(_runBatchScannerIsolate, params);
  }
}

// ============================================================================
// ISOLATE IMPLEMENTATIONS
// ============================================================================

Future<DetectedDocumentInfo> _runAutoDetectIsolate(String imagePath) async {
  try {
    final rawBytes = await File(imagePath).readAsBytes();
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) {
      return const DetectedDocumentInfo(
        corners: DocumentQuadCorners.defaultInset,
        imageWidth: 0,
        imageHeight: 0,
      );
    }

    // Honor EXIF orientation so coordinates strictly match Flutter's Image.file
    final src = img.bakeOrientation(decoded);
    final origW = src.width;
    final origH = src.height;

    const targetLong = 380;
    final scale = targetLong / math.max(origW, origH);
    final w = (origW * scale).round().clamp(48, targetLong);
    final h = (origH * scale).round().clamp(48, targetLong);
    final thumb = img.copyResize(
      src,
      width: w,
      height: h,
      interpolation: img.Interpolation.average,
    );

    final luma = Uint8List(w * h);
    final chroma = Uint8List(w * h);
    for (int y = 0; y < h; y++) {
      final row = y * w;
      for (int x = 0; x < w; x++) {
        final p = thumb.getPixel(x, y);
        final r = p.r.toInt();
        final g = p.g.toInt();
        final b = p.b.toInt();
        luma[row + x] = ((77 * r + 150 * g + 29 * b) >> 8).clamp(0, 255);
        final maxC = math.max(r, math.max(g, b));
        final minC = math.min(r, math.min(g, b));
        chroma[row + x] = ((maxC - minC) * 2).clamp(0, 255);
      }
    }

    // Primary pass on luminance; secondary pass on chroma for isoluminant colored sheets
    DetectedQuad? quad = DocumentEdgeDetector.detect(luma, w, h, minAreaRatio: 0.08);
    quad ??= DocumentEdgeDetector.detect(chroma, w, h, minAreaRatio: 0.10);

    if (quad != null) {
      final corners = DocumentQuadCorners(
        topLeft: Offset(quad.tlX, quad.tlY),
        topRight: Offset(quad.trX, quad.trY),
        bottomRight: Offset(quad.brX, quad.brY),
        bottomLeft: Offset(quad.blX, quad.blY),
      ).clamped();

      if (corners.isConvex &&
          corners.normalizedArea >= 0.06 &&
          corners.normalizedArea <= 0.99) {
        return DetectedDocumentInfo(
          corners: corners,
          imageWidth: origW,
          imageHeight: origH,
          confidence: quad.confidence,
          wasDetected: true,
        );
      }
    }

    return DetectedDocumentInfo(
      corners: DocumentQuadCorners.defaultInset,
      imageWidth: origW,
      imageHeight: origH,
      confidence: 0.0,
      wasDetected: false,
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

Future<Uint8List?> _runLivePreviewIsolate(LivePreviewRenderParams params) async {
  final rawBytes = await File(params.inputPath).readAsBytes();
  final decoded = img.decodeImage(rawBytes);
  if (decoded == null) return null;

  img.Image src = img.bakeOrientation(decoded);

  // Downscale source slightly before warping for ultra-snappy interactive studio preview
  final maxSrc = params.maxDimension + 250;
  if (math.max(src.width, src.height) > maxSrc) {
    final s = maxSrc / math.max(src.width, src.height);
    src = img.copyResize(
      src,
      width: (src.width * s).round(),
      height: (src.height * s).round(),
      interpolation: img.Interpolation.linear,
    );
  }

  if (params.rotationDegrees % 360 != 0) {
    src = img.copyRotate(src, angle: params.rotationDegrees);
  }

  img.Image warped = _warpQuadPerspective(
    src,
    params.corners.topLeft,
    params.corners.topRight,
    params.corners.bottomRight,
    params.corners.bottomLeft,
  );

  if (math.max(warped.width, warped.height) > params.maxDimension) {
    final s = params.maxDimension / math.max(warped.width, warped.height);
    warped = img.copyResize(
      warped,
      width: (warped.width * s).round(),
      height: (warped.height * s).round(),
      interpolation: img.Interpolation.linear,
    );
  }

  final filtered = _applyDocumentFilter(warped, params.filter);
  return Uint8List.fromList(img.encodeJpg(filtered, quality: 90));
}

Future<DocumentScannerResult> _runScannerIsolate(
  DocumentScannerParams params,
) async {
  final startTime = DateTime.now();
  try {
    final rawBytes = await File(params.inputPath).readAsBytes();
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) {
      return DocumentScannerResult(
        isSuccess: false,
        errorMessage: 'Unable to decode input image file',
        outputPath: '',
        duration: DateTime.now().difference(startTime),
      );
    }

    img.Image srcImg = img.bakeOrientation(decoded);
    if (params.rotationDegrees % 360 != 0) {
      srcImg = img.copyRotate(srcImg, angle: params.rotationDegrees);
    }

    final warped = _warpQuadPerspective(
      srcImg,
      params.topLeft,
      params.topRight,
      params.bottomRight,
      params.bottomLeft,
    );

    final filtered = _applyDocumentFilter(warped, params.filter);

    if (params.exportAsPdf) {
      final pdf = pw.Document();
      final jpgBytes = Uint8List.fromList(img.encodeJpg(filtered, quality: 93));
      final pwImg = pw.MemoryImage(jpgBytes);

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
      final decoded = img.decodeImage(rawBytes);
      if (decoded == null) continue;

      img.Image srcImg = img.bakeOrientation(decoded);
      if (page.rotationDegrees % 360 != 0) {
        srcImg = img.copyRotate(srcImg, angle: page.rotationDegrees);
      }

      final warped = _warpQuadPerspective(
        srcImg,
        page.corners.topLeft,
        page.corners.topRight,
        page.corners.bottomRight,
        page.corners.bottomLeft,
      );

      final filtered = _applyDocumentFilter(warped, page.filter);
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
        final jpgBytes = Uint8List.fromList(img.encodeJpg(image, quality: 93));
        final pwImg = pw.MemoryImage(jpgBytes);

        late PdfPageFormat pageFormat;
        if (params.pageFormat == DocumentPageExportFormat.auto) {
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
      final baseDir = File(params.outputPath).parent.path;
      final fileObj = File(params.outputPath);
      final rawName = fileObj.uri.pathSegments.last.replaceAll(RegExp(r'\.[^.]+$'), '');

      if (processedImages.length == 1) {
        final jpgBytes = img.encodeJpg(processedImages[0], quality: 95);
        await File(params.outputPath).writeAsBytes(jpgBytes);
        generatedImagePaths.add(params.outputPath);
      } else {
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
/// with bilinear sub-pixel resampling.
img.Image _warpQuadPerspective(
  img.Image srcImg,
  Offset topLeft,
  Offset topRight,
  Offset bottomRight,
  Offset bottomLeft,
) {
  final srcW = srcImg.width.toDouble();
  final srcH = srcImg.height.toDouble();

  final p0x = (topLeft.dx * srcW).clamp(0.0, srcW - 1);
  final p0y = (topLeft.dy * srcH).clamp(0.0, srcH - 1);

  final p1x = (topRight.dx * srcW).clamp(0.0, srcW - 1);
  final p1y = (topRight.dy * srcH).clamp(0.0, srcH - 1);

  final p2x = (bottomRight.dx * srcW).clamp(0.0, srcW - 1);
  final p2y = (bottomRight.dy * srcH).clamp(0.0, srcH - 1);

  final p3x = (bottomLeft.dx * srcW).clamp(0.0, srcW - 1);
  final p3y = (bottomLeft.dy * srcH).clamp(0.0, srcH - 1);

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
  final denomW = math.max(1, targetW - 1).toDouble();
  final denomH = math.max(1, targetH - 1).toDouble();

  for (int y = 0; y < targetH; y++) {
    final v = y / denomH;
    for (int x = 0; x < targetW; x++) {
      final u = x / denomW;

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

      final w00 = (1 - fx) * (1 - fy);
      final w10 = fx * (1 - fy);
      final w01 = (1 - fx) * fy;
      final w11 = fx * fy;

      final r = (p00.r * w00 + p10.r * w10 + p01.r * w01 + p11.r * w11)
          .round()
          .clamp(0, 255);
      final g = (p00.g * w00 + p10.g * w10 + p01.g * w01 + p11.g * w11)
          .round()
          .clamp(0, 255);
      final b = (p00.b * w00 + p10.b * w10 + p01.b * w01 + p11.b * w11)
          .round()
          .clamp(0, 255);

      outputImg.setPixelRgb(x, y, r, g, b);
    }
  }

  return outputImg;
}

/// Estimates a smooth 2D local paper illumination envelope `(bgR, bgG, bgB)`
/// on a coarse grid so uneven room lighting, phone shadows, and warm color casts
/// are cleanly divided out without halos or text deformation.
class _IlluminationField {
  final int gw;
  final int gh;
  final int cell;
  final Float32List bgR;
  final Float32List bgG;
  final Float32List bgB;

  const _IlluminationField({
    required this.gw,
    required this.gh,
    required this.cell,
    required this.bgR,
    required this.bgG,
    required this.bgB,
  });

  static _IlluminationField compute(img.Image input) {
    final w = input.width;
    final h = input.height;
    final cell = math.max(16, math.min(w, h) ~/ 42);
    final gw = (w + cell - 1) ~/ cell;
    final gh = (h + cell - 1) ~/ cell;
    final n = gw * gh;

    final rawR = Float32List(n);
    final rawG = Float32List(n);
    final rawB = Float32List(n);
    final rawL = Float32List(n);

    // 1. In each cell, track bright-percentile paper color (ignoring dark ink & single hot pixels)
    final step = math.max(1, cell ~/ 8);
    for (int cy = 0; cy < gh; cy++) {
      final y0 = cy * cell;
      final y1 = math.min(h, y0 + cell);
      for (int cx = 0; cx < gw; cx++) {
        final x0 = cx * cell;
        final x1 = math.min(w, x0 + cell);

        // First pass: max luminance in cell
        int maxLum = 0;
        for (int y = y0; y < y1; y += step) {
          for (int x = x0; x < x1; x += step) {
            final p = input.getPixel(x, y);
            final l = (77 * p.r.toInt() + 150 * p.g.toInt() + 29 * p.b.toInt()) >> 8;
            if (l > maxLum) maxLum = l;
          }
        }

        // Average pixels within 12% of cell's peak luminance (true local paper surface)
        final cutoff = (maxLum * 0.88).round();
        double sr = 0, sg = 0, sb = 0, sl = 0;
        int cnt = 0;
        for (int y = y0; y < y1; y += step) {
          for (int x = x0; x < x1; x += step) {
            final p = input.getPixel(x, y);
            final r = p.r.toInt(), g = p.g.toInt(), b = p.b.toInt();
            final l = (77 * r + 150 * g + 29 * b) >> 8;
            if (l >= cutoff) {
              sr += r;
              sg += g;
              sb += b;
              sl += l;
              cnt++;
            }
          }
        }
        final idx = cy * gw + cx;
        if (cnt > 0) {
          rawR[idx] = sr / cnt;
          rawG[idx] = sg / cnt;
          rawB[idx] = sb / cnt;
          rawL[idx] = sl / cnt;
        } else {
          rawR[idx] = 220;
          rawG[idx] = 220;
          rawB[idx] = 220;
          rawL[idx] = 220;
        }
      }
    }

    // 2. 5x5 morphological max-dilation by luminance so cells inside thick dark
    //    logos/headers inherit the surrounding paper illumination
    final dilR = Float32List(n);
    final dilG = Float32List(n);
    final dilB = Float32List(n);
    for (int cy = 0; cy < gh; cy++) {
      for (int cx = 0; cx < gw; cx++) {
        double bestL = -1;
        int bestIdx = cy * gw + cx;
        for (int dy = -2; dy <= 2; dy++) {
          final ny = (cy + dy).clamp(0, gh - 1);
          for (int dx = -2; dx <= 2; dx++) {
            final nx = (cx + dx).clamp(0, gw - 1);
            final ni = ny * gw + nx;
            if (rawL[ni] > bestL) {
              bestL = rawL[ni];
              bestIdx = ni;
            }
          }
        }
        final idx = cy * gw + cx;
        dilR[idx] = rawR[bestIdx];
        dilG[idx] = rawG[bestIdx];
        dilB[idx] = rawB[bestIdx];
      }
    }

    // 3. 5x5 Gaussian-weighted smooth across grid for seamless illumination field
    final smR = Float32List(n);
    final smG = Float32List(n);
    final smB = Float32List(n);
    const kWeights = [1, 2, 3, 2, 1];
    for (int cy = 0; cy < gh; cy++) {
      for (int cx = 0; cx < gw; cx++) {
        double sr = 0, sg = 0, sb = 0, sw = 0;
        for (int dy = -2; dy <= 2; dy++) {
          final ny = (cy + dy).clamp(0, gh - 1);
          final wy = kWeights[dy + 2];
          for (int dx = -2; dx <= 2; dx++) {
            final nx = (cx + dx).clamp(0, gw - 1);
            final weight = (wy * kWeights[dx + 2]).toDouble();
            final ni = ny * gw + nx;
            sr += dilR[ni] * weight;
            sg += dilG[ni] * weight;
            sb += dilB[ni] * weight;
            sw += weight;
          }
        }
        final idx = cy * gw + cx;
        smR[idx] = sr / sw;
        smG[idx] = sg / sw;
        smB[idx] = sb / sw;
      }
    }

    return _IlluminationField(
      gw: gw,
      gh: gh,
      cell: cell,
      bgR: smR,
      bgG: smG,
      bgB: smB,
    );
  }
}

/// Applies studio-grade adaptive shadow-removal and document mastering filter.
img.Image _applyDocumentFilter(img.Image input, DocumentScanFilter filter) {
  if (filter == DocumentScanFilter.original) return input;

  final output = img.Image.from(input);
  final w = output.width;
  final h = output.height;
  final field = _IlluminationField.compute(input);
  final gw = field.gw;
  final gh = field.gh;
  final cell = field.cell.toDouble();

  for (int y = 0; y < h; y++) {
    final gy = ((y + 0.5) / cell - 0.5).clamp(0.0, (gh - 1).toDouble());
    final gy0 = gy.floor();
    final gy1 = math.min(gh - 1, gy0 + 1);
    final fy = gy - gy0;

    for (int x = 0; x < w; x++) {
      final gx = ((x + 0.5) / cell - 0.5).clamp(0.0, (gw - 1).toDouble());
      final gx0 = gx.floor();
      final gx1 = math.min(gw - 1, gx0 + 1);
      final fx = gx - gx0;

      final i00 = gy0 * gw + gx0;
      final i10 = gy0 * gw + gx1;
      final i01 = gy1 * gw + gx0;
      final i11 = gy1 * gw + gx1;

      final w00 = (1 - fx) * (1 - fy);
      final w10 = fx * (1 - fy);
      final w01 = (1 - fx) * fy;
      final w11 = fx * fy;

      final bgR = math.max(
        58.0,
        field.bgR[i00] * w00 +
            field.bgR[i10] * w10 +
            field.bgR[i01] * w01 +
            field.bgR[i11] * w11,
      );
      final bgG = math.max(
        58.0,
        field.bgG[i00] * w00 +
            field.bgG[i10] * w10 +
            field.bgG[i01] * w01 +
            field.bgG[i11] * w11,
      );
      final bgB = math.max(
        58.0,
        field.bgB[i00] * w00 +
            field.bgB[i10] * w10 +
            field.bgB[i01] * w01 +
            field.bgB[i11] * w11,
      );

      final p = output.getPixel(x, y);
      final r = p.r.toDouble();
      final g = p.g.toDouble();
      final b = p.b.toDouble();

      switch (filter) {
        case DocumentScanFilter.magicColor:
          // 1. Divide out uneven illumination & warm lamp color cast
          double nr = (r / bgR * 255.0).clamp(0.0, 255.0);
          double ng = (g / bgG * 255.0).clamp(0.0, 255.0);
          double nb = (b / bgB * 255.0).clamp(0.0, 255.0);
          final nLum = 0.299 * nr + 0.587 * ng + 0.114 * nb;

          if (nLum >= 208.0) {
            // Smoothly pull paper background & faint grain to pure crisp white
            final t = ((nLum - 208.0) / 47.0).clamp(0.0, 1.0);
            final s = t * t * (3.0 - 2.0 * t);
            final pull = 0.35 + 0.65 * s;
            nr = nr + (255.0 - nr) * pull;
            ng = ng + (255.0 - ng) * pull;
            nb = nb + (255.0 - nb) * pull;
          } else {
            // Deepen ink & enrich colored stamps / signatures
            final inkFactor = (0.70 + 0.30 * (nLum / 208.0)).clamp(0.68, 1.0);
            final dLum = nLum * inkFactor;
            // Preserve & gently boost chroma saturation (1.16x)
            nr = dLum + (nr - nLum) * 1.16;
            ng = dLum + (ng - nLum) * 1.16;
            nb = dLum + (nb - nLum) * 1.16;
          }

          output.setPixelRgb(
            x,
            y,
            nr.round().clamp(0, 255),
            ng.round().clamp(0, 255),
            nb.round().clamp(0, 255),
          );
          break;

        case DocumentScanFilter.blackAndWhite:
          // Illumination-invariant ratio eliminates shadows across the entire sheet
          final lum = 0.299 * r + 0.587 * g + 0.114 * b;
          final bgLum = 0.299 * bgR + 0.587 * bgG + 0.114 * bgB;
          final nLum = (lum / math.max(58.0, bgLum) * 255.0).clamp(0.0, 255.0);

          double val;
          if (nLum >= 206.0) {
            val = 255.0;
          } else if (nLum <= 112.0) {
            val = (nLum * 0.22).clamp(0.0, 255.0);
          } else {
            final t = (nLum - 112.0) / 94.0;
            final smoothT = t * t * (3.0 - 2.0 * t);
            val = 24.6 + smoothT * (255.0 - 24.6);
          }
          final bVal = val.round().clamp(0, 255);
          output.setPixelRgb(x, y, bVal, bVal, bVal);
          break;

        case DocumentScanFilter.grayscale:
          final lum = 0.299 * r + 0.587 * g + 0.114 * b;
          final bgLum = 0.299 * bgR + 0.587 * bgG + 0.114 * bgB;
          final leveled = (lum / math.max(58.0, bgLum) * 250.0).clamp(0.0, 255.0);
          final gray = (0.65 * leveled + 0.35 * lum).round().clamp(0, 255);
          output.setPixelRgb(x, y, gray, gray, gray);
          break;

        case DocumentScanFilter.original:
          break;
      }
    }
  }

  return output;
}
