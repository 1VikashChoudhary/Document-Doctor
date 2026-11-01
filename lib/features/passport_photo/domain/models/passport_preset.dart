import 'package:flutter/material.dart';

/// Pre-configured specification for international and national passport/ID photos.
class PassportPreset {
  final String id;
  final String name;
  final String country;
  final double widthMm;
  final double heightMm;
  final String description;
  final int? targetWidthPx;
  final int? targetHeightPx;
  final int? recommendedKbLimit;

  const PassportPreset({
    required this.id,
    required this.name,
    required this.country,
    required this.widthMm,
    required this.heightMm,
    required this.description,
    this.targetWidthPx,
    this.targetHeightPx,
    this.recommendedKbLimit,
  });

  /// Calculates target pixel width at the given DPI.
  int getWidthPx(int dpi) =>
      targetWidthPx ?? ((widthMm * dpi) / 25.4).round();

  /// Calculates target pixel height at the given DPI.
  int getHeightPx(int dpi) =>
      targetHeightPx ?? ((heightMm * dpi) / 25.4).round();

  /// Aspect ratio: width / height.
  double get aspectRatio => widthMm / heightMm;

  /// Human-readable dimension string in millimeters and centimeters.
  String get dimensionLabel {
    if (targetWidthPx != null && targetHeightPx != null) {
      return '$targetWidthPx × $targetHeightPx px';
    }
    return '${widthMm % 1 == 0 ? widthMm.toInt() : widthMm} × ${heightMm % 1 == 0 ? heightMm.toInt() : heightMm} mm';
  }

  /// Preloaded international & national presets.
  static const List<PassportPreset> defaultPresets = [
    PassportPreset(
      id: 'india_passport',
      name: 'India Passport / Visa',
      country: 'India',
      widthMm: 35.0,
      heightMm: 45.0,
      description: 'Official Indian Passport, Visa, OCI & Police Clearance',
    ),
    PassportPreset(
      id: 'upsc_ssc_photo',
      name: 'SSC / UPSC Online Photo (200×230 px)',
      country: 'India',
      widthMm: 35.0,
      heightMm: 45.0,
      targetWidthPx: 200,
      targetHeightPx: 230,
      recommendedKbLimit: 50,
      description: 'Strict 200×230 px biometric photo for UPSC, SSC, IBPS (20-50 KB)',
    ),
    PassportPreset(
      id: 'ssc_upsc_signature',
      name: 'SSC / UPSC Online Signature (140×60 px)',
      country: 'India',
      widthMm: 35.0,
      heightMm: 15.0,
      targetWidthPx: 140,
      targetHeightPx: 60,
      recommendedKbLimit: 20,
      description: 'Official 140×60 px signature upload for Indian competitive exams (10-20 KB)',
    ),
    PassportPreset(
      id: 'neet_postcard',
      name: 'NEET / NTA Postcard Photo (4×6 in)',
      country: 'India',
      widthMm: 101.6,
      heightMm: 152.4,
      recommendedKbLimit: 200,
      description: 'NTA NEET mandatory 4×6 inch postcard photo for exam hall & admit card',
    ),
    PassportPreset(
      id: 'india_pan_upsc',
      name: 'India PAN Card (25×35 mm)',
      country: 'India',
      widthMm: 25.0,
      heightMm: 35.0,
      description: 'Indian Government PAN card physical specification',
    ),
    PassportPreset(
      id: 'us_visa_passport',
      name: 'US Visa / Passport (2×2 in)',
      country: 'United States',
      widthMm: 50.8,
      heightMm: 50.8,
      description: 'US Passport, DS-160/260 Visa & Green Card DV Lottery',
    ),
    PassportPreset(
      id: 'us_greencard_dv',
      name: 'US Green Card / DV Lottery (600×600 px)',
      country: 'United States',
      widthMm: 50.8,
      heightMm: 50.8,
      targetWidthPx: 600,
      targetHeightPx: 600,
      recommendedKbLimit: 240,
      description: 'Department of State Diversity Visa lottery & Green Card portal (≤ 240 KB)',
    ),
    PassportPreset(
      id: 'schengen_visa',
      name: 'Schengen Visa (Europe)',
      country: 'European Union',
      widthMm: 35.0,
      heightMm: 45.0,
      description: 'European Schengen Visa (70-80% biometric face coverage)',
    ),
    PassportPreset(
      id: 'uk_passport',
      name: 'UK Passport & Driving License',
      country: 'United Kingdom',
      widthMm: 35.0,
      heightMm: 45.0,
      description: 'HM Passport Office & DVLA driving license format',
    ),
    PassportPreset(
      id: 'canada_passport',
      name: 'Canada Passport',
      country: 'Canada',
      widthMm: 50.0,
      heightMm: 70.0,
      description: 'Canadian Citizenship & Passport specifications',
    ),
    PassportPreset(
      id: 'australia_passport',
      name: 'Australia Passport',
      country: 'Australia',
      widthMm: 35.0,
      heightMm: 45.0,
      description: 'Australian Passport & Maritime Security Identity Card',
    ),
    PassportPreset(
      id: 'china_singapore',
      name: 'China / Singapore Visa',
      country: 'Asia',
      widthMm: 33.0,
      heightMm: 48.0,
      description: 'Chinese Visa & Singapore Immigration requirements',
    ),
    PassportPreset(
      id: 'japan_passport',
      name: 'Japan Passport / ID',
      country: 'Japan',
      widthMm: 35.0,
      heightMm: 45.0,
      description: 'Japanese Passport & My Number National ID card',
    ),
    PassportPreset(
      id: 'standard_id_3x4',
      name: 'Standard ID Card (3×4 cm)',
      country: 'International',
      widthMm: 30.0,
      heightMm: 40.0,
      description: 'Standard student, corporate & driving identification cards',
    ),
  ];

