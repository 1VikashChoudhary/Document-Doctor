import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/file_utils.dart';
import '../domain/services/document_scanner_service.dart';

class DocumentScannerDialog extends StatefulWidget {
  final String imagePath;
  final String defaultOutputDirectory;

  const DocumentScannerDialog({
    super.key,
    required this.imagePath,
    required this.defaultOutputDirectory,
  });

  @override
  State<DocumentScannerDialog> createState() => _DocumentScannerDialogState();
}

class _DocumentScannerDialogState extends State<DocumentScannerDialog> {
  // 4 quad corners in normalized coordinates (0.0 to 1.0)
  Offset _topLeft = const Offset(0.08, 0.08);
  Offset _topRight = const Offset(0.92, 0.08);
  Offset _bottomRight = const Offset(0.92, 0.92);
  Offset _bottomLeft = const Offset(0.08, 0.92);

  int? _activeCornerIndex; // 0 = TL, 1 = TR, 2 = BR, 3 = BL
  DocumentScanFilter _selectedFilter = DocumentScanFilter.magicColor;
  bool _exportAsPdf = true;
  bool _isProcessing = false;
  bool _isAutoDetecting = false;

  @override
  void initState() {
    super.initState();
    _autoDetectEdges();
  }

  Future<void> _autoDetectEdges() async {
    setState(() => _isAutoDetecting = true);
    try {
      final detected = await DocumentScannerService.autoDetectEdges(widget.imagePath);
      if (mounted) {
        setState(() {
          _topLeft = detected.topLeft;
          _topRight = detected.topRight;
          _bottomRight = detected.bottomRight;
          _bottomLeft = detected.bottomLeft;
          _isAutoDetecting = false;
        });
        HapticService.selection();
      }
    } catch (_) {
      if (mounted) setState(() => _isAutoDetecting = false);
    }
  }

  void _fullBounds() {
    setState(() {
      _topLeft = const Offset(0.0, 0.0);
      _topRight = const Offset(1.0, 0.0);
      _bottomRight = const Offset(1.0, 1.0);
      _bottomLeft = const Offset(0.0, 1.0);
    });
    HapticService.selection();
  }

  void _resetCorners() {
    setState(() {
      _topLeft = const Offset(0.05, 0.05);
      _topRight = const Offset(0.95, 0.05);
      _bottomRight = const Offset(0.95, 0.95);
      _bottomLeft = const Offset(0.05, 0.95);
    });
    HapticService.selection();
  }

