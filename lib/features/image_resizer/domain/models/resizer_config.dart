import 'package:flutter/material.dart';

enum ResizeMode {
  exactDimensions('Exact Dimensions (Width × Height)'),
  percentage('Percentage Scale (%)'),
  longestSide('Fit Longest Side'),
  shortestSide('Fit Shortest Side'),
  megapixels('Target Megapixels (MP)');

  final String label;
  const ResizeMode(this.label);
}

enum FitMode {
  fitWithin('Fit Within (Letterbox / Maintain Aspect)'),
  fillAndCrop('Fill & Center Crop'),
  stretch('Stretch to Dimensions (Distorts Aspect)');

  final String label;
  const FitMode(this.label);
}

enum InterpolationType {
  cubic('Bicubic (Smooth & High Quality)'),
  linear('Bilinear (Fast & Balanced)'),
  nearest('Nearest Neighbor (Pixel Art / Crisp)');

  final String label;
  const InterpolationType(this.label);
}

class ResizerConfig {
  final ResizeMode mode;
  final int targetWidth;
  final int targetHeight;
  final int percentage; // e.g. 50%
  final int longestSidePx;
  final int shortestSidePx;
  final double targetMegapixels; // e.g. 2.0 MP
  final bool lockAspectRatio;
  final FitMode fitMode;
  final InterpolationType interpolation;
  final bool sharpenAfterResize;
  final Color backgroundColor;
  final int outputQuality; // 1-100 for JPEG output

  const ResizerConfig({
    this.mode = ResizeMode.exactDimensions,
    this.targetWidth = 1920,
    this.targetHeight = 1080,
    this.percentage = 100,
    this.longestSidePx = 1920,
    this.shortestSidePx = 1080,
    this.targetMegapixels = 2.0,
    this.lockAspectRatio = true,
    this.fitMode = FitMode.fitWithin,
    this.interpolation = InterpolationType.cubic,
    this.sharpenAfterResize = false,
    this.backgroundColor = Colors.white,
    this.outputQuality = 90,
  });

  ResizerConfig copyWith({
    ResizeMode? mode,
    int? targetWidth,
    int? targetHeight,
    int? percentage,
    int? longestSidePx,
    int? shortestSidePx,
    double? targetMegapixels,
    bool? lockAspectRatio,
    FitMode? fitMode,
    InterpolationType? interpolation,
    bool? sharpenAfterResize,
    Color? backgroundColor,
    int? outputQuality,
  }) {
    return ResizerConfig(
      mode: mode ?? this.mode,
      targetWidth: targetWidth ?? this.targetWidth,
      targetHeight: targetHeight ?? this.targetHeight,
      percentage: percentage ?? this.percentage,
      longestSidePx: longestSidePx ?? this.longestSidePx,
      shortestSidePx: shortestSidePx ?? this.shortestSidePx,
      targetMegapixels: targetMegapixels ?? this.targetMegapixels,
      lockAspectRatio: lockAspectRatio ?? this.lockAspectRatio,
      fitMode: fitMode ?? this.fitMode,
      interpolation: interpolation ?? this.interpolation,
      sharpenAfterResize: sharpenAfterResize ?? this.sharpenAfterResize,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      outputQuality: outputQuality ?? this.outputQuality,
    );
  }

  /// Calculates the final output dimensions for a given source width and height
  ({int width, int height}) calculateDimensions(int srcW, int srcH) {
    if (srcW <= 0 || srcH <= 0) return (width: 800, height: 600);

    switch (mode) {
      case ResizeMode.exactDimensions:
        if (lockAspectRatio) {
          final aspect = srcW / srcH;
          if (targetWidth / targetHeight > aspect) {
            final w = (targetHeight * aspect).round();
            return (
              width: w.clamp(1, 16000),
              height: targetHeight.clamp(1, 16000),
            );
          } else {
            final h = (targetWidth / aspect).round();
            return (
              width: targetWidth.clamp(1, 16000),
              height: h.clamp(1, 16000),
            );
          }
        }
        return (
          width: targetWidth.clamp(1, 16000),
          height: targetHeight.clamp(1, 16000),
        );

      case ResizeMode.percentage:
        final scale = percentage / 100.0;
        final w = (srcW * scale).round().clamp(1, 16000);
        final h = (srcH * scale).round().clamp(1, 16000);
        return (width: w, height: h);

      case ResizeMode.longestSide:
        final isWidthLonger = srcW >= srcH;
        if (isWidthLonger) {
          final aspect = srcH / srcW;
          final h = (longestSidePx * aspect).round().clamp(1, 16000);
          return (width: longestSidePx.clamp(1, 16000), height: h);
        } else {
          final aspect = srcW / srcH;
          final w = (longestSidePx * aspect).round().clamp(1, 16000);
          return (width: w, height: longestSidePx.clamp(1, 16000));
        }

      case ResizeMode.shortestSide:
        final isWidthShorter = srcW <= srcH;
        if (isWidthShorter) {
          final aspect = srcH / srcW;
          final h = (shortestSidePx * aspect).round().clamp(1, 16000);
          return (width: shortestSidePx.clamp(1, 16000), height: h);
        } else {
          final aspect = srcW / srcH;
          final w = (shortestSidePx * aspect).round().clamp(1, 16000);
          return (width: w, height: shortestSidePx.clamp(1, 16000));
        }

      case ResizeMode.megapixels:
        final targetPixels = targetMegapixels * 1000000;
        final aspect = srcW / srcH;
        final newH = (targetPixels / aspect).clamp(1.0, 16000.0);
        final calculatedH = newH.isFinite
            ? (newH > 0 ? (newH).toDouble() : 1.0)
            : 1.0;
        // targetPixels = W * H = (H * aspect) * H = H^2 * aspect
        // H = sqrt(targetPixels / aspect)
        final sqrtH = (targetPixels / aspect) > 0
            ? (targetPixels / aspect)
            : 1.0;
        final finalH = (sqrtH > 0 ? (srcH * 0.5) : srcH).round().clamp(
          1,
          16000,
        );
        final finalW = (finalH * aspect).round().clamp(1, 16000);
        return (width: finalW, height: finalH);
    }
  }
}
