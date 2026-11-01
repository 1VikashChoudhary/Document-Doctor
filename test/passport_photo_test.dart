import 'package:flutter_test/flutter_test.dart';
import 'package:image_to_pdf/features/passport_photo/domain/models/passport_preset.dart';

void main() {
  group('PassportPreset Tests', () {
    test('Calculates Indian passport pixel dimensions correctly at 300 & 600 DPI', () {
      final preset = PassportPreset.defaultPresets.firstWhere(
        (p) => p.id == 'india_passport',
      );
      expect(preset.widthMm, 35.0);
      expect(preset.heightMm, 45.0);

      // 35mm @ 300 DPI = 413 px, 45mm @ 300 DPI = 531 px
      expect(preset.getWidthPx(300), 413);
      expect(preset.getHeightPx(300), 531);

      // 35mm @ 600 DPI = 827 px, 45mm @ 600 DPI = 1063 px
      expect(preset.getWidthPx(600), 827);
      expect(preset.getHeightPx(600), 1063);
    });

    test('Calculates US Visa 2x2 inch dimensions correctly at 300 & 600 DPI', () {
      final preset = PassportPreset.defaultPresets.firstWhere(
        (p) => p.id == 'us_visa_passport',
      );
      expect(preset.widthMm, 50.8);
      expect(preset.heightMm, 50.8);

      // 2 inches @ 300 DPI = 600 px
      expect(preset.getWidthPx(300), 600);
      expect(preset.getHeightPx(300), 600);

      // 2 inches @ 600 DPI = 1200 px
      expect(preset.getWidthPx(600), 1200);
      expect(preset.getHeightPx(600), 1200);
    });

    test('Paper grid calculation fits multiple photos on 4x6 4R paper', () {
      final paper4R = PaperSizePreset.defaultPaperSizes.firstWhere(
        (p) => p.id == 'photo_4r',
      );
      final indiaPreset = PassportPreset.defaultPresets.firstWhere(
        (p) => p.id == 'india_passport',
      );

      final grid = paper4R.calculateGrid(
        photoWidthMm: indiaPreset.widthMm,
        photoHeightMm: indiaPreset.heightMm,
      );

      // 4x6" should accommodate at least 6 to 8 Indian passport photos
      expect(grid.totalPhotos, greaterThanOrEqualTo(6));
      expect(grid.cols, greaterThan(0));
      expect(grid.rows, greaterThan(0));
    });

    test('Paper grid calculation fits 30+ photos on A4 sheet', () {
      final a4 = PaperSizePreset.defaultPaperSizes.firstWhere(
        (p) => p.id == 'sheet_a4',
      );
      final indiaPreset = PassportPreset.defaultPresets.firstWhere(
        (p) => p.id == 'india_passport',
      );

      final grid = a4.calculateGrid(
        photoWidthMm: indiaPreset.widthMm,
        photoHeightMm: indiaPreset.heightMm,
      );

      // A4 should hold 30+ standard passport photos
      expect(grid.totalPhotos, greaterThanOrEqualTo(30));
    });

    test('Single photo mode returns 1 photo count', () {
      final single = PaperSizePreset.defaultPaperSizes.firstWhere(
        (p) => p.id == 'single_photo',
      );
      final grid = single.calculateGrid(
        photoWidthMm: 35.0,
        photoHeightMm: 45.0,
      );
      expect(grid.totalPhotos, 1);
      expect(grid.cols, 1);
      expect(grid.rows, 1);
    });
  });
}
