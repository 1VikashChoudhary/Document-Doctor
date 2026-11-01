import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_to_pdf/features/document_scanner/domain/models/document_quad_corners.dart';
import 'package:image_to_pdf/features/document_scanner/domain/models/scanned_document_page.dart';
import 'package:image_to_pdf/features/document_scanner/domain/services/document_scanner_service.dart';
import 'package:image_to_pdf/features/pdf_tools/domain/models/pdf_tool_item.dart';
import 'package:image_to_pdf/features/pdf_tools/domain/services/pdf_tools_service.dart';
import 'package:path/path.dart' as p;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late String sampleImgPath;
  late String samplePdfPath;

  setUpAll(() {
    tempDir = Directory.systemTemp.createTempSync('scan_bates_test_');

    // Create a 400x300 sample test image with a pattern and text area
    final sampleImg = img.Image(width: 400, height: 300);
    img.fill(sampleImg, color: img.ColorRgb8(240, 240, 240));
    // Draw some contrast lines / pattern
    img.fillRect(sampleImg, x1: 50, y1: 50, x2: 350, y2: 250, color: img.ColorRgb8(255, 255, 255));
    img.drawLine(sampleImg, x1: 60, y1: 100, x2: 340, y2: 100, color: img.ColorRgb8(20, 20, 20));
    img.drawLine(sampleImg, x1: 60, y1: 150, x2: 340, y2: 150, color: img.ColorRgb8(30, 30, 30));

    sampleImgPath = p.join(tempDir.path, 'sample_doc.jpg');
    File(sampleImgPath).writeAsBytesSync(img.encodeJpg(sampleImg));

    // Create a 2-page sample PDF
    final doc = sf.PdfDocument();
    doc.pages.add().graphics.drawString('First Page', sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 18));
    doc.pages.add().graphics.drawString('Second Page', sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 18));
    final pdfBytes = doc.saveSync();
    doc.dispose();

    samplePdfPath = p.join(tempDir.path, 'sample_legal.pdf');
    File(samplePdfPath).writeAsBytesSync(pdfBytes);
  });

  tearDownAll(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('Document Scanner & Perspective Warp Tests', () {
    test('Rectifies 4-corner perspective quad and exports PDF', () async {
      final outPdf = p.join(tempDir.path, 'scanned_doc.pdf');
      final result = await DocumentScannerService.scanAndEnhanceDocument(
        DocumentScannerParams(
          inputPath: sampleImgPath,
          outputPath: outPdf,
          topLeft: const Offset(0.1, 0.1),
          topRight: const Offset(0.9, 0.15),
          bottomRight: const Offset(0.85, 0.85),
          bottomLeft: const Offset(0.15, 0.9),
          filter: DocumentScanFilter.magicColor,
          exportAsPdf: true,
        ),
      );

      expect(result.isSuccess, isTrue);
      expect(File(outPdf).existsSync(), isTrue);
      expect(result.widthPx, greaterThan(100));
      expect(result.heightPx, greaterThan(100));

      // Verify valid PDF created
      final doc = sf.PdfDocument(inputBytes: File(outPdf).readAsBytesSync());
      expect(doc.pages.count, 1);
      doc.dispose();
    });

    test('Applies Black & White Clean document filter and exports JPG', () async {
      final outJpg = p.join(tempDir.path, 'scanned_bw.jpg');
      final result = await DocumentScannerService.scanAndEnhanceDocument(
        DocumentScannerParams(
          inputPath: sampleImgPath,
          outputPath: outJpg,
          filter: DocumentScanFilter.blackAndWhite,
          exportAsPdf: false,
        ),
      );

      expect(result.isSuccess, isTrue);
      expect(File(outJpg).existsSync(), isTrue);

      final decoded = img.decodeImage(File(outJpg).readAsBytesSync());
      expect(decoded, isNotNull);
      expect(decoded!.width, greaterThan(100));
    });

    test('Auto-detects document edges on sample image', () async {
      final corners = await DocumentScannerService.autoDetectEdges(sampleImgPath);
      expect(corners.isConvex, isTrue);
      expect(corners.normalizedArea, greaterThan(0.1));
      expect(corners.topLeft.dx, inInclusiveRange(0.0, 0.5));
      expect(corners.topRight.dx, inInclusiveRange(0.5, 1.0));
      expect(corners.bottomRight.dx, inInclusiveRange(0.5, 1.0));
      expect(corners.bottomLeft.dx, inInclusiveRange(0.0, 0.5));
    });

    test('DocumentQuadCorners validates convexity, clamping, and rotation', () {
      const corners = DocumentQuadCorners.defaultInset;
      expect(corners.isConvex, isTrue);
      expect(corners.normalizedArea, closeTo(0.81, 0.05));

      final rotatedCw = corners.rotate90Clockwise();
      expect(rotatedCw.isConvex, isTrue);

      final rotatedCcw = corners.rotate90CounterClockwise();
      expect(rotatedCcw.isConvex, isTrue);
    });

    test('Batch multi-page document compiles unified multi-page PDF', () async {
      final outBatchPdf = p.join(tempDir.path, 'scanned_batch.pdf');
      final batchResult = await DocumentScannerService.batchProcessMultiPageDocument(
        BatchDocumentScanParams(
          pages: [
            ScannedDocumentPage(
              id: 'p1',
              originalImagePath: sampleImgPath,
              corners: DocumentQuadCorners.defaultInset,
              filter: DocumentScanFilter.magicColor,
            ),
            ScannedDocumentPage(
              id: 'p2',
              originalImagePath: sampleImgPath,
              corners: DocumentQuadCorners.defaultInset,
              filter: DocumentScanFilter.blackAndWhite,
            ),
          ],
          outputPath: outBatchPdf,
          exportAsPdf: true,
          pageFormat: DocumentPageExportFormat.a4,
        ),
      );

      expect(batchResult.isSuccess, isTrue);
      expect(batchResult.pageCount, 2);
      expect(File(outBatchPdf).existsSync(), isTrue);

      final doc = sf.PdfDocument(inputBytes: File(outBatchPdf).readAsBytesSync());
      expect(doc.pages.count, 2);
      doc.dispose();
    });

    test('Batch single-page document exports JPG and exists at outputPath', () async {
      final outSingleJpg = p.join(tempDir.path, 'scanned_single.jpg');
      final batchResult = await DocumentScannerService.batchProcessMultiPageDocument(
        BatchDocumentScanParams(
          pages: [
            ScannedDocumentPage(
              id: 'p1',
              originalImagePath: sampleImgPath,
              corners: DocumentQuadCorners.defaultInset,
              filter: DocumentScanFilter.magicColor,
            ),
          ],
          outputPath: outSingleJpg,
          exportAsPdf: false,
        ),
      );

      expect(batchResult.isSuccess, isTrue);
      expect(batchResult.pageCount, 1);
      expect(batchResult.outputPath, equals(outSingleJpg));
      expect(File(batchResult.outputPath).existsSync(), isTrue);
    });

    test('Batch multi-page document exports JPGs and exists at outputPath', () async {
      final outMultiJpg = p.join(tempDir.path, 'scanned_multipage.jpg');
      final batchResult = await DocumentScannerService.batchProcessMultiPageDocument(
        BatchDocumentScanParams(
          pages: [
            ScannedDocumentPage(
              id: 'p1',
              originalImagePath: sampleImgPath,
              corners: DocumentQuadCorners.defaultInset,
              filter: DocumentScanFilter.magicColor,
            ),
            ScannedDocumentPage(
              id: 'p2',
              originalImagePath: sampleImgPath,
              corners: DocumentQuadCorners.defaultInset,
              filter: DocumentScanFilter.blackAndWhite,
            ),
          ],
          outputPath: outMultiJpg,
          exportAsPdf: false,
        ),
      );

      expect(batchResult.isSuccess, isTrue);
      expect(batchResult.pageCount, 2);
      expect(File(batchResult.outputPath).existsSync(), isTrue);
      expect(batchResult.generatedImagePaths.length, 2);
      for (final pth in batchResult.generatedImagePaths) {
        expect(File(pth).existsSync(), isTrue);
      }
    });
  });

  group('Legal Bates Numbering Tests', () {
    test('Applies sequential Bates numbering to PDF pages with zero-padding', () async {
      final outPdf = p.join(tempDir.path, 'bates_output.pdf');
      final resPath = await PdfToolsService.applyBatesNumbering(
        BatesNumberingParams(
          inputPath: samplePdfPath,
          outputPath: outPdf,
          prefix: 'EXHIBIT-',
          startNumber: 1,
          digitCount: 6,
          suffix: '-CONF',
          position: 'bottom_right',
        ),
      );

      expect(resPath, outPdf);
      expect(File(outPdf).existsSync(), isTrue);

      // Verify PDF has 2 pages
      final doc = sf.PdfDocument(inputBytes: File(outPdf).readAsBytesSync());
      expect(doc.pages.count, 2);
      doc.dispose();
    });

    test('Custom watermark with angle and opacity executes cleanly', () async {
      final outPdf = p.join(tempDir.path, 'custom_watermark.pdf');
      final resPath = await PdfToolsService.addWatermark(
        inputPath: samplePdfPath,
        watermarkText: 'TOP SECRET',
        outputPath: outPdf,
        rotationDegrees: 45.0,
        fontSize: 36.0,
        opacity: 0.35,
      );

      expect(resPath, outPdf);
      expect(File(outPdf).existsSync(), isTrue);
    });

    test('PdfToolType includes batesNumbering and documentScanner with keywords', () {
      final bates = PdfToolType.values.firstWhere((t) => t == PdfToolType.batesNumbering);
      expect(bates.badge, 'Legal');
      expect(bates.keywords, contains('bates'));

      final scanner = PdfToolType.values.firstWhere((t) => t == PdfToolType.documentScanner);
      expect(scanner.badge, 'HD Scan');
      expect(scanner.keywords, contains('scan'));
    });
  });
}
