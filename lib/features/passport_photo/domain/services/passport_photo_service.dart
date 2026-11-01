import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../../../../core/utils/file_utils.dart';
import '../models/passport_preset.dart';

/// Parameters for processing passport photos in a background isolate.
class PassportPhotoParams {
  final String inputPath;
  final String outputDirectory;
  final String outputBaseName;
  final PassportConfig config;

  const PassportPhotoParams({
    required this.inputPath,
    required this.outputDirectory,
    required this.outputBaseName,
    required this.config,
  });
}

/// Result containing file paths, dimensions, sizes and metrics.
class PassportPhotoResult {
  final bool isSuccess;
  final String? errorMessage;
  final String? singlePhotoPath;
  final String? printSheetImagePath;
  final String? printSheetPdfPath;
  final int photoCount;
  final int photoWidthPx;
  final int photoHeightPx;
  final int sheetWidthPx;
  final int sheetHeightPx;
  final int dpi;
  final int singlePhotoBytes;
  final int printSheetImageBytes;
  final int printSheetPdfBytes;
  final Duration duration;

  const PassportPhotoResult({
    required this.isSuccess,
    this.errorMessage,
    this.singlePhotoPath,
    this.printSheetImagePath,
    this.printSheetPdfPath,
    required this.photoCount,
    required this.photoWidthPx,
    required this.photoHeightPx,
    this.sheetWidthPx = 0,
    this.sheetHeightPx = 0,
    required this.dpi,
    this.singlePhotoBytes = 0,
    this.printSheetImageBytes = 0,
    this.printSheetPdfBytes = 0,
    required this.duration,
  });
}

class PassportPhotoService {
  /// Entry point to process passport photo and optional multi-photo print sheet.
  static Future<PassportPhotoResult> processPassportPhoto(
    PassportPhotoParams params,
  ) async {
    final startTime = DateTime.now();

    try {
      final result = await compute(_runPassportIsolate, params);
      final totalDuration = DateTime.now().difference(startTime);

      return PassportPhotoResult(
        isSuccess: result.isSuccess,
        errorMessage: result.errorMessage,
        singlePhotoPath: result.singlePhotoPath,
        printSheetImagePath: result.printSheetImagePath,
        printSheetPdfPath: result.printSheetPdfPath,
        photoCount: result.photoCount,
        photoWidthPx: result.photoWidthPx,
        photoHeightPx: result.photoHeightPx,
        sheetWidthPx: result.sheetWidthPx,
        sheetHeightPx: result.sheetHeightPx,
        dpi: result.dpi,
        singlePhotoBytes: result.singlePhotoBytes,
        printSheetImageBytes: result.printSheetImageBytes,
        printSheetPdfBytes: result.printSheetPdfBytes,
        duration: totalDuration,
      );
    } catch (e, stack) {
      debugPrint('PassportPhotoService error: $e\n$stack');
      return PassportPhotoResult(
        isSuccess: false,
        errorMessage: 'Failed to process passport photo: $e',
        photoCount: 0,
        photoWidthPx: 0,
        photoHeightPx: 0,
        dpi: params.config.dpi,
        duration: DateTime.now().difference(startTime),
      );
    }
  }
}

