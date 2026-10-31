import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_to_pdf/core/models/app_image_file.dart';
import 'package:image_to_pdf/features/image_compressor/domain/models/compressor_config.dart';
import 'package:image_to_pdf/features/image_compressor/domain/services/image_compressor_service.dart';

void main() {
  late Directory tempDir;

  setUpAll(() {
    tempDir = Directory.systemTemp.createTempSync('imagetopdf_compress_test_');
  });

  tearDownAll(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test(
    'Image Compressor strictly guarantees target file size <= target',
    () async {
      // Generate complex test image
      final image = img.Image(width: 600, height: 600);
      for (int y = 0; y < 600; y++) {
        for (int x = 0; x < 600; x++) {
          image.setPixelRgb(
            x,
            y,
            (x * y) % 256,
            (x + y * 2) % 256,
            (x * 3) % 256,
          );
        }
      }
      final rawJpg = img.encodeJpg(image, quality: 95);
      final srcFile = File('${tempDir.path}/compress_src.jpg');
      srcFile.writeAsBytesSync(rawJpg);

      final appFile = AppImageFile(
        id: 'comp_src',
        path: srcFile.path,
        name: 'compress_src.jpg',
        sizeBytes: rawJpg.length,
        width: 600,
        height: 600,
        format: 'jpg',
      );

      // Compress to target size 40 KB
      const targetKb = 40;
      const targetBytes = targetKb * 1024;

      final res = await ImageCompressorService.compressImage(
        imageFile: appFile,
        config: const CompressorConfig(
          mode: CompressMode.targetFileSize,
          targetSizeKb: targetKb,
        ),
        outputDirectory: tempDir.path,
      );

      expect(res.isSuccess, true);
      expect(res.targetAchieved, true);
      final outFile = File(res.outputPath);
      expect(outFile.existsSync(), true);
      final finalSize = outFile.lengthSync();
      expect(
        finalSize <= targetBytes,
        true,
        reason: 'Final size ($finalSize) must be <= target ($targetBytes)',
      );
    },
  );
}
