class PdfOptimizationResult {
  final int originalSizeBytes;
  final int finalSizeBytes;
  final int? targetSizeBytes;
  final String qualityLevelUsed;
  final Duration duration;
  final bool targetAchieved;
  final bool isSuccess;
  final String message;
  final String outputPath;
  final int iterationsCount;

  const PdfOptimizationResult({
    required this.originalSizeBytes,
    required this.finalSizeBytes,
    this.targetSizeBytes,
    required this.qualityLevelUsed,
    required this.duration,
    required this.targetAchieved,
    required this.isSuccess,
    required this.message,
    required this.outputPath,
    this.iterationsCount = 1,
  });

  double get reductionPercentage {
    if (originalSizeBytes <= 0 || finalSizeBytes <= 0) return 0.0;
    final diff = originalSizeBytes - finalSizeBytes;
    return (diff / originalSizeBytes) * 100.0;
  }

  double get compressionRatio {
    if (finalSizeBytes <= 0) return 1.0;
    return originalSizeBytes / finalSizeBytes;
  }
}