/// Background isolate runner for heavy photographic processing.
Future<PassportPhotoResult> _runPassportIsolate(PassportPhotoParams params) async {
  final startTime = DateTime.now();
  final config = params.config;
  final inputFile = File(params.inputPath);

  if (!await inputFile.exists()) {
    return PassportPhotoResult(
      isSuccess: false,
      errorMessage: 'Source image does not exist: ${params.inputPath}',
      photoCount: 0,
      photoWidthPx: 0,
      photoHeightPx: 0,
      dpi: config.dpi,
      duration: Duration.zero,
    );
  }

  final rawBytes = await inputFile.readAsBytes();
  var sourceImage = img.decodeImage(rawBytes);

  if (sourceImage == null) {
    return PassportPhotoResult(
      isSuccess: false,
      errorMessage: 'Could not decode image format.',
      photoCount: 0,
      photoWidthPx: 0,
      photoHeightPx: 0,
      dpi: config.dpi,
      duration: Duration.zero,
    );
  }

  // 1. Normalize EXIF orientation
  sourceImage = img.bakeOrientation(sourceImage);

  // 2. Apply 90-degree step rotation if any
  if (config.rotationAngle != 0) {
    sourceImage = img.copyRotate(sourceImage, angle: config.rotationAngle);
  }

  // 3. Apply fine tilt adjustment (-15 to +15 degrees)
  if (config.tiltDegrees.abs() > 0.1) {
    sourceImage = img.copyRotate(
      sourceImage,
      angle: config.tiltDegrees,
      interpolation: img.Interpolation.cubic,
    );
  }

  // 4. Crop Normalized Biometric Bounding Box
  final imgW = sourceImage.width;
  final imgH = sourceImage.height;

  final rawCropX = (config.cropRect.left * imgW).round();
  final rawCropY = (config.cropRect.top * imgH).round();
  final rawCropW = (config.cropRect.width * imgW).round().clamp(1, imgW * 4);
  final rawCropH = (config.cropRect.height * imgH).round().clamp(1, imgH * 4);

  img.Image croppedPhoto;
  if (rawCropX >= 0 &&
      rawCropY >= 0 &&
      (rawCropX + rawCropW) <= imgW &&
      (rawCropY + rawCropH) <= imgH) {
    croppedPhoto = img.copyCrop(
      sourceImage,
      x: rawCropX,
      y: rawCropY,
      width: rawCropW,
      height: rawCropH,
    );
  } else {
    // Fill canvas with studio background color if crop bounds extend outside image
    final toneColor = config.backgroundTone.color;
    final bgR = toneColor != null ? (toneColor.r * 255.0).round().clamp(0, 255) : 255;
    final bgG = toneColor != null ? (toneColor.g * 255.0).round().clamp(0, 255) : 255;
    final bgB = toneColor != null ? (toneColor.b * 255.0).round().clamp(0, 255) : 255;

    croppedPhoto = img.Image(width: rawCropW, height: rawCropH);
    img.fill(croppedPhoto, color: img.ColorRgb8(bgR, bgG, bgB));

    final srcX = rawCropX.clamp(0, imgW);
    final srcY = rawCropY.clamp(0, imgH);
    final srcMaxX = (rawCropX + rawCropW).clamp(0, imgW);
    final srcMaxY = (rawCropY + rawCropH).clamp(0, imgH);
    final validW = srcMaxX - srcX;
    final validH = srcMaxY - srcY;

    if (validW > 0 && validH > 0) {
      final validPart = img.copyCrop(
        sourceImage,
        x: srcX,
        y: srcY,
        width: validW,
        height: validH,
      );
      final dstX = srcX - rawCropX;
      final dstY = srcY - rawCropY;
      img.compositeImage(croppedPhoto, validPart, dstX: dstX, dstY: dstY);
    }
  }

  // 5. High-Fidelity 300 / 600 DPI Resampling
  final targetW = config.effectiveWidthPx;
  final targetH = config.effectiveHeightPx;

  var singlePhoto = img.copyResize(
    croppedPhoto,
    width: targetW,
    height: targetH,
    interpolation: img.Interpolation.cubic,
  );

  // 5.5. Apply Color, Brightness & Contrast Adjustments
  if (config.hasColorAdjustments) {
    singlePhoto = _applyColorAdjustments(
      singlePhoto,
      brightness: config.brightness,
      contrast: config.contrast,
      saturation: config.saturation,
      warmth: config.warmth,
    );
  }

  // 6. Studio Background Tone Adjustment
  if (!config.backgroundTone.isOriginal && config.backgroundTone.color != null) {
    final toneColor = config.backgroundTone.color!;
    final r = (toneColor.r * 255.0).round().clamp(0, 255);
    final g = (toneColor.g * 255.0).round().clamp(0, 255);
    final b = (toneColor.b * 255.0).round().clamp(0, 255);

    if (singlePhoto.hasAlpha) {
      // Clean backdrop composite for transparent cutout portraits
      final bg = img.Image(width: targetW, height: targetH);
      img.fill(bg, color: img.ColorRgb8(r, g, b));
      img.compositeImage(bg, singlePhoto);
      singlePhoto = bg;
    } else if (config.isolateBackground) {
      // Smart offline edge-aware background replacement for solid wall/studio backdrops
      singlePhoto = _isolateAndReplaceBackground(
        singlePhoto,
        targetR: r,
        targetG: g,
        targetB: b,
        tolerance: config.backgroundTolerance,
      );
    }
  }

  // 7. Process Single Digital Photo (saved if requested or in single photo mode)
  final singlePhotoExt = config.exportFormat.toLowerCase() == 'png' ? 'png' : 'jpg';
  final shouldSaveSinglePhoto = config.paperSize.isSinglePhoto || config.exportSinglePhoto;
  String? singlePhotoPath;
  Uint8List? singlePhotoBytes;
  int singlePhotoBytesLength = 0;

  if (shouldSaveSinglePhoto || config.exportPdfSheet) {
    late Uint8List encoded;
    if (singlePhotoExt == 'png') {
      encoded = Uint8List.fromList(img.encodePng(singlePhoto));
    } else {
      int quality = 98;
      encoded = Uint8List.fromList(img.encodeJpg(singlePhoto, quality: quality));

      // If user specified an online portal target KB limit, refine quality
      if (config.exportTargetKb != null && config.exportTargetKb! > 0) {
        final targetBytes = config.exportTargetKb! * 1024;
        while (encoded.lengthInBytes > targetBytes && quality > 40) {
          quality -= 5;
          encoded = Uint8List.fromList(img.encodeJpg(singlePhoto, quality: quality));
        }
      }
    }
    singlePhotoBytes = encoded;
    singlePhotoBytesLength = encoded.lengthInBytes;

    if (shouldSaveSinglePhoto) {
      singlePhotoPath = FileUtils.getSafeUniquePath(
        params.outputDirectory,
        '${params.outputBaseName}_single',
        singlePhotoExt,
      );
      await File(singlePhotoPath).writeAsBytes(encoded);
    }
  }

  // 8. If Paper Sheet Layout is selected, generate Grid Image (Default) and optional PDF
  String? printSheetImagePath;
  String? printSheetPdfPath;
  int printSheetImageBytes = 0;
  int printSheetPdfBytes = 0;
  int totalPhotoCount = 1;
  int sheetWidthPx = targetW;
  int sheetHeightPx = targetH;

  if (!config.paperSize.isSinglePhoto) {
    final grid = config.paperSize.calculateGrid(
      photoWidthMm: config.effectiveWidthMm,
      photoHeightMm: config.effectiveHeightMm,
    );
    totalPhotoCount = grid.totalPhotos;

    // Raster Grid Image (at same DPI) - Default primary export
    final paperWPx = ((grid.paperWidthMm * config.dpi) / 25.4).round();
    final paperHPx = ((grid.paperHeightMm * config.dpi) / 25.4).round();
    sheetWidthPx = paperWPx;
    sheetHeightPx = paperHPx;
    final spacingPx = ((grid.spacingMm * config.dpi) / 25.4).round();

    final sheetImage = img.Image(width: paperWPx, height: paperHPx);
    img.fill(sheetImage, color: img.ColorRgb8(255, 255, 255));

    final totalGridW = grid.cols * targetW + (grid.cols - 1) * spacingPx;
    final totalGridH = grid.rows * targetH + (grid.rows - 1) * spacingPx;
    final startX = ((paperWPx - totalGridW) / 2).round().clamp(0, paperWPx);
    final startY = ((paperHPx - totalGridH) / 2).round().clamp(0, paperHPx);

    for (int r = 0; r < grid.rows; r++) {
      for (int c = 0; c < grid.cols; c++) {
        final x = startX + c * (targetW + spacingPx);
        final y = startY + r * (targetH + spacingPx);
        img.compositeImage(sheetImage, singlePhoto, dstX: x, dstY: y);

        if (config.drawCutLines) {
          img.drawRect(
            sheetImage,
            x1: x - 1,
            y1: y - 1,
            x2: x + targetW,
            y2: y + targetH,
            color: img.ColorRgb8(210, 210, 210),
          );
        }
      }
    }

    printSheetImagePath = FileUtils.getSafeUniquePath(
      params.outputDirectory,
      '${params.outputBaseName}_print_sheet_${config.paperSize.id}',
      'jpg',
    );
    final sheetBytes = Uint8List.fromList(img.encodeJpg(sheetImage, quality: 96));
    await File(printSheetImagePath).writeAsBytes(sheetBytes);
    printSheetImageBytes = sheetBytes.lengthInBytes;

    // 9. Generate 1:1 Scale Print-Ready PDF ONLY if explicitly enabled
    if (config.exportPdfSheet && singlePhotoBytes != null) {
      try {
        final pdf = pw.Document();
        final pdfPageFormat = PdfPageFormat(
          grid.paperWidthMm * PdfPageFormat.mm,
          grid.paperHeightMm * PdfPageFormat.mm,
          marginAll: 0,
        );

        final pdfSinglePhotoImage = pw.MemoryImage(singlePhotoBytes);
        final photoWMm = config.effectiveWidthMm;
        final photoHMm = config.effectiveHeightMm;
        final totalGridWMm = grid.cols * photoWMm + (grid.cols - 1) * grid.spacingMm;
        final totalGridHMm = grid.rows * photoHMm + (grid.rows - 1) * grid.spacingMm;
        final startXMm = (grid.paperWidthMm - totalGridWMm) / 2;
        final startYMm = (grid.paperHeightMm - totalGridHMm) / 2;

        pdf.addPage(
          pw.Page(
            pageFormat: pdfPageFormat,
            build: (pw.Context context) {
              return pw.Stack(
                children: [
                  for (int r = 0; r < grid.rows; r++)
                    for (int c = 0; c < grid.cols; c++)
                      pw.Positioned(
                        left: (startXMm + c * (photoWMm + grid.spacingMm)) *
                            PdfPageFormat.mm,
                        top: (startYMm + r * (photoHMm + grid.spacingMm)) *
                            PdfPageFormat.mm,
                        child: pw.Container(
                          width: photoWMm * PdfPageFormat.mm,
                          height: photoHMm * PdfPageFormat.mm,
                          decoration: config.drawCutLines
                              ? pw.BoxDecoration(
                                  border: pw.Border.all(
                                    color: PdfColors.grey400,
                                    width: 0.5,
                                  ),
                                )
                              : null,
                          child: pw.Image(
                            pdfSinglePhotoImage,
                            fit: pw.BoxFit.fill,
                          ),
                        ),
                      ),
                ],
              );
            },
          ),
        );

        printSheetPdfPath = FileUtils.getSafeUniquePath(
          params.outputDirectory,
          '${params.outputBaseName}_print_sheet_${config.paperSize.id}',
          'pdf',
        );
        final pdfBytes = await pdf.save();
        await File(printSheetPdfPath).writeAsBytes(pdfBytes);
        printSheetPdfBytes = pdfBytes.lengthInBytes;
      } catch (e) {
        debugPrint('Error generating print-ready PDF: $e');
      }
    }
  }

  return PassportPhotoResult(
    isSuccess: true,
    singlePhotoPath: singlePhotoPath,
    printSheetImagePath: printSheetImagePath,
    printSheetPdfPath: printSheetPdfPath,
    photoCount: totalPhotoCount,
    photoWidthPx: targetW,
    photoHeightPx: targetH,
    sheetWidthPx: sheetWidthPx,
    sheetHeightPx: sheetHeightPx,
    dpi: config.dpi,
    singlePhotoBytes: singlePhotoBytesLength,
    printSheetImageBytes: printSheetImageBytes,
    printSheetPdfBytes: printSheetPdfBytes,
    duration: DateTime.now().difference(startTime),
  );
}

