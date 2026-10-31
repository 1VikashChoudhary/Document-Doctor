import 'dart:io';
import 'package:permission_handler/permission_handler.dart';

class PermissionService {
  static Future<bool> requestStoragePermission() async {
    if (!Platform.isAndroid) {
      // Desktop platforms (Windows, Linux, macOS) handle permissions via OS file dialogs
      return true;
    }

    try {
      // Android 13+ uses READ_MEDIA_IMAGES
      if (await Permission.photos.isGranted) {
        return true;
      }

      final photosStatus = await Permission.photos.request();
      if (photosStatus.isGranted) {
        return true;
      }

      // Fallback for Android 12 and below
      if (await Permission.storage.isGranted) {
        return true;
      }
      final storageStatus = await Permission.storage.request();
      return storageStatus.isGranted;
    } catch (_) {
      return true;
    }
  }
}