  static const PassportPreset customPreset = PassportPreset(
    id: 'custom',
    name: 'Custom Dimensions',
    country: 'Custom',
    widthMm: 35.0,
    heightMm: 45.0,
    description: 'User-specified exact physical width and height',
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PassportPreset && other.id == id);

  @override
  int get hashCode => id.hashCode;
}

/// Paper specifications for printing sheets.
class PaperSizePreset {
  final String id;
  final String name;
  final double widthMm;
  final double heightMm;
  final bool isSinglePhoto;
  final String description;

  const PaperSizePreset({
    required this.id,
    required this.name,
    required this.widthMm,
    required this.heightMm,
    this.isSinglePhoto = false,
    required this.description,
  });

  /// Standard paper presets.
  static const List<PaperSizePreset> defaultPaperSizes = [
    PaperSizePreset(
      id: 'single_photo',
      name: 'Single Digital Photo',
      widthMm: 0,
      heightMm: 0,
      isSinglePhoto: true,
      description: 'Individual photo saved to device storage (for online portal uploads)',
    ),
    PaperSizePreset(
      id: 'photo_4r',
      name: '4 × 6 inch (4R Photo Paper)',
      widthMm: 101.6,
      heightMm: 152.4,
      description: 'Standard 4R glossy photo paper (Prints 6-8 photos)',
    ),
    PaperSizePreset(
      id: 'photo_5r',
      name: '5 × 7 inch (5R Photo Paper)',
      widthMm: 127.0,
      heightMm: 177.8,
      description: 'Standard 5R photo paper (Prints 12-15 photos)',
    ),
    PaperSizePreset(
      id: 'photo_3r',
      name: '3.5 × 5 inch (3R Photo Paper)',
      widthMm: 88.9,
      heightMm: 127.0,
      description: 'Compact 3R photo paper (Prints 4-6 photos)',
    ),
    PaperSizePreset(
      id: 'sheet_a4',
      name: 'A4 Document Sheet',
      widthMm: 210.0,
      heightMm: 297.0,
      description: 'Standard A4 paper for home/office laser printers (Up to 36 photos)',
    ),
    PaperSizePreset(
      id: 'sheet_a5',
      name: 'A5 Document Sheet',
      widthMm: 148.0,
      heightMm: 210.0,
      description: 'Half A4 paper size (Prints 12-16 photos)',
    ),
  ];

