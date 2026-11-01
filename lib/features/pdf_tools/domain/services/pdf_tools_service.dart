import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Color, Offset, Rect, Size;
import 'package:flutter_ocr_native/flutter_ocr_native.dart';
import 'package:image/image.dart' as img;
import 'package:printing/printing.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;
import '../../../../core/utils/file_utils.dart';
import '../models/pdf_tool_item.dart';

class OcrSearchablePdfParams {
  final String inputPath;
  final String outputPath;
  final bool maskAadhaar;

  const OcrSearchablePdfParams({
    required this.inputPath,
    required this.outputPath,
    this.maskAadhaar = false,
  });
}

class OcrSearchablePdfResult {
  final bool isSuccess;
  final String? errorMessage;
  final String outputPath;
  final int totalPagesProcessed;
  final int totalWordsRecognized;
  final Duration duration;

  const OcrSearchablePdfResult({
    required this.isSuccess,
    this.errorMessage,
    this.outputPath = '',
    this.totalPagesProcessed = 0,
    this.totalWordsRecognized = 0,
    required this.duration,
  });
}

class PdfToImageParams {
  final String inputPath;
  final String outputDirectory;
  final String format; // 'jpg', 'png', 'webp'
  final int dpi; // 150, 300, 600
  final int quality; // 1-100
  final List<int>? selectedPages1Based; // null for all
  final String baseName;

  const PdfToImageParams({
    required this.inputPath,
    required this.outputDirectory,
    this.format = 'jpg',
    this.dpi = 300,
    this.quality = 90,
    this.selectedPages1Based,
    this.baseName = 'page',
  });
}

class PdfToImageResult {
  final bool isSuccess;
  final String? errorMessage;
  final List<String> outputPaths;
  final int totalPagesRendered;
  final String outputDirectory;
  final Duration duration;

  const PdfToImageResult({
    required this.isSuccess,
    this.errorMessage,
    this.outputPaths = const [],
    this.totalPagesRendered = 0,
    this.outputDirectory = '',
    required this.duration,
  });
}

class BatesNumberingParams {
  final String inputPath;
  final String outputPath;
  final String prefix;
  final int startNumber;
  final int digitCount;
  final String suffix;
  final String position; // 'top_left', 'top_center', 'top_right', 'bottom_left', 'bottom_center', 'bottom_right'
  final double fontSize;
  final Color fontColor;

  const BatesNumberingParams({
    required this.inputPath,
    required this.outputPath,
    this.prefix = 'EXHIBIT-',
    this.startNumber = 1,
    this.digitCount = 6,
    this.suffix = '',
    this.position = 'bottom_right',
    this.fontSize = 10.0,
    this.fontColor = const Color(0xFF1E293B),
  });
}

class PdfToolsService {
  /// Reads PDF metadata
  static Future<PdfMetadataInfo> readMetadata(String filePath) async {
    final file = File(filePath);
    final bytes = await file.readAsBytes();
    final doc = sf.PdfDocument(inputBytes: bytes);

    final info = doc.documentInformation;
    final metadata = PdfMetadataInfo(
      title: info.title.isNotEmpty
          ? info.title
          : FileUtils.getFileName(filePath),
      author: info.author.isNotEmpty ? info.author : 'Unknown',
      subject: info.subject,
      keywords: info.keywords,
      creator: info.creator,
      producer: info.producer,
      pageCount: doc.pages.count,
      fileSizeBytes: bytes.length,
      creationDate: info.creationDate,
    );

    doc.dispose();
    return metadata;
  }

  /// Merges multiple PDFs into one
  static Future<String> mergePdfs({
    required List<String> inputPaths,
    required String outputPath,
  }) async {
    return await compute((List<String> paths) {
      final finalDoc = sf.PdfDocument();

      for (final path in paths) {
        if (!File(path).existsSync()) continue;
        final bytes = File(path).readAsBytesSync();
        final doc = sf.PdfDocument(inputBytes: bytes);

        for (int i = 0; i < doc.pages.count; i++) {
          final page = doc.pages[i];
          final template = page.createTemplate();
          final newPage = finalDoc.pages.add();
          newPage.graphics.drawPdfTemplate(template, const Offset(0, 0));
        }

        doc.dispose();
      }

      final outBytes = finalDoc.saveSync();
      finalDoc.dispose();

      final outFile = File(outputPath);
      outFile.writeAsBytesSync(outBytes, flush: true);
      return outputPath;
    }, inputPaths);
  }

