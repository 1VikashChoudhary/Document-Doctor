import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import '../models/document_quad_corners.dart';
import 'document_scanner_service.dart';

/// Parameters for stitching a 2-sided ID card (Front & Back) onto a single A4 page.
class IdCardStitchParams {
  final String frontImagePath;
  final String backImagePath;
  final DocumentQuadCorners? frontCorners;
  final DocumentQuadCorners? backCorners;
  final int frontRotationDegrees;
  final int backRotationDegrees;
  final DocumentScanFilter? frontFilter;
  final DocumentScanFilter? backFilter;
  final DocumentScanFilter filter;
  final String outputPath;
  final bool addFoldGuide;

  const IdCardStitchParams({
    required this.frontImagePath,
    required this.backImagePath,
    this.frontCorners,
    this.backCorners,
    this.frontRotationDegrees = 0,
    this.backRotationDegrees = 0,
    this.frontFilter,
    this.backFilter,
    this.filter = DocumentScanFilter.colorPro,
    required this.outputPath,
    this.addFoldGuide = true,
  });
}

/// Commercial-grade 2-Sided ID Card Stitcher.
/// Assembles Front & Back captures of an ID card onto a pristine 300-DPI A4 sheet
/// matching ISO/IEC 7810 ID-1 (CR80) standard photocopy and KYC submission specifications.
class IdCardStitcherService {
  /// Standard 300-DPI A4 sheet pixel dimensions (210 × 297 mm)
  static const int a4Width = 2480;
  static const int a4Height = 3508;

  /// Target printed ID card width on A4 (55% width, ~4.6 inches / 117 mm)
  static const int targetCardWidth = 1380;

  /// CR80 aspect ratio (85.60 mm / 53.98 mm = 1.5858)
  static const double cr80AspectRatio = 1.5858;

  /// Stitches Front and Back ID card images into a single print-ready 300-DPI A4 image file.
  static Future<String> stitchIdCardsToA4(IdCardStitchParams params) async {
    return await compute(_runIdCardStitchIsolate, params);
  }

  /// Generates a fast in-memory JPEG preview of the stitched A4 composite sheet.
  static Future<Uint8List> generateA4PreviewBytes(
    IdCardStitchParams params, {
    int maxDimension = 1200,
  }) async {
    return await compute(_runIdCardPreviewIsolate, _PreviewTask(params, maxDimension));
  }
}

class _PreviewTask {
  final IdCardStitchParams params;
  final int maxDimension;
  const _PreviewTask(this.params, this.maxDimension);
}

Future<Uint8List> _runIdCardPreviewIsolate(_PreviewTask task) async {
  final composite = await _renderStitchedA4Canvas(task.params);
  final scale = task.maxDimension / math.max(composite.width, composite.height);
  final previewImg = img.copyResize(
    composite,
    width: (composite.width * scale).round(),
    height: (composite.height * scale).round(),
    interpolation: img.Interpolation.linear,
  );
  return Uint8List.fromList(img.encodeJpg(previewImg, quality: 85));
}

Future<String> _runIdCardStitchIsolate(IdCardStitchParams params) async {
  final a4 = await _renderStitchedA4Canvas(params);

  // Encode to high-grade 300-DPI JPEG and save
  final jpgBytes = img.encodeJpg(a4, quality: 94);
  final outFile = File(params.outputPath);
  if (!outFile.parent.existsSync()) {
    outFile.parent.createSync(recursive: true);
  }
  await outFile.writeAsBytes(jpgBytes);

  return params.outputPath;
}

