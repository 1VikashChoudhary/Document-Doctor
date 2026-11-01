import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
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
    },
  );
}