  /// Splits PDF into individual pages
  static Future<List<String>> splitPdf({
    required String inputPath,
    required String outputDirectory,
  }) async {
    return await compute((String path) {
      final bytes = File(path).readAsBytesSync();
      final doc = sf.PdfDocument(inputBytes: bytes);
      final List<String> generatedPaths = [];
      final baseName = FileUtils.getFileNameWithoutExtension(path);

      for (int i = 0; i < doc.pages.count; i++) {
        final singleDoc = sf.PdfDocument();
        final template = doc.pages[i].createTemplate();
        final newPage = singleDoc.pages.add();
        newPage.graphics.drawPdfTemplate(template, const Offset(0, 0));

        final outPath = FileUtils.getSafeUniquePath(
          outputDirectory,
          '${baseName}_page_${i + 1}',
          'pdf',
        );
        final outBytes = singleDoc.saveSync();
        singleDoc.dispose();

        File(outPath).writeAsBytesSync(outBytes, flush: true);
        generatedPaths.add(outPath);
      }

      doc.dispose();
      return generatedPaths;
    }, inputPath);
  }

  /// Extracts specific page numbers (1-based) into a new PDF
  static Future<String> extractPages({
    required String inputPath,
    required List<int> pageNumbers1Based,
    required String outputPath,
  }) async {
    return await compute(
      (Map<String, dynamic> data) {
        final inPath = data['inputPath'] as String;
        final outPath = data['outputPath'] as String;
        final pagesList = (data['pages'] as List<dynamic>).cast<int>();

        final bytes = File(inPath).readAsBytesSync();
        final doc = sf.PdfDocument(inputBytes: bytes);
        final newDoc = sf.PdfDocument();

        for (final pNum in pagesList) {
          final index = pNum - 1;
          if (index >= 0 && index < doc.pages.count) {
            final template = doc.pages[index].createTemplate();
            final newPage = newDoc.pages.add();
            newPage.graphics.drawPdfTemplate(template, const Offset(0, 0));
          }
        }

        doc.dispose();
        final outBytes = newDoc.saveSync();
        newDoc.dispose();

        File(outPath).writeAsBytesSync(outBytes, flush: true);
        return outPath;
      },
      {
        'inputPath': inputPath,
        'outputPath': outputPath,
        'pages': pageNumbers1Based,
      },
    );
  }

  /// Rotates all pages in the PDF by angleDegrees (90, 180, 270)
  static Future<String> rotatePages({
    required String inputPath,
    required int angleDegrees,
    required String outputPath,
  }) async {
    return await compute(
      (Map<String, dynamic> data) {
        final inPath = data['inputPath'] as String;
        final outPath = data['outputPath'] as String;
        final angle = data['angle'] as int;

        final bytes = File(inPath).readAsBytesSync();
        final doc = sf.PdfDocument(inputBytes: bytes);

        sf.PdfPageRotateAngle rot;
        if (angle == 90) {
          rot = sf.PdfPageRotateAngle.rotateAngle90;
        } else if (angle == 180) {
          rot = sf.PdfPageRotateAngle.rotateAngle180;
        } else {
          rot = sf.PdfPageRotateAngle.rotateAngle270;
        }

        for (int i = 0; i < doc.pages.count; i++) {
          doc.pages[i].rotation = rot;
        }

        final outBytes = doc.saveSync();
        doc.dispose();

        File(outPath).writeAsBytesSync(outBytes, flush: true);
        return outPath;
      },
      {'inputPath': inputPath, 'outputPath': outputPath, 'angle': angleDegrees},
    );
  }

