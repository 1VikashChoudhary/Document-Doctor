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
    'Crisp Grayscale (Gov Recommended)',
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

/// Official Indian Government & Institutional Portal Ceiling Presets
class GovPortalPreset {
  final String label;
  final int targetSizeKb;
  final String tag;
  final String description;
  final IconData icon;

  const GovPortalPreset({
    required this.label,
    required this.targetSizeKb,
    required this.tag,
    required this.description,
    required this.icon,
  });

  static const List<GovPortalPreset> officialPresets = [
    GovPortalPreset(
      label: '100 KB',
      targetSizeKb: 100,
      tag: 'UPSC / SSC ID',
      description: 'Photos, signatures, identity cards, caste certificates',
      icon: Icons.badge_outlined,
    ),
    GovPortalPreset(
      label: '200 KB',
      targetSizeKb: 200,
      tag: 'UPSC / SSC Cert',
      description: '10th/12th marksheets, graduation degrees, affidavits',
      icon: Icons.school_outlined,
    ),
    GovPortalPreset(
      label: '300 KB',
      targetSizeKb: 300,
      tag: 'Passport / Visa',
      description: 'Passport Seva uploads, Visa support documentation',
      icon: Icons.flight_takeoff_outlined,
    ),
    GovPortalPreset(
      label: '500 KB',
      targetSizeKb: 500,
      tag: 'EPFO / Welfare',
      description: 'EPFO UAN portal, Jeevan Pramaan, state scholarships',
      icon: Icons.account_balance_outlined,
    ),
    GovPortalPreset(
      label: '1 MB',
      targetSizeKb: 1024,
      tag: 'Income Tax / GST',
      description: 'ITR attachments, GST registration, MCA corporate e-filing',
      icon: Icons.receipt_long_outlined,
    ),
    GovPortalPreset(
      label: '2 MB',
      targetSizeKb: 2048,
      tag: 'Courts / Banking',
      description: 'High Court e-filings, bank loan KYC, legal petitions',
      icon: Icons.gavel_outlined,
    ),
    GovPortalPreset(
      label: '5 MB',
      targetSizeKb: 5120,
      tag: 'GeM / Tenders',
      description: 'GeM portal tender submissions, government procurement',
      icon: Icons.business_outlined,
    ),
  ];
}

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
