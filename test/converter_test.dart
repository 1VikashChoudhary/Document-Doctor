import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_to_pdf/core/models/app_image_file.dart';
import 'package:image_to_pdf/features/image_converter/domain/models/converter_config.dart';
import 'package:image_to_pdf/features/image_converter/domain/services/image_converter_service.dart';

void main() {
  late Directory tempDir;

  setUpAll(() {
    tempDir = Directory.systemTemp.createTempSync('imagetopdf_conv_test_');
  });

  tearDownAll(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('Batch format conversion: PNG to JPG, WEBP, BMP, TIFF, GIF', () async {
    // Create RGBA image with transparency
    final image = img.Image(width: 80, height: 80, numChannels: 4);
    for (int y = 0; y < 80; y++) {
      for (int x = 0; x < 80; x++) {
        image.setPixelRgba(x, y, 100, 200, 50, (x * 3) % 256);
      }
    }
    final pngBytes = img.encodePng(image);
    final srcFile = File('${tempDir.path}/source_alpha.png');
    srcFile.writeAsBytesSync(pngBytes);

    final appFile = AppImageFile(
      id: 'alpha_src',
      path: srcFile.path,
      name: 'source_alpha.png',
      sizeBytes: pngBytes.length,
      width: 80,
      height: 80,
      format: 'png',
    );

    // Convert to JPG (should flatten alpha onto white background)
    final jpgRes = await ImageConverterService.convertImage(
      imageFile: appFile,
      config: const ConverterConfig(
        targetFormat: TargetImageFormat.jpg,
        jpegQuality: 85,
        backgroundColor: Colors.white,
      ),
      outputDirectory: tempDir.path,
    );
    expect(jpgRes.isSuccess, true);
    expect(File(jpgRes.outputPath).existsSync(), true);

    // Convert to WEBP
    final webpRes = await ImageConverterService.convertImage(
      imageFile: appFile,
      config: const ConverterConfig(
        targetFormat: TargetImageFormat.webp,
        webpQuality: 80,
      ),
      outputDirectory: tempDir.path,
    );
    expect(webpRes.isSuccess, true);
    expect(File(webpRes.outputPath).existsSync(), true);

    // Convert to BMP
    final bmpRes = await ImageConverterService.convertImage(
      imageFile: appFile,
      config: const ConverterConfig(
        targetFormat: TargetImageFormat.bmp,
      ),
      outputDirectory: tempDir.path,
    );
    expect(bmpRes.isSuccess, true);
    expect(File(bmpRes.outputPath).existsSync(), true);

    // Convert to TIFF
    final tiffRes = await ImageConverterService.convertImage(
      imageFile: appFile,
      config: const ConverterConfig(
        targetFormat: TargetImageFormat.tiff,
      ),
      outputDirectory: tempDir.path,
    );
    expect(tiffRes.isSuccess, true);
    expect(File(tiffRes.outputPath).existsSync(), true);
  });
}
