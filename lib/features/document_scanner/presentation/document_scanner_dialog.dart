import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/file_utils.dart';
import '../domain/models/document_quad_corners.dart';
import '../domain/services/document_scanner_service.dart';

enum _DialogCanvasMode { adjustEdges, enhancedPreview }

class DocumentScannerDialog extends StatefulWidget {
  final String imagePath;
  final String defaultOutputDirectory;
  final bool initialExportAsPdf;
  final bool lockExportFormat;
  final String? confirmLabel;

  const DocumentScannerDialog({
    super.key,
    required this.imagePath,
    required this.defaultOutputDirectory,
    this.initialExportAsPdf = true,
    this.lockExportFormat = false,
    this.confirmLabel,
  });

  @override
  State<DocumentScannerDialog> createState() => _DocumentScannerDialogState();
}

class _DocumentScannerDialogState extends State<DocumentScannerDialog> {
  DocumentQuadCorners _corners = const DocumentQuadCorners(
    topLeft: Offset(0.06, 0.06),
    topRight: Offset(0.94, 0.06),
    bottomRight: Offset(0.94, 0.94),
    bottomLeft: Offset(0.06, 0.94),
  );

  int _imageWidth = 0;
  int _imageHeight = 0;
  int _rotationDegrees = 0;
  bool _wasDetected = false;

  int? _activeHandleIndex; // 0..3 corners, 4..7 mid-edges
  Offset? _lastPanNorm;

  _DialogCanvasMode _canvasMode = _DialogCanvasMode.adjustEdges;
  DocumentScanFilter _selectedFilter = DocumentScanFilter.magicColor;
  bool _exportAsPdf = true;
  bool _isProcessing = false;
  bool _isAutoDetecting = false;

  final Map<String, Uint8List> _previewCache = {};
  bool _isRenderingPreview = false;
  int _previewJobEpoch = 0;

  @override
  void initState() {
    super.initState();
    _exportAsPdf = widget.initialExportAsPdf;
    _autoDetectEdges(initial: true);
  }

  String _currentPreviewKey() {
    String fmt(Offset o) =>
        '${o.dx.toStringAsFixed(3)},${o.dy.toStringAsFixed(3)}';
    return '${_rotationDegrees}_${_selectedFilter.name}_'
        '${fmt(_corners.topLeft)}_${fmt(_corners.topRight)}_'
        '${fmt(_corners.bottomRight)}_${fmt(_corners.bottomLeft)}';
  }

  Future<void> _ensurePreviewRendered() async {
    if (_canvasMode != _DialogCanvasMode.enhancedPreview) return;
    final key = _currentPreviewKey();
    if (_previewCache.containsKey(key)) return;

    final epoch = ++_previewJobEpoch;
    setState(() => _isRenderingPreview = true);

    final bytes = await DocumentScannerService.renderLiveDeskewPreview(
      LivePreviewRenderParams(
        inputPath: widget.imagePath,
        corners: _corners,
        filter: _selectedFilter,
        rotationDegrees: _rotationDegrees,
        maxDimension: 1050,
      ),
    );

    if (!mounted || epoch != _previewJobEpoch) return;
    setState(() {
      if (bytes != null) {
        if (_previewCache.length > 8) {
          _previewCache.remove(_previewCache.keys.first);
        }
        _previewCache[key] = bytes;
      }
      _isRenderingPreview = false;
    });
  }

  Future<void> _autoDetectEdges({bool initial = false}) async {
    setState(() => _isAutoDetecting = true);
    try {
      final detection = await DocumentScannerService.autoDetectDocument(
        widget.imagePath,
      );
      if (!mounted) return;

      DocumentQuadCorners mapped = detection.corners;
      final turns = (_rotationDegrees ~/ 90) % 4;
      for (int i = 0; i < turns; i++) {
        mapped = mapped.rotate90Clockwise();
      }

      setState(() {
        _corners = mapped;
        if (detection.imageWidth > 0 && detection.imageHeight > 0) {
          _imageWidth = detection.imageWidth;
          _imageHeight = detection.imageHeight;
        }
        _wasDetected = detection.wasDetected;
        _isAutoDetecting = false;
      });
      if (!initial) {
        HapticService.selection();
      }
      _ensurePreviewRendered();
    } catch (_) {
      if (mounted) setState(() => _isAutoDetecting = false);
    }
  }

