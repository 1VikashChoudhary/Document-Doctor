import 'dart:io';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import '../../../core/services/file_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/file_utils.dart';

class DropTargetZone extends StatefulWidget {
  final Function(List<String> paths) onFilesDropped;
  final String title;
  final String subtitle;
  final IconData icon;
  final bool showFolderButton;
  final bool isCompact;

  const DropTargetZone({
    super.key,
    required this.onFilesDropped,
    this.title = 'Drag & Drop Images Here',
    this.subtitle = 'Supports JPG, PNG, WEBP, BMP, GIF, TIFF, and more',
    this.icon = Icons.cloud_upload_outlined,
    this.showFolderButton = true,
    this.isCompact = false,
  });

  @override
  State<DropTargetZone> createState() => _DropTargetZoneState();
}

class _DropTargetZoneState extends State<DropTargetZone> {
  bool _isDragging = false;

  void _handleDropFiles(List<String> paths) {
    final validPaths = paths.where((p) {
      if (FileUtils.isImageFile(p) || FileUtils.isPdfFile(p)) {
        return true;
      }
      return false;
    }).toList();

    if (validPaths.isNotEmpty) {
      widget.onFilesDropped(validPaths);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final childWidget = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: EdgeInsets.symmetric(
        horizontal: 24,
        vertical: widget.isCompact ? 24 : 40,
      ),
      decoration: BoxDecoration(
        color: _isDragging
            ? AppColors.primaryBlue.withOpacity(0.08)
            : (isDark ? AppColors.darkSurfaceSecondary : AppColors.lightSurfaceSecondary),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _isDragging
              ? AppColors.primaryBlue
              : (isDark ? AppColors.darkBorder : AppColors.lightBorder),
          width: _isDragging ? 2.0 : 1.5,
          strokeAlign: BorderSide.strokeAlignInside,
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _isDragging
                    ? AppColors.primaryBlue.withOpacity(0.2)
                    : (isDark ? Colors.white10 : Colors.black.withOpacity(0.04)),
                shape: BoxShape.circle,
              ),
              child: Icon(
                widget.icon,
                size: widget.isCompact ? 28 : 42,
                color: _isDragging ? AppColors.primaryBlue : theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              widget.title,
              style: TextStyle(
                fontSize: widget.isCompact ? 16 : 18,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              widget.subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: theme.colorScheme.onSurface.withOpacity(0.6),
              ),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                ElevatedButton.icon(
                  onPressed: () async {
                    final files = await FileService.pickImages();
                    if (files.isNotEmpty) {
                      widget.onFilesDropped(files);
                    }
                  },
                  icon: const Icon(Icons.file_open_outlined, size: 18),
                  label: const Text('Browse Files'),
                ),
                if (widget.showFolderButton &&
                    (Platform.isWindows || Platform.isLinux || Platform.isMacOS || Platform.isAndroid))
                  OutlinedButton.icon(
                    onPressed: () async {
                      final files = await FileService.pickImagesFromFolder();
                      if (files.isNotEmpty) {
                        widget.onFilesDropped(files);
                      }
                    },
                    icon: const Icon(Icons.folder_open_outlined, size: 18),
                    label: const Text('Browse Folder'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );

    return DropTarget(
      onDragEntered: (_) => setState(() => _isDragging = true),
      onDragExited: (_) => setState(() => _isDragging = false),
      onDragDone: (details) {
        setState(() => _isDragging = false);
        final paths = details.files.map((e) => e.path).toList();
        _handleDropFiles(paths);
      },
      child: childWidget,
    );
  }
}
