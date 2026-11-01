import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import '../../../../core/theme/app_colors.dart';

class VisualPdfPage {
  final int originalPageNumber; // 1-based
  final Uint8List thumbnailPng;
  int rotationAngle; // 0, 90, 180, 270

  VisualPdfPage({
    required this.originalPageNumber,
    required this.thumbnailPng,
    this.rotationAngle = 0,
  });
}

class PdfVisualOrganizerDialog extends StatefulWidget {
  final String pdfPath;

  const PdfVisualOrganizerDialog({super.key, required this.pdfPath});

  static Future<Map<String, dynamic>?> show(
    BuildContext context,
    String pdfPath,
  ) {
    return showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PdfVisualOrganizerDialog(pdfPath: pdfPath),
    );
  }

  @override
  State<PdfVisualOrganizerDialog> createState() =>
      _PdfVisualOrganizerDialogState();
}

class _PdfVisualOrganizerDialogState extends State<PdfVisualOrganizerDialog> {
  bool _isLoading = true;
  String? _errorMessage;
  List<VisualPdfPage> _pages = [];
  List<VisualPdfPage> _originalPages = [];

  @override
  void initState() {
    super.initState();
    _loadPdfPages();
  }

  Future<void> _loadPdfPages() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final file = File(widget.pdfPath);
      if (!file.existsSync()) {
        throw Exception('PDF file not found on disk');
      }

      final bytes = await file.readAsBytes();
      final List<VisualPdfPage> loaded = [];
      int pageNum = 1;

      // Rasterize pages at 72 DPI for smooth, lightweight thumbnails
      await for (final page in Printing.raster(bytes, dpi: 72)) {
        final pngBytes = await page.toPng();
        loaded.add(
          VisualPdfPage(
            originalPageNumber: pageNum,
            thumbnailPng: pngBytes,
          ),
        );
        pageNum++;
      }

      if (loaded.isEmpty) {
        throw Exception('The document does not contain any readable pages.');
      }

      setState(() {
        _pages = loaded;
        _originalPages = List.from(loaded);
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  void _rotatePage(int index) {
    setState(() {
      _pages[index].rotationAngle = (_pages[index].rotationAngle + 90) % 360;
    });
  }

  void _removePage(int index) {
    if (_pages.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cannot delete the last remaining page.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }
    setState(() {
      _pages.removeAt(index);
    });
  }

  void _reset() {
    setState(() {
      _pages = _originalPages
          .map(
            (p) => VisualPdfPage(
              originalPageNumber: p.originalPageNumber,
              thumbnailPng: p.thumbnailPng,
              rotationAngle: 0,
            ),
          )
          .toList();
    });
  }

  void _apply() {
    final order = _pages.map((p) => p.originalPageNumber).toList();
    final rotations = <int, int>{};
    for (final p in _pages) {
      if (p.rotationAngle != 0) {
        rotations[p.originalPageNumber] = p.rotationAngle;
      }
    }

    Navigator.of(context).pop({
      'order': order,
      'rotations': rotations,
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titlePadding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              const Icon(Icons.dashboard_customize_outlined, color: AppColors.primaryBlue),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Visual Page Organizer',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    'Drag pages to reorder, tap rotate or delete',
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.onSurface.withOpacity(0.6),
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                ],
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
        width: 680,
        height: 480,
        child: _isLoading
            ? const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text('Rendering page thumbnails...'),
                  ],
                ),
              )
            : _errorMessage != null
                ? Center(
                    child: Text(
                      'Error loading pages: $_errorMessage',
                      style: const TextStyle(color: Colors.red),
                    ),
                  )
                : Column(
                    children: [
                      // Subheader actions
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${_pages.length} pages selected',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _reset,
                            icon: const Icon(Icons.refresh, size: 16),
                            label: const Text('Reset to Original'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),

                      // Reorderable Grid
                      Expanded(
                        child: ReorderableListView.builder(
                          scrollDirection: Axis.vertical,
                          itemCount: _pages.length,
                          onReorder: (oldIdx, newIdx) {
                            setState(() {
                              if (newIdx > oldIdx) newIdx--;
                              final item = _pages.removeAt(oldIdx);
                              _pages.insert(newIdx, item);
                            });
                          },
                          itemBuilder: (ctx, index) {
                            final page = _pages[index];
                            return Card(
                              key: ValueKey('page_${page.originalPageNumber}_$index'),
                              margin: const EdgeInsets.symmetric(vertical: 6),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: BorderSide(
                                  color: theme.colorScheme.outlineVariant.withOpacity(0.5),
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(10),
                                child: Row(
                                  children: [
                                    // Drag handle indicator
                                    const Icon(Icons.drag_indicator, color: Colors.grey),
                                    const SizedBox(width: 10),

                                    // Thumbnail preview with rotation
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: RotatedBox(
                                        quarterTurns: (page.rotationAngle / 90).round(),
                                        child: Image.memory(
                                          page.thumbnailPng,
                                          width: 65,
                                          height: 90,
                                          fit: BoxFit.contain,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 16),

                                    // Page Details
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Page ${index + 1}',
                                            style: const TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            'Original: Page ${page.originalPageNumber}'
                                            '${page.rotationAngle != 0 ? " • Rotated ${page.rotationAngle}°" : ""}',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: theme.colorScheme.onSurface.withOpacity(0.6),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),

                                    // Actions: Rotate & Delete
                                    IconButton(
                                      icon: const Icon(Icons.rotate_right),
                                      tooltip: 'Rotate 90°',
                                      onPressed: () => _rotatePage(index),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                                      tooltip: 'Delete page',
                                      onPressed: () => _removePage(index),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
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
          onPressed: _isLoading || _pages.isEmpty ? null : _apply,
          icon: const Icon(Icons.check, size: 16),
          label: const Text('Save Reorganized PDF'),
        ),
      ],
    );
  }
}
