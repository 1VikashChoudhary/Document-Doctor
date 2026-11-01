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
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      const size = Size(600, 300);

      // Render strokes with transparent background
      for (final stroke in _strokes) {
        if (stroke.points.isEmpty) continue;
        final paint = Paint()
          ..color = stroke.color
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = stroke.strokeWidth * 1.5
          ..style = PaintingStyle.stroke;

        if (stroke.points.length == 1) {
          canvas.drawCircle(
            stroke.points[0],
            (stroke.strokeWidth * 1.5) / 2,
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
      final img = await picture.toImage(size.width.toInt(), size.height.toInt());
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
      titlePadding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
      contentPadding: const EdgeInsets.symmetric(horizontal: 24),
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Row(
            children: [
              Icon(Icons.draw_outlined, color: AppColors.primaryBlue),
              SizedBox(width: 10),
              Text(
                'Digital Signature',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 20),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Sign on the pad below with your finger or stylus. Your signature will be saved as a high-resolution transparent stamp.',
              style: TextStyle(
                fontSize: 12.5,
                color: theme.colorScheme.onSurface.withOpacity(0.65),
              ),
            ),
            const SizedBox(height: 14),

            // Drawing Canvas Area
            Container(
              height: 200,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E2430) : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                  width: 1.5,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(
                  children: [
                    // Guide Line
                    Positioned(
                      bottom: 45,
                      left: 20,
                      right: 20,
                      child: Container(
                        height: 1,
                        color: (isDark ? Colors.white : Colors.black).withOpacity(0.12),
                      ),
                    ),
                    const Positioned(
                      bottom: 24,
                      left: 24,
                      child: Text(
                        'x __________________________',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                          letterSpacing: 1.2,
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
            const SizedBox(height: 14),

            // Controls: Color & Stroke Width & Actions
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Color Picker Options
                Row(
                  children: [
                    _colorOption(const Color(0xFF0D47A1), 'Ink Blue'),
                    const SizedBox(width: 8),
                    _colorOption(Colors.black, 'Black'),
                    const SizedBox(width: 8),
                    _colorOption(const Color(0xFF37474F), 'Slate'),
                  ],
                ),
                // Thickness Toggle
                Row(
                  children: [
                    _thicknessOption(2.0, Icons.line_weight_sharp),
                    const SizedBox(width: 4),
                    _thicknessOption(3.5, Icons.edit),
                    const SizedBox(width: 4),
                    _thicknessOption(5.0, Icons.brush),
                  ],
                ),
                // Clear & Undo
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.undo, size: 20),
                      tooltip: 'Undo last stroke',
                      onPressed: _strokes.isEmpty ? null : _undo,
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, size: 20),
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
      actionsPadding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton.icon(
          onPressed: _isSaving ? null : _exportSignature,
          icon: _isSaving
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.check, size: 16),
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
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(
              color: isSelected ? AppColors.primaryBlue : Colors.grey.withOpacity(0.4),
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
      icon: Icon(icon, size: 16),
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
