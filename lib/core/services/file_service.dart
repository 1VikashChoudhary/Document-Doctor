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
  /// Picks multiple image files using the native file picker
  static Future<List<String>> pickImages() async {
    try {
      await PermissionService.requestStoragePermission();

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

  /// Picks a single image file
  static Future<String?> pickSingleImage() async {
    try {
      await PermissionService.requestStoragePermission();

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

  /// Picks one or more PDF files
  static Future<List<String>> pickPdfFiles({bool allowMultiple = true}) async {
    try {
      await PermissionService.requestStoragePermission();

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

  /// Gets the default application output directory (Documents/ImageToPdf or Downloads)
  static Future<String> getDefaultOutputDirectory() async {
    try {
      Directory? dir;
      if (Platform.isAndroid) {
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