  /// Removes specific pages from the PDF
  static Future<String> removePages({
    required String inputPath,
    required List<int> pagesToRemove1Based,
    required String outputPath,
  }) async {
    return await compute(
      (Map<String, dynamic> data) {
        final inPath = data['inputPath'] as String;
        final outPath = data['outputPath'] as String;
        final removeList = (data['remove'] as List<dynamic>).cast<int>();

        final bytes = File(inPath).readAsBytesSync();
        final doc = sf.PdfDocument(inputBytes: bytes);
        final newDoc = sf.PdfDocument();

        for (int i = 0; i < doc.pages.count; i++) {
          final pageNum = i + 1;
          if (!removeList.contains(pageNum)) {
            final template = doc.pages[i].createTemplate();
            final newPage = newDoc.pages.add();
            newPage.graphics.drawPdfTemplate(template, const Offset(0, 0));
          }
        }

        doc.dispose();
        final outBytes = newDoc.saveSync();
        newDoc.dispose();

        File(outPath).writeAsBytesSync(outBytes, flush: true);
        return outPath;
      },
      {
        'inputPath': inputPath,
        'outputPath': outputPath,
        'remove': pagesToRemove1Based,
      },
    );
  }

  /// Compresses PDF with content-stream optimization
  static Future<String> compressPdf({
    required String inputPath,
    required String outputPath,
  }) async {
    return await compute((Map<String, dynamic> data) {
      final inPath = data['inputPath'] as String;
      final outPath = data['outputPath'] as String;

      final bytes = File(inPath).readAsBytesSync();
      final doc = sf.PdfDocument(inputBytes: bytes);
      doc.compressionLevel = sf.PdfCompressionLevel.best;

      final outBytes = doc.saveSync();
      doc.dispose();

      File(outPath).writeAsBytesSync(outBytes, flush: true);
      return outPath;
    }, {'inputPath': inputPath, 'outputPath': outputPath});
  }

