import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_to_pdf/features/document_scanner/domain/services/document_scanner_service.dart';

void main() {
  test('verify autoDetectDocument on user image', () async {
    final file = File(r'C:\Users\vikas\.gemini\antigravity\brain\48b88e04-abb2-4ab9-9f26-09025cd1bc80\.user_uploaded\media_1793549487116_c44192e5.png');
    if (!file.existsSync()) return;

    final info = await DocumentScannerService.autoDetectDocument(file.path);

    expect(info.imageWidth, equals(460));
    expect(info.imageHeight, equals(1024));
    expect(info.corners.topLeft.dx, closeTo(0.174, 0.08));
    expect(info.corners.topLeft.dy, closeTo(0.247, 0.08));
    expect(info.corners.topRight.dx, closeTo(0.903, 0.08));
    expect(info.corners.bottomRight.dx, closeTo(0.993, 0.08));
    expect(info.corners.bottomLeft.dx, closeTo(0.181, 0.08));
    expect(info.corners.normalizedArea, greaterThan(0.20));
  });
}
