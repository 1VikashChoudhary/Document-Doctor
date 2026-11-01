import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_to_pdf/features/document_scanner/domain/services/document_scanner_service.dart';

void main() {
  test('test smooth B&W Clean and Magic Color filters', () async {
    final file = File(r'C:\Users\vikas\.gemini\antigravity\brain\48b88e04-abb2-4ab9-9f26-09025cd1bc80\.user_uploaded\media_1793549487116_c44192e5.png');
    if (!file.existsSync()) return;

    final resultBw = await DocumentScannerService.scanAndEnhanceDocument(
      DocumentScannerParams(
        inputPath: file.path,
        outputPath: '${Directory.systemTemp.path}/test_bw_enhanced.jpg',
        filter: DocumentScanFilter.blackAndWhite,
        exportAsPdf: false,
      ),
    );

    expect(resultBw.isSuccess, isTrue);
    expect(File(resultBw.outputPath).existsSync(), isTrue);

    final resultMagic = await DocumentScannerService.scanAndEnhanceDocument(
      DocumentScannerParams(
        inputPath: file.path,
        outputPath: '${Directory.systemTemp.path}/test_magic_enhanced.jpg',
        filter: DocumentScanFilter.magicColor,
        exportAsPdf: false,
      ),
    );

    expect(resultMagic.isSuccess, isTrue);
    expect(File(resultMagic.outputPath).existsSync(), isTrue);
  });
}
