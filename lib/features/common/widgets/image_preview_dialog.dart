import 'dart:io';
import 'package:flutter/material.dart';
import '../../../core/models/app_image_file.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/file_utils.dart';
import 'metric_badge.dart';

class ImagePreviewDialog extends StatefulWidget {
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
  State<ImagePreviewDialog> createState() => _ImagePreviewDialogState();
}

class _ImagePreviewDialogState extends State<ImagePreviewDialog> {
  late int _rotationDegrees;
  final TransformationController _transformController =
      TransformationController();

  @override
  void initState() {
    super.initState();
    _rotationDegrees = widget.imageFile.rotationDegrees;
  }

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  void _handleRotateLeft() {
    setState(() {
      _rotationDegrees = (_rotationDegrees - 90) % 360;
      if (_rotationDegrees < 0) _rotationDegrees += 360;
    });
    widget.onRotateLeft?.call();
  }

  void _handleRotateRight() {
    setState(() {
      _rotationDegrees = (_rotationDegrees + 90) % 360;
    });
    widget.onRotateRight?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final img = widget.imageFile;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920, maxHeight: 760),
        child: Container(
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSurface : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.36),
                blurRadius: 28,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            children: [
              // Header
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: AppColors.primaryBlue.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: const Icon(
                        Icons.photo_library_outlined,
                        size: 20,
                        color: AppColors.primaryBlue,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            img.name,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 5),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              MetricBadge(
                                label: img.format.toUpperCase(),
                                color: AppColors.primaryBlue
                                    .withValues(alpha: 0.12),
                                textColor: AppColors.primaryBlue,
                              ),
                              MetricBadge(
                                label: FileUtils.formatBytes(img.sizeBytes),
                              ),
                              if (img.width > 0 && img.height > 0)
                                MetricBadge(
                                  label: '${img.width} × ${img.height} px',
                                ),
                              if (_rotationDegrees != 0)
                                MetricBadge(
                                  label: '$_rotationDegrees°',
                                  color: AppColors.warningOrange
                                      .withValues(alpha: 0.14),
                                  textColor: AppColors.warningOrange,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.zoom_out_map_rounded, size: 19),
                      tooltip: 'Reset Zoom',
                      onPressed: () {
                        _transformController.value = Matrix4.identity();
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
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
                    transformationController: _transformController,
                    minScale: 0.5,
                    maxScale: 5.0,
                    child: RotatedBox(
                      quarterTurns: (_rotationDegrees ~/ 90) % 4,
                      child: img.thumbnailBytes != null &&
                              !File(img.path).existsSync()
                          ? Image.memory(
                              img.thumbnailBytes!,
                              fit: BoxFit.contain,
                            )
                          : Image.file(
                              File(img.path),
                              fit: BoxFit.contain,
                              errorBuilder: (ctx, err, stack) {
                                return Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(
                                      Icons.broken_image_outlined,
                                      size: 56,
                                      color: AppColors.errorRed,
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
              // Responsive Footer Toolbar
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (widget.onRotateLeft != null)
                          OutlinedButton.icon(
                            onPressed: _handleRotateLeft,
                            icon: const Icon(Icons.rotate_left, size: 18),
                            label: const Text('Rotate Left (90°)'),
                          ),
                        if (widget.onRotateRight != null)
                          OutlinedButton.icon(
                            onPressed: _handleRotateRight,
                            icon: const Icon(Icons.rotate_right, size: 18),
                            label: const Text('Rotate Right (90°)'),
                          ),
                      ],
                    ),
                    if (widget.onDelete != null)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.errorRed,
                        ),
                        onPressed: () {
                          Navigator.of(context).pop();
                          widget.onDelete!();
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