  Future<void> _processScan() async {
    setState(() => _isProcessing = true);
    try {
      final baseName = FileUtils.getFileNameWithoutExtension(widget.imagePath);
      final ext = _exportAsPdf ? 'pdf' : 'jpg';
      final outPath = FileUtils.getSafeUniquePath(
        widget.defaultOutputDirectory,
        '${baseName}_scanned',
        ext,
      );

      final result = await DocumentScannerService.scanAndEnhanceDocument(
        DocumentScannerParams(
          inputPath: widget.imagePath,
          outputPath: outPath,
          topLeft: _topLeft,
          topRight: _topRight,
          bottomRight: _bottomRight,
          bottomLeft: _bottomLeft,
          filter: _selectedFilter,
          exportAsPdf: _exportAsPdf,
        ),
      );

      if (mounted) {
        setState(() => _isProcessing = false);
        if (result.isSuccess) {
          Navigator.of(context).pop(result);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(result.errorMessage ?? 'Error scanning document'),
              backgroundColor: AppColors.errorRed,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final size = MediaQuery.of(context).size;
    final isCompact = size.width < 700;

    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: isCompact ? 12 : 36,
        vertical: isCompact ? 16 : 28,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      backgroundColor: isDark ? AppColors.darkSurface : Colors.white,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 960,
          maxHeight: size.height * 0.92,
        ),
        child: Padding(
          padding: EdgeInsets.all(isCompact ? 14 : 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primaryBlue.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.crop_free_rounded,
                      color: AppColors.primaryBlue,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Document Scanner & Deskew',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Drag the 4 corner pins to frame document boundaries',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                    tooltip: 'Cancel',
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Interactive Quad Canvas
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      return Stack(
                        children: [
                          // Background document image
                          Positioned.fill(
                            child: Image.file(
                              File(widget.imagePath),
                              fit: BoxFit.contain,
                            ),
                          ),

                          // Quad Scrim & Lines Painter
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _QuadOverlayPainter(
                                topLeft: _topLeft,
                                topRight: _topRight,
                                bottomRight: _bottomRight,
                                bottomLeft: _bottomLeft,
                                isDark: isDark,
                              ),
                            ),
                          ),

                          // Interactive Touch Surface for moving corners
                          Positioned.fill(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onPanStart: (details) {
                                final localPos = details.localPosition;
                                final normX = (localPos.dx / constraints.maxWidth).clamp(0.0, 1.0);
                                final normY = (localPos.dy / constraints.maxHeight).clamp(0.0, 1.0);
                                final touchNorm = Offset(normX, normY);

                                // Find closest corner
                                double dist(Offset a, Offset b) =>
                                    math.sqrt(math.pow(a.dx - b.dx, 2) + math.pow(a.dy - b.dy, 2));

                                final d0 = dist(touchNorm, _topLeft);
                                final d1 = dist(touchNorm, _topRight);
                                final d2 = dist(touchNorm, _bottomRight);
                                final d3 = dist(touchNorm, _bottomLeft);

                                int closest = 0;
                                double minD = d0;
                                if (d1 < minD) { minD = d1; closest = 1; }
                                if (d2 < minD) { minD = d2; closest = 2; }
                                if (d3 < minD) { closest = 3; }

                                setState(() => _activeCornerIndex = closest);
                                HapticFeedback.lightImpact();
                              },
                              onPanUpdate: (details) {
                                if (_activeCornerIndex == null) return;
                                final localPos = details.localPosition;
                                final normX = (localPos.dx / constraints.maxWidth).clamp(0.0, 1.0);
                                final normY = (localPos.dy / constraints.maxHeight).clamp(0.0, 1.0);
                                final updated = Offset(normX, normY);

                                setState(() {
                                  switch (_activeCornerIndex!) {
                                    case 0: _topLeft = updated; break;
                                    case 1: _topRight = updated; break;
                                    case 2: _bottomRight = updated; break;
                                    case 3: _bottomLeft = updated; break;
                                  }
                                });
                              },
                              onPanEnd: (_) {
                                setState(() => _activeCornerIndex = null);
                                HapticFeedback.selectionClick();
                              },
                            ),
                          ),

                          // Magnifying Loupe when a pin is actively dragged
                          if (_activeCornerIndex != null)
                            _buildLoupe(constraints),
                        ],
                      );
                    },
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // Filter Selection Chips
              Row(
                children: [
                  const Text(
                    'Filter: ',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: DocumentScanFilter.values.map((f) {
                          final isSelected = _selectedFilter == f;
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(f.icon, size: 14),
                                  const SizedBox(width: 4),
                                  Text(f.label, style: const TextStyle(fontSize: 11.5)),
                                ],
                              ),
                              selected: isSelected,
                              onSelected: (_) {
                                setState(() => _selectedFilter = f);
                                HapticService.selection();
                              },
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _isAutoDetecting ? null : _autoDetectEdges,
                    icon: _isAutoDetecting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.auto_awesome_rounded, size: 18),
                    tooltip: 'Smart Auto-Detect Edges',
                  ),
                  IconButton(
                    onPressed: _fullBounds,
                    icon: const Icon(Icons.fullscreen_rounded, size: 18),
                    tooltip: 'Full Page',
                  ),
                  IconButton(
                    onPressed: _resetCorners,
                    icon: const Icon(Icons.restart_alt_rounded, size: 18),
                    tooltip: 'Reset Corners',
                  ),
                ],
              ),

              const SizedBox(height: 10),