  void _rotate90() {
    HapticService.selection();
    setState(() {
      _rotationDegrees = (_rotationDegrees + 90) % 360;
      _corners = _corners.rotate90Clockwise();
    });
    _ensurePreviewRendered();
  }

  void _fullBounds() {
    HapticService.selection();
    setState(() {
      _corners = DocumentQuadCorners.fullBounds;
      _canvasMode = _DialogCanvasMode.adjustEdges;
    });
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
          topLeft: _corners.topLeft,
          topRight: _corners.topRight,
          bottomRight: _corners.bottomRight,
          bottomLeft: _corners.bottomLeft,
          filter: _selectedFilter,
          rotationDegrees: _rotationDegrees,
          exportAsPdf: _exportAsPdf,
        ),
      );

      if (mounted) {
        setState(() => _isProcessing = false);
        if (result.isSuccess) {
          HapticFeedback.heavyImpact();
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
    final isCompact = size.width < 680;

    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: isCompact ? 10 : 32,
        vertical: isCompact ? 14 : 24,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      backgroundColor: isDark ? AppColors.darkSurface : Colors.white,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 960,
          maxHeight: size.height * 0.92,
        ),
        child: Padding(
          padding: EdgeInsets.all(isCompact ? 12 : 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      _wasDetected
                          ? Icons.auto_awesome_rounded
                          : Icons.document_scanner_rounded,
                      color: const Color(0xFF10B981),
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Document Scanner & Deskew',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          _wasDetected
                              ? 'Paper edges auto-locked • Drag corners or midpoints to fine-tune'
                              : 'Drag corner pins or edge bars to frame paper boundaries',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.62),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  // Mode switcher: Edges | Enhanced
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.darkSurfaceSecondary
                          : AppColors.lightSurfaceSecondary,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color:
                            isDark ? AppColors.darkBorder : AppColors.lightBorder,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _MiniModeTab(
                          label: 'Edges',
                          icon: Icons.crop_rounded,
                          selected:
                              _canvasMode == _DialogCanvasMode.adjustEdges,
                          isDark: isDark,
                          onTap: () {
                            HapticService.selection();
                            setState(
                              () => _canvasMode = _DialogCanvasMode.adjustEdges,
                            );
                          },
                        ),
                        _MiniModeTab(
                          label: 'Enhanced',
                          icon: Icons.auto_fix_high_rounded,
                          selected:
                              _canvasMode == _DialogCanvasMode.enhancedPreview,
                          isDark: isDark,
                          onTap: () {
                            HapticService.selection();
                            setState(
                              () => _canvasMode =
                                  _DialogCanvasMode.enhancedPreview,
                            );
                            _ensurePreviewRendered();
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    onPressed: _rotate90,
                    icon: const Icon(Icons.rotate_right_rounded, size: 20),
                    tooltip: 'Rotate 90°',
                    visualDensity: VisualDensity.compact,
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                    tooltip: 'Close',
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),

              const SizedBox(height: 10),

              // Studio Canvas
              Expanded(
                child: _canvasMode == _DialogCanvasMode.adjustEdges
                    ? _buildQuadCanvas()
                    : _buildEnhancedPreviewCanvas(),
              ),

              const SizedBox(height: 12),

              // Filter Strip
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: DocumentScanFilter.values.map((f) {
                    final isSelected = _selectedFilter == f;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        avatar: Icon(
                          f.icon,
                          size: 14,
                          color: isSelected
                              ? (isDark
                                  ? const Color(0xFF34D399)
                                  : AppColors.primaryBlue)
                              : theme.colorScheme.onSurface
                                  .withValues(alpha: 0.65),
                        ),
                        label: Text(
                          f.label,
                          style: const TextStyle(fontSize: 12),
                        ),
                        selected: isSelected,
                        showCheckmark: false,
                        onSelected: (_) {
                          HapticService.selection();
                          setState(() => _selectedFilter = f);
                          _ensurePreviewRendered();
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),

              const SizedBox(height: 12),

              // Bottom Action Row
              Row(
                children: [
                  // Export format toggle pill (or locked format indicator)
                  if (!widget.lockExportFormat)
                    Container(
                      height: 40,
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppColors.darkSurfaceSecondary
                            : AppColors.lightSurfaceSecondary,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isDark
                              ? AppColors.darkBorder
                              : AppColors.lightBorder,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _FormatOption(
                            label: 'PDF',
                            selected: _exportAsPdf,
                            isDark: isDark,
                            onTap: () => setState(() => _exportAsPdf = true),
                          ),
                          _FormatOption(
                            label: 'JPG',
                            selected: !_exportAsPdf,
                            isDark: isDark,
                            onTap: () => setState(() => _exportAsPdf = false),
                          ),
                        ],
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color:
                              const Color(0xFF10B981).withValues(alpha: 0.30),
                        ),
                      ),
                      child: Text(
                        _exportAsPdf ? 'PDF DOCUMENT' : 'HIGH-RES PAGE',
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                          color: Color(0xFF10B981),
                        ),
                      ),
                    ),
                  const Spacer(),
                  if (!isCompact) ...[
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 10),
                  ],
                  FilledButton.icon(
                    onPressed: _isProcessing ? null : _processScan,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 11,
                      ),
                    ),
                    icon: _isProcessing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_rounded, size: 18),
                    label: Text(
                      _isProcessing
                          ? 'Enhancing...'
                          : (widget.confirmLabel ?? 'Apply & Save'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEnhancedPreviewCanvas() {
    final cached = _previewCache[_currentPreviewKey()];

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0B1120),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (cached != null)
              InteractiveViewer(
                minScale: 0.85,
                maxScale: 4.0,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Image.memory(
                      cached,
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                    ),
                  ),
                ),
              )
            else
              const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Color(0xFF10B981),
                      ),
                    ),
                    SizedBox(height: 10),
                    Text(
                      'Deskewing & whitening paper...',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            if (_isRenderingPreview && cached != null)
              Positioned(
                top: 10,
                right: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Text(
                    'Updating...',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuadCanvas() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0B1120),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isQuarterTurn = (_rotationDegrees ~/ 90).isOdd;
            final natW =
                (isQuarterTurn ? _imageHeight : _imageWidth).toDouble();
            final natH =
                (isQuarterTurn ? _imageWidth : _imageHeight).toDouble();
            final imageSize =
                (natW > 0 && natH > 0) ? Size(natW, natH) : constraints.biggest;

            final padArea = Size(
              math.max(40, constraints.maxWidth - 20),
              math.max(40, constraints.maxHeight - 52),
            );
            final fitted = applyBoxFit(BoxFit.contain, imageSize, padArea);
            final imageRect = Rect.fromLTWH(
              (constraints.maxWidth - fitted.destination.width) * 0.5,
              (constraints.maxHeight - 32 - fitted.destination.height) * 0.5 +
                  4,
              fitted.destination.width,
              fitted.destination.height,
            );

            Offset toNorm(Offset screenPos) {
              final nx = ((screenPos.dx - imageRect.left) / imageRect.width)
                  .clamp(0.0, 1.0);
              final ny = ((screenPos.dy - imageRect.top) / imageRect.height)
                  .clamp(0.0, 1.0);
              return Offset(nx, ny);
            }

            Offset toScreen(Offset norm) => Offset(
                  imageRect.left + norm.dx * imageRect.width,
                  imageRect.top + norm.dy * imageRect.height,
                );

            return Stack(
              children: [
                Positioned.fromRect(
                  rect: imageRect,
                  child: RotatedBox(
                    quarterTurns: (_rotationDegrees ~/ 90),
                    child: Image.file(
                      File(widget.imagePath),
                      fit: BoxFit.fill,
                    ),
                  ),
                ),

                Positioned.fill(
                  child: CustomPaint(
                    painter: _DialogQuadOverlayPainter(
                      corners: _corners,
                      imageRect: imageRect,
                      activeHandle: _activeHandleIndex,
                    ),
                  ),
                ),

                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanStart: (details) {
                      final touchScreen = details.localPosition;
                      final c = _corners;
                      final handles = <Offset>[
                        toScreen(c.topLeft),
                        toScreen(c.topRight),
                        toScreen(c.bottomRight),
                        toScreen(c.bottomLeft),
                        toScreen((c.topLeft + c.topRight) * 0.5),
                        toScreen((c.topRight + c.bottomRight) * 0.5),
                        toScreen((c.bottomRight + c.bottomLeft) * 0.5),
                        toScreen((c.bottomLeft + c.topLeft) * 0.5),
                      ];

                      int bestIdx = 0;
                      double bestDist = double.infinity;
                      for (int i = 0; i < handles.length; i++) {
                        final d = (touchScreen - handles[i]).distance;
                        final weighted = i < 4 ? d : d + 6.0;
                        if (weighted < bestDist) {
                          bestDist = weighted;
                          bestIdx = i;
                        }
                      }

                      setState(() {
                        _activeHandleIndex = bestIdx;
                        _lastPanNorm = toNorm(touchScreen);
                      });
                      HapticFeedback.lightImpact();
                    },
                    onPanUpdate: (details) {
                      if (_activeHandleIndex == null) return;
                      final curNorm = toNorm(details.localPosition);
                      final prevNorm = _lastPanNorm ?? curNorm;
                      final delta = curNorm - prevNorm;
                      _lastPanNorm = curNorm;

                      final c = _corners;
                      DocumentQuadCorners next = c;
                      switch (_activeHandleIndex!) {
                        case 0:
                          next = c.copyWith(topLeft: curNorm);
                          break;
                        case 1:
                          next = c.copyWith(topRight: curNorm);
                          break;
                        case 2:
                          next = c.copyWith(bottomRight: curNorm);
                          break;
                        case 3:
                          next = c.copyWith(bottomLeft: curNorm);
                          break;
                        case 4:
                          next = c
                              .copyWith(
                                topLeft: c.topLeft + delta,
                                topRight: c.topRight + delta,
                              )
                              .clamped();
                          break;
                        case 5:
                          next = c
                              .copyWith(
                                topRight: c.topRight + delta,
                                bottomRight: c.bottomRight + delta,
                              )
                              .clamped();
                          break;
                        case 6:
                          next = c
                              .copyWith(
                                bottomRight: c.bottomRight + delta,
                                bottomLeft: c.bottomLeft + delta,
                              )
                              .clamped();
                          break;
                        case 7:
                          next = c
                              .copyWith(
                                bottomLeft: c.bottomLeft + delta,
                                topLeft: c.topLeft + delta,
                              )
                              .clamped();
                          break;
                      }

                      setState(() => _corners = next);
                    },
                    onPanEnd: (_) {
                      setState(() {
                        _activeHandleIndex = null;
                        _lastPanNorm = null;
                      });
                      HapticFeedback.selectionClick();
                    },
                  ),
                ),

                // Bottom floating Auto-Snap / Full Page pill
                if (_activeHandleIndex == null)
                  Positioned(
                    bottom: 8,
                    left: 12,
                    right: 12,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.14),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _ActionPillButton(
                              icon: Icons.auto_awesome_rounded,
                              label: _isAutoDetecting
                                  ? 'Snapping...'
                                  : 'AI Auto-Snap',
                              accent: const Color(0xFF34D399),
                              onTap: _isAutoDetecting
                                  ? null
                                  : () => _autoDetectEdges(),
                            ),
                            Container(
                              width: 1,
                              height: 14,
                              margin: const EdgeInsets.symmetric(horizontal: 6),
                              color: Colors.white24,
                            ),
                            _ActionPillButton(
                              icon: Icons.crop_free_rounded,
                              label: 'Full Page',
                              onTap: _fullBounds,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // True 1:1 Pixel-Accurate Magnifying Loupe
                if (_activeHandleIndex != null)
                  _buildPixelAccurateLoupe(imageRect, constraints),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildPixelAccurateLoupe(
    Rect imageRect,
    BoxConstraints constraints,
  ) {
    final c = _corners;
    final activeNorm = switch (_activeHandleIndex!) {
      0 => c.topLeft,
      1 => c.topRight,
      2 => c.bottomRight,
      3 => c.bottomLeft,
      4 => (c.topLeft + c.topRight) * 0.5,
      5 => (c.topRight + c.bottomRight) * 0.5,
      6 => (c.bottomRight + c.bottomLeft) * 0.5,
      7 => (c.bottomLeft + c.topLeft) * 0.5,
      _ => const Offset(0.5, 0.5),
    };

    final focalX = activeNorm.dx * imageRect.width;
    final focalY = activeNorm.dy * imageRect.height;
    final screenX = imageRect.left + focalX;
    final screenY = imageRect.top + focalY;

    const double loupeDiameter = 106.0;
    const double loupeRadius = loupeDiameter * 0.5;
    const double zoom = 2.7;

    double loupeLeft = screenX - loupeRadius;
    double loupeTop = screenY - loupeDiameter - 26.0;
    if (loupeTop < 10.0) {
      loupeTop = 10.0;
      loupeLeft = screenX > constraints.maxWidth * 0.5
          ? 10.0
          : constraints.maxWidth - loupeDiameter - 10.0;
    } else {
      loupeLeft = loupeLeft.clamp(
        10.0,
        math.max(10.0, constraints.maxWidth - loupeDiameter - 10.0),
      );
    }

    final tx = loupeRadius - focalX * zoom;
    final ty = loupeRadius - focalY * zoom;

    return Positioned(
      left: loupeLeft,
      top: loupeTop,
      child: IgnorePointer(
        child: Container(
          width: loupeDiameter,
          height: loupeDiameter,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFF05080F),
            border: Border.all(color: const Color(0xFF10B981), width: 2.6),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.55),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: ClipOval(
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  top: 0,
                  width: imageRect.width,
                  height: imageRect.height,
                  child: Transform(
                    transform: Matrix4.diagonal3Values(zoom, zoom, 1.0)
                      ..setTranslationRaw(tx, ty, 0.0),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        RotatedBox(
                          quarterTurns: (_rotationDegrees ~/ 90),
                          child: Image.file(
                            File(widget.imagePath),
                            fit: BoxFit.fill,
                          ),
                        ),
                        CustomPaint(
                          painter: _DialogLoupeQuadPainter(corners: _corners),
                        ),
                      ],
                    ),
                  ),
                ),
                Center(
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF34D399),
                        width: 1.8,
                      ),
                    ),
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

class _MiniModeTab extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  const _MiniModeTab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? (isDark ? const Color(0xFF10B981) : AppColors.primaryBlue)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13,
              color: selected
                  ? Colors.white
                  : (isDark ? Colors.white70 : AppColors.lightTextSecondary),
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: selected
                    ? Colors.white
                    : (isDark ? Colors.white70 : AppColors.lightTextSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FormatOption extends StatelessWidget {
  final String label;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  const _FormatOption({
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? (isDark ? AppColors.darkSurface : Colors.white)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected
                ? (isDark ? Colors.white : AppColors.lightTextPrimary)
                : (isDark ? Colors.white60 : AppColors.lightTextSecondary),
          ),
        ),
      ),
    );
  }
}

