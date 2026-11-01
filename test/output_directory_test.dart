import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_to_pdf/core/services/file_service.dart';
import 'package:image_to_pdf/core/utils/file_utils.dart';
import 'package:image_to_pdf/features/settings/data/settings_controller.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final tempTestDir = Directory('test_temp_output_dir');

  setUpAll(() {
    if (!tempTestDir.existsSync()) {
      tempTestDir.createSync(recursive: true);
    }

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (MethodCall methodCall) async => tempTestDir.path,
        );
  });

  tearDownAll(() {
    if (tempTestDir.existsSync()) {
      tempTestDir.deleteSync(recursive: true);
    }
  });

  test('getDefaultOutputDirectory creates and returns existing directory', () async {
    final defaultDir = await FileService.getDefaultOutputDirectory();
    expect(defaultDir, isNotEmpty);
    expect(Directory(defaultDir).existsSync(), isTrue);
  });

  test('getEffectiveOutputDirectory uses valid configured directory', () async {
    final customFolder = p.join(tempTestDir.path, 'MyCustomOutput');
    final effective = await FileService.getEffectiveOutputDirectory(customFolder);
    expect(effective, customFolder);
    expect(Directory(customFolder).existsSync(), isTrue);
  });

  test('getEffectiveOutputDirectory falls back to default when empty or null', () async {
    final effectiveNull = await FileService.getEffectiveOutputDirectory(null);
    expect(effectiveNull, isNotEmpty);
    expect(Directory(effectiveNull).existsSync(), isTrue);

    final effectiveEmpty = await FileService.getEffectiveOutputDirectory('   ');
    expect(effectiveEmpty, isNotEmpty);
    expect(Directory(effectiveEmpty).existsSync(), isTrue);
  });

  test('FileUtils.getSafeUniquePath guarantees directory creation', () {
    final subFolder = p.join(tempTestDir.path, 'NestedFolder_${DateTime.now().millisecondsSinceEpoch}');
    expect(Directory(subFolder).existsSync(), isFalse);

    final safePath = FileUtils.getSafeUniquePath(subFolder, 'TestDoc', 'pdf');
    expect(Directory(subFolder).existsSync(), isTrue);
    expect(safePath, p.join(subFolder, 'TestDoc.pdf'));
  });

  test('SettingsNotifier resetOutputDirectory restores default directory', () async {
    final container = ProviderContainer(
      overrides: [
        settingsProvider.overrideWith(
          () => SettingsNotifier(
            const AppSettings(defaultOutputDirectory: '/temporary/custom/path'),
          ),
        ),
      ],
    );

    expect(
      container.read(settingsProvider).defaultOutputDirectory,
      '/temporary/custom/path',
    );

    await container.read(settingsProvider.notifier).resetOutputDirectory();

    final defaultDir = await FileService.getDefaultOutputDirectory();
    expect(container.read(settingsProvider).defaultOutputDirectory, defaultDir);
    container.dispose();
  });

  test('FileService calculates cache size and clears all cache cleanly', () async {
    final cacheFile = File(p.join(tempTestDir.path, 'sample_temp_cache.bin'));
    cacheFile.writeAsBytesSync(List.filled(1024, 0)); // 1 KB

    final sizeBefore = await FileService.getCacheSizeBytes();
    expect(sizeBefore, greaterThanOrEqualTo(1024));

    final freed = await FileService.clearAllCache();
    expect(freed, greaterThanOrEqualTo(1024));

    final sizeAfter = await FileService.getCacheSizeBytes();
    expect(sizeAfter, 0);
  });

  test('FileService pruneOrphanedCache prunes unselected files and keeps active ones', () async {
    final activeFile = File(p.join(tempTestDir.path, 'active_photo.jpg'));
    final orphanFile = File(p.join(tempTestDir.path, 'orphan_old.jpg'));
    activeFile.writeAsBytesSync(List.filled(2048, 1));
    orphanFile.writeAsBytesSync(List.filled(4096, 2));

    expect(activeFile.existsSync(), isTrue);
    expect(orphanFile.existsSync(), isTrue);

    final pruned = await FileService.pruneOrphanedCache(
      activePaths: {activeFile.path},
    );
    expect(pruned, greaterThanOrEqualTo(4096));

    expect(activeFile.existsSync(), isTrue);
    expect(orphanFile.existsSync(), isFalse);

    // Clean up
    await FileService.clearAllCache();
  });

  test('FileService deleteFileIfCached safely deletes cache files only', () async {
    final cachedFile = File(p.join(tempTestDir.path, 'cache_sample.png'));
    cachedFile.writeAsBytesSync(List.filled(512, 0));

    final deleted = await FileService.deleteFileIfCached(cachedFile.path);
    expect(deleted, isTrue);
    expect(cachedFile.existsSync(), isFalse);
  });
}
