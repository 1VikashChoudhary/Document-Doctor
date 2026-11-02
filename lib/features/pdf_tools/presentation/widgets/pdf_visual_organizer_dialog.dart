import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
    HapticFeedback.lightImpact();
    setState(() {
      _pages[index].rotationAngle = (_pages[index].rotationAngle + 90) % 360;
    });
  }

  void _duplicatePage(int index) {
    HapticFeedback.mediumImpact();
    final p = _pages[index];
    setState(() {
      _pages.insert(
        index + 1,
        VisualPdfPage(
          originalPageNumber: p.originalPageNumber,
          thumbnailPng: p.thumbnailPng,
          rotationAngle: p.rotationAngle,
        ),
      );
    });
  }

  void _removePage(int index) {
    HapticFeedback.mediumImpact();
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

  void _showZoomPreview(VisualPdfPage page, int displayIndex) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Page $displayIndex Preview',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Flexible(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: InteractiveViewer(
                  panEnabled: true,
                  minScale: 0.8,
                  maxScale: 4.0,
                  child: RotatedBox(
                    quarterTurns: (page.rotationAngle / 90).round(),
                    child: Image.memory(
                      page.thumbnailPng,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _reset() {
    HapticFeedback.lightImpact();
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
    HapticFeedback.selectionClick();
    final order = _pages.map((p) => p.originalPageNumber).toList();
    final rotations = <int, int>{};
    for (int i = 0; i < _pages.length; i++) {
      if (_pages[i].rotationAngle != 0) {
        rotations[i] = _pages[i].rotationAngle;
        rotations[_pages[i].originalPageNumber] = _pages[i].rotationAngle;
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
    final screenSize = MediaQuery.of(context).size;
    final isCompact = screenSize.width < 520;

    return AlertDialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: isCompact ? 12 : 28,
        vertical: isCompact ? 16 : 24,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titlePadding: EdgeInsets.zero,
      contentPadding: EdgeInsets.fromLTRB(
        isCompact ? 14 : 20,
        14,
        isCompact ? 14 : 20,
        4,
      ),
      title: Container(
        padding: EdgeInsets.fromLTRB(
          isCompact ? 16 : 22,
          16,
          isCompact ? 10 : 16,
          16,
        ),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF0B1120), Color(0xFF131E33), Color(0xFF0F252E)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          border: Border(
            bottom: BorderSide(color: Colors.white.withValues(alpha: 0.10)),
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: const Color(0xFF38BDF8).withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: const Color(0xFF38BDF8).withValues(alpha: 0.30),
                ),
              ),
              child: const Icon(
                Icons.dashboard_customize_outlined,
                color: Color(0xFF38BDF8),
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Visual Page Organizer',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Drag pages to reorder, tap to zoom, rotate or delete',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.white.withValues(alpha: 0.72),
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close_rounded, size: 20, color: Colors.white70),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
      content: SizedBox(
        width: 680,
        height: (screenSize.height * 0.62).clamp(300.0, 500.0),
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
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Text(
                            '${_pages.length} pages selected',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _reset,
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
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
                          onReorderItem: (oldIdx, newIdx) {
                            setState(() {
                              final item = _pages.removeAt(oldIdx);
                              _pages.insert(newIdx, item);
                            });
                          },
                          itemBuilder: (ctx, index) {
                            final page = _pages[index];
                            return Card(
                              key: ObjectKey(page),
                              margin: const EdgeInsets.symmetric(vertical: 5),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(13),
                                side: BorderSide(
                                  color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
                                ),
                              ),
                              child: Padding(
                                padding: EdgeInsets.all(isCompact ? 8 : 10),
                                child: Row(
                                  children: [
                                    // Drag handle indicator
                                    Icon(
                                      Icons.drag_indicator_rounded,
                                      color: Colors.grey,
                                      size: isCompact ? 18 : 22,
                                    ),
                                    SizedBox(width: isCompact ? 6 : 10),

                                    // Thumbnail preview with rotation & zoom on tap
                                    Tooltip(
                                      message: 'Tap to zoom page',
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(8),
                                        onTap: () => _showZoomPreview(page, index + 1),
                                        child: Stack(
                                          children: [
                                            ClipRRect(
                                              borderRadius: BorderRadius.circular(8),
                                              child: RotatedBox(
                                                quarterTurns: (page.rotationAngle / 90).round(),
                                                child: Image.memory(
                                                  page.thumbnailPng,
                                                  width: isCompact ? 50 : 65,
                                                  height: isCompact ? 70 : 90,
                                                  fit: BoxFit.contain,
                                                ),
                                              ),
                                            ),
                                            Positioned(
                                              right: 2,
                                              bottom: 2,
                                              child: Container(
                                                padding: const EdgeInsets.all(2),
                                                decoration: BoxDecoration(
                                                  color: Colors.black.withValues(alpha: 0.6),
                                                  borderRadius: BorderRadius.circular(4),
                                                ),
                                                child: const Icon(
                                                  Icons.zoom_in_rounded,
                                                  color: Colors.white,
                                                  size: 13,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    SizedBox(width: isCompact ? 10 : 16),

                                    // Page Details
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Page ${index + 1}',
                                            style: const TextStyle(
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            'Original: Page ${page.originalPageNumber}'
                                            '${page.rotationAngle != 0 ? " • ${page.rotationAngle}°" : ""}',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              color: theme.colorScheme.onSurface.withValues(alpha: 0.62),
                                            ),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),

                                    // Actions: Rotate, Duplicate, Delete
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      constraints: const BoxConstraints(
                                        minWidth: 32,
                                        minHeight: 32,
                                      ),
                                      icon: const Icon(Icons.rotate_right_rounded, size: 19),
                                      tooltip: 'Rotate 90°',
                                      onPressed: () => _rotatePage(index),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      constraints: const BoxConstraints(
                                        minWidth: 32,
                                        minHeight: 32,
                                      ),
                                      icon: const Icon(Icons.copy_rounded, size: 18),
                                      tooltip: 'Duplicate page',
                                      onPressed: () => _duplicatePage(index),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      constraints: const BoxConstraints(
                                        minWidth: 32,
                                        minHeight: 32,
                                      ),
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        color: AppColors.errorRed,
                                        size: 19,
                                      ),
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
