import 'dart:io';
import 'package:flutter/material.dart';
import '../../../core/models/app_image_file.dart';
import '../../../core/utils/file_utils.dart';
import 'metric_badge.dart';

class ImagePreviewDialog extends StatelessWidget {
  final AppImageFile imageFile;
  final VoidCallback? onRotateLeft;
  final VoidCallback? onRotateRight;
  final VoidCallback? onDelete;

  const ImagePreviewDialog({
    super.key,
    required this.imageFile,
    this.onRotateLeft,
    this.onRotateRight,
    this.onDelete,
  });

  static Future<void> show(
    BuildContext context, {
    required AppImageFile imageFile,
    VoidCallback? onRotateLeft,
    VoidCallback? onRotateRight,
    VoidCallback? onDelete,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => ImagePreviewDialog(
        imageFile: imageFile,
        onRotateLeft: onRotateLeft,
        onRotateRight: onRotateRight,
        onDelete: onDelete,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900, maxHeight: 750),
        child: Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF131A26) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [
              BoxShadow(
                color: Colors.black38,
                blurRadius: 24,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            children: [
              // Header
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 16,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            imageFile.name,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 8,
                            children: [
                              MetricBadge(
                                label: imageFile.format.toUpperCase(),
                              ),
                              MetricBadge(
                                label: FileUtils.formatBytes(
                                  imageFile.sizeBytes,
                                ),
                              ),
                              if (imageFile.width > 0 && imageFile.height > 0)
                                MetricBadge(
                                  label:
                                      '${imageFile.width} × ${imageFile.height} px',
                                ),
                              if (imageFile.rotationDegrees != 0)
                                MetricBadge(
                                  label: '${imageFile.rotationDegrees}°',
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(context).pop(),
                      tooltip: 'Close',
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),

              // Image Content Area
              Expanded(
                child: Container(
                  width: double.infinity,
                  color: isDark
                      ? const Color(0xFF090D14)
                      : const Color(0xFFF1F5F9),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(16),
                  child: InteractiveViewer(
                    minScale: 0.5,
                    maxScale: 4.0,
                    child: RotatedBox(
                      quarterTurns: (imageFile.rotationDegrees ~/ 90) % 4,
                      child:
                          imageFile.thumbnailBytes != null &&
                              !File(imageFile.path).existsSync()
                          ? Image.memory(
                              imageFile.thumbnailBytes!,
                              fit: BoxFit.contain,
                            )
                          : Image.file(
                              File(imageFile.path),
                              fit: BoxFit.contain,
                              errorBuilder: (ctx, err, stack) {
                                return Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(
                                      Icons.broken_image_outlined,
                                      size: 64,
                                      color: Colors.redAccent,
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'Failed to display preview: $err',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ],
                                );
                              },
                            ),
                    ),
                  ),
                ),
              ),

              const Divider(height: 1),
              // Footer toolbar
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        if (onRotateLeft != null)
                          OutlinedButton.icon(
                            onPressed: onRotateLeft,
                            icon: const Icon(Icons.rotate_left, size: 18),
                            label: const Text('Rotate Left (90°)'),
                          ),
                        const SizedBox(width: 8),
                        if (onRotateRight != null)
                          OutlinedButton.icon(
                            onPressed: onRotateRight,
                            icon: const Icon(Icons.rotate_right, size: 18),
                            label: const Text('Rotate Right (90°)'),
                          ),
                      ],
                    ),
                    if (onDelete != null)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.red,
                        ),
                        onPressed: () {
                          Navigator.of(context).pop();
                          onDelete!();
                        },
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: const Text('Remove Image'),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