              // Bottom Actions
              Row(
                children: [
                  // Format Segmented Toggle
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(
                        value: true,
                        icon: Icon(Icons.picture_as_pdf_rounded, size: 14),
                        label: Text('PDF', style: TextStyle(fontSize: 12)),
                      ),
                      ButtonSegment(
                        value: false,
                        icon: Icon(Icons.image_outlined, size: 14),
                        label: Text('Image', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                    selected: {_exportAsPdf},
                    onSelectionChanged: (set) {
                      setState(() => _exportAsPdf = set.first);
                    },
                    style: const ButtonStyle(visualDensity: VisualDensity.compact),
                  ),
                  const Spacer(),
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed: _isProcessing ? null : _processScan,
                    icon: _isProcessing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.auto_fix_high_rounded, size: 16),
                    label: Text(_isProcessing ? 'Processing...' : 'Apply & Save'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLoupe(BoxConstraints constraints) {
    Offset targetNorm;
    switch (_activeCornerIndex!) {
      case 0: targetNorm = _topLeft; break;
      case 1: targetNorm = _topRight; break;
      case 2: targetNorm = _bottomRight; break;
      case 3:
      default: targetNorm = _bottomLeft; break;
    }

    final px = targetNorm.dx * constraints.maxWidth;
    final py = targetNorm.dy * constraints.maxHeight;

    // Position loupe offset from finger
    final loupeX = (px - 50).clamp(10.0, constraints.maxWidth - 110.0);
    final loupeY = (py - 110).clamp(10.0, constraints.maxHeight - 110.0);

    return Positioned(
      left: loupeX,
      top: loupeY,
      child: IgnorePointer(
        child: Container(
          width: 90,
          height: 90,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.black,
            border: Border.all(color: Colors.white, width: 2.5),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.4),
                blurRadius: 10,
                spreadRadius: 2,
              ),
            ],
          ),
          child: ClipOval(
            child: Stack(
              alignment: Alignment.center,
              children: [
                Transform.scale(
                  scale: 2.5,
                  origin: Offset(
                    (0.5 - targetNorm.dx) * constraints.maxWidth,
                    (0.5 - targetNorm.dy) * constraints.maxHeight,
                  ),
                  child: Image.file(
                    File(widget.imagePath),
                    fit: BoxFit.contain,
                  ),
                ),
                // Center reticle
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: AppColors.primaryBlue,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QuadOverlayPainter extends CustomPainter {
  final Offset topLeft;
  final Offset topRight;
  final Offset bottomRight;
  final Offset bottomLeft;
  final bool isDark;

  _QuadOverlayPainter({
    required this.topLeft,
    required this.topRight,
    required this.bottomRight,
    required this.bottomLeft,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final p0 = Offset(topLeft.dx * size.width, topLeft.dy * size.height);
    final p1 = Offset(topRight.dx * size.width, topRight.dy * size.height);
    final p2 = Offset(bottomRight.dx * size.width, bottomRight.dy * size.height);
    final p3 = Offset(bottomLeft.dx * size.width, bottomLeft.dy * size.height);

    // Quad Path
    final path = Path()
      ..moveTo(p0.dx, p0.dy)
      ..lineTo(p1.dx, p1.dy)
      ..lineTo(p2.dx, p2.dy)
      ..lineTo(p3.dx, p3.dy)
      ..close();

    // Semi-transparent Scrim outside the quad
    final fullRect = Path()..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final scrim = Path.combine(PathOperation.difference, fullRect, path);
    final scrimPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.45)
      ..style = PaintingStyle.fill;
    canvas.drawPath(scrim, scrimPaint);

    // Quad Border lines
    final linePaint = Paint()
      ..color = AppColors.primaryBlue
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;
    canvas.drawPath(path, linePaint);

    // Corner Handles
    void drawPin(Offset pt) {
      // Outer glow
      canvas.drawCircle(
        pt,
        14,
        Paint()
          ..color = AppColors.primaryBlue.withValues(alpha: 0.25)
          ..style = PaintingStyle.fill,
      );
      // Ring
      canvas.drawCircle(
        pt,
        10,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.fill,
      );
      canvas.drawCircle(
        pt,
        6,
        Paint()
          ..color = AppColors.primaryBlue
          ..style = PaintingStyle.fill,
      );
    }

    drawPin(p0);
    drawPin(p1);
    drawPin(p2);
    drawPin(p3);
  }

  @override
  bool shouldRepaint(covariant _QuadOverlayPainter oldDelegate) {
    return oldDelegate.topLeft != topLeft ||
        oldDelegate.topRight != topRight ||
        oldDelegate.bottomRight != bottomRight ||
        oldDelegate.bottomLeft != bottomLeft;
  }
}