class _ActionPillButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? accent;
  final VoidCallback? onTap;

  const _ActionPillButton({
    required this.icon,
    required this.label,
    this.accent,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fg = accent ?? Colors.white;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13.5, color: fg),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: fg,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DialogLoupeQuadPainter extends CustomPainter {
  final DocumentQuadCorners corners;

  const _DialogLoupeQuadPainter({required this.corners});

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(corners.topLeft.dx * size.width, corners.topLeft.dy * size.height)
      ..lineTo(
          corners.topRight.dx * size.width, corners.topRight.dy * size.height)
      ..lineTo(corners.bottomRight.dx * size.width,
          corners.bottomRight.dy * size.height)
      ..lineTo(corners.bottomLeft.dx * size.width,
          corners.bottomLeft.dy * size.height)
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF10B981).withValues(alpha: 0.9)
        ..strokeWidth = 1.2
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _DialogLoupeQuadPainter oldDelegate) =>
      oldDelegate.corners != corners;
}

class _DialogQuadOverlayPainter extends CustomPainter {
  final DocumentQuadCorners corners;
  final Rect imageRect;
  final int? activeHandle;

  const _DialogQuadOverlayPainter({
    required this.corners,
    required this.imageRect,
    required this.activeHandle,
  });

  @override
  void paint(Canvas canvas, Size size) {
    Offset pt(Offset norm) => Offset(
          imageRect.left + norm.dx * imageRect.width,
          imageRect.top + norm.dy * imageRect.height,
        );

    final p0 = pt(corners.topLeft);
    final p1 = pt(corners.topRight);
    final p2 = pt(corners.bottomRight);
    final p3 = pt(corners.bottomLeft);

    final quadPath = Path()
      ..moveTo(p0.dx, p0.dy)
      ..lineTo(p1.dx, p1.dy)
      ..lineTo(p2.dx, p2.dy)
      ..lineTo(p3.dx, p3.dy)
      ..close();

    final fullRect = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final scrim = Path.combine(PathOperation.difference, fullRect, quadPath);
    canvas.drawPath(
      scrim,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.56)
        ..style = PaintingStyle.fill,
    );