  /// Adds page numbering to footer
  static Future<String> addPageNumbers({
    required String inputPath,
    required String outputPath,
  }) async {
    return await compute((Map<String, dynamic> data) {
      final inPath = data['inputPath'] as String;
      final outPath = data['outputPath'] as String;

      final bytes = File(inPath).readAsBytesSync();
      final doc = sf.PdfDocument(inputBytes: bytes);
      final total = doc.pages.count;

      for (int i = 0; i < total; i++) {
        final page = doc.pages[i];
        final text = 'Page ${i + 1} of $total';
        page.graphics.drawString(
          text,
          sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 9),
          brush: sf.PdfSolidBrush(sf.PdfColor(100, 100, 100)),
          bounds: Rect.fromLTWH(0, page.size.height - 25, page.size.width, 20),
          format: sf.PdfStringFormat(alignment: sf.PdfTextAlignment.center),
        );
      }

      final outBytes = doc.saveSync();
      doc.dispose();

      File(outPath).writeAsBytesSync(outBytes, flush: true);
      return outPath;
    }, {'inputPath': inputPath, 'outputPath': outputPath});
  }

  /// Adds a diagonal or horizontal text watermark across every page with customizable styling
  static Future<String> addWatermark({
    required String inputPath,
    required String watermarkText,
    required String outputPath,
    double rotationDegrees = -40.0,
    double fontSize = 42.0,
    double opacity = 0.22,
    Color color = const Color(0xFF94A3B8),
  }) async {
    return await compute(
      (Map<String, dynamic> data) {
        final inPath = data['inputPath'] as String;
        final outPath = data['outputPath'] as String;
        final text = data['text'] as String;
        final rot = (data['rot'] as num).toDouble();
        final fSize = (data['fontSize'] as num).toDouble();
        final op = (data['opacity'] as num).toDouble();
        final colorVal = data['colorVal'] as int;

        final c = Color(colorVal);
        final pdfColor = sf.PdfColor(
          (c.r * 255.0).round().clamp(0, 255),
          (c.g * 255.0).round().clamp(0, 255),
          (c.b * 255.0).round().clamp(0, 255),
        );

        final bytes = File(inPath).readAsBytesSync();
        final doc = sf.PdfDocument(inputBytes: bytes);

        for (int i = 0; i < doc.pages.count; i++) {
          final page = doc.pages[i];
          final g = page.graphics;
          g.save();
          g.setTransparency(op);
          g.translateTransform(page.size.width / 2, page.size.height / 2);
          g.rotateTransform(rot);
          final font = sf.PdfStandardFont(
            sf.PdfFontFamily.helvetica,
            fSize,
            style: sf.PdfFontStyle.bold,
          );
          final measured = font.measureString(text);
          g.drawString(
            text,
            font,
            brush: sf.PdfSolidBrush(pdfColor),
            bounds: Rect.fromLTWH(
              -measured.width / 2,
              -measured.height / 2,
              measured.width,
              measured.height,
            ),
            format: sf.PdfStringFormat(alignment: sf.PdfTextAlignment.center),
          );
          g.restore();
        }

        final outBytes = doc.saveSync();
        doc.dispose();

        File(outPath).writeAsBytesSync(outBytes, flush: true);
        return outPath;
      },
      {
        'inputPath': inputPath,
        'outputPath': outputPath,
        'text': watermarkText,
        'rot': rotationDegrees,
        'fontSize': fontSize,
        'opacity': opacity,
        'colorVal': color.toARGB32(),
      },
    );
  }

  /// Sequentially applies legal Bates numbering across PDF pages
  static Future<String> applyBatesNumbering(BatesNumberingParams params) async {
    return await compute(
      (Map<String, dynamic> data) {
        final inPath = data['inputPath'] as String;
        final outPath = data['outputPath'] as String;
        final prefix = data['prefix'] as String;
        final startNumber = data['startNumber'] as int;
        final digitCount = data['digitCount'] as int;
        final suffix = data['suffix'] as String;
        final position = data['position'] as String;
        final fontSize = (data['fontSize'] as num).toDouble();
        final colorVal = data['colorVal'] as int;

        final c = Color(colorVal);
        final pdfColor = sf.PdfColor(
          (c.r * 255.0).round().clamp(0, 255),
          (c.g * 255.0).round().clamp(0, 255),
          (c.b * 255.0).round().clamp(0, 255),
        );

        final bytes = File(inPath).readAsBytesSync();
        final doc = sf.PdfDocument(inputBytes: bytes);
        final font = sf.PdfStandardFont(
          sf.PdfFontFamily.helvetica,
          fontSize,
          style: sf.PdfFontStyle.bold,
        );

        const margin = 24.0;

        for (int i = 0; i < doc.pages.count; i++) {
          final page = doc.pages[i];
          final numVal = startNumber + i;
          final numStr = numVal.toString().padLeft(digitCount, '0');
          final batesText = '$prefix$numStr$suffix';

          final measured = font.measureString(batesText);
          double x = margin;
          double y = margin;
          sf.PdfTextAlignment align = sf.PdfTextAlignment.left;

          switch (position) {
            case 'top_left':
              x = margin;
              y = margin;
              align = sf.PdfTextAlignment.left;
              break;
            case 'top_center':
              x = (page.size.width - measured.width) / 2;
              y = margin;
              align = sf.PdfTextAlignment.center;
              break;
            case 'top_right':
              x = page.size.width - measured.width - margin;
              y = margin;
              align = sf.PdfTextAlignment.right;
              break;
            case 'bottom_left':
              x = margin;
              y = page.size.height - measured.height - margin;
              align = sf.PdfTextAlignment.left;
              break;
            case 'bottom_center':
              x = (page.size.width - measured.width) / 2;
              y = page.size.height - measured.height - margin;
              align = sf.PdfTextAlignment.center;
              break;
            case 'bottom_right':
            default:
              x = page.size.width - measured.width - margin;
              y = page.size.height - measured.height - margin;
              align = sf.PdfTextAlignment.right;
              break;
          }

          page.graphics.drawString(
            batesText,
            font,
            brush: sf.PdfSolidBrush(pdfColor),
            bounds: Rect.fromLTWH(
              x,
              y,
              measured.width + 4,
              measured.height + 4,
            ),
            format: sf.PdfStringFormat(alignment: align),
          );
        }

        final outBytes = doc.saveSync();
        doc.dispose();

        File(outPath).writeAsBytesSync(outBytes, flush: true);
        return outPath;
      },
      {
        'inputPath': params.inputPath,
        'outputPath': params.outputPath,
        'prefix': params.prefix,
        'startNumber': params.startNumber,
        'digitCount': params.digitCount,
        'suffix': params.suffix,
        'position': params.position,
        'fontSize': params.fontSize,
        'colorVal': params.fontColor.toARGB32(),
      },
    );
  }

  /// Password-protects PDF
  static Future<String> passwordProtect({
    required String inputPath,
    required String password,
    required String outputPath,
  }) async {
    return await compute(
      (Map<String, dynamic> data) {
        final inPath = data['inputPath'] as String;
        final outPath = data['outputPath'] as String;
        final pwd = data['password'] as String;

        final bytes = File(inPath).readAsBytesSync();
        final doc = sf.PdfDocument(inputBytes: bytes);

        doc.security.userPassword = pwd;
        doc.security.ownerPassword = pwd;
        doc.security.encryptionOptions =
            sf.PdfEncryptionOptions.encryptAllContents;

        final outBytes = doc.saveSync();
        doc.dispose();

        File(outPath).writeAsBytesSync(outBytes, flush: true);
        return outPath;
      },
      {'inputPath': inputPath, 'outputPath': outputPath, 'password': password},
    );
  }

  /// Removes password from an authorized encrypted PDF
  static Future<String> removePassword({
    required String inputPath,
    required String password,
    required String outputPath,
  }) async {
    return await compute(
      (Map<String, dynamic> data) {
        final inPath = data['inputPath'] as String;
        final outPath = data['outputPath'] as String;
        final pwd = data['password'] as String;

        final bytes = File(inPath).readAsBytesSync();
        final doc = sf.PdfDocument(inputBytes: bytes, password: pwd);

        doc.security.userPassword = '';
        doc.security.ownerPassword = '';

        final outBytes = doc.saveSync();
        doc.dispose();

        File(outPath).writeAsBytesSync(outBytes, flush: true);
        return outPath;
      },
      {'inputPath': inputPath, 'outputPath': outputPath, 'password': password},
    );
  }

  /// Adds a digital signature / stamp PNG onto a specified page (or last page) of a PDF
  static Future<String> stampSignature({
    required String inputPath,
    required Uint8List signatureBytes,
    required String outputPath,
    int pageIndex = -1,
    String position = 'bottom_right',
  }) async {
    return await compute((Map<String, dynamic> data) {
      final inPath = data['inputPath'] as String;
      final outPath = data['outputPath'] as String;
      final sigBytes = data['signatureBytes'] as Uint8List;
      final pIndex = data['pageIndex'] as int;
      final pos = data['position'] as String;

      final doc = sf.PdfDocument(inputBytes: File(inPath).readAsBytesSync());
      final totalPages = doc.pages.count;
      if (totalPages == 0) {
        doc.dispose();
        throw Exception('PDF has no pages');
      }

      final targetIndices = <int>[];
      if (pIndex == -2) {
        // All pages
        for (int i = 0; i < totalPages; i++) {
          targetIndices.add(i);
        }
      } else if (pIndex < 0) {
        // Last page default
        targetIndices.add(totalPages - 1);
      } else {
        targetIndices.add(pIndex.clamp(0, totalPages - 1));
      }

      final sigBitmap = sf.PdfBitmap(sigBytes);
      const sigWidth = 160.0;
      const sigHeight = 80.0;
      const margin = 30.0;

      for (final idx in targetIndices) {
        final page = doc.pages[idx];
        final pageSize = page.size;

        double x;
        double y;
        switch (pos) {
          case 'top_left':
            x = margin;
            y = margin;
            break;
          case 'top_right':
            x = pageSize.width - sigWidth - margin;
            y = margin;
            break;
          case 'bottom_left':
            x = margin;
            y = pageSize.height - sigHeight - margin;
            break;
          case 'center':
            x = (pageSize.width - sigWidth) / 2;
            y = (pageSize.height - sigHeight) / 2;
            break;
          case 'bottom_right':
          default:
            x = pageSize.width - sigWidth - margin;
            y = pageSize.height - sigHeight - margin;
            break;
        }

        page.graphics.drawImage(
          sigBitmap,
          Rect.fromLTWH(x, y, sigWidth, sigHeight),
        );
      }

      final outBytes = doc.saveSync();
      doc.dispose();
      File(outPath).writeAsBytesSync(outBytes, flush: true);
      return outPath;
    }, {
      'inputPath': inputPath,
      'outputPath': outputPath,
      'signatureBytes': signatureBytes,
      'pageIndex': pageIndex,
      'position': position,
    });
  }

  /// Reorganizes a PDF document by copying pages in a custom order with custom rotations
  static Future<String> reorganizePdf({
    required String inputPath,
    required List<int> pageOrder1Based,
    required Map<int, int> pageRotationsDegrees,
    required String outputPath,
  }) async {
    return await compute((Map<String, dynamic> data) {
      final inPath = data['inputPath'] as String;
      final outPath = data['outputPath'] as String;
      final order = (data['order'] as List).cast<int>();
      final rotations = (data['rotations'] as Map).cast<int, int>();

      final srcDoc = sf.PdfDocument(inputBytes: File(inPath).readAsBytesSync());
      final newDoc = sf.PdfDocument();

      for (int i = 0; i < order.length; i++) {
        final pageNum = order[i];
        final idx = pageNum - 1;
        if (idx >= 0 && idx < srcDoc.pages.count) {
          final srcPage = srcDoc.pages[idx];
          final template = srcPage.createTemplate();
          final newPage = newDoc.pages.add();

          final rotation = rotations[i] ?? rotations[pageNum] ?? 0;
          if (rotation != 0) {
            final rotEnum = switch (rotation % 360) {
              90 => sf.PdfPageRotateAngle.rotateAngle90,
              180 => sf.PdfPageRotateAngle.rotateAngle180,
              270 => sf.PdfPageRotateAngle.rotateAngle270,
              _ => sf.PdfPageRotateAngle.rotateAngle0,
            };
            newPage.rotation = rotEnum;
          }
          newPage.graphics.drawPdfTemplate(template, const Offset(0, 0));
        }
      }

      final outBytes = newDoc.saveSync();
      newDoc.dispose();
      srcDoc.dispose();

      File(outPath).writeAsBytesSync(outBytes, flush: true);
      return outPath;
    }, {
      'inputPath': inputPath,
      'order': pageOrder1Based,
      'rotations': pageRotationsDegrees,
      'outputPath': outputPath,
    });
  }

  /// Converts PDF pages into high-resolution JPG, PNG, or WEBP images
  static Future<PdfToImageResult> renderPdfToImages(
    PdfToImageParams params, {
    void Function(int current, int total)? onProgress,
  }) async {
    final startTime = DateTime.now();
    try {
      final file = File(params.inputPath);
      if (!await file.exists()) {
        return PdfToImageResult(
          isSuccess: false,
          errorMessage: 'PDF file not found: ${params.inputPath}',
          duration: DateTime.now().difference(startTime),
        );
      }

      final bytes = await file.readAsBytes();
      final outDir = Directory(params.outputDirectory);
      if (!await outDir.exists()) {
        await outDir.create(recursive: true);
      }

      // Convert 1-based page numbers to 0-based page indices if provided
      List<int>? pageIndices;
      if (params.selectedPages1Based != null &&
          params.selectedPages1Based!.isNotEmpty) {
        pageIndices = params.selectedPages1Based!
            .map((p) => p - 1)
            .where((p) => p >= 0)
            .toList();
      }

      final List<String> outputPaths = [];
      int renderedCount = 0;
      final totalToRender = pageIndices?.length;

      await for (final rasterPage in Printing.raster(
        bytes,
        pages: pageIndices,
        dpi: params.dpi.toDouble(),
      )) {
        final pageNum = pageIndices != null && renderedCount < pageIndices.length
            ? pageIndices[renderedCount] + 1
            : renderedCount + 1;

        final pagePngBytes = await rasterPage.toPng();
        final ext = params.format.toLowerCase();
        final outFilePath = FileUtils.getSafeUniquePath(
          params.outputDirectory,
          '${params.baseName}_page_${pageNum.toString().padLeft(3, '0')}',
          ext == 'jpeg' ? 'jpg' : ext,
        );

        if (ext == 'png') {
          await File(outFilePath).writeAsBytes(pagePngBytes, flush: true);
        } else {
          final decoded = img.decodePng(pagePngBytes);
          if (decoded != null) {
            Uint8List encodedBytes;
            if (ext == 'webp') {
              final encoder = img.WebPEncoder(quality: params.quality);
              encodedBytes = Uint8List.fromList(encoder.encode(decoded));
            } else {
              // Default to JPG
              encodedBytes = Uint8List.fromList(
                img.encodeJpg(decoded, quality: params.quality),
              );
            }
            await File(outFilePath).writeAsBytes(encodedBytes, flush: true);
          } else {
            await File(outFilePath).writeAsBytes(pagePngBytes, flush: true);
          }
        }

        outputPaths.add(outFilePath);
        renderedCount++;
        onProgress?.call(renderedCount, totalToRender ?? renderedCount);
      }

      if (outputPaths.isEmpty) {
        return PdfToImageResult(
          isSuccess: false,
          errorMessage: 'No pages were rendered from the document.',
          duration: DateTime.now().difference(startTime),
        );
      }

      return PdfToImageResult(
        isSuccess: true,
        outputPaths: outputPaths,
        totalPagesRendered: renderedCount,
        outputDirectory: params.outputDirectory,
        duration: DateTime.now().difference(startTime),
      );
    } catch (e) {
      return PdfToImageResult(
        isSuccess: false,
        errorMessage: 'Failed to convert PDF to images: $e',
        duration: DateTime.now().difference(startTime),
      );
    }
  }

  /// Creates a searchable PDF by running offline OCR and overlaying an invisible selectable text layer
  static Future<OcrSearchablePdfResult> createSearchablePdfWithOcr(
    OcrSearchablePdfParams params, {
    void Function(int current, int total)? onProgress,
  }) async {
    final startTime = DateTime.now();
    try {
      final inputFile = File(params.inputPath);
      if (!await inputFile.exists()) {
        return OcrSearchablePdfResult(
          isSuccess: false,
          errorMessage: 'Input file does not exist: ${params.inputPath}',
          duration: DateTime.now().difference(startTime),
        );
      }

      final ext = FileUtils.getFileExtension(params.inputPath).toLowerCase();
      final isPdf = ext == 'pdf';
      final ocrReader = OcrReader(maskAadhaar: params.maskAadhaar);

      final outDoc = sf.PdfDocument();
      int totalPages = 0;
      int totalWords = 0;

      if (isPdf) {
        final pdfBytes = await inputFile.readAsBytes();
        final srcDoc = sf.PdfDocument(inputBytes: pdfBytes);
        final pageCount = srcDoc.pages.count;

        for (int i = 0; i < pageCount; i++) {
          onProgress?.call(i + 1, pageCount);
          final srcPage = srcDoc.pages[i];
          final pageSize = srcPage.size;

          // Render page to image at 150 DPI for fast and accurate OCR
          Uint8List? rasterBytes;
          await for (final r in Printing.raster(pdfBytes, pages: [i], dpi: 150)) {
            rasterBytes = await r.toPng();
            break;
          }

          outDoc.pageSettings.size = Size(pageSize.width, pageSize.height);
          final newPage = outDoc.pages.add();
          final template = srcPage.createTemplate();
          newPage.graphics.drawPdfTemplate(template, const Offset(0, 0));

          if (rasterBytes != null && rasterBytes.isNotEmpty) {
            final decodedImg = img.decodeImage(rasterBytes);
            final imgW = decodedImg?.width.toDouble() ?? (pageSize.width * 150.0 / 72.0);
            final imgH = decodedImg?.height.toDouble() ?? (pageSize.height * 150.0 / 72.0);

            final scaleX = pageSize.width / imgW;
            final scaleY = pageSize.height / imgH;

            final ocrResult = await ocrReader.readFromBytes(rasterBytes);
            for (final block in ocrResult.blocks) {
              for (final line in block.lines) {
                final lineText = line.text.trim();
                if (lineText.isEmpty) continue;
                totalWords += lineText.split(RegExp(r'\s+')).length;

                final b = line.boundingBox;
                final pdfX = b.left * scaleX;
                final pdfY = b.top * scaleY;
                final pdfW = b.width * scaleX;
                final pdfH = b.height * scaleY;
                final fontSize = (pdfH * 0.8).clamp(6.0, 36.0);

                newPage.graphics.save();
                newPage.graphics.setTransparency(0.001); // invisible but selectable
                final font = sf.PdfStandardFont(sf.PdfFontFamily.helvetica, fontSize);
                newPage.graphics.drawString(
                  lineText,
                  font,
                  bounds: Rect.fromLTWH(
                    pdfX,
                    pdfY,
                    pdfW.clamp(10.0, pageSize.width),
                    pdfH.clamp(8.0, pageSize.height),
                  ),
                  brush: sf.PdfSolidBrush(sf.PdfColor(0, 0, 0)),
                );
                newPage.graphics.restore();
              }
            }
          }
          totalPages++;
        }
        srcDoc.dispose();
      } else {
        // Scanned Image input (e.g. JPG, PNG, WEBP)
        onProgress?.call(1, 1);
        final imgBytes = await inputFile.readAsBytes();
        final decodedImg = img.decodeImage(imgBytes);
        if (decodedImg == null) {
          throw Exception('Could not decode input image format.');
        }

        final ocrResult = await ocrReader.readFromBytes(imgBytes);

        // Standard PDF points (72 points per inch assuming 150 DPI scan)
        final pdfW = decodedImg.width * 72.0 / 150.0;
        final pdfH = decodedImg.height * 72.0 / 150.0;
        final scaleX = pdfW / decodedImg.width;
        final scaleY = pdfH / decodedImg.height;

        outDoc.pageSettings.size = Size(pdfW, pdfH);
        final page = outDoc.pages.add();

        // Draw original background image
        final bitmap = sf.PdfBitmap(imgBytes);
        page.graphics.drawImage(bitmap, Rect.fromLTWH(0, 0, pdfW, pdfH));

        // Draw invisible selectable text layer
        for (final block in ocrResult.blocks) {
          for (final line in block.lines) {
            final lineText = line.text.trim();
            if (lineText.isEmpty) continue;
            totalWords += lineText.split(RegExp(r'\s+')).length;

            final b = line.boundingBox;
            final pdfX = b.left * scaleX;
            final pdfY = b.top * scaleY;
            final rectW = b.width * scaleX;
            final rectH = b.height * scaleY;
            final fontSize = (rectH * 0.8).clamp(6.0, 36.0);

            page.graphics.save();
            page.graphics.setTransparency(0.001);
            final font = sf.PdfStandardFont(sf.PdfFontFamily.helvetica, fontSize);
            page.graphics.drawString(
              lineText,
              font,
              bounds: Rect.fromLTWH(
                pdfX,
                pdfY,
                rectW.clamp(10.0, pdfW),
                rectH.clamp(8.0, pdfH),
              ),
              brush: sf.PdfSolidBrush(sf.PdfColor(0, 0, 0)),
            );
            page.graphics.restore();
          }
        }
        totalPages = 1;
      }

      final outBytes = outDoc.saveSync();
      outDoc.dispose();
      await ocrReader.dispose();

      final outFile = File(params.outputPath);
      await outFile.writeAsBytes(outBytes, flush: true);

      return OcrSearchablePdfResult(
        isSuccess: true,
        outputPath: params.outputPath,
        totalPagesProcessed: totalPages,
        totalWordsRecognized: totalWords,
        duration: DateTime.now().difference(startTime),
      );
    } catch (e) {
      return OcrSearchablePdfResult(
        isSuccess: false,
        errorMessage: 'OCR Searchable PDF creation failed: $e',
        duration: DateTime.now().difference(startTime),
      );
    }
  }
}
