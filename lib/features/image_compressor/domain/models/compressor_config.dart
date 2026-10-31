enum CompressMode {
  qualityBased('Quality Level'),
  targetFileSize('Target File Size (KB/MB)');

  final String label;
  const CompressMode(this.label);
}

class CompressorConfig {
  final CompressMode mode;
  final int quality; // 1 - 100
  final int targetSizeKb; // e.g. 200 KB
  final double maxResolutionScale; // 0.2 to 1.0
  final bool stripMetadata;
  final bool convertToJpeg; // Convert to JPG for maximum compression ratio

  const CompressorConfig({
    this.mode = CompressMode.qualityBased,
    this.quality = 75,
    this.targetSizeKb = 300,
    this.maxResolutionScale = 1.0,
    this.stripMetadata = true,
    this.convertToJpeg = true,
  });

  CompressorConfig copyWith({
    CompressMode? mode,
    int? quality,
    int? targetSizeKb,
    double? maxResolutionScale,
    bool? stripMetadata,
    bool? convertToJpeg,
  }) {
    return CompressorConfig(
      mode: mode ?? this.mode,
      quality: quality ?? this.quality,
      targetSizeKb: targetSizeKb ?? this.targetSizeKb,
      maxResolutionScale: maxResolutionScale ?? this.maxResolutionScale,
      stripMetadata: stripMetadata ?? this.stripMetadata,
      convertToJpeg: convertToJpeg ?? this.convertToJpeg,
    );
  }
}
