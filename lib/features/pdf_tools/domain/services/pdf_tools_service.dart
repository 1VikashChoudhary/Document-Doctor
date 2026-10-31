import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Offset, Rect;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;
import '../../../../core/utils/file_utils.dart';
import '../models/pdf_tool_item.dart';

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

  /// Adds a diagonal text watermark across every page
  static Future<String> addWatermark({
    required String inputPath,
    required String watermarkText,
    required String outputPath,
  }) async {
    return await compute(
      (Map<String, dynamic> data) {
        final inPath = data['inputPath'] as String;
        final outPath = data['outputPath'] as String;
        final text = data['text'] as String;

        final bytes = File(inPath).readAsBytesSync();
        final doc = sf.PdfDocument(inputBytes: bytes);

        for (int i = 0; i < doc.pages.count; i++) {
          final page = doc.pages[i];
          final g = page.graphics;
          g.save();
          g.setTransparency(0.22);
          g.translateTransform(page.size.width / 4, page.size.height / 2);
          g.rotateTransform(-40);
          g.drawString(
            text,
            sf.PdfStandardFont(
              sf.PdfFontFamily.helvetica,
              42,
              style: sf.PdfFontStyle.bold,
            ),
            brush: sf.PdfSolidBrush(sf.PdfColor(150, 150, 150)),
          );
          g.restore();
        }

        final outBytes = doc.saveSync();
        doc.dispose();

        File(outPath).writeAsBytesSync(outBytes, flush: true);
        return outPath;
      },
      {'inputPath': inputPath, 'outputPath': outputPath, 'text': watermarkText},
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
}
