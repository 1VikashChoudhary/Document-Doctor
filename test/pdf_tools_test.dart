import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_to_pdf/features/pdf_tools/domain/models/pdf_tool_item.dart';
import 'package:image_to_pdf/features/pdf_tools/domain/services/pdf_tools_service.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

void main() {
  late Directory tempDir;

  setUpAll(() {
    tempDir = Directory.systemTemp.createTempSync('imagetopdf_tools_test_');
  });

  tearDownAll(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test(
    'PDF Tools: merge, watermark, page numbers, encrypt, decrypt, metadata',
    () async {
      // 1. Create two test PDFs
      final doc1 = sf.PdfDocument();
      doc1.documentInformation.title = 'Test Document 1';
      doc1.documentInformation.author = 'Antigravity';
      doc1.pages.add().graphics.drawString(
        'Doc 1 Page 1',
        sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 16),
      );
      final file1 = File('${tempDir.path}/doc1.pdf');
      file1.writeAsBytesSync(doc1.saveSync());
      doc1.dispose();

      final doc2 = sf.PdfDocument();
      doc2.pages.add().graphics.drawString(
        'Doc 2 Page 1',
        sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 16),
      );
      final file2 = File('${tempDir.path}/doc2.pdf');
      file2.writeAsBytesSync(doc2.saveSync());
      doc2.dispose();

      // 2. Read Metadata
      final meta = await PdfToolsService.readMetadata(file1.path);
      expect(meta.title, 'Test Document 1');
      expect(meta.author, 'Antigravity');
      expect(meta.pageCount, 1);

      // 3. Merge
      final mergedPath = '${tempDir.path}/merged.pdf';
      await PdfToolsService.mergePdfs(
        inputPaths: [file1.path, file2.path],
        outputPath: mergedPath,
      );
      expect(File(mergedPath).existsSync(), true);

      final mergedMeta = await PdfToolsService.readMetadata(mergedPath);
      expect(mergedMeta.pageCount, 2);

      // 4. Add Watermark
      final wmPath = '${tempDir.path}/watermarked.pdf';
      await PdfToolsService.addWatermark(
        inputPath: mergedPath,
        watermarkText: 'CONFIDENTIAL',
        outputPath: wmPath,
      );
      expect(File(wmPath).existsSync(), true);

      // 5. Add Page Numbers
      final pNumPath = '${tempDir.path}/numbered.pdf';
      await PdfToolsService.addPageNumbers(
        inputPath: wmPath,
        outputPath: pNumPath,
      );
      expect(File(pNumPath).existsSync(), true);

      // 6. Password Protect
      final encPath = '${tempDir.path}/protected.pdf';
      await PdfToolsService.passwordProtect(
        inputPath: pNumPath,
        password: 'SecretPassword123',
        outputPath: encPath,
      );
      expect(File(encPath).existsSync(), true);

      // 7. Remove Password
      final decPath = '${tempDir.path}/decrypted.pdf';
      await PdfToolsService.removePassword(
        inputPath: encPath,
        password: 'SecretPassword123',
        outputPath: decPath,
      );
      expect(File(decPath).existsSync(), true);

      // 8. Reorganize Pages
      final reorgPath = '${tempDir.path}/reorganized.pdf';
      await PdfToolsService.reorganizePdf(
        inputPath: mergedPath,
        pageOrder1Based: [2, 1],
        pageRotationsDegrees: {1: 90},
        outputPath: reorgPath,
      );
      expect(File(reorgPath).existsSync(), true);
      final reorgMeta = await PdfToolsService.readMetadata(reorgPath);
      expect(reorgMeta.pageCount, 2);

      // 9. Digital Signature Stamp
      final sigPath = '${tempDir.path}/signed.pdf';
      final dummySig = img.Image(width: 20, height: 20);
      final sigBytes = Uint8List.fromList(img.encodePng(dummySig));
      await PdfToolsService.stampSignature(
        inputPath: reorgPath,
        signatureBytes: sigBytes,
        outputPath: sigPath,
        position: 'bottom_right',
      );
      expect(File(sigPath).existsSync(), true);

      // 10. PDF to Image Params & Result validation
      const params = PdfToImageParams(
        inputPath: '/mock/path/doc.pdf',
        outputDirectory: '/mock/output',
        format: 'jpg',
        dpi: 300,
        quality: 92,
        selectedPages1Based: [1, 2],
        baseName: 'document_page',
      );
      expect(params.dpi, 300);
      expect(params.format, 'jpg');
      expect(params.quality, 92);
      expect(params.selectedPages1Based, [1, 2]);

      final missingResult = await PdfToolsService.renderPdfToImages(
        const PdfToImageParams(
          inputPath: '/non/existent/path.pdf',
          outputDirectory: '/mock/output',
        ),
      );
      expect(missingResult.isSuccess, false);
      expect(missingResult.errorMessage, contains('PDF file not found'));

      // 11. OCR Searchable PDF Params & graceful handling
      const ocrParams = OcrSearchablePdfParams(
        inputPath: '/non/existent/input.pdf',
        outputPath: '/mock/output/searchable.pdf',
        maskAadhaar: true,
      );
      expect(ocrParams.maskAadhaar, true);

      final ocrMissingResult = await PdfToolsService.createSearchablePdfWithOcr(ocrParams);
      expect(ocrMissingResult.isSuccess, false);
      expect(ocrMissingResult.errorMessage, contains('Input file does not exist'));
    },
  );

  test('PdfToolType.pdfToImage has correct metadata and keywords', () {
    final tool = PdfToolType.pdfToImage;
    expect(tool.title, 'PDF to Image');
    expect(tool.badge, 'Popular');
    expect(tool.keywords, contains('jpg'));
    expect(tool.keywords, contains('png'));
    expect(tool.keywords, contains('webp'));
    expect(tool.category, PdfToolCategory.organize);
  });

  test('PdfToolType.ocrSearchablePdf has correct metadata and keywords', () {
    final tool = PdfToolType.ocrSearchablePdf;
    expect(tool.title, 'OCR Searchable PDF');
    expect(tool.badge, 'OCR');
    expect(tool.keywords, contains('ocr'));
    expect(tool.keywords, contains('searchable'));
    expect(tool.keywords, contains('ctrl+f'));
    expect(tool.category, PdfToolCategory.edit);
  });
}
