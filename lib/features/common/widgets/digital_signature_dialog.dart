import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

class SignatureStroke {
  final List<Offset> points;
  final Color color;
  final double strokeWidth;

  const SignatureStroke({
    required this.points,
    required this.color,
    required this.strokeWidth,
  });
}

class DigitalSignatureDialog extends StatefulWidget {
  const DigitalSignatureDialog({super.key});

  static Future<Uint8List?> show(BuildContext context) {
    return showDialog<Uint8List>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const DigitalSignatureDialog(),
    );
  }

  @override
  State<DigitalSignatureDialog> createState() => _DigitalSignatureDialogState();
}

class _DigitalSignatureDialogState extends State<DigitalSignatureDialog> {
  final List<SignatureStroke> _strokes = [];
  List<Offset> _currentPoints = [];
  Color _selectedColor = const Color(0xFF0D47A1); // Ink Blue
  double _selectedWidth = 3.0;
  bool _isSaving = false;

  void _undo() {
    if (_strokes.isNotEmpty) {
      setState(() {
        _strokes.removeLast();
      });
    }
  }

  void _clear() {
    setState(() {
      _strokes.clear();
      _currentPoints.clear();
    });
  }

  Future<void> _exportSignature() async {
    if (_strokes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please draw your signature before saving.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      // Compute tight ink bounding box so signature renders crisp & centered
      // regardless of mobile vs desktop canvas width!
      double minX = double.infinity;
      double minY = double.infinity;
      double maxX = -double.infinity;
      double maxY = -double.infinity;

      for (final stroke in _strokes) {
        for (final p in stroke.points) {
          minX = math.min(minX, p.dx - stroke.strokeWidth);
          minY = math.min(minY, p.dy - stroke.strokeWidth);
          maxX = math.max(maxX, p.dx + stroke.strokeWidth);
          maxY = math.max(maxY, p.dy + stroke.strokeWidth);
        }
      }

      if (!minX.isFinite || !minY.isFinite) {
        minX = 0;
        minY = 0;
        maxX = 400;
        maxY = 180;
      }

      const pad = 16.0;
      final srcW = math.max(40.0, (maxX - minX) + pad * 2);
      final srcH = math.max(24.0, (maxY - minY) + pad * 2);
      const targetOutW = 640.0;
      final scale = targetOutW / srcW;
      final outW = targetOutW.round();
      final outH = math.max(120, (srcH * scale).round());

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.scale(scale, scale);
      canvas.translate(-minX + pad, -minY + pad);

      for (final stroke in _strokes) {
        if (stroke.points.isEmpty) continue;
        final paint = Paint()
          ..color = stroke.color
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = stroke.strokeWidth
          ..style = PaintingStyle.stroke;

        if (stroke.points.length == 1) {
          canvas.drawCircle(
            stroke.points[0],
            stroke.strokeWidth / 2,
            paint..style = PaintingStyle.fill,
          );
          continue;
        }

        final path = Path()..moveTo(stroke.points[0].dx, stroke.points[0].dy);
        for (int i = 1; i < stroke.points.length; i++) {
          final p0 = stroke.points[i - 1];
          final p1 = stroke.points[i];
          path.quadraticBezierTo(
            p0.dx,
            p0.dy,
            (p0.dx + p1.dx) / 2,
            (p0.dy + p1.dy) / 2,
          );
        }
        canvas.drawPath(path, paint);
      }

      final picture = recorder.endRecording();
      final img = await picture.toImage(outW, outH);
      final byteData = await img.toByteData(format: ui.ImageByteFormat.png);

      if (byteData != null && mounted) {
        Navigator.of(context).pop(byteData.buffer.asUint8List());
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titlePadding: const EdgeInsets.fromLTRB(22, 18, 16, 10),
      contentPadding: const EdgeInsets.symmetric(horizontal: 22),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.primaryBlue.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.draw_outlined,
              color: AppColors.primaryBlue,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Digital Signature',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded, size: 20),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Sign on the pad below with your finger, mouse, or stylus. Your signature is auto-cropped into a crisp transparent vector-grade stamp.',
              style: TextStyle(
                fontSize: 12.5,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.68),
              ),
            ),
            const SizedBox(height: 14),

            // Drawing Canvas Area
            Container(
              height: 200,
              decoration: BoxDecoration(
                color:
                    isDark ? const Color(0xFF18202D) : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                  width: 1.5,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(
                  children: [
                    // Guide Line
                    Positioned(
                      bottom: 44,
                      left: 20,
                      right: 20,
                      child: Container(
                        height: 1,
                        color: (isDark ? Colors.white : Colors.black)
                            .withValues(alpha: 0.12),
                      ),
                    ),
                    Positioned(
                      bottom: 22,
                      left: 22,
                      child: Text(
                        'SIGN ABOVE BASELINE',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: 0.35),
                          letterSpacing: 1.0,
                        ),
                      ),
                    ),
                    // Gesture Canvas
                    GestureDetector(
                      onPanStart: (details) {
                        final local = details.localPosition;
                        setState(() {
                          _currentPoints = [local];
                          _strokes.add(
                            SignatureStroke(
                              points: _currentPoints,
                              color: _selectedColor,
                              strokeWidth: _selectedWidth,
                            ),
                          );
                        });
                      },
                      onPanUpdate: (details) {
                        setState(() {
                          _currentPoints.add(details.localPosition);
                        });
                      },
                      onPanEnd: (_) {
                        setState(() {
                          _currentPoints = [];
                        });
                      },
                      child: CustomPaint(
                        painter: _SignaturePainter(strokes: _strokes),
                        size: Size.infinite,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Responsive Controls: Color & Stroke Width & Actions
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _colorOption(const Color(0xFF0D47A1), 'Ink Blue'),
                    const SizedBox(width: 8),
                    _colorOption(Colors.black, 'Black'),
                    const SizedBox(width: 8),
                    _colorOption(const Color(0xFF37474F), 'Slate'),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _thicknessOption(2.0, Icons.line_weight_sharp),
                    _thicknessOption(3.5, Icons.edit),
                    _thicknessOption(5.0, Icons.brush),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.undo_rounded, size: 20),
                      tooltip: 'Undo last stroke',
                      onPressed: _strokes.isEmpty ? null : _undo,
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, size: 20),
                      tooltip: 'Clear canvas',
                      onPressed: _strokes.isEmpty ? null : _clear,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          onPressed: _isSaving ? null : _exportSignature,
          icon: _isSaving
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.check_rounded, size: 16),
          label: Text(_isSaving ? 'Processing...' : 'Apply Signature'),
        ),
      ],
    );
  }

  Widget _colorOption(Color color, String tooltip) {
    final isSelected = _selectedColor == color;
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: () => setState(() => _selectedColor = color),
        child: Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(
              color: isSelected
                  ? AppColors.primaryBlue
                  : Colors.grey.withValues(alpha: 0.4),
              width: isSelected ? 2.5 : 1,
            ),
          ),
          child: isSelected
              ? const Icon(Icons.check, size: 14, color: Colors.white)
              : null,
        ),
      ),
    );
  }

  Widget _thicknessOption(double width, IconData icon) {
    final isSelected = _selectedWidth == width;
    return IconButton(
      visualDensity: VisualDensity.compact,
      icon: Icon(icon, size: 17),
      color: isSelected ? AppColors.primaryBlue : Colors.grey,
      onPressed: () => setState(() => _selectedWidth = width),
    );
  }
}

class _SignaturePainter extends CustomPainter {
  final List<SignatureStroke> strokes;

  _SignaturePainter({required this.strokes});

  @override
  void paint(Canvas canvas, Size size) {
    for (final stroke in strokes) {
      if (stroke.points.isEmpty) continue;
      final paint = Paint()
        ..color = stroke.color
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = stroke.strokeWidth
        ..style = PaintingStyle.stroke;

      if (stroke.points.length == 1) {
        canvas.drawCircle(
          stroke.points[0],
          stroke.strokeWidth / 2,
          paint..style = PaintingStyle.fill,
        );
        continue;
      }

      final path = Path()..moveTo(stroke.points[0].dx, stroke.points[0].dy);
      for (int i = 1; i < stroke.points.length; i++) {
        final p0 = stroke.points[i - 1];
        final p1 = stroke.points[i];
        path.quadraticBezierTo(
          p0.dx,
          p0.dy,
          (p0.dx + p1.dx) / 2,
          (p0.dy + p1.dy) / 2,
        );
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter oldDelegate) => true;
}