/// Applies brightness, contrast, saturation, and color warmth to photographic image.
img.Image _applyColorAdjustments(
  img.Image input, {
  required double brightness, // -50.0 to +50.0
  required double contrast,   // -50.0 to +50.0
  required double saturation, // -50.0 to +50.0
  required double warmth,     // -50.0 to +50.0
}) {
  final output = img.Image.from(input);
  final w = output.width;
  final h = output.height;

  final bOffset = (brightness / 50.0) * 80.0;
  final cFactor = contrast >= 0
      ? 1.0 + (contrast / 50.0) * 0.8
      : 1.0 + (contrast / 50.0) * 0.5;
  final sFactor = saturation >= 0
      ? 1.0 + (saturation / 50.0) * 1.0
      : 1.0 + (saturation / 50.0) * 1.0;
  final wShift = (warmth / 50.0) * 25.0;

  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      final p = output.getPixel(x, y);

      // Contrast & Brightness & Warmth
      var r = (p.r - 128) * cFactor + 128 + bOffset + wShift;
      var g = (p.g - 128) * cFactor + 128 + bOffset;
      var b = (p.b - 128) * cFactor + 128 + bOffset - wShift;

      // Saturation
      if (sFactor != 1.0) {
        final lum = 0.299 * r + 0.587 * g + 0.114 * b;
        r = lum + (r - lum) * sFactor;
        g = lum + (g - lum) * sFactor;
        b = lum + (b - lum) * sFactor;
      }

      final finalR = r.round().clamp(0, 255);
      final finalG = g.round().clamp(0, 255);
      final finalB = b.round().clamp(0, 255);

      output.setPixelRgb(x, y, finalR, finalG, finalB);
    }
  }

  return output;
}

