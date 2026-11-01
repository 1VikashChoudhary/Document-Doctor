import 'package:flutter_test/flutter_test.dart';
import 'package:image_to_pdf/features/passport_photo/domain/models/passport_preset.dart';
import 'package:image_to_pdf/features/passport_photo/domain/services/passport_photo_service.dart';
import 'package:image_to_pdf/features/settings/data/settings_controller.dart';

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

    test('PaperSizePreset supports value equality', () {
      const p1 = PaperSizePreset(
        id: 'photo_4r',
        name: '4x6',
        widthMm: 101.6,
        heightMm: 152.4,
        description: 'Test',
      );
      const p2 = PaperSizePreset(
        id: 'photo_4r',
        name: 'Different Name',
        widthMm: 100,
        heightMm: 150,
        description: 'Other',
      );
      expect(p1, equals(p2));
      expect(p1.hashCode, equals(p2.hashCode));
    });

    test('PassportConfig hasColorAdjustments correctly reports adjustment state', () {
      final defaultPreset = PassportPreset.defaultPresets.first;
      final defaultPaper = PaperSizePreset.defaultPaperSizes[1];
      final tone = StudioBackgroundTone.defaultTones.first;

      final configNoAdjust = PassportConfig(
        preset: defaultPreset,
        paperSize: defaultPaper,
        backgroundTone: tone,
        dpi: 300,
        brightness: 0.0,
        contrast: 0.0,
        saturation: 0.0,
        warmth: 0.0,
      );
      expect(configNoAdjust.hasColorAdjustments, isFalse);

      final configWithBrightness = PassportConfig(
        preset: defaultPreset,
        paperSize: defaultPaper,
        backgroundTone: tone,
        dpi: 300,
        brightness: 12.0,
      );
      expect(configWithBrightness.hasColorAdjustments, isTrue);

      final configWithWarmth = PassportConfig(
        preset: defaultPreset,
        paperSize: defaultPaper,
        backgroundTone: tone,
        dpi: 300,
        warmth: -5.0,
      );
      expect(configWithWarmth.hasColorAdjustments, isTrue);
    });

    test('PassportConfig defaults to exporting only High-Res Print Grid Sheet', () {
      final defaultPreset = PassportPreset.defaultPresets.first;
      final defaultPaper = PaperSizePreset.defaultPaperSizes[1]; // 4R sheet
      final tone = StudioBackgroundTone.defaultTones.first;

      final config = PassportConfig(
        preset: defaultPreset,
        paperSize: defaultPaper,
        backgroundTone: tone,
      );

      // Default: only print sheet is generated, optional single photo and PDF are false
      expect(config.exportSinglePhoto, isFalse);
      expect(config.exportPdfSheet, isFalse);
    });

    test('PassportConfig allows opting into single photo and PDF exports', () {
      final defaultPreset = PassportPreset.defaultPresets.first;
      final defaultPaper = PaperSizePreset.defaultPaperSizes[1];
      final tone = StudioBackgroundTone.defaultTones.first;

      final config = PassportConfig(
        preset: defaultPreset,
        paperSize: defaultPaper,
        backgroundTone: tone,
        exportSinglePhoto: true,
        exportPdfSheet: true,
      );

      expect(config.exportSinglePhoto, isTrue);
      expect(config.exportPdfSheet, isTrue);
    });

    test('PassportPhotoResult records both sheet and photo dimensions correctly', () {
      const result = PassportPhotoResult(
        isSuccess: true,
        photoCount: 30,
        photoWidthPx: 413,
        photoHeightPx: 531,
        sheetWidthPx: 2480,
        sheetHeightPx: 3508,
        dpi: 300,
        duration: Duration(milliseconds: 120),
      );

      expect(result.photoCount, 30);
      expect(result.photoWidthPx, 413);
      expect(result.photoHeightPx, 531);
      expect(result.sheetWidthPx, 2480);
      expect(result.sheetHeightPx, 3508);
      expect(result.dpi, 300);
    });

    test('Indian Exam & International presets have exact portal pixel & KB targets', () {
      final sscPhoto = PassportPreset.defaultPresets.firstWhere((p) => p.id == 'upsc_ssc_photo');
      expect(sscPhoto.getWidthPx(300), 200);
      expect(sscPhoto.getHeightPx(300), 230);
      expect(sscPhoto.recommendedKbLimit, 50);
      expect(sscPhoto.dimensionLabel, '200 × 230 px');

      final sscSig = PassportPreset.defaultPresets.firstWhere((p) => p.id == 'ssc_upsc_signature');
      expect(sscSig.getWidthPx(300), 140);
      expect(sscSig.getHeightPx(300), 60);
      expect(sscSig.recommendedKbLimit, 20);
      expect(sscSig.dimensionLabel, '140 × 60 px');

      final dvGreencard = PassportPreset.defaultPresets.firstWhere((p) => p.id == 'us_greencard_dv');
      expect(dvGreencard.getWidthPx(300), 600);
      expect(dvGreencard.getHeightPx(300), 600);
      expect(dvGreencard.recommendedKbLimit, 240);

      final neetPostcard = PassportPreset.defaultPresets.firstWhere((p) => p.id == 'neet_postcard');
      expect(neetPostcard.widthMm, 101.6);
      expect(neetPostcard.heightMm, 152.4);
      expect(neetPostcard.recommendedKbLimit, 200);
    });

    test('PassportConfig supports smart background tone isolation and tolerance', () {
      final defaultPreset = PassportPreset.defaultPresets.first;
      final defaultPaper = PaperSizePreset.defaultPaperSizes[1];
      final tone = StudioBackgroundTone.defaultTones[3]; // Light Blue

      final config = PassportConfig(
        preset: defaultPreset,
        paperSize: defaultPaper,
        backgroundTone: tone,
        isolateBackground: true,
        backgroundTolerance: 32.0,
      );

      expect(config.isolateBackground, isTrue);
      expect(config.backgroundTolerance, 32.0);

      final updated = config.copyWith(backgroundTolerance: 24.0, isolateBackground: false);
      expect(updated.isolateBackground, isFalse);
      expect(updated.backgroundTolerance, 24.0);
    });
  });

  group('AppSettings Passport Paper Size Preference Tests', () {
    test('Defaults to photo_4r paper size', () {
      const settings = AppSettings();
      expect(settings.defaultPassportPaperSize, 'photo_4r');
    });

    test('Serializes and deserializes defaultPassportPaperSize correctly', () {
      final json = const AppSettings(
        defaultPassportPaperSize: 'sheet_a4',
      ).toJson();

      expect(json['defaultPassportPaperSize'], 'sheet_a4');

      final restored = AppSettings.fromJson(json);
      expect(restored.defaultPassportPaperSize, 'sheet_a4');
    });

    test('copyWith updates defaultPassportPaperSize', () {
      const settings = AppSettings();
      final updated = settings.copyWith(defaultPassportPaperSize: 'photo_5r');
      expect(updated.defaultPassportPaperSize, 'photo_5r');
    });
  });
}