  /// Calculates the optimal grid arrangement for a given passport photo dimension.
  GridCalculationResult calculateGrid({
    required double photoWidthMm,
    required double photoHeightMm,
    double marginMm = 6.0,
    double spacingMm = 2.5,
  }) {
    if (isSinglePhoto) {
      return GridCalculationResult(
        cols: 1,
        rows: 1,
        totalPhotos: 1,
        isLandscape: false,
        paperWidthMm: photoWidthMm,
        paperHeightMm: photoHeightMm,
        marginMm: 0,
        spacingMm: 0,
      );
    }

    // Try Orientation 1: Portrait paper (widthMm x heightMm)
    final pAvailW = widthMm - (2 * marginMm);
    final pAvailH = heightMm - (2 * marginMm);
    final pCols = ((pAvailW + spacingMm) / (photoWidthMm + spacingMm)).floor().clamp(1, 100);
    final pRows = ((pAvailH + spacingMm) / (photoHeightMm + spacingMm)).floor().clamp(1, 100);
    final pCount = pCols * pRows;

    // Try Orientation 2: Landscape paper (heightMm x widthMm)
    final lAvailW = heightMm - (2 * marginMm);
    final lAvailH = widthMm - (2 * marginMm);
    final lCols = ((lAvailW + spacingMm) / (photoWidthMm + spacingMm)).floor().clamp(1, 100);
    final lRows = ((lAvailH + spacingMm) / (photoHeightMm + spacingMm)).floor().clamp(1, 100);
    final lCount = lCols * lRows;

    if (lCount > pCount) {
      return GridCalculationResult(
        cols: lCols,
        rows: lRows,
        totalPhotos: lCount,
        isLandscape: true,
        paperWidthMm: heightMm,
        paperHeightMm: widthMm,
        marginMm: marginMm,
        spacingMm: spacingMm,
      );
    } else {
      return GridCalculationResult(
        cols: pCols,
        rows: pRows,
        totalPhotos: pCount,
        isLandscape: false,
        paperWidthMm: widthMm,
        paperHeightMm: heightMm,
        marginMm: marginMm,
        spacingMm: spacingMm,
      );
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PaperSizePreset && other.id == id);

  @override
  int get hashCode => id.hashCode;
}

/// Result of a paper grid layout calculation.
class GridCalculationResult {
  final int cols;
  final int rows;
  final int totalPhotos;
  final bool isLandscape;
  final double paperWidthMm;
  final double paperHeightMm;
  final double marginMm;
  final double spacingMm;

  const GridCalculationResult({
    required this.cols,
    required this.rows,
    required this.totalPhotos,
    required this.isLandscape,
    required this.paperWidthMm,
    required this.paperHeightMm,
    required this.marginMm,
    required this.spacingMm,
  });
}

/// Studio background color tones.
class StudioBackgroundTone {
  final String id;
  final String name;
  final Color? color;
  final bool isOriginal;

  const StudioBackgroundTone({
    required this.id,
    required this.name,
    this.color,
    this.isOriginal = false,
  });

  static const List<StudioBackgroundTone> defaultTones = [
    StudioBackgroundTone(
      id: 'original',
      name: 'Original',
      isOriginal: true,
    ),
    StudioBackgroundTone(
      id: 'white',
      name: 'Studio White',
      color: Color(0xFFFFFFFF),
    ),
    StudioBackgroundTone(
      id: 'off_white',
      name: 'Off-White',
      color: Color(0xFFF7F7F7),
    ),
    StudioBackgroundTone(
      id: 'light_blue',
      name: 'Light Blue',
      color: Color(0xFFE1F0FA),
    ),
    StudioBackgroundTone(
      id: 'light_grey',
      name: 'Light Grey',
      color: Color(0xFFE5E5E5),
    ),
    StudioBackgroundTone(
      id: 'warm_ivory',
      name: 'Warm Ivory',
      color: Color(0xFFFFF9E6),
    ),
  ];
}

/// Complete configuration for a passport photo processing run.
class PassportConfig {
  final PassportPreset preset;
  final double customWidthMm;
  final double customHeightMm;
  final int dpi; // 300 or 600
  final PaperSizePreset paperSize;
  final StudioBackgroundTone backgroundTone;
  final bool drawCutLines;
  final int rotationAngle; // 0, 90, 180, 270
  final double tiltDegrees; // -15.0 to +15.0
  final String exportFormat; // 'jpg' or 'png'
  final int? exportTargetKb; // optional target KB for online portals
  final Rect cropRect; // Normalized (0.0 to 1.0) relative to rotated image bounds
  final double brightness; // -50.0 to +50.0, default 0.0
  final double contrast; // -50.0 to +50.0, default 0.0
  final double saturation; // -50.0 to +50.0, default 0.0
  final double warmth; // -50.0 to +50.0, default 0.0
  final bool exportSinglePhoto; // Optional export of single cropped photo when grid sheet is selected
  final bool exportPdfSheet; // Optional export of 1:1 scale PDF print document
  final bool isolateBackground; // Smart flood-fill edge isolation on solid wall backgrounds
  final double backgroundTolerance; // Color Euclidean tolerance (15.0 - 50.0, default 28.0)

