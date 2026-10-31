import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_to_pdf/core/models/app_image_file.dart';
import 'package:image_to_pdf/features/image_resizer/domain/models/resizer_config.dart';
import 'package:image_to_pdf/features/image_resizer/domain/services/image_resizer_service.dart';

void main() {
  late Directory tempDir;

  setUpAll(() {
    tempDir = Directory.systemTemp.createTempSync('imagetopdf_resize_test_');
  });

  tearDownAll(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test(
    'Image resizing: exact dimensions, aspect ratio lock, and sharpening',
    () async {
      final image = img.Image(width: 800, height: 400);
      img.fill(image, color: img.ColorRgb8(50, 100, 150));
      final jpgBytes = img.encodeJpg(image);
      final srcFile = File('${tempDir.path}/resize_src.jpg');
      srcFile.writeAsBytesSync(jpgBytes);

      final appFile = AppImageFile(
        id: 'resize_src',
        path: srcFile.path,
        name: 'resize_src.jpg',
        sizeBytes: jpgBytes.length,
        width: 800,
        height: 400,
        format: 'jpg',
      );

      // Resize to width: 400 (aspect ratio lock should make height 200)
      final res = await ImageResizerService.resizeImage(
        imageFile: appFile,
        config: const ResizerConfig(
          mode: ResizeMode.exactDimensions,
          targetWidth: 400,
          targetHeight: 300,
          lockAspectRatio: true,
          sharpenAfterResize: true,
        ),
        outputDirectory: tempDir.path,
      );

      expect(res.isSuccess, true);
      expect(res.newWidth, 400);
      expect(res.newHeight, 200);
      expect(File(res.outputPath).existsSync(), true);

      // Verify output image dimensions with image decoder
      final decoded = img.decodeImage(File(res.outputPath).readAsBytesSync());
      expect(decoded != null, true);
      expect(decoded!.width, 400);
      expect(decoded.height, 200);
    },
  );
}
