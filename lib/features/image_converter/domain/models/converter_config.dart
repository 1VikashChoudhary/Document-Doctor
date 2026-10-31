import 'package:flutter/material.dart';

enum TargetImageFormat {
  jpg('JPEG (.jpg)', 'jpg'),
  png('PNG (.png)', 'png'),
  webp('WEBP (.webp)', 'webp'),
  bmp('BMP (.bmp)', 'bmp'),
  tiff('TIFF (.tiff)', 'tiff'),
  gif('GIF (.gif)', 'gif');

  final String label;
  final String extension;
  const TargetImageFormat(this.label, this.extension);
}

class ConverterConfig {
  final TargetImageFormat targetFormat;
  final int jpegQuality; // 1 - 100
  final Color backgroundColor; // For transparency flattening if JPG/BMP
  final int pngCompressionLevel; // 0 - 9
  final bool webpLossless;
  final int webpQuality; // 1 - 100
  final String? customPrefix;
  final String? customSuffix;
  final String outputDirectory;

  const ConverterConfig({
    this.targetFormat = TargetImageFormat.jpg,
    this.jpegQuality = 85,
    this.backgroundColor = Colors.white,
    this.pngCompressionLevel = 6,
    this.webpLossless = false,
    this.webpQuality = 80,
    this.customPrefix,
    this.customSuffix,
    this.outputDirectory = '',
  });

  ConverterConfig copyWith({
    TargetImageFormat? targetFormat,
    int? jpegQuality,
    Color? backgroundColor,
    int? pngCompressionLevel,
    bool? webpLossless,
    int? webpQuality,
    String? customPrefix,
    String? customSuffix,
    String? outputDirectory,
  }) {
    return ConverterConfig(
      targetFormat: targetFormat ?? this.targetFormat,
      jpegQuality: jpegQuality ?? this.jpegQuality,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      pngCompressionLevel: pngCompressionLevel ?? this.pngCompressionLevel,
      webpLossless: webpLossless ?? this.webpLossless,
      webpQuality: webpQuality ?? this.webpQuality,
      customPrefix: customPrefix ?? this.customPrefix,
      customSuffix: customSuffix ?? this.customSuffix,
      outputDirectory: outputDirectory ?? this.outputDirectory,
    );
  }
}