Future<img.Image> _renderStitchedA4Canvas(IdCardStitchParams params) async {
  // 1. Load and prepare Front Card
  final frontBytes = await File(params.frontImagePath).readAsBytes();
  img.Image? frontRaw = img.decodeImage(frontBytes);
  if (frontRaw == null) {
    throw Exception('Failed to decode Front ID card image');
  }
  frontRaw = img.bakeOrientation(frontRaw);

  img.Image frontDeskewed;
  if (params.frontCorners != null && params.frontCorners!.isConvex) {
    frontDeskewed = DocumentScannerService.warpQuadPerspective(
      frontRaw,
      params.frontCorners!.topLeft,
      params.frontCorners!.topRight,
      params.frontCorners!.bottomRight,
      params.frontCorners!.bottomLeft,
    );
  } else {
    frontDeskewed = frontRaw;
  }
  if (params.frontRotationDegrees != 0) {
    frontDeskewed = img.copyRotate(frontDeskewed, angle: params.frontRotationDegrees);
  }
  final frontEnhanced = DocumentScannerService.applyDocumentFilter(
    frontDeskewed,
    params.frontFilter ?? params.filter,
  );

  // 2. Load and prepare Back Card
  final backBytes = await File(params.backImagePath).readAsBytes();
  img.Image? backRaw = img.decodeImage(backBytes);
  if (backRaw == null) {
    throw Exception('Failed to decode Back ID card image');
  }
  backRaw = img.bakeOrientation(backRaw);

  img.Image backDeskewed;
  if (params.backCorners != null && params.backCorners!.isConvex) {
    backDeskewed = DocumentScannerService.warpQuadPerspective(
      backRaw,
      params.backCorners!.topLeft,
      params.backCorners!.topRight,
      params.backCorners!.bottomRight,
      params.backCorners!.bottomLeft,
    );
  } else {
    backDeskewed = backRaw;
  }
  if (params.backRotationDegrees != 0) {
    backDeskewed = img.copyRotate(backDeskewed, angle: params.backRotationDegrees);
  }
  final backEnhanced = DocumentScannerService.applyDocumentFilter(
    backDeskewed,
    params.backFilter ?? params.filter,
  );

  // 3. Resize each card to standard ID proportions
  int frontW = IdCardStitcherService.targetCardWidth;
  final frontAspect = frontEnhanced.width / math.max(1, frontEnhanced.height);
  int frontH = (frontW / (frontAspect > 0.5 ? frontAspect : IdCardStitcherService.cr80AspectRatio))
      .round()
      .clamp(600, 1050);

  final frontResized = img.copyResize(
    frontEnhanced,
    width: frontW,
    height: frontH,
    interpolation: img.Interpolation.cubic,
  );

  int backW = IdCardStitcherService.targetCardWidth;
  final backAspect = backEnhanced.width / math.max(1, backEnhanced.height);
  int backH = (backW / (backAspect > 0.5 ? backAspect : IdCardStitcherService.cr80AspectRatio))
      .round()
      .clamp(600, 1050);

  final backResized = img.copyResize(
    backEnhanced,
    width: backW,
    height: backH,
    interpolation: img.Interpolation.cubic,
  );

  // 4. Create pristine 300-DPI A4 pure white canvas
  final a4 = img.Image(
    width: IdCardStitcherService.a4Width,
    height: IdCardStitcherService.a4Height,
    numChannels: 3,
  );
  img.fill(a4, color: img.ColorRgb8(255, 255, 255));

  // 5. Layout calculations for balanced vertical and horizontal centering
  final totalCardsHeight = frontH + backH;
  const gapBetweenCards = 360;
  final topMargin = ((IdCardStitcherService.a4Height - totalCardsHeight - gapBetweenCards) / 2)
      .round()
      .clamp(400, 1200);

  final frontY = topMargin;
  final backY = frontY + frontH + gapBetweenCards;
  final frontX = ((IdCardStitcherService.a4Width - frontW) / 2).round();
  final backX = ((IdCardStitcherService.a4Width - backW) / 2).round();

  // 6. Draw clean hairline boundaries for cards (prevents white IDs bleeding into white paper)
  final borderOutlineColor = img.ColorRgb8(203, 213, 225); // Slate 300 hairline

  // Composite Front Card
  img.compositeImage(a4, frontResized, dstX: frontX, dstY: frontY);
  _drawCardBorder(a4, frontX, frontY, frontW, frontH, borderOutlineColor);

  // Composite Back Card
  img.compositeImage(a4, backResized, dstX: backX, dstY: backY);
  _drawCardBorder(a4, backX, backY, backW, backH, borderOutlineColor);

  // 7. Center fold guideline (standard photocopy alignment mark)
  if (params.addFoldGuide) {
    final centerY = (frontY + frontH + backY) ~/ 2;
    _drawDashedGuide(
      a4,
      startX: 380,
      endX: IdCardStitcherService.a4Width - 380,
      y: centerY,
      color: img.ColorRgb8(226, 232, 240), // Slate 200
    );
  }

  return a4;
}

/// Draws an anti-aliased 2px hairline border around an ID card.
void _drawCardBorder(
  img.Image canvas,
  int x,
  int y,
  int w,
  int h,
  img.Color color,
) {
  const thickness = 2;
  for (int t = 0; t < thickness; t++) {
    img.drawRect(
      canvas,
      x1: x - t,
      y1: y - t,
      x2: x + w + t,
      y2: y + h + t,
      color: color,
    );
  }
}

/// Draws a subtle dashed horizontal dividing guideline between Front and Back.
void _drawDashedGuide(
  img.Image canvas, {
  required int startX,
  required int endX,
  required int y,
  required img.Color color,
}) {
  const dashLen = 24;
  const gapLen = 16;
  int curX = startX;
  while (curX < endX) {
    final nextX = math.min(curX + dashLen, endX);
    img.drawLine(
      canvas,
      x1: curX,
      y1: y,
      x2: nextX,
      y2: y,
      color: color,
      thickness: 1.5,
    );
    curX = nextX + gapLen;
  }
}
