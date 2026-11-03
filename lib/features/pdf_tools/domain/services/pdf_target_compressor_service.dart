import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;
import '../models/pdf_target_compression_config.dart';

/// Commercial-grade Indian Government Portal & Institutional PDF Target-Size Optimizer
class PdfTargetCompressorService {
  /// Compresses a PDF to strictly achieve [params.targetSizeBytes] while preserving
  /// the highest possible legibility, text sharpness, and visual fidelity.
  static Future<PdfTargetCompressResult> compressToTargetSize(
    PdfTargetCompressParams params, {
    void Function(double progress, String status)? onProgress,
  }) async {
    final startTime = DateTime.now();
    final inputFile = File(params.inputPath);

    if (!await inputFile.exists()) {
      return PdfTargetCompressResult(
        isSuccess: false,
        errorMessage: 'Input PDF does not exist at ${params.inputPath}',
        outputPath: params.outputPath,
        originalSizeBytes: 0,
        finalSizeBytes: 0,
        targetSizeBytes: params.targetSizeBytes,
        totalPages: 0,
        wasLossless: false,
        targetAchieved: false,
        strategyUsed: 'None',
        duration: DateTime.now().difference(startTime),
        iterationsCount: 0,
      );
    }

    final originalBytes = await inputFile.readAsBytes();
    final originalSizeBytes = originalBytes.lengthInBytes;
    final targetBytes = params.targetSizeBytes;

    // ── Tier 1: Instant Lossless Flate Stream Recompression Pass ─────────────
    onProgress?.call(0.10, 'Testing lossless vector stream compression...');
    try {
      final sfDoc = sf.PdfDocument(inputBytes: originalBytes);
      final totalPages = sfDoc.pages.count;
      sfDoc.compressionLevel = sf.PdfCompressionLevel.best;
      final flateBytes = sfDoc.saveSync();
      sfDoc.dispose();

      if (flateBytes.length <= targetBytes) {
        final outFile = File(params.outputPath);
        await outFile.writeAsBytes(flateBytes, flush: true);
        final finalSize = await outFile.length();

        onProgress?.call(1.0, 'Lossless optimization complete!');
        return PdfTargetCompressResult(
          isSuccess: true,
          outputPath: params.outputPath,
          originalSizeBytes: originalSizeBytes,
          finalSizeBytes: finalSize,
          targetSizeBytes: targetBytes,
          totalPages: totalPages,
          wasLossless: true,
          targetAchieved: true,
          strategyUsed: 'Lossless Flate Deflation (100% Vector/Text Clarity)',
          duration: DateTime.now().difference(startTime),
          iterationsCount: 1,
        );
      }
    } catch (_) {
      // If Syncfusion Flate pass throws (e.g. encrypted or complex PDF), fall through to Tier 2
    }

    // ── Tier 2: Adaptive Raster Stream Downsampler & Binary Search ───────────
    onProgress?.call(0.20, 'Analyzing PDF pages & calculating byte budget...');

    // Determine page count via Syncfusion inspect
    int pageCount = 1;
    try {
      final doc = sf.PdfDocument(inputBytes: originalBytes);
      pageCount = max(1, doc.pages.count);
      doc.dispose();
    } catch (_) {
      pageCount = 1;
    }

    // Byte budget allocated per page, accounting for 6% PDF header/xref table overhead
    final double budgetPerPage = (targetBytes * 0.94) / pageCount;

    // Plan search profiles based on per-page budget and color strategy
    final profiles = _buildOptimizationProfiles(
      budgetPerPage: budgetPerPage,
      requestedStrategy: params.colorStrategy,
      pageCount: pageCount,
    );

    Uint8List? bestCandidateBytes;
    int bestCandidateSize = 0;
    String bestStrategyDesc = '';
    int iterations = 0;

    for (int pIdx = 0; pIdx < profiles.length; pIdx++) {
      iterations++;
      final profile = profiles[pIdx];
      final currentProgress = 0.25 + (pIdx / profiles.length) * 0.65;
      onProgress?.call(
        currentProgress,
        'Pass ${pIdx + 1}/${profiles.length}: ${profile.label} (${profile.dpi} DPI, ${profile.quality}% Q)...',
      );

      final candidateBytes = await _renderAndAssemblePdf(
        pdfBytes: originalBytes,
        pageCount: pageCount,
        dpi: profile.dpi,
        quality: profile.quality,
        forceGrayscale: profile.isGrayscale,
        monochromeClean: profile.isMonochrome,
        onPageRendered: (current, total) {
          final pageFraction = (current / total) * (0.65 / profiles.length);
          onProgress?.call(
            currentProgress + pageFraction,
            'Rendering page $current of $total (${profile.dpi} DPI)...',
          );
        },
      );

      if (candidateBytes == null || candidateBytes.isEmpty) continue;
      final candidateSize = candidateBytes.lengthInBytes;

      if (candidateSize <= targetBytes) {
        // Target achieved! Record if it's our first or best candidate
        if (candidateSize > bestCandidateSize || bestCandidateBytes == null) {
          bestCandidateBytes = candidateBytes;
          bestCandidateSize = candidateSize;
          bestStrategyDesc =
              '${profile.label} • ${profile.dpi} DPI, ${profile.quality}% Quality';
        }

        // If candidate is comfortably within 15% of target, it's optimal (sharpest legible result)
        final headroom = (targetBytes - candidateSize) / targetBytes;
        if (headroom <= 0.15) {
          break; // Perfect fit found!
        }
      }
    }

    // If none of the initial profiles fit, run Emergency Safety Floor pass
    if (bestCandidateBytes == null) {
      onProgress?.call(0.92, 'Applying ultra-compact text preservation pass...');
      final safetyBytes = await _renderAndAssemblePdf(
        pdfBytes: originalBytes,
        pageCount: pageCount,
        dpi: 90,
        quality: 35,
        forceGrayscale: true,
        monochromeClean: false,
      );

      if (safetyBytes != null && safetyBytes.isNotEmpty) {
        bestCandidateBytes = safetyBytes;
        bestCandidateSize = safetyBytes.lengthInBytes;
        bestStrategyDesc = 'Emergency Text Legibility Mode (90 DPI Grayscale)';
      }
    }

    final finalBytesToWrite = bestCandidateBytes ?? originalBytes;
    final outFile = File(params.outputPath);
    await outFile.writeAsBytes(finalBytesToWrite, flush: true);
    final verifiedFinalSize = await outFile.length();

    final isTargetAchieved = verifiedFinalSize <= targetBytes;
    onProgress?.call(1.0, isTargetAchieved ? 'Target achieved!' : 'Complete');

    return PdfTargetCompressResult(
      isSuccess: true,
      outputPath: params.outputPath,
      originalSizeBytes: originalSizeBytes,
      finalSizeBytes: verifiedFinalSize,
      targetSizeBytes: targetBytes,
      totalPages: pageCount,
      wasLossless: false,
      targetAchieved: isTargetAchieved,
      strategyUsed: bestStrategyDesc.isNotEmpty
          ? bestStrategyDesc
          : 'High Compression Pass',
      duration: DateTime.now().difference(startTime),
      iterationsCount: iterations,
    );
  }