  const PassportConfig({
    required this.preset,
    this.customWidthMm = 35.0,
    this.customHeightMm = 45.0,
    this.dpi = 300,
    required this.paperSize,
    required this.backgroundTone,
    this.drawCutLines = true,
    this.rotationAngle = 0,
    this.tiltDegrees = 0.0,
    this.exportFormat = 'jpg',
    this.exportTargetKb,
    this.cropRect = const Rect.fromLTWH(0.1, 0.05, 0.8, 0.9),
    this.brightness = 0.0,
    this.contrast = 0.0,
    this.saturation = 0.0,
    this.warmth = 0.0,
    this.exportSinglePhoto = false,
    this.exportPdfSheet = false,
    this.isolateBackground = true,
    this.backgroundTolerance = 28.0,
  });

  bool get hasColorAdjustments =>
      brightness != 0.0 || contrast != 0.0 || saturation != 0.0 || warmth != 0.0;

  double get effectiveWidthMm =>
      preset.id == 'custom' ? customWidthMm : preset.widthMm;

  double get effectiveHeightMm =>
      preset.id == 'custom' ? customHeightMm : preset.heightMm;

  int get effectiveWidthPx =>
      preset.id == 'custom'
          ? ((customWidthMm * dpi) / 25.4).round()
          : preset.getWidthPx(dpi);

  int get effectiveHeightPx =>
      preset.id == 'custom'
          ? ((customHeightMm * dpi) / 25.4).round()
          : preset.getHeightPx(dpi);

  double get effectiveAspectRatio => effectiveWidthMm / effectiveHeightMm;

  PassportConfig copyWith({
    PassportPreset? preset,
    double? customWidthMm,
    double? customHeightMm,
    int? dpi,
    PaperSizePreset? paperSize,
    StudioBackgroundTone? backgroundTone,
    bool? drawCutLines,
    int? rotationAngle,
    double? tiltDegrees,
    String? exportFormat,
    int? exportTargetKb,
    Rect? cropRect,
    double? brightness,
    double? contrast,
    double? saturation,
    double? warmth,
    bool? exportSinglePhoto,
    bool? exportPdfSheet,
    bool? isolateBackground,
    double? backgroundTolerance,
  }) {
    return PassportConfig(
      preset: preset ?? this.preset,
      customWidthMm: customWidthMm ?? this.customWidthMm,
      customHeightMm: customHeightMm ?? this.customHeightMm,
      dpi: dpi ?? this.dpi,
      paperSize: paperSize ?? this.paperSize,
      backgroundTone: backgroundTone ?? this.backgroundTone,
      drawCutLines: drawCutLines ?? this.drawCutLines,
      rotationAngle: rotationAngle ?? this.rotationAngle,
      tiltDegrees: tiltDegrees ?? this.tiltDegrees,
      exportFormat: exportFormat ?? this.exportFormat,
      exportTargetKb: exportTargetKb ?? this.exportTargetKb,
      cropRect: cropRect ?? this.cropRect,
      brightness: brightness ?? this.brightness,
      contrast: contrast ?? this.contrast,
      saturation: saturation ?? this.saturation,
      warmth: warmth ?? this.warmth,
      exportSinglePhoto: exportSinglePhoto ?? this.exportSinglePhoto,
      exportPdfSheet: exportPdfSheet ?? this.exportPdfSheet,
      isolateBackground: isolateBackground ?? this.isolateBackground,
      backgroundTolerance: backgroundTolerance ?? this.backgroundTolerance,
    );
  }
}
