import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';

import '../../../core/services/file_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/file_utils.dart';
import '../../common/widgets/app_card.dart';
import '../../history/data/history_repository.dart';
import '../../history/domain/models/history_entry.dart';
import '../../settings/data/settings_controller.dart';
import '../domain/models/document_quad_corners.dart';
import '../domain/models/scanned_document_page.dart';
import '../domain/services/document_scanner_service.dart';

class DocumentScannerScreen extends ConsumerStatefulWidget {
  final void Function(int tabIndex, {int subTab})? onNavigate;
  final void Function(List<String> paths)? onSendToPdf;

  const DocumentScannerScreen({
    super.key,
    this.onNavigate,
    this.onSendToPdf,
  });

  @override
  ConsumerState<DocumentScannerScreen> createState() => _DocumentScannerScreenState();
}

class _DocumentScannerScreenState extends ConsumerState<DocumentScannerScreen> {
  final List<ScannedDocumentPage> _pages = [];
  int _activePageIndex = 0;

  bool _isAutoDetecting = false;
  bool _isProcessingExport = false;
  int? _activeCornerIndex; // 0 = TL, 1 = TR, 2 = BR, 3 = BL

  DocumentPageExportFormat _selectedPageFormat = DocumentPageExportFormat.a4;
  bool _exportAsPdf = false; // Default to Image (JPG) as requested

  ScannedDocumentPage? get _currentPage =>
      _pages.isNotEmpty && _activePageIndex < _pages.length
          ? _pages[_activePageIndex]
          : null;

  // ---------------------------------------------------------------------------
  // Camera & Gallery Scanning Workflow
  // ---------------------------------------------------------------------------

  /// Launches live native camera scanner (Google ML Kit on Android with auto-capture & edge tracking)
  /// or falls back to camera capture on Desktop.
  Future<void> _startSmartCameraScan() async {
    HapticService.selection();
    try {
      final capturedPaths = await DocumentScannerService.captureLiveDocuments();
      if (capturedPaths.isNotEmpty && mounted) {
        await _addImages(capturedPaths);
      }
    } catch (e) {
      debugPrint('Error starting camera scan: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Camera scan error: $e'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      }
    }
  }

  Future<void> _pickFromGallery() async {
    final paths = await FileService.pickImages();
    if (paths.isNotEmpty && mounted) {
      await _addImages(paths);
    }
  }

  Future<void> _addImages(List<String> paths) async {
    setState(() => _isAutoDetecting = true);
    HapticService.selection();

    final List<ScannedDocumentPage> newPages = [];
    for (int i = 0; i < paths.length; i++) {
      final path = paths[i];
      final docInfo = await DocumentScannerService.autoDetectDocument(path);
      newPages.add(
        ScannedDocumentPage(
          id: '${DateTime.now().microsecondsSinceEpoch}_$i',
          originalImagePath: path,
          corners: docInfo.corners,
          filter: DocumentScanFilter.magicColor,
          originalWidth: docInfo.imageWidth,
          originalHeight: docInfo.imageHeight,
        ),
      );
    }

    if (mounted) {
      setState(() {
        _pages.addAll(newPages);
        _activePageIndex = _pages.length - newPages.length;
        _isAutoDetecting = false;
      });
      HapticService.success();
    }
  }

  Future<void> _runAutoDetectOnCurrent() async {
    final page = _currentPage;
    if (page == null) return;

    setState(() => _isAutoDetecting = true);
    HapticService.selection();

    final docInfo = await DocumentScannerService.autoDetectDocument(page.originalImagePath);
    if (mounted) {
      setState(() {
        _pages[_activePageIndex] = page.copyWith(
          corners: docInfo.corners,
          originalWidth: docInfo.imageWidth > 0 ? docInfo.imageWidth : page.originalWidth,
          originalHeight: docInfo.imageHeight > 0 ? docInfo.imageHeight : page.originalHeight,
        );
        _isAutoDetecting = false;
      });
      HapticService.success();
    }
  }

  void _snapCurrentToFullBounds() {
    final page = _currentPage;
    if (page == null) return;
    setState(() {
      _pages[_activePageIndex] = page.copyWith(corners: DocumentQuadCorners.fullBounds);
    });
    HapticService.selection();
  }

  void _resetCurrentToInset() {
    final page = _currentPage;
    if (page == null) return;
    setState(() {
      _pages[_activePageIndex] = page.copyWith(corners: DocumentQuadCorners.defaultInset);
    });
    HapticService.selection();
  }