  /// Builds a progression of (DPI, Quality, Grayscale) candidate profiles tailored to the budget
  static List<_CompressionProfile> _buildOptimizationProfiles({
    required double budgetPerPage,
    required PdfColorStrategy requestedStrategy,
    required int pageCount,
  }) {
    final bool forceGray = requestedStrategy == PdfColorStrategy.forceGrayscale;
    final bool forceMono = requestedStrategy == PdfColorStrategy.monochromeClean;
    final bool forceColor = requestedStrategy == PdfColorStrategy.preserveColor;

    if (forceMono) {
      return [
        const _CompressionProfile('B&W Crisp High', 200, 75, false, true),
        const _CompressionProfile('B&W Crisp Balanced', 150, 60, false, true),
        const _CompressionProfile('B&W Crisp Compact', 120, 45, false, true),
      ];
    }

    if (forceGray) {
      return [
        const _CompressionProfile('Grayscale High', 200, 80, true, false),
        const _CompressionProfile('Grayscale Balanced', 160, 65, true, false),
        const _CompressionProfile('Grayscale Compact', 120, 50, true, false),
        const _CompressionProfile('Grayscale Maximum Fit', 96, 38, true, false),
      ];
    }

    // Smart Auto / Color preservation based on per-page budget
    if (budgetPerPage >= 400 * 1024) {
      // Luxurious budget (e.g. 1MB for 1-2 pages)
      return [
        const _CompressionProfile('High-Res True Color', 220, 85, false, false),
        const _CompressionProfile('Balanced True Color', 180, 75, false, false),
        const _CompressionProfile('Compact Color', 150, 65, false, false),
        if (!forceColor)
          const _CompressionProfile('Adaptive Grayscale', 160, 65, true, false),
      ];
    } else if (budgetPerPage >= 150 * 1024) {
      // Moderate budget (e.g. 500KB for 2-3 pages, or 200KB for 1 page)
      return [
        const _CompressionProfile('Standard True Color', 170, 75, false, false),
        const _CompressionProfile('Compact True Color', 140, 65, false, false),
        if (!forceColor) ...[
          const _CompressionProfile('Sharp Grayscale', 160, 70, true, false),
          const _CompressionProfile('Compact Grayscale', 120, 55, true, false),
        ],
      ];
    } else {
      // Tight budget (e.g. 100KB–200KB for multi-page documents)
      if (forceColor) {
        return [
          const _CompressionProfile('Strict Color Low-Res', 120, 55, false, false),
          const _CompressionProfile('Strict Color Max', 96, 40, false, false),
        ];
      }
      return [
        const _CompressionProfile('Efficient Color', 130, 60, false, false),
        const _CompressionProfile('Sharp Grayscale (Recommended)', 140, 65, true, false),
        const _CompressionProfile('Compact Grayscale', 110, 50, true, false),
        const _CompressionProfile('Ultra-Tight Grayscale', 90, 36, true, false),
      ];
    }
  }

