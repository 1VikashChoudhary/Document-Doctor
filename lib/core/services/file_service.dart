import 'dart:io';
import 'package:file_picker/file_picker.dart';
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
  /// - Desktop (Windows, macOS, Linux): Downloads/ImageToPdf_Output
  /// - Mobile (Android): Public Download/ImageToPdf (if writable) or app-specific external storage
  /// - Fallback: Documents/ImageToPdf_Output or Temporary directory
  static Future<String> getDefaultOutputDirectory() async {
    try {
      Directory? dir;

      if (Platform.isAndroid) {
        // 1. Try public Download folder (/storage/emulated/0/Download/ImageToPdf) first
        try {
          const publicDownloadPath = '/storage/emulated/0/Download';
          final publicDownloadDir = Directory(publicDownloadPath);
          if (publicDownloadDir.existsSync()) {
            final targetDir = Directory(p.join(publicDownloadPath, 'ImageToPdf'));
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

      final outDir = Directory(p.join(dir.path, 'ImageToPdf_Output'));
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

  /// Calculates total size of all temporary cache files in bytes
  static Future<int> getCacheSizeBytes() async {
    int total = 0;
    try {
      final tempDir = await getTemporaryDirectory();
      if (tempDir.existsSync()) {
        final entities = tempDir.listSync(recursive: true, followLinks: false);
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

  /// Cleans all temporary files, isolate intermediate files, and FilePicker cached buffers
  static Future<int> clearAllCache() async {
    int bytesFreed = 0;
    try {
      // 1. Clear native FilePicker temporary file cache
      try {
        await FilePicker.clearTemporaryFiles();
      } catch (_) {}

      // 2. Clear application temporary directory
      final tempDir = await getTemporaryDirectory();
      if (tempDir.existsSync()) {
        final entities = tempDir.listSync(recursive: false, followLinks: false);
        for (final entity in entities) {
          try {
            if (entity is File) {
              bytesFreed += entity.lengthSync();
              entity.deleteSync();
            } else if (entity is Directory) {
              bytesFreed += _getDirectorySize(entity);
              entity.deleteSync(recursive: true);
            }
          } catch (_) {}
        }
      }
    } catch (_) {}
    return bytesFreed;
  }

  /// Helper to calculate directory byte size recursively
  static int _getDirectorySize(Directory dir) {
    int size = 0;
    try {
      final entities = dir.listSync(recursive: true, followLinks: false);
      for (final entity in entities) {
        if (entity is File) {
          try {
            size += entity.lengthSync();
          } catch (_) {}
        }
      }
    } catch (_) {}
    return size;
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
    final tempDir = Directory(p.join(tempBase.path, 'imagetopdf_temp'));
    if (!tempDir.existsSync()) {
      tempDir.createSync(recursive: true);
    }
    return tempDir.path;
  }

  /// Cleans up temporary processing files
  static Future<void> cleanTempProcessingDirectory() async {
    try {
      final tempBase = await getTemporaryDirectory();
      final tempDir = Directory(p.join(tempBase.path, 'imagetopdf_temp'));
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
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
    if (normalized.contains('/Download') ||
        normalized.endsWith('/Download') ||
        normalized.endsWith('/Downloads')) {
      return 'Downloads / ImageToPdf';
    } else if (normalized.contains('/Android/data/')) {
      return 'App Storage / ImageToPdf';
    } else if (normalized.contains('/Documents') ||
        normalized.endsWith('/Documents')) {
      return 'Documents / ImageToPdf';
    } else if (normalized.contains('/Pictures') ||
        normalized.endsWith('/Pictures')) {
      return 'Pictures / ImageToPdf';
    }
    return p.basename(dirPath);
  }

  /// Opens folder containing the file
  static Future<void> openDirectory(String folderPath) async {
    if (Directory(folderPath).existsSync()) {
      await OpenFilex.open(folderPath);
    }
  }

  /// Shares file using native share sheet
  static Future<void> shareFile(String filePath, {String? text}) async {
    if (File(filePath).existsSync()) {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(filePath)],
          text: text ?? 'Generated with Image to PDF',
        ),
      );
    }
  }
}