  Future<void> _showDeskewPreviewDialog() async {
    final page = _currentPage;
    if (page == null) return;

    HapticService.selection();

    // Show a loading dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const Center(
        child: Card(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Color(0xFF10B981),
                  ),
                ),
                SizedBox(width: 16),
                Text('Rendering Deskew Preview...', style: TextStyle(fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      final tempDir = Directory.systemTemp.createTempSync('deskew_preview_');
      final previewPath = '${tempDir.path}/preview_page_${_activePageIndex + 1}.jpg';

      final res = await DocumentScannerService.scanAndEnhanceDocument(
        DocumentScannerParams(
          inputPath: page.originalImagePath,
          outputPath: previewPath,
          topLeft: page.corners.topLeft,
          topRight: page.corners.topRight,
          bottomRight: page.corners.bottomRight,
          bottomLeft: page.corners.bottomLeft,
          filter: page.filter,
          exportAsPdf: false,
          rotationDegrees: page.rotationDegrees,
        ),
      );

      if (mounted) Navigator.of(context, rootNavigator: true).pop();

      if (!res.isSuccess || !File(res.outputPath).existsSync()) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to generate preview: ${res.errorMessage}')),
          );
        }
        return;
      }

      if (!mounted) return;

      final isDark = Theme.of(context).brightness == Brightness.dark;

      await showDialog(
        context: context,
        builder: (ctx) {
          return Dialog(
            backgroundColor: isDark ? AppColors.darkSurface : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 10, 8),
                  child: Row(
                    children: [
                      const Icon(Icons.document_scanner_rounded, color: Color(0xFF10B981), size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Flattened Deskew Preview (Page ${_activePageIndex + 1})',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 20),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Flexible(
                  child: Container(
                    color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(ctx).size.height * 0.65,
                    ),
                    child: InteractiveViewer(
                      minScale: 0.8,
                      maxScale: 4.0,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: Image.file(
                              File(res.outputPath),
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(page.filter.icon, size: 14, color: const Color(0xFF10B981)),
                            const SizedBox(width: 6),
                            Text(
                              page.filter.label,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF10B981),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      ElevatedButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF10B981),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: const Text('Looks Good'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      );
    } catch (e) {
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error generating deskew preview: $e')),
        );
      }
    }
  }

  void _rotateCurrent(int deltaDegrees) {
    final page = _currentPage;
    if (page == null) return;
    final newAngle = (page.rotationDegrees + deltaDegrees) % 360;
    setState(() {
      _pages[_activePageIndex] = page.copyWith(rotationDegrees: newAngle);
    });
    HapticService.selection();
  }

  void _setFilter(DocumentScanFilter filter, {bool applyToAll = false}) {
    if (_pages.isEmpty) return;
    setState(() {
      if (applyToAll) {
        for (int i = 0; i < _pages.length; i++) {
          _pages[i] = _pages[i].copyWith(filter: filter);
        }
      } else {
        _pages[_activePageIndex] = _pages[_activePageIndex].copyWith(filter: filter);
      }
    });
    HapticService.selection();
  }

  void _removePage(int index) {
    if (index < 0 || index >= _pages.length) return;
    setState(() {
      _pages.removeAt(index);
      if (_activePageIndex >= _pages.length) {
        _activePageIndex = math.max(0, _pages.length - 1);
      }
    });
    HapticService.selection();
  }

  void _clearSession() {
    setState(() {
      _pages.clear();
      _activePageIndex = 0;
    });
    HapticService.selection();
  }

  // ---------------------------------------------------------------------------
  // Export & Compilation
  // ---------------------------------------------------------------------------

  Future<void> _exportDocument() async {
    if (_pages.isEmpty) return;

    setState(() => _isProcessingExport = true);
    HapticService.selection();

    try {
      final settings = ref.read(settingsProvider);
      final outDir = await FileService.getEffectiveOutputDirectory(
        settings.defaultOutputDirectory,
      );

      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final ext = _exportAsPdf ? 'pdf' : 'jpg';
      final fileName = 'DocScan_${_pages.length}p_$timestamp';
      final finalPath = FileUtils.getSafeUniquePath(outDir, fileName, ext);

      final result = await DocumentScannerService.batchProcessMultiPageDocument(
        BatchDocumentScanParams(
          pages: _pages,
          outputPath: finalPath,
          exportAsPdf: _exportAsPdf,
          pageFormat: _selectedPageFormat,
          targetDpi: 300,
        ),
      );

      if (mounted) {
        setState(() => _isProcessingExport = false);

        if (result.isSuccess) {
          final inBytes = _pages.fold<int>(
            0,
            (s, p) => s + (File(p.originalImagePath).existsSync() ? File(p.originalImagePath).lengthSync() : 0),
          );
          final outBytes = File(result.outputPath).existsSync() ? File(result.outputPath).lengthSync() : 0;
          await ref.read(historyListProvider.notifier).addEntry(
            HistoryEntry(
              id: timestamp.toString(),
              operationType: 'Smart Document Scanner',
              inputFiles: _pages.map((p) => p.originalImagePath).toList(),
              outputFile: result.outputPath,
              inputTotalBytes: inBytes,
              outputBytes: outBytes,
              timestamp: DateTime.now(),
              duration: result.duration,
              isSuccess: true,
            ),
          );

          HapticService.success();
          _showExportSuccessDialog(result);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(result.errorMessage ?? 'Error exporting scanned document'),
              backgroundColor: AppColors.errorRed,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessingExport = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Export failed: $e'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      }
    }
  }

  Future<void> _sendToImageToPdf() async {
    if (_pages.isEmpty) return;

    setState(() => _isProcessingExport = true);
    HapticService.selection();

    try {
      final tempDir = Directory.systemTemp.createTempSync('scanned_pdf_bridge_');
      final List<String> rectifiedImagePaths = [];

      for (int i = 0; i < _pages.length; i++) {
        final page = _pages[i];
        final outPath = '${tempDir.path}/scanned_page_${i + 1}.jpg';
        final res = await DocumentScannerService.scanAndEnhanceDocument(
          DocumentScannerParams(
            inputPath: page.originalImagePath,
            outputPath: outPath,
            topLeft: page.corners.topLeft,
            topRight: page.corners.topRight,
            bottomRight: page.corners.bottomRight,
            bottomLeft: page.corners.bottomLeft,
            filter: page.filter,
            exportAsPdf: false,
            rotationDegrees: page.rotationDegrees,
          ),
        );
        if (res.isSuccess) {
          rectifiedImagePaths.add(res.outputPath);
        }
      }

      if (mounted) {
        setState(() => _isProcessingExport = false);
        if (rectifiedImagePaths.isNotEmpty) {
          if (widget.onSendToPdf != null) {
            widget.onSendToPdf!(rectifiedImagePaths);
          }
          if (widget.onNavigate != null) {
            widget.onNavigate!(2); // Switch to Image to PDF tab
          }
          HapticService.success();
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessingExport = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error preparing pages for Image to PDF: $e'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Build Methods
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isDesktop = size.width >= 900;

    if (_pages.isEmpty) {
      return _buildEmptyState(context, isDesktop);
    }

    return _buildActiveStudio(context, isDesktop);
  }

  // ---------------------------------------------------------------------------
  // Empty State View (Aesthetic & Premium Hero)
  // ---------------------------------------------------------------------------

  Widget _buildEmptyState(BuildContext context, bool isDesktop) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(
        horizontal: isDesktop ? 48 : 20,
        vertical: isDesktop ? 40 : 24,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 780),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(height: 12),
              // Glowing Scanner Hero Badge
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF10B981), Color(0xFF06B6D4)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF10B981).withValues(alpha: 0.35),
                      blurRadius: 28,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.document_scanner_rounded,
                  size: 48,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Smart Document Scanner',
                style: TextStyle(
                  fontSize: isDesktop ? 28 : 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  color: theme.colorScheme.onSurface,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Auto-detects paper boundaries and captures automatically when steady. Deskews perspective, whitens paper & compiles multi-page PDFs.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: isDesktop ? 14.5 : 13,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.70),
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 32),

              // Action Buttons
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 16,
                runSpacing: 14,
                children: [
                  ElevatedButton.icon(
                    onPressed: _startSmartCameraScan,
                    icon: const Icon(Icons.camera_alt_rounded, size: 20),
                    label: const Text('Smart Camera Scan (Auto-Capture)'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 26,
                        vertical: 16,
                      ),
                      textStyle: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 4,
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _pickFromGallery,
                    icon: const Icon(Icons.photo_library_outlined, size: 20),
                    label: const Text('Browse Images / Pages'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 16,
                      ),
                      textStyle: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                      side: BorderSide(
                        color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                        width: 1.5,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 36),

              // Feature Highlights List / Grid
              if (isDesktop)
                GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                  childAspectRatio: 1.5,
                  children: const [
                    _ScannerFeatureCard(
                      icon: Icons.auto_awesome_rounded,
                      title: 'Smart Edge Detection',
                      description:
                          'Instant contour boundary detection snaps to paper edges automatically.',
                      color: Color(0xFF10B981),
                    ),
                    _ScannerFeatureCard(
                      icon: Icons.auto_fix_high_rounded,
                      title: 'Magic Color Whitening',
                      description:
                          'CamScanner-style paper whitening removes shadows and wrinkles while boosting ink.',
                      color: AppColors.accentCyan,
                    ),
                    _ScannerFeatureCard(
                      icon: Icons.dynamic_feed_rounded,
                      title: 'Multi-Page Batch Scan',
                      description:
                          'Scan and compile multiple document pages into unified multi-page PDF documents.',
                      color: AppColors.primaryBlue,
                    ),
                  ],
                )
              else
                const Column(
                  children: [
                    _ScannerFeatureCard(
                      icon: Icons.auto_awesome_rounded,
                      title: 'Smart Edge Detection',
                      description:
                          'Live contour detection automatically tracks and snaps to paper edges.',
                      color: Color(0xFF10B981),
                    ),
                    SizedBox(height: 12),
                    _ScannerFeatureCard(
                      icon: Icons.auto_fix_high_rounded,
                      title: 'Magic Color Whitening',
                      description:
                          'CamScanner-style paper whitening eliminates shadows and wrinkles while boosting text ink.',
                      color: AppColors.accentCyan,
                    ),
                    SizedBox(height: 12),
                    _ScannerFeatureCard(
                      icon: Icons.dynamic_feed_rounded,
                      title: 'Multi-Page Batch Scan',
                      description:
                          'Scan multiple pages seamlessly and export as single PDF or ZIP image set.',
                      color: AppColors.primaryBlue,
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Active Scanning Studio View (Sleek Edge-to-Edge Workbench)
  // ---------------------------------------------------------------------------

  Widget _buildActiveStudio(BuildContext context, bool isDesktop) {
    return Column(
      children: [
        // Minimal Floating Studio Header (No second AppBar!)
        _buildStudioHeader(context),

        // Main Document Workbench
        Expanded(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              isDesktop ? 24 : 10,
              6,
              isDesktop ? 24 : 10,
              6,
            ),
            child: _buildQuadCanvas(context),
          ),
        ),

        // Sleek Bottom Control Bar
        _buildBottomToolbar(context, isDesktop),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Minimal Floating Studio Header
  // ---------------------------------------------------------------------------

  Widget _buildStudioHeader(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        border: Border(
          bottom: BorderSide(
            color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          // Page Count Pill
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFF10B981).withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.document_scanner_rounded,
                  color: Color(0xFF10B981),
                  size: 15,
                ),
                const SizedBox(width: 6),
                Text(
                  'Page ${_activePageIndex + 1} of ${_pages.length}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF10B981),
                  ),
                ),
              ],
            ),
          ),

          const Spacer(),

          // Toolbar Action Icons with generous spacing
          if (_isAutoDetecting)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Color(0xFF10B981),
                ),
              ),
            )
          else
            _ToolbarIconButton(
              icon: Icons.auto_awesome_rounded,
              tooltip: 'Smart Auto-Detect Edges',
              color: const Color(0xFF10B981),
              onPressed: _runAutoDetectOnCurrent,
            ),
          _ToolbarIconButton(
            icon: Icons.visibility_rounded,
            tooltip: 'Preview Flat Document',
            color: const Color(0xFF10B981),
            onPressed: _showDeskewPreviewDialog,
          ),
          _ToolbarIconButton(
            icon: Icons.crop_free_rounded,
            tooltip: 'Snap to Full Page',
            onPressed: _snapCurrentToFullBounds,
          ),
          _ToolbarIconButton(
            icon: Icons.restart_alt_rounded,
            tooltip: 'Reset Inset',
            onPressed: _resetCurrentToInset,
          ),
          _ToolbarIconButton(
            icon: Icons.rotate_right_rounded,
            tooltip: 'Rotate 90°',
            onPressed: () => _rotateCurrent(90),
          ),
          _ToolbarIconButton(
            icon: Icons.delete_outline_rounded,
            tooltip: _pages.length > 1 ? 'Delete This Page' : 'Discard Scan',
            color: AppColors.errorRed,
            onPressed: () {
              if (_pages.length > 1) {
                _removePage(_activePageIndex);
              } else {
                _clearSession();
              }
            },
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Real-time GPU Filter Renderer
  // ---------------------------------------------------------------------------

  Widget _buildFilteredImage({
    required ScannedDocumentPage page,
    required BoxFit fit,
    Alignment alignment = Alignment.center,
  }) {
    final imageWidget = Image.file(
      File(page.originalImagePath),
      fit: fit,
      alignment: alignment,
    );

    switch (page.filter) {
      case DocumentScanFilter.original:
        return imageWidget;

      case DocumentScanFilter.grayscale:
        return ColorFiltered(
          colorFilter: const ColorFilter.matrix(<double>[
            0.299, 0.587, 0.114, 0, 0,
            0.299, 0.587, 0.114, 0, 0,
            0.299, 0.587, 0.114, 0, 0,
            0,     0,     0,     1, 0,
          ]),
          child: imageWidget,
        );

      case DocumentScanFilter.magicColor:
        // CamScanner style: boost contrast, clean paper background, sharpen ink
        return ColorFiltered(
          colorFilter: const ColorFilter.matrix(<double>[
            1.32, 0,    0,    0, -25,
            0,    1.32, 0,    0, -25,
            0,    0,    1.32, 0, -25,
            0,    0,    0,    1,   0,
          ]),
          child: imageWidget,
        );

      case DocumentScanFilter.blackAndWhite:
        // Smooth Hermite high-contrast monochrome: deep charcoal ink + clean white paper
        return ColorFiltered(
          colorFilter: const ColorFilter.matrix(<double>[
            0.5681, 1.1153, 0.2166, 0, -85,
            0.5681, 1.1153, 0.2166, 0, -85,
            0.5681, 1.1153, 0.2166, 0, -85,
            0,      0,      0,      1,   0,
          ]),
          child: imageWidget,
        );
    }
  }

  // ---------------------------------------------------------------------------
  // Interactive Quad Canvas with Exact Letterbox Coordinate Mapping & Loupe
  // ---------------------------------------------------------------------------

  Widget _buildQuadCanvas(BuildContext context) {
    final page = _currentPage!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isQuarterTurn = (page.rotationDegrees ~/ 90).isOdd;
            final natW = (isQuarterTurn ? page.originalHeight : page.originalWidth).toDouble();
            final natH = (isQuarterTurn ? page.originalWidth : page.originalHeight).toDouble();
            final imageSize = (natW > 0 && natH > 0) ? Size(natW, natH) : constraints.biggest;

            final fitted = applyBoxFit(BoxFit.contain, imageSize, constraints.biggest);
            final imageRect = Alignment.center.inscribe(
              fitted.destination,
              Offset.zero & constraints.biggest,
            );

            Offset toNorm(Offset screenPos) {
              final nx = ((screenPos.dx - imageRect.left) / imageRect.width).clamp(0.0, 1.0);
              final ny = ((screenPos.dy - imageRect.top) / imageRect.height).clamp(0.0, 1.0);
              return Offset(nx, ny);
            }

            return Stack(
              children: [
                // 1. Centered Rotated Document Image
                Positioned.fromRect(
                  rect: imageRect,
                  child: RotatedBox(
                    quarterTurns: (page.rotationDegrees ~/ 90),
                    child: _buildFilteredImage(
                      page: page,
                      fit: BoxFit.fill,
                    ),
                  ),
                ),

                // 2. High-Precision Quad Overlay Painter strictly mapped to imageRect
                Positioned.fill(
                  child: CustomPaint(
                    painter: _QuadOverlayPainter(
                      corners: page.corners,
                      imageRect: imageRect,
                      isDark: isDark,
                    ),
                  ),
                ),

                // 3. Gesture Detector for Dragging Corners mapped to imageRect
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanStart: (details) {
                      final touchNorm = toNorm(details.localPosition);

                      double dist(Offset a, Offset b) =>
                          math.sqrt(math.pow(a.dx - b.dx, 2) + math.pow(a.dy - b.dy, 2));

                      final d0 = dist(touchNorm, page.corners.topLeft);
                      final d1 = dist(touchNorm, page.corners.topRight);
                      final d2 = dist(touchNorm, page.corners.bottomRight);
                      final d3 = dist(touchNorm, page.corners.bottomLeft);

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
                      final updated = toNorm(details.localPosition);

                      setState(() {
                        switch (_activeCornerIndex!) {
                          case 0:
                            _pages[_activePageIndex] = page.copyWith(
                              corners: page.corners.copyWith(topLeft: updated),
                            );
                            break;
                          case 1:
                            _pages[_activePageIndex] = page.copyWith(
                              corners: page.corners.copyWith(topRight: updated),
                            );
                            break;
                          case 2:
                            _pages[_activePageIndex] = page.copyWith(
                              corners: page.corners.copyWith(bottomRight: updated),
                            );
                            break;
                          case 3:
                            _pages[_activePageIndex] = page.copyWith(
                              corners: page.corners.copyWith(bottomLeft: updated),
                            );
                            break;
                        }
                      });
                    },
                    onPanEnd: (_) {
                      setState(() => _activeCornerIndex = null);
                      HapticFeedback.selectionClick();
                    },
                  ),
                ),

                // 4. Magnifying Loupe
                if (_activeCornerIndex != null)
                  _buildLoupe(imageRect, constraints, page),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildLoupe(Rect imageRect, BoxConstraints constraints, ScannedDocumentPage page) {
    late Offset activeNorm;
    switch (_activeCornerIndex!) {
      case 0: activeNorm = page.corners.topLeft; break;
      case 1: activeNorm = page.corners.topRight; break;
      case 2: activeNorm = page.corners.bottomRight; break;
      case 3: activeNorm = page.corners.bottomLeft; break;
      default: activeNorm = const Offset(0.5, 0.5);
    }

    final screenX = imageRect.left + activeNorm.dx * imageRect.width;
    final screenY = imageRect.top + activeNorm.dy * imageRect.height;

    const loupeRadius = 52.0;
    double loupeLeft = screenX - loupeRadius;
    double loupeTop = screenY - loupeRadius - 70.0;

    if (loupeTop < 10) {
      loupeTop = screenY + 35.0;
    }
    loupeLeft = loupeLeft.clamp(10.0, constraints.maxWidth - loupeRadius * 2 - 10.0);

    return Positioned(
      left: loupeLeft,
      top: loupeTop,
      child: IgnorePointer(
        child: Container(
          width: loupeRadius * 2,
          height: loupeRadius * 2,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0xFF10B981), width: 3),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.50),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipOval(
            child: Stack(
              children: [
                Positioned.fill(
                  child: Transform.scale(
                    scale: 2.8,
                    alignment: Alignment(
                      activeNorm.dx * 2.0 - 1.0,
                      activeNorm.dy * 2.0 - 1.0,
                    ),
                    child: RotatedBox(
                      quarterTurns: (page.rotationDegrees ~/ 90),
                      child: _buildFilteredImage(
                        page: page,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
                Center(
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0xFF10B981), width: 2),
                      color: Colors.white.withValues(alpha: 0.35),
                    ),
                  ),
                ),
                Center(
                  child: CustomPaint(
                    size: const Size(24, 24),
                    painter: _CrosshairPainter(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Sleek Bottom Toolbar & Controls
  // ---------------------------------------------------------------------------

  Widget _buildBottomToolbar(BuildContext context, bool isDesktop) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final page = _currentPage!;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isDesktop ? 24 : 14,
        vertical: 8,
      ),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        border: Border(
          top: BorderSide(
            color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
            width: 1,
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Filter Chips Row
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: DocumentScanFilter.values.map((f) {
                      final isSelected = page.filter == f;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          avatar: Icon(f.icon, size: 14),
                          label: Text(f.label, style: const TextStyle(fontSize: 11.5)),
                          selected: isSelected,
                          onSelected: (_) => _setFilter(f),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
              if (_pages.length > 1)
                TextButton(
                  onPressed: () => _setFilter(page.filter, applyToAll: true),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Apply All', style: TextStyle(fontSize: 11)),
                ),
            ],
          ),

          const SizedBox(height: 8),

          // Multi-Page Thumbnails Strip (if > 1 page or Add Page)
          Row(
            children: [
              // Page Thumbnails
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: _pages.length,
                    itemBuilder: (context, idx) {
                      final p = _pages[idx];
                      final isActive = idx == _activePageIndex;

                      return GestureDetector(
                        onTap: () {
                          setState(() => _activePageIndex = idx);
                          HapticService.selection();
                        },
                        child: Container(
                          width: 40,
                          margin: const EdgeInsets.only(right: 8),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: isActive ? const Color(0xFF10B981) : Colors.transparent,
                              width: 2,
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: _buildFilteredImage(
                              page: p,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),

              // Add Page Action
              PopupMenuButton<String>(
                onSelected: (val) {
                  if (val == 'camera') _startSmartCameraScan();
                  if (val == 'gallery') _pickFromGallery();
                },
                itemBuilder: (ctx) => [
                  const PopupMenuItem(
                    value: 'camera',
                    child: Row(
                      children: [
                        Icon(Icons.camera_alt_outlined, size: 18),
                        SizedBox(width: 8),
                        Text('Smart Camera Scan'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'gallery',
                    child: Row(
                      children: [
                        Icon(Icons.photo_library_outlined, size: 18),
                        SizedBox(width: 8),
                        Text('Browse Gallery'),
                      ],
                    ),
                  ),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add, size: 16, color: Color(0xFF10B981)),
                      SizedBox(width: 4),
                      Text(
                        'Add Page',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF10B981),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          // Primary Export Button Row
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _isProcessingExport ? null : _exportDocument,
                  icon: _isProcessingExport
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : Icon(
                          _exportAsPdf
                              ? Icons.picture_as_pdf_rounded
                              : Icons.image_rounded,
                          size: 18,
                        ),
                  label: Text(
                    _exportAsPdf
                        ? 'Export PDF (${_pages.length} ${_pages.length == 1 ? 'Page' : 'Pages'})'
                        : (_pages.length == 1
                            ? 'Save Image (JPG)'
                            : 'Save Images (${_pages.length} JPGs)'),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 2,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // More Export Options Button (format, size, send to PDF)
              IconButton.filledTonal(
                onPressed: () => _showExportOptionsSheet(context),
                icon: const Icon(Icons.tune_rounded, size: 18),
                tooltip: 'Export & Layout Options',
                style: IconButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.all(13),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showExportOptionsSheet(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      backgroundColor: isDark ? AppColors.darkSurface : Colors.white,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  16,
                  20,
                  MediaQuery.of(ctx).viewInsets.bottom + 20,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.onSurface.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Export & Layout Settings',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 14),

                    // Format Segmented Toggle (Images JPG default first)
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(
                          value: false,
                          icon: Icon(Icons.image_outlined, size: 16),
                          label: Text('Images (JPG)'),
                        ),
                        ButtonSegment(
                          value: true,
                          icon: Icon(Icons.picture_as_pdf_rounded, size: 16),
                          label: Text('Multi-Page PDF'),
                        ),
                      ],
                      selected: {_exportAsPdf},
                      onSelectionChanged: (val) {
                        setState(() => _exportAsPdf = val.first);
                        setModalState(() {});
                      },
                    ),
                    if (_exportAsPdf) ...[
                      const SizedBox(height: 12),
                      DropdownButtonFormField<DocumentPageExportFormat>(
                        initialValue: _selectedPageFormat,
                        decoration: const InputDecoration(
                          labelText: 'Document Paper Size',
                          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        ),
                        items: DocumentPageExportFormat.values.map((f) {
                          return DropdownMenuItem(
                            value: f,
                            child: Text(f.label, style: const TextStyle(fontSize: 13)),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _selectedPageFormat = val);
                            setModalState(() {});
                          }
                        },
                      ),
                    ],
                    const SizedBox(height: 16),

                    // Send to Image to PDF Bridge
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _sendToImageToPdf();
                      },
                      icon: const Icon(Icons.send_rounded, size: 16),
                      label: const Text('Send to Image to PDF Converter'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showExportSuccessDialog(BatchDocumentScanResult result) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return SafeArea(
          top: false,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(26),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 30,
                  offset: const Offset(0, -4),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Drag handle pill
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Glowing Success Badge
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.successGreen.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.successGreen.withValues(alpha: 0.25),
                      width: 2,
                    ),
                  ),
                  child: const Icon(
                    Icons.check_circle_rounded,
                    color: AppColors.successGreen,
                    size: 38,
                  ),
                ),
                const SizedBox(height: 12),

                const Text(
                  'Document Scanned Successfully!',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(
                  _exportAsPdf
                      ? 'Saved as print-ready high-resolution PDF document'
                      : 'Saved as clean high-resolution document image (JPG)',
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),

                // Metrics Badges
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    _MetricBadge(
                      icon: _exportAsPdf ? Icons.picture_as_pdf_rounded : Icons.image_rounded,
                      label: _exportAsPdf
                          ? '${result.pageCount} ${result.pageCount == 1 ? 'Page' : 'Pages'} (PDF)'
                          : '${result.pageCount} ${result.pageCount == 1 ? 'Image' : 'Images'} (JPG)',
                      color: AppColors.primaryBlue,
                    ),
                    _MetricBadge(
                      icon: Icons.timer_outlined,
                      label: '${(result.duration.inMilliseconds / 1000).toStringAsFixed(1)}s',
                      color: AppColors.accentCyan,
                    ),
                    const _MetricBadge(
                      icon: Icons.high_quality_rounded,
                      label: '300 DPI Studio',
                      color: AppColors.successGreen,
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Primary Action Button (Open Document)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      final targetPath = result.outputPath;
                      if (File(targetPath).existsSync()) {
                        await OpenFilex.open(targetPath);
                      } else if (result.generatedImagePaths.isNotEmpty &&
                          File(result.generatedImagePaths.first).existsSync()) {
                        await OpenFilex.open(result.generatedImagePaths.first);
                      } else {
                        final dir = File(targetPath).parent.path;
                        await FileService.openDirectory(dir);
                      }
                    },
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: Text(
                      _exportAsPdf ? 'Open PDF Document' : 'Open Scanned Image',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 2,
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // Secondary Action Buttons Row (Folder + Share + Done)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          final dir = File(result.outputPath).parent.path;
                          FileService.openDirectory(dir);
                        },
                        icon: const Icon(Icons.folder_open_rounded, size: 16),
                        label: const Text('Folder', style: TextStyle(fontSize: 12.5)),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          final targetPath = File(result.outputPath).existsSync()
                              ? result.outputPath
                              : (result.generatedImagePaths.isNotEmpty
                                  ? result.generatedImagePaths.first
                                  : result.outputPath);
                          FileService.shareFile(targetPath);
                        },
                        icon: const Icon(Icons.share_rounded, size: 16),
                        label: const Text('Share', style: TextStyle(fontSize: 12.5)),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text('Done', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// -----------------------------------------------------------------------------
// Small Toolbar Icon Button with Clean Spacing
// -----------------------------------------------------------------------------

class _ToolbarIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final Color? color;

  const _ToolbarIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: IconButton(
        onPressed: onPressed,
        icon: Icon(icon, size: 20, color: color),
        tooltip: tooltip,
        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
        padding: const EdgeInsets.all(8),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Quad Overlay Painter
// -----------------------------------------------------------------------------

class _QuadOverlayPainter extends CustomPainter {
  final DocumentQuadCorners corners;
  final Rect imageRect;
  final bool isDark;

  _QuadOverlayPainter({
    required this.corners,
    required this.imageRect,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final p0 = Offset(
      imageRect.left + corners.topLeft.dx * imageRect.width,
      imageRect.top + corners.topLeft.dy * imageRect.height,
    );
    final p1 = Offset(
      imageRect.left + corners.topRight.dx * imageRect.width,
      imageRect.top + corners.topRight.dy * imageRect.height,
    );
    final p2 = Offset(
      imageRect.left + corners.bottomRight.dx * imageRect.width,
      imageRect.top + corners.bottomRight.dy * imageRect.height,
    );
    final p3 = Offset(
      imageRect.left + corners.bottomLeft.dx * imageRect.width,
      imageRect.top + corners.bottomLeft.dy * imageRect.height,
    );

    // Quad Polygon Path
    final quadPath = Path()
      ..moveTo(p0.dx, p0.dy)
      ..lineTo(p1.dx, p1.dy)
      ..lineTo(p2.dx, p2.dy)
      ..lineTo(p3.dx, p3.dy)
      ..close();

    // Darkened Scrim Outside Quad (relative to entire viewport)
    final scrimPath = Path.combine(
      PathOperation.difference,
      Path()..addRect(Rect.fromLTWH(0, 0, size.width, size.height)),
      quadPath,
    );
    canvas.drawPath(
      scrimPath,
      Paint()..color = Colors.black.withValues(alpha: 0.52),
    );

    // Subtle emerald tint inside quad
    canvas.drawPath(
      quadPath,
      Paint()..color = const Color(0xFF10B981).withValues(alpha: 0.08),
    );

    // Glowing boundary line
    final glowPaint = Paint()
      ..color = const Color(0xFF10B981).withValues(alpha: 0.40)
      ..strokeWidth = 6.0
      ..style = PaintingStyle.stroke;
    canvas.drawPath(quadPath, glowPaint);

    // Sharp border line
    final linePaint = Paint()
      ..color = const Color(0xFF10B981)
      ..strokeWidth = 2.4
      ..style = PaintingStyle.stroke;
    canvas.drawPath(quadPath, linePaint);

    // Draw Corner Pins
    final pinPoints = [p0, p1, p2, p3];
    for (final p in pinPoints) {
      canvas.drawCircle(
        p,
        15,
        Paint()..color = const Color(0xFF10B981).withValues(alpha: 0.35),
      );
      canvas.drawCircle(
        p,
        8.5,
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(
        p,
        5,
        Paint()..color = const Color(0xFF10B981),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _QuadOverlayPainter oldDelegate) {
    return oldDelegate.corners != corners ||
        oldDelegate.imageRect != imageRect ||
        oldDelegate.isDark != isDark;
  }
}

class _CrosshairPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0xFF10B981)
      ..strokeWidth = 1.2;
    final cx = size.width / 2;
    final cy = size.height / 2;
    canvas.drawLine(Offset(cx, 0), Offset(cx, cy - 4), p);
    canvas.drawLine(Offset(cx, cy + 4), Offset(cx, size.height), p);
    canvas.drawLine(Offset(0, cy), Offset(cx - 4, cy), p);
    canvas.drawLine(Offset(cx + 4, cy), Offset(size.width, cy), p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// -----------------------------------------------------------------------------
// Small Helper Widgets
// -----------------------------------------------------------------------------

class _ScannerFeatureCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final Color color;

  const _ScannerFeatureCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = MediaQuery.of(context).size;
    final isDesktop = size.width >= 900;

    if (!isDesktop) {
      return AppCard(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    description,
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: Text(
              description,
              style: TextStyle(
                fontSize: 11.5,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricBadge extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _MetricBadge({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