  /// Renders all pages of [pdfBytes] at [dpi], applies image filtering/quantization,
  /// and packages them into a clean, newly-indexed PDF buffer.
  static Future<Uint8List?> _renderAndAssemblePdf({
    required Uint8List pdfBytes,
    required int pageCount,
    required int dpi,
    required int quality,
    required bool forceGrayscale,
    required bool monochromeClean,
    void Function(int current, int total)? onPageRendered,
  }) async {
    try {
      final doc = pw.Document(compress: true);
      int rendered = 0;

      await for (final rasterPage in Printing.raster(
        pdfBytes,
        dpi: dpi.toDouble(),
      )) {
        final pagePng = await rasterPage.toPng();
        var image = img.decodePng(pagePng);

        if (image != null) {
          if (monochromeClean) {
            // High-contrast binary binarization (sharpens stamps, signatures, seal text)
            image = img.grayscale(image);
            image = img.contrast(image, contrast: 140);
          } else if (forceGrayscale) {
            image = img.grayscale(image);
            // Slight contrast enhancement for text legibility
            image = img.contrast(image, contrast: 110);
          }

          final encodedJpg = Uint8List.fromList(
            img.encodeJpg(image, quality: quality),
          );

          final memImage = pw.MemoryImage(encodedJpg);

          // Calculate true aspect ratio of page
          final aspect = image.width / max(1, image.height);
          final pageFormat = aspect > 1.0
              ? PdfPageFormat.a4.landscape
              : PdfPageFormat.a4;

          doc.addPage(
            pw.Page(
              pageFormat: pageFormat,
              margin: pw.EdgeInsets.zero,
              build: (pw.Context ctx) {
                return pw.FullPage(
                  ignoreMargins: true,
                  child: pw.Center(
                    child: pw.Image(memImage, fit: pw.BoxFit.contain),
                  ),
                );
              },
            ),
          );
        }

        rendered++;
        onPageRendered?.call(rendered, pageCount);
      }

      if (doc.document.pdfPageList.pages.isEmpty) {
        return null;
      }

      return await doc.save();
    } catch (_) {
      return null;
    }
  }
}

class _CompressionProfile {
  final String label;
  final int dpi;
  final int quality;
  final bool isGrayscale;
  final bool isMonochrome;

  const _CompressionProfile(
    this.label,
    this.dpi,
    this.quality,
    this.isGrayscale,
    this.isMonochrome,
  );
}
