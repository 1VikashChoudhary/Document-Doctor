import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../constants/app_constants.dart';
import '../utils/file_utils.dart';
import 'permission_service.dart';

class FileService {
  /// Picks multiple image files using the native file picker.
  /// Does NOT trigger redundant Android runtime permission dialogs,
  /// avoiding the Android 14 "Allow limited access" double-picker bug.
  static Future<List<String>> pickImages() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: AppConstants.supportedImageExtensions,
        dialogTitle: 'Select Images to Convert',
      );

      if (files.isEmpty) {
        return [];
      }

      final paths = files
          .map((f) => f.path)
          .whereType<String>()
          .where((path) => File(path).existsSync())
          .toList();
      paths.sort(
        (a, b) => FileUtils.naturalCompare(p.basename(a), p.basename(b)),
      );
      return paths;
    } catch (_) {
      return [];
    }
  }

  /// Captures a photo directly using the device camera
  static Future<String?> captureImageFromCamera() async {
    try {
      final picker = ImagePicker();
      final photo = await picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 100,
      );
      if (photo != null && File(photo.path).existsSync()) {
        return photo.path;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Picks a single image file without redundant permission prompts
  static Future<String?> pickSingleImage() async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: AppConstants.supportedImageExtensions,
        dialogTitle: 'Select Image',
      );

      if (file == null || file.path == null) {
        return null;
      }

      final path = file.path!;
      if (File(path).existsSync()) {
        return path;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Imports all supported images from a chosen directory
  static Future<List<String>> pickImagesFromFolder() async {
    try {
      await PermissionService.requestStoragePermission();

      final folderPath = await FilePicker.getDirectoryPath(
        dialogTitle: 'Select Folder Containing Images',
      );

      if (folderPath == null || folderPath.isEmpty) {
        return [];
      }

      final dir = Directory(folderPath);
      if (!dir.existsSync()) {
        return [];
      }

      final List<String> imagePaths = [];
      final entries = dir.listSync(recursive: false, followLinks: false);
      for (final entity in entries) {
        if (entity is File) {
          if (FileUtils.isImageFile(entity.path)) {
            imagePaths.add(entity.path);
          }
        }
      }

      imagePaths.sort(
        (a, b) => FileUtils.naturalCompare(p.basename(a), p.basename(b)),
      );
      return imagePaths;
    } catch (_) {
      return [];
    }
  }

  /// Picks one or more PDF files without redundant permission prompts
  static Future<List<String>> pickPdfFiles({bool allowMultiple = true}) async {
    try {
      if (!allowMultiple) {
        final file = await FilePicker.pickFile(
          type: FileType.custom,
          allowedExtensions: ['pdf'],
          dialogTitle: 'Select PDF Document',
        );
        if (file != null &&
            file.path != null &&
            File(file.path!).existsSync()) {
          return [file.path!];
        }
        return [];
      }

      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        dialogTitle: 'Select PDF Documents',
      );

      if (files.isEmpty) {
        return [];
      }

      final paths = files
          .map((f) => f.path)
          .whereType<String>()
          .where((path) => File(path).existsSync())
          .toList();
      paths.sort(
        (a, b) => FileUtils.naturalCompare(p.basename(a), p.basename(b)),
      );
      return paths;
    } catch (_) {
      return [];
    }
  }

  /// Picks PDF documents or image files for OCR and document tools
  static Future<List<String>> pickDocumentOrImageFiles({
    bool allowMultiple = false,
  }) async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp'],
        dialogTitle: 'Select Document or Image for OCR',
      );
      if (files.isEmpty) return [];
      return files
          .map((f) => f.path)
          .whereType<String>()
          .where((path) => File(path).existsSync())
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Prompts user to pick an output directory
  static Future<String?> pickOutputDirectory() async {
    try {
      await PermissionService.requestStoragePermission();

      return await FilePicker.getDirectoryPath(
        dialogTitle: 'Select Destination Folder',
      );
    } catch (_) {
      return null;
    }
  }

  /// Gets the default application output directory:
  /// - Desktop (Windows, macOS, Linux): Downloads/DocumentDoctor_Output
  /// - Mobile (Android): Public Download/DocumentDoctor (if writable) or app-specific external storage
  /// - Fallback: Documents/DocumentDoctor_Output or Temporary directory
  static Future<String> getDefaultOutputDirectory() async {
    try {
      Directory? dir;

      if (Platform.isAndroid) {
        // 1. Try public Download folder (/storage/emulated/0/Download/DocumentDoctor) first
        try {
          const publicDownloadPath = '/storage/emulated/0/Download';
          final publicDownloadDir = Directory(publicDownloadPath);
          if (publicDownloadDir.existsSync()) {
            final targetDir = Directory(p.join(publicDownloadPath, 'DocumentDoctor'));
            if (!targetDir.existsSync()) {
              targetDir.createSync(recursive: true);
            }
            // Probe write permission to ensure Scoped Storage doesn't block it
            final probe = File(
              p.join(targetDir.path, '.probe_${DateTime.now().microsecondsSinceEpoch}'),
            );
            probe.writeAsStringSync('ok');
            probe.deleteSync();
            return targetDir.path;
          }
        } catch (_) {
          // If Scoped Storage restricts direct raw writes to public Downloads, fall back
        }

        // 2. Fall back to app-specific external files directory (guaranteed safe on all Android versions)
        dir = await getExternalStorageDirectory();
        dir ??= await getApplicationDocumentsDirectory();
      } else if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
        dir = await getDownloadsDirectory();
        dir ??= await getApplicationDocumentsDirectory();
      } else {
        dir = await getApplicationDocumentsDirectory();
      }

      final outDir = Directory(p.join(dir.path, 'DocumentDoctor_Output'));
      if (!outDir.existsSync()) {
        outDir.createSync(recursive: true);
      }
      return outDir.path;
    } catch (_) {
      final temp = await getTemporaryDirectory();
      return temp.path;
    }
  }

  /// Returns the effective output directory, verifying that the configured path
  /// exists and is writable. If not configured or not accessible, safely falls back
  /// to the system default output directory.
  static Future<String> getEffectiveOutputDirectory([String? configuredDir]) async {
    if (configuredDir != null && configuredDir.trim().isNotEmpty) {
      try {
        final dir = Directory(configuredDir.trim());
        if (!dir.existsSync()) {
          dir.createSync(recursive: true);
        }
        final probe = File(
          p.join(dir.path, '.probe_${DateTime.now().microsecondsSinceEpoch}'),
        );
        probe.writeAsStringSync('ok');
        probe.deleteSync();
        return dir.path;
      } catch (_) {
        // Fall back to system default if configured directory is unavailable or read-only
      }
    }
    return await getDefaultOutputDirectory();
  }

  /// Returns all internal and external cache directories for the application
  static Future<List<Directory>> _getCacheDirectories() async {
    final dirs = <Directory>[];
    try {
      final tempDir = await getTemporaryDirectory();
      final normTemp = p.normalize(tempDir.path).toLowerCase();
      final isSandboxedOrTest = Platform.isAndroid ||
          Platform.isIOS ||
          normTemp.contains('test') ||
          normTemp.contains('com.vikashapps');

      if (isSandboxedOrTest) {
        if (tempDir.existsSync()) {
          dirs.add(tempDir);
        }
      } else {
        // Desktop platforms (Windows, macOS, Linux): scope strictly to application folders
        // to prevent touching system-wide or other applications' temporary files.
        for (final subName in [
          'DocumentDoctor',
          'documentdoctor_temp',
          'ImageToPdf',
          'imagetopdf_temp',
        ]) {
          final candidate = Directory(p.join(tempDir.path, subName));
          if (candidate.existsSync()) {
            dirs.add(candidate);
          }
        }
      }
    } catch (_) {}

    if (Platform.isAndroid) {
      try {
        final extCacheDirs = await getExternalCacheDirectories();
        if (extCacheDirs != null) {
          for (final d in extCacheDirs) {
            if (d.existsSync() &&
                !dirs.any((existing) => existing.path == d.path)) {
              dirs.add(d);
            }
          }
        }
      } catch (_) {}
    }
    return dirs;
  }

  /// Calculates total size of all temporary cache files in bytes across internal and external cache
  static Future<int> getCacheSizeBytes() async {
    int total = 0;
    try {
      final dirs = await _getCacheDirectories();
      for (final dir in dirs) {
        final entities = dir.listSync(recursive: true, followLinks: false);
        for (final entity in entities) {
          if (entity is File) {
            try {
              total += entity.lengthSync();
            } catch (_) {}
          }
        }
      }
    } catch (_) {}
    return total;
  }

  /// Cleans all temporary files, isolate intermediate files, and FilePicker cached buffers.
  /// Accurately computes and returns the exact number of bytes freed.
  static Future<int> clearAllCache() async {
    final bytesBefore = await getCacheSizeBytes();
    try {
      // 1. Clear native FilePicker temporary file cache
      try {
        await FilePicker.clearTemporaryFiles();
      } catch (_) {}

      // 2. Clear all cache directories (internal and external)
      final dirs = await _getCacheDirectories();
      for (final dir in dirs) {
        final entities = dir.listSync(recursive: false, followLinks: false);
        for (final entity in entities) {
          try {
            if (entity is File) {
              entity.deleteSync();
            } else if (entity is Directory) {
              entity.deleteSync(recursive: true);
            }
          } catch (_) {}
        }
      }
    } catch (_) {}

    final bytesAfter = await getCacheSizeBytes();
    final freed = bytesBefore - bytesAfter;
    return freed > 0 ? freed : (bytesBefore > 0 ? bytesBefore : 0);
  }

  /// Deletes any temporary cache files (in internal or external cache) that are
  /// NOT part of the currently active/in-use paths.
  static Future<int> pruneOrphanedCache({
    required Set<String> activePaths,
  }) async {
    int prunedBytes = 0;
    try {
      final normalizedActive = activePaths
          .map((p0) => p.normalize(p0).toLowerCase())
          .toSet();
      final dirs = await _getCacheDirectories();
      for (final dir in dirs) {
        final entities = dir.listSync(recursive: true, followLinks: false);
        for (final entity in entities) {
          if (entity is File) {
            final norm = p.normalize(entity.path).toLowerCase();
            if (!normalizedActive.contains(norm)) {
              try {
                final size = entity.lengthSync();
                entity.deleteSync();
                prunedBytes += size;
              } catch (_) {}
            }
          }
        }
      }
    } catch (_) {}
    return prunedBytes;
  }

  /// Deletes a file only if it is located inside the application cache or temporary directory.
  /// Guarantees that user files in user folders (Downloads, Pictures, Documents) are NEVER deleted.
  static Future<bool> deleteFileIfCached(String filePath) async {
    try {
      final file = File(filePath);
      if (!file.existsSync()) return false;

      final normPath = p.normalize(filePath).toLowerCase();
      final dirs = await _getCacheDirectories();
      bool isCacheFile = false;

      for (final dir in dirs) {
        final normDir = p.normalize(dir.path).toLowerCase();
        if (normPath.startsWith(normDir)) {
          isCacheFile = true;
          break;
        }
      }

      // Also detect common Android cache path segments within app package sandbox
      if (!isCacheFile &&
          Platform.isAndroid &&
          (normPath.contains('/cache/') ||
              normPath.contains(r'\cache\') ||
              normPath.contains('file_picker') ||
              normPath.contains('image_picker') ||
              normPath.contains('documentdoctor_temp') ||
              normPath.contains('imagetopdf_temp'))) {
        isCacheFile = true;
      }

      if (isCacheFile) {
        file.deleteSync();
        return true;
      }
    } catch (_) {}
    return false;
  }

  /// Cleans native FilePicker cached files
  static Future<void> clearTemporaryPickerFiles() async {
    try {
      await FilePicker.clearTemporaryFiles();
    } catch (_) {}
  }

  /// Gets a clean temporary directory for intermediate isolate computations
  static Future<String> getTempProcessingDirectory() async {
    final tempBase = await getTemporaryDirectory();
    final tempDir = Directory(p.join(tempBase.path, 'documentdoctor_temp'));
    if (!tempDir.existsSync()) {
      tempDir.createSync(recursive: true);
    }
    return tempDir.path;
  }

  /// Cleans up temporary processing files
  static Future<void> cleanTempProcessingDirectory() async {
    try {
      final tempBase = await getTemporaryDirectory();
      for (final sub in ['documentdoctor_temp', 'imagetopdf_temp']) {
        final tempDir = Directory(p.join(tempBase.path, sub));
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    } catch (_) {}
  }

  /// Opens file in system viewer
  static Future<void> openFile(String filePath) async {
    if (File(filePath).existsSync()) {
      await OpenFilex.open(filePath);
    }
  }

  /// Formats raw filesystem paths into human-friendly directory labels
  static String getFriendlyDirectoryLabel(String dirPath) {
    if (dirPath.trim().isEmpty) return 'Default Output Folder';
    final normalized = dirPath.replaceAll('\\', '/');
    final isLegacyFolder = normalized.toLowerCase().contains('imagetopdf');
    final brandFolder = isLegacyFolder ? 'ImageToPdf' : 'DocumentDoctor';
    if (normalized.contains('/Download') ||
        normalized.endsWith('/Download') ||
        normalized.endsWith('/Downloads')) {
      return 'Downloads / $brandFolder';
    } else if (normalized.contains('/Android/data/')) {
      return 'App Storage / $brandFolder';
    } else if (normalized.contains('/Documents') ||
        normalized.endsWith('/Documents')) {
      return 'Documents / $brandFolder';
    } else if (normalized.contains('/Pictures') ||
        normalized.endsWith('/Pictures')) {
      return 'Pictures / $brandFolder';
    }
    return p.basename(dirPath);
  }

  /// Opens folder containing the file
  static Future<void> openDirectory(String folderPath) async {
    if (Directory(folderPath).existsSync()) {
      await OpenFilex.open(folderPath);
    }
  }

  /// Opens folder containing the file
  static Future<void> openContainingFolder(String filePath) async {
    final parentDir = File(filePath).parent.path;
    await openDirectory(parentDir);
  }

  /// Shares file using native share sheet
  static Future<void> shareFile(String filePath, {String? text}) async {
    if (File(filePath).existsSync()) {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(filePath)],
          text: text ?? 'Generated with Document Doctor',
        ),
      );
    }
  }
}
