import 'dart:io';
import 'package:permission_handler/permission_handler.dart';

class PermissionService {
  /// Requests storage/media access where strictly needed (e.g. legacy folder scans).
  /// Correctly handles Android 14+ "Allow limited access" (PermissionStatus.limited).
  static Future<bool> requestStoragePermission() async {
    if (!Platform.isAndroid) {
      // Desktop platforms handle permissions via OS file dialogs
      return true;
    }

    try {
      // Android 14+ support: both isGranted and isLimited represent user authorization
      final photoStatus = await Permission.photos.status;
      if (photoStatus.isGranted || photoStatus.isLimited) {
        return true;
      }

      // Android 12 and below storage permission check
      final storageStatus = await Permission.storage.status;
      if (storageStatus.isGranted || storageStatus.isLimited) {
        return true;
      }

      // Request photos permission (Android 13+)
      final reqPhotos = await Permission.photos.request();
      if (reqPhotos.isGranted || reqPhotos.isLimited) {
        return true;
      }

      // Fallback request for Android 12 and below
      final reqStorage = await Permission.storage.request();
      return reqStorage.isGranted || reqStorage.isLimited;
    } catch (_) {
      return true;
    }
  }
}