    if (activeHandle != null) {
      final gridPaint = Paint()
        ..color = const Color(0xFF34D399).withValues(alpha: 0.32)
        ..strokeWidth = 1.0;
      for (int i = 1; i <= 2; i++) {
        final t = i / 3.0;
        canvas.drawLine(Offset.lerp(p0, p1, t)!, Offset.lerp(p3, p2, t)!, gridPaint);
        canvas.drawLine(Offset.lerp(p0, p3, t)!, Offset.lerp(p1, p2, t)!, gridPaint);
      }
    }

    const accent = Color(0xFF10B981);
    canvas.drawPath(
      quadPath,
      Paint()
        ..color = accent.withValues(alpha: 0.30)
        ..strokeWidth = 6.0
        ..style = PaintingStyle.stroke
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawPath(
      quadPath,
      Paint()
        ..color = accent
        ..strokeWidth = 2.4
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round,
    );

    final mids = <Offset>[
      (p0 + p1) * 0.5,
      (p1 + p2) * 0.5,
      (p2 + p3) * 0.5,
      (p3 + p0) * 0.5,
    ];
    final edges = <(Offset, Offset)>[(p0, p1), (p1, p2), (p2, p3), (p3, p0)];

    for (int i = 0; i < 4; i++) {
      final isEdgeActive = activeHandle == (i + 4);
      final dir = edges[i].$2 - edges[i].$1;
      final angle = math.atan2(dir.dy, dir.dx);
      canvas.save();
      canvas.translate(mids[i].dx, mids[i].dy);
      canvas.rotate(angle);
      final pill = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset.zero,
          width: isEdgeActive ? 26 : 20,
          height: isEdgeActive ? 9 : 7,
        ),
        const Radius.circular(5),
      );
      canvas.drawRRect(pill, Paint()..color = Colors.white);
      canvas.drawRRect(
        pill,
        Paint()
          ..color = accent
          ..strokeWidth = 2.0
          ..style = PaintingStyle.stroke,
      );
      canvas.restore();
    }

    final pts = <Offset>[p0, p1, p2, p3];
    for (int i = 0; i < 4; i++) {
      final isPinActive = activeHandle == i;
      canvas.drawCircle(
        pts[i],
        isPinActive ? 17 : 13,
        Paint()..color = accent.withValues(alpha: isPinActive ? 0.35 : 0.22),
      );
      canvas.drawCircle(
        pts[i],
        isPinActive ? 11 : 9,
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(
        pts[i],
        isPinActive ? 6.2 : 5.0,
        Paint()..color = accent,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DialogQuadOverlayPainter oldDelegate) {
    return oldDelegate.corners != corners ||
        oldDelegate.imageRect != imageRect ||
        oldDelegate.activeHandle != activeHandle;
  }
}