/// Smart offline edge-aware background replacement using border-seeded flood fill,
/// biometric skin tone protection, and boundary anti-aliasing.
img.Image _isolateAndReplaceBackground(
  img.Image input, {
  required int targetR,
  required int targetG,
  required int targetB,
  double tolerance = 28.0,
}) {
  final w = input.width;
  final h = input.height;
  final output = img.Image.from(input);

  // 1. Sample perimeter border pixels to estimate background reference color
  int bgRSum = 0;
  int bgGSum = 0;
  int bgBSum = 0;
  int sampleCount = 0;

  // Top corners and top edge (first 10% height)
  final sampleH = math.max(2, (h * 0.10).toInt());
  final sampleW = math.max(2, (w * 0.15).toInt());

  for (int y = 0; y < sampleH; y++) {
    for (int x = 0; x < sampleW; x++) {
      // Top-left corner
      final p1 = input.getPixel(x, y);
      bgRSum += p1.r.toInt();
      bgGSum += p1.g.toInt();
      bgBSum += p1.b.toInt();

      // Top-right corner
      final p2 = input.getPixel(w - 1 - x, y);
      bgRSum += p2.r.toInt();
      bgGSum += p2.g.toInt();
      bgBSum += p2.b.toInt();
      sampleCount += 2;
    }
  }

  // Top center strip
  final centerStart = (w * 0.4).toInt();
  final centerEnd = (w * 0.6).toInt();
  for (int y = 0; y < math.max(1, (h * 0.05).toInt()); y++) {
    for (int x = centerStart; x < centerEnd; x++) {
      final p = input.getPixel(x, y);
      bgRSum += p.r.toInt();
      bgGSum += p.g.toInt();
      bgBSum += p.b.toInt();
      sampleCount++;
    }
  }

  if (sampleCount == 0) return output;

  final bgRefR = (bgRSum / sampleCount).round();
  final bgRefG = (bgGSum / sampleCount).round();
  final bgRefB = (bgBSum / sampleCount).round();

  // Helper: Biometric skin tone detection in YCbCr color space
  bool isSkin(int r, int g, int b) {
    final cb = 128 - 0.168736 * r - 0.331264 * g + 0.5 * b;
    final cr = 128 + 0.5 * r - 0.418688 * g - 0.081312 * b;
    return cb >= 77 && cb <= 130 && cr >= 133 && cr <= 175;
  }

  // Helper: Euclidean color distance
  double colorDist(int r, int g, int b, int refR, int refG, int refB) {
    final dr = r - refR;
    final dg = g - refG;
    final db = b - refB;
    return math.sqrt(dr * dr + dg * dg + db * db);
  }

  // 2. Region-growing mask: 0 = unvisited, 1 = background, 2 = foreground
  final mask = Uint8List(w * h);
  final queue = Int32List(w * h);
  int head = 0;
  int tail = 0;

  void tryPush(int x, int y) {
    if (x < 0 || x >= w || y < 0 || y >= h) return;
    final idx = y * w + x;
    if (mask[idx] != 0) return;

    final p = input.getPixel(x, y);
    final pr = p.r.toInt();
    final pg = p.g.toInt();
    final pb = p.b.toInt();

    if (isSkin(pr, pg, pb)) {
      mask[idx] = 2; // Strict foreground skin protection
      return;
    }

    final d = colorDist(pr, pg, pb, bgRefR, bgRefG, bgRefB);
    if (d <= tolerance) {
      mask[idx] = 1; // Confirmed background
      queue[tail++] = idx;
    } else {
      mask[idx] = 2; // Foreground (hair, clothes, non-matching)
    }
  }

  // Initialize perimeter seeds: entire top row, and top 40% of left and right columns
  for (int x = 0; x < w; x++) {
    tryPush(x, 0);
  }
  final sideMaxY = (h * 0.40).toInt();
  for (int y = 1; y < sideMaxY; y++) {
    tryPush(0, y);
    tryPush(w - 1, y);
  }

  // Process BFS queue
  while (head < tail) {
    final idx = queue[head++];
    final cx = idx % w;
    final cy = idx ~/ w;

    if (cx > 0) tryPush(cx - 1, cy);
    if (cx < w - 1) tryPush(cx + 1, cy);
    if (cy > 0) tryPush(cx, cy - 1);
    if (cy < h - 1) tryPush(cx, cy + 1);
  }

  // 3. Render output with edge-feathering / anti-aliasing
  const featherWidth = 10.0;
  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      final idx = y * w + x;
      if (mask[idx] == 1) {
        // Check if on boundary (adjacent to a foreground pixel)
        bool isBoundary = false;
        if (x > 0 && mask[idx - 1] == 2) isBoundary = true;
        if (!isBoundary && x < w - 1 && mask[idx + 1] == 2) isBoundary = true;
        if (!isBoundary && y > 0 && mask[idx - w] == 2) isBoundary = true;
        if (!isBoundary && y < h - 1 && mask[idx + w] == 2) isBoundary = true;

        if (isBoundary) {
          final p = input.getPixel(x, y);
          final d = colorDist(p.r.toInt(), p.g.toInt(), p.b.toInt(), bgRefR, bgRefG, bgRefB);
          final alpha = ((tolerance - d) / featherWidth).clamp(0.0, 1.0);
          final finalR = (targetR * alpha + p.r * (1.0 - alpha)).round().clamp(0, 255);
          final finalG = (targetG * alpha + p.g * (1.0 - alpha)).round().clamp(0, 255);
          final finalB = (targetB * alpha + p.b * (1.0 - alpha)).round().clamp(0, 255);
          output.setPixelRgb(x, y, finalR, finalG, finalB);
        } else {
          output.setPixelRgb(x, y, targetR, targetG, targetB);
        }
      }
    }
  }

  return output;
}
