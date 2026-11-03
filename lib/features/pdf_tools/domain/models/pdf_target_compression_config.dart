import 'package:flutter/material.dart';

/// Color preservation modes for target-size PDF optimization
enum PdfColorStrategy {
  smartAuto(
    'Smart Auto (Recommended)',
    'Preserves color if within size budget; auto-switches to grayscale for heavy scans',
    Icons.auto_awesome_rounded,
  ),
  preserveColor(
    'Preserve Original Color',
    'Maintains full RGB color gamut across all document pages',
    Icons.palette_outlined,
  ),
  forceGrayscale(
    'Crisp Grayscale (Recommended)',
    'Converts to 8-bit grayscale for maximum ink sharpness and 60% smaller size',
    Icons.filter_b_and_w_rounded,
  ),
  monochromeClean(
    'Pure B&W Clean (Stamps & Text)',
    'High-contrast thresholding ideal for typed letters, certificates, and seals',
    Icons.document_scanner_outlined,
  );

  final String label;
  final String description;
  final IconData icon;

  const PdfColorStrategy(this.label, this.description, this.icon);
}

/// Standard Target Size Ceilings (100 KB, 200 KB, 300 KB, 500 KB, 1 MB, 2 MB, 5 MB)
class PdfTargetPreset {
  final String label;
  final int targetSizeKb;

  const PdfTargetPreset({
    required this.label,
    required this.targetSizeKb,
  });

  static const List<PdfTargetPreset> standardPresets = [
    PdfTargetPreset(label: '100 KB', targetSizeKb: 100),
    PdfTargetPreset(label: '200 KB', targetSizeKb: 200),
    PdfTargetPreset(label: '300 KB', targetSizeKb: 300),
    PdfTargetPreset(label: '500 KB', targetSizeKb: 500),
    PdfTargetPreset(label: '1 MB', targetSizeKb: 1024),
    PdfTargetPreset(label: '2 MB', targetSizeKb: 2048),
    PdfTargetPreset(label: '5 MB', targetSizeKb: 5120),
  ];

  // Backward compatibility alias
  static List<PdfTargetPreset> get officialPresets => standardPresets;
}

// Backward compatibility alias
typedef GovPortalPreset = PdfTargetPreset;

/// Input parameters for PDF Target-Size Compression
class PdfTargetCompressParams {
  final String inputPath;
  final String outputPath;
  final int targetSizeKb;
  final PdfColorStrategy colorStrategy;

  const PdfTargetCompressParams({
    required this.inputPath,
    required this.outputPath,
    required this.targetSizeKb,
    this.colorStrategy = PdfColorStrategy.smartAuto,
  });

  int get targetSizeBytes => targetSizeKb * 1024;
}

/// Execution telemetry and output results
class PdfTargetCompressResult {
  final bool isSuccess;
  final String? errorMessage;
  final String outputPath;
  final int originalSizeBytes;
  final int finalSizeBytes;
  final int targetSizeBytes;
  final int totalPages;
  final bool wasLossless;
  final bool targetAchieved;
  final String strategyUsed;
  final Duration duration;
  final int iterationsCount;

  const PdfTargetCompressResult({
    required this.isSuccess,
    this.errorMessage,
    required this.outputPath,
    required this.originalSizeBytes,
    required this.finalSizeBytes,
    required this.targetSizeBytes,
    required this.totalPages,
    required this.wasLossless,
    required this.targetAchieved,
    required this.strategyUsed,
    required this.duration,
    required this.iterationsCount,
  });

  double get reductionPercentage {
    if (originalSizeBytes <= 0) return 0.0;
    final diff = originalSizeBytes - finalSizeBytes;
    return (diff / originalSizeBytes) * 100.0;
  }
}
