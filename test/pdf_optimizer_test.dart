import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_to_pdf/core/models/app_image_file.dart';
import 'package:image_to_pdf/features/image_to_pdf/domain/models/pdf_creation_config.dart';
import 'package:image_to_pdf/features/image_to_pdf/domain/services/pdf_creation_service.dart';

void main() {
  late Directory tempDir;

  setUpAll(() {
    tempDir = Directory.systemTemp.createTempSync('imagetopdf_test_');
  });

  tearDownAll(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test(
    'Target Size PDF Optimizer strictly respects target file size limit',
    () async {
      // 1. Generate 2 synthetic test images with complex gradients (larger file size)
      final List<AppImageFile> images = [];
      for (int i = 0; i < 2; i++) {
        final image = img.Image(width: 600, height: 600);
        for (int y = 0; y < 600; y++) {
          for (int x = 0; x < 600; x++) {
            image.setPixelRgb(
              x,
              y,
              (x + i * 50) % 256,
              (y * 2) % 256,
              ((x + y) * 3) % 256,
            );
          }
        }
        final jpgBytes = img.encodeJpg(image, quality: 95);
        final file = File('${tempDir.path}/test_img_$i.jpg');
        file.writeAsBytesSync(jpgBytes);

        images.add(
          AppImageFile(
            id: 'test_$i',
            path: file.path,
            name: 'test_img_$i.jpg',
            sizeBytes: jpgBytes.length,
            width: 600,
            height: 600,
            format: 'jpg',
          ),
        );
      }

      final totalInputBytes = images.fold<int>(
        0,
        (sum, e) => sum + e.sizeBytes,
      );
      expect(totalInputBytes > 50000, true);

      // 2. Set target of 80 KB
      const targetKb = 80;
      const targetBytes = targetKb * 1024;
      final outPath = '${tempDir.path}/optimized_target_80kb.pdf';

      final result = await PdfCreationService.createPdf(
        images: images,
        config: const PdfCreationConfig(
          compressionMode: PdfCompressionMode.targetSize,
          targetSizeKb: targetKb,
        ),
        outputPath: outPath,
      );

      // 3. Verify actual disk file exists and is <= target size
      final outFile = File(outPath);
      expect(outFile.existsSync(), true);
      final diskSize = outFile.lengthSync();

      expect(result.isSuccess, true);
      expect(result.finalSizeBytes, diskSize);
      expect(result.targetAchieved, true);
      expect(
        diskSize <= targetBytes,
        true,
        reason:
            'Actual disk size ($diskSize bytes) must not exceed target ($targetBytes bytes)',
      );
    },
  );

  test(
    'Scenario C: Input smaller than target preserves quality without inflating',
    () async {
      final image = img.Image(width: 150, height: 150);
      img.fill(image, color: img.ColorRgb8(20, 180, 50));
      final jpgBytes = img.encodeJpg(image, quality: 85);
      final file = File('${tempDir.path}/small_img.jpg');
      file.writeAsBytesSync(jpgBytes);

      final images = [
        AppImageFile(
          id: 'small_1',
          path: file.path,
          name: 'small_img.jpg',
          sizeBytes: jpgBytes.length,
          width: 150,
          height: 150,
          format: 'jpg',
        ),
      ];

      final outPath = '${tempDir.path}/small_target_test.pdf';
      final result = await PdfCreationService.createPdf(
        images: images,
        config: const PdfCreationConfig(
          compressionMode: PdfCompressionMode.targetSize,
          targetSizeKb: 5120, // 5 MB target for ~3 KB file
        ),
        outputPath: outPath,
      );

      expect(result.isSuccess, true);
      expect(result.targetAchieved, true);
      expect(result.finalSizeBytes < 100000, true); // Stays small
    },
  );
}
