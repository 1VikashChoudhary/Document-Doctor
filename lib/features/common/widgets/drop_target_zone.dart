import 'dart:io';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import '../../../core/localization/app_localizations.dart';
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
  final String? cameraLabel;
  final String? browseFilesLabel;

  const DropTargetZone({
    super.key,
    required this.onFilesDropped,
    this.title = 'Drag & Drop Images Here',
    this.subtitle = 'Supports JPG, PNG, WEBP, BMP, GIF, TIFF, and more',
    this.icon = Icons.cloud_upload_outlined,
    this.showFolderButton = true,
    this.isCompact = false,
    this.cameraLabel,
    this.browseFilesLabel,
  });

  @override
  State<DropTargetZone> createState() => _DropTargetZoneState();
}

class _DropTargetZoneState extends State<DropTargetZone> {
  bool _isDragging = false;
  bool _isPicking = false;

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

  Future<void> _pickFiles() async {
    if (_isPicking) return;
    setState(() => _isPicking = true);
    try {
      final files = await FileService.pickImages();
      if (files.isNotEmpty && mounted) {
        widget.onFilesDropped(files);
      }
    } finally {
      if (mounted) {
        setState(() => _isPicking = false);
      }
    }
  }

  Future<void> _captureCamera() async {
    if (_isPicking) return;
    setState(() => _isPicking = true);
    try {
      final file = await FileService.captureImageFromCamera();
      if (file != null && mounted) {
        widget.onFilesDropped([file]);
      }
    } finally {
      if (mounted) {
        setState(() => _isPicking = false);
      }
    }
  }

  Future<void> _pickFolder() async {
    if (_isPicking) return;
    setState(() => _isPicking = true);
    try {
      final files = await FileService.pickImagesFromFolder();
      if (files.isNotEmpty && mounted) {
        widget.onFilesDropped(files);
      }
    } finally {
      if (mounted) {
        setState(() => _isPicking = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final l10n = AppLocalizations.of(context);

    final cardContent = AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: _isDragging
              ? [
                  primary.withValues(alpha: isDark ? 0.18 : 0.10),
                  AppColors.accentCyan.withValues(alpha: isDark ? 0.12 : 0.06),
                ]
              : isDark
                  ? [
                      AppColors.darkSurface,
                      AppColors.darkSurfaceSecondary.withValues(alpha: 0.72),
                    ]
                  : [
                      Colors.white,
                      const Color(0xFFF8FAFC),
                    ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _isDragging
              ? primary
              : (isDark ? AppColors.darkBorder : AppColors.lightBorder),
          width: _isDragging ? 2.0 : 1.2,
          strokeAlign: BorderSide.strokeAlignInside,
        ),
        boxShadow: [
          BoxShadow(
            color: _isDragging
                ? primary.withValues(alpha: 0.16)
                : Colors.black.withValues(alpha: isDark ? 0.22 : 0.04),
            blurRadius: _isDragging ? 24 : 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: CustomPaint(
        painter: _StudioDropFramePainter(
          accentColor: _isDragging
              ? primary
              : primary.withValues(alpha: isDark ? 0.35 : 0.25),
          gridColor: (isDark ? Colors.white : const Color(0xFF0F172A))
              .withValues(alpha: isDark ? 0.025 : 0.018),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: widget.isCompact ? 18 : 26,
            vertical: widget.isCompact ? 22 : 34,
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!widget.isCompact) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.successGreen.withValues(alpha: 0.11),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: AppColors.successGreen.withValues(alpha: 0.28),
                      ),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.verified_user_outlined,
                          size: 12.5,
                          color: AppColors.successGreen,
                        ),
                        SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            '100% OFFLINE STUDIO • LOCAL SANDBOX',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                              color: AppColors.successGreen,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                // Layered glowing icon emblem
                Container(
                  padding: EdgeInsets.all(widget.isCompact ? 6 : 8),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: primary.withValues(alpha: _isDragging ? 0.18 : 0.08),
                  ),
                  child: Container(
                    padding: EdgeInsets.all(widget.isCompact ? 12 : 16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          primary,
                          Color.lerp(primary, AppColors.accentCyan, 0.45) ??
                              AppColors.accentCyan,
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: primary.withValues(alpha: 0.28),
                          blurRadius: 14,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: Icon(
                      widget.icon,
                      size: widget.isCompact ? 24 : 34,
                      color: Colors.white,
                    ),
                  ),
                ),
                SizedBox(height: widget.isCompact ? 12 : 16),
                Text(
                  widget.title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: widget.isCompact ? 16 : 19,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.35,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Text(
                    widget.subtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
                    ),
                  ),
                ),
                SizedBox(height: widget.isCompact ? 16 : 22),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: [
                    ElevatedButton.icon(
                      onPressed: _isPicking ? null : _pickFiles,
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 13,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: _isPicking
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.add_photo_alternate_outlined, size: 18),
                      label: Text(
                        _isPicking
                            ? 'Selecting...'
                            : (widget.browseFilesLabel ?? l10n.browseFiles),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _isPicking ? null : _captureCamera,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 13,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.camera_alt_outlined, size: 18),
                      label: Text(widget.cameraLabel ?? l10n.camera),
                    ),
                    if (widget.showFolderButton &&
                        (Platform.isWindows ||
                            Platform.isLinux ||
                            Platform.isMacOS ||
                            Platform.isAndroid))
                      OutlinedButton.icon(
                        onPressed: _isPicking ? null : _pickFolder,
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 13,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.folder_open_outlined, size: 18),
                        label: Text(l10n.browseFolder),
                      ),
                  ],
                ),
              ],
            ),
          ),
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
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _isPicking ? null : _pickFiles,
          borderRadius: BorderRadius.circular(20),
          splashColor: primary.withValues(alpha: 0.06),
          highlightColor: Colors.transparent,
          child: cardContent,
        ),
      ),
    );
  }
}

class _StudioDropFramePainter extends CustomPainter {
  final Color accentColor;
  final Color gridColor;

  const _StudioDropFramePainter({
    required this.accentColor,
    required this.gridColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;

    const step = 28.0;
    for (double x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // Subtle viewfinder corner brackets inside card
    const inset = 13.0;
    const arm = 14.0;
    final bracketPaint = Paint()
      ..color = accentColor
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // Top-left
    canvas.drawPath(
      Path()
        ..moveTo(inset, inset + arm)
        ..lineTo(inset, inset)
        ..lineTo(inset + arm, inset),
      bracketPaint,
    );
    // Top-right
    canvas.drawPath(
      Path()
        ..moveTo(size.width - inset - arm, inset)
        ..lineTo(size.width - inset, inset)
        ..lineTo(size.width - inset, inset + arm),
      bracketPaint,
    );
    // Bottom-left
    canvas.drawPath(
      Path()
        ..moveTo(inset, size.height - inset - arm)
        ..lineTo(inset, size.height - inset)
        ..lineTo(inset + arm, size.height - inset),
      bracketPaint,
    );
    // Bottom-right
    canvas.drawPath(
      Path()
        ..moveTo(size.width - inset - arm, size.height - inset)
        ..lineTo(size.width - inset, size.height - inset)
        ..lineTo(size.width - inset, size.height - inset - arm),
      bracketPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _StudioDropFramePainter oldDelegate) =>
      oldDelegate.accentColor != accentColor ||
      oldDelegate.gridColor != gridColor;
}
