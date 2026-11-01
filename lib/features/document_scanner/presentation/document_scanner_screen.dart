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
  bool _exportAsPdf = true;

  ScannedDocumentPage? get _currentPage =>
      _pages.isNotEmpty && _activePageIndex < _pages.length
          ? _pages[_activePageIndex]
          : null;

  // ---------------------------------------------------------------------------
  // Page Import & Edge Detection
  // ---------------------------------------------------------------------------

  Future<void> _captureFromCamera() async {
    final photoPath = await FileService.captureImageFromCamera();
    if (photoPath != null && mounted) {
      await _addImages([photoPath]);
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
      // Auto-detect document edges in background isolate
      final corners = await DocumentScannerService.autoDetectEdges(path);
      newPages.add(
        ScannedDocumentPage(
          id: '${DateTime.now().microsecondsSinceEpoch}_$i',
          originalImagePath: path,
          corners: corners,
          filter: DocumentScanFilter.magicColor,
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

    final detected = await DocumentScannerService.autoDetectEdges(page.originalImagePath);
    if (mounted) {
      setState(() {
        _pages[_activePageIndex] = page.copyWith(corners: detected);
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
          // Log to History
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

  void _showExportSuccessDialog(BatchDocumentScanResult result) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSurface : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.3),
                blurRadius: 30,
                offset: const Offset(0, -6),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 5,
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.successGreen.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.successGreen,
                  size: 44,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Document Scanned Successfully!',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                '100% offline deskew homography & clean document filter applied',
                style: TextStyle(
                  fontSize: 12.5,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              // Metric chips
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  _MetricBadge(
                    icon: Icons.pages_rounded,
                    label: '${result.pageCount} Pages',
                    color: AppColors.primaryBlue,
                  ),
                  _MetricBadge(
                    icon: Icons.timer_outlined,
                    label: '${(result.duration.inMilliseconds / 1000).toStringAsFixed(1)}s',
                    color: AppColors.accentCyan,
                  ),
                  _MetricBadge(
                    icon: Icons.high_quality_rounded,
                    label: '300 DPI Studio',
                    color: AppColors.successGreen,
                  ),
                ],
              ),
              const SizedBox(height: 24),
              // Action buttons
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        OpenFilex.open(result.outputPath);
                      },
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      label: const Text('Open File'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        FileService.shareFile(result.outputPath);
                      },
                      icon: const Icon(Icons.share_rounded, size: 18),
                      label: const Text('Share'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryBlue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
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
  // Empty State View
  // ---------------------------------------------------------------------------

  Widget _buildEmptyState(BuildContext context, bool isDesktop) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: isDesktop ? 48 : 20,
          vertical: isDesktop ? 36 : 20,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 880),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SizedBox(height: 16),
                // Hero Icon Badge
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        const Color(0xFF10B981).withValues(alpha: 0.18),
                        AppColors.accentCyan.withValues(alpha: 0.18),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.document_scanner_rounded,
                    size: 54,
                    color: Color(0xFF10B981),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Smart Document Scanner',
                  style: TextStyle(
                    fontSize: isDesktop ? 28 : 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Commercial-grade offline scanner with smart auto-edge detection, 4-corner perspective deskew & paper whitening',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: isDesktop ? 14.5 : 13,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 32),

                // Primary CTA Buttons
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 16,
                  runSpacing: 14,
                  children: [
                    ElevatedButton.icon(
                      onPressed: _captureFromCamera,
                      icon: const Icon(Icons.camera_alt_rounded, size: 20),
                      label: const Text('Capture with Camera'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF10B981),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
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
                      icon: const Icon(Icons.file_upload_outlined, size: 20),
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

                const SizedBox(height: 40),

                // Feature Highlights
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
                            'Instant AI-grade contour boundary detection snaps to paper edges automatically.',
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
                            'Instant AI-grade contour boundary detection snaps to paper edges automatically.',
                        color: Color(0xFF10B981),
                      ),
                      SizedBox(height: 12),
                      _ScannerFeatureCard(
                        icon: Icons.auto_fix_high_rounded,
                        title: 'Magic Color Whitening',
                        description:
                            'CamScanner-style paper whitening removes shadows and wrinkles while boosting ink.',
                        color: AppColors.accentCyan,
                      ),
                      SizedBox(height: 12),
                      _ScannerFeatureCard(
                        icon: Icons.dynamic_feed_rounded,
                        title: 'Multi-Page Batch Scan',
                        description:
                            'Scan and compile multiple document pages into unified multi-page PDF documents.',
                        color: AppColors.primaryBlue,
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Active Scanning Studio View
  // ---------------------------------------------------------------------------

  Widget _buildActiveStudio(BuildContext context, bool isDesktop) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.document_scanner_rounded,
                color: Color(0xFF10B981),
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Smart Document Scanner',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                Text(
                  'Page ${_activePageIndex + 1} of ${_pages.length}',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          // Auto Detect Button
          IconButton(
            onPressed: _isAutoDetecting ? null : _runAutoDetectOnCurrent,
            icon: _isAutoDetecting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.auto_awesome_rounded),
            tooltip: 'Smart Auto-Detect Edges',
          ),
          // Full Page
          IconButton(
            onPressed: _snapCurrentToFullBounds,
            icon: const Icon(Icons.fullscreen_rounded),
            tooltip: 'Snap to Full Page',
          ),
          // Reset Inset
          IconButton(
            onPressed: _resetCurrentToInset,
            icon: const Icon(Icons.restart_alt_rounded),
            tooltip: 'Reset Corners',
          ),
          // Rotate Left
          IconButton(
            onPressed: () => _rotateCurrent(-90),
            icon: const Icon(Icons.rotate_left_rounded),
            tooltip: 'Rotate 90° Left',
          ),
          // Rotate Right
          IconButton(
            onPressed: () => _rotateCurrent(90),
            icon: const Icon(Icons.rotate_right_rounded),
            tooltip: 'Rotate 90° Right',
          ),
          // Clear / Discard
          IconButton(
            onPressed: () {
              if (_pages.length > 1) {
                _removePage(_activePageIndex);
              } else {
                _clearSession();
              }
            },
            icon: const Icon(Icons.delete_outline_rounded),
            tooltip: _pages.length > 1 ? 'Delete This Page' : 'Discard Scan',
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: isDesktop ? _buildDesktopLayout(context) : _buildMobileLayout(context),
    );
  }

  // ---------------------------------------------------------------------------
  // Desktop Layout (Split View)
  // ---------------------------------------------------------------------------

  Widget _buildDesktopLayout(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Left: Interactive Quad Canvas
        Expanded(
          flex: 6,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: _buildQuadCanvas(context),
          ),
        ),

        // Right: Controls & Multi-Page Reel
        Expanded(
          flex: 4,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 20, right: 24, bottom: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildFilterCard(context),
                const SizedBox(height: 16),
                _buildMultiPageReelCard(context),
                const SizedBox(height: 16),
                _buildExportSettingsCard(context),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Mobile Layout (Vertical Stack)
  // ---------------------------------------------------------------------------

  Widget _buildMobileLayout(BuildContext context) {
    return Column(
      children: [
        // Top: Interactive Quad Canvas
        Expanded(
          flex: 6,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: _buildQuadCanvas(context),
          ),
        ),

        // Bottom Controls in Scrollable Area
        Expanded(
          flex: 4,
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildFilterCard(context),
                const SizedBox(height: 12),
                if (_pages.length > 1) ...[
                  _buildMultiPageReelCard(context),
                  const SizedBox(height: 12),
                ],
                _buildExportSettingsCard(context),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Interactive Quad Canvas with 2.5x Magnifying Loupe
  // ---------------------------------------------------------------------------

  Widget _buildQuadCanvas(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final page = _currentPage!;

    return AppCard(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: LayoutBuilder(
          builder: (context, constraints) {
            return Stack(
              children: [
                // Background Document Image
                Positioned.fill(
                  child: RotatedBox(
                    quarterTurns: (page.rotationDegrees ~/ 90),
                    child: Image.file(
                      File(page.originalImagePath),
                      fit: BoxFit.contain,
                    ),
                  ),
                ),

                // Quad Overlay Painter
                Positioned.fill(
                  child: CustomPaint(
                    painter: _QuadOverlayPainter(
                      corners: page.corners,
                      isDark: isDark,
                    ),
                  ),
                ),

                // Gesture Detector for Dragging Corners
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanStart: (details) {
                      final localPos = details.localPosition;
                      final normX = (localPos.dx / constraints.maxWidth).clamp(0.0, 1.0);
                      final normY = (localPos.dy / constraints.maxHeight).clamp(0.0, 1.0);
                      final touchNorm = Offset(normX, normY);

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
                      final localPos = details.localPosition;
                      final normX = (localPos.dx / constraints.maxWidth).clamp(0.0, 1.0);
                      final normY = (localPos.dy / constraints.maxHeight).clamp(0.0, 1.0);
                      final updated = Offset(normX, normY);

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

                // Magnifying Loupe
                if (_activeCornerIndex != null)
                  _buildLoupe(constraints, page),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildLoupe(BoxConstraints constraints, ScannedDocumentPage page) {
    late Offset activeCoord;
    switch (_activeCornerIndex!) {
      case 0: activeCoord = page.corners.topLeft; break;
      case 1: activeCoord = page.corners.topRight; break;
      case 2: activeCoord = page.corners.bottomRight; break;
      case 3: activeCoord = page.corners.bottomLeft; break;
      default: activeCoord = const Offset(0.5, 0.5);
    }

    final screenX = activeCoord.dx * constraints.maxWidth;
    final screenY = activeCoord.dy * constraints.maxHeight;

    // Position loupe offset from finger
    const loupeRadius = 55.0;
    double loupeLeft = screenX - loupeRadius;
    double loupeTop = screenY - loupeRadius - 75.0;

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
                color: Colors.black.withValues(alpha: 0.4),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipOval(
            child: Stack(
              children: [
                Positioned.fill(
                  child: Transform.scale(
                    scale: 2.5,
                    alignment: Alignment(
                      activeCoord.dx * 2.0 - 1.0,
                      activeCoord.dy * 2.0 - 1.0,
                    ),
                    child: Image.file(
                      File(page.originalImagePath),
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                // Center reticle
                Center(
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0xFF10B981), width: 2),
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

  // ---------------------------------------------------------------------------
  // Control Cards (Filter, Reel, Export)
  // ---------------------------------------------------------------------------

  Widget _buildFilterCard(BuildContext context) {
    final page = _currentPage!;

    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Enhancement Filter',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
              ),
              if (_pages.length > 1)
                TextButton(
                  onPressed: () => _setFilter(page.filter, applyToAll: true),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Apply to All', style: TextStyle(fontSize: 11.5)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: DocumentScanFilter.values.map((f) {
                final isSelected = page.filter == f;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    avatar: Icon(f.icon, size: 14),
                    label: Text(f.label, style: const TextStyle(fontSize: 12)),
                    selected: isSelected,
                    onSelected: (_) => _setFilter(f),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMultiPageReelCard(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Scanned Pages (${_pages.length})',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
              ),
              // Add Page Action Button
              PopupMenuButton<String>(
                onSelected: (val) {
                  if (val == 'camera') _captureFromCamera();
                  if (val == 'gallery') _pickFromGallery();
                },
                itemBuilder: (ctx) => [
                  const PopupMenuItem(
                    value: 'camera',
                    child: Row(
                      children: [
                        Icon(Icons.camera_alt_outlined, size: 18),
                        SizedBox(width: 8),
                        Text('Take Photo'),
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
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add, size: 14, color: Color(0xFF10B981)),
                      SizedBox(width: 4),
                      Text(
                        'Add Page',
                        style: TextStyle(
                          fontSize: 11.5,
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
          const SizedBox(height: 10),
          SizedBox(
            height: 72,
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
                    width: 56,
                    margin: const EdgeInsets.only(right: 10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isActive ? const Color(0xFF10B981) : Colors.transparent,
                        width: 2.5,
                      ),
                    ),
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: Image.file(
                              File(p.originalImagePath),
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 2,
                          left: 2,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              '${idx + 1}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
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
    );
  }

  Widget _buildExportSettingsCard(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Export Settings',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          // Format Selector
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(
                value: true,
                icon: Icon(Icons.picture_as_pdf_rounded, size: 16),
                label: Text('Multi-Page PDF'),
              ),
              ButtonSegment(
                value: false,
                icon: Icon(Icons.image_outlined, size: 16),
                label: Text('Images (JPG)'),
              ),
            ],
            selected: {_exportAsPdf},
            onSelectionChanged: (val) {
              setState(() => _exportAsPdf = val.first);
              HapticService.selection();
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
                if (val != null) setState(() => _selectedPageFormat = val);
              },
            ),
          ],
          const SizedBox(height: 18),
          // Export Button
          ElevatedButton.icon(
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
                : const Icon(Icons.save_alt_rounded, size: 20),
            label: Text(
              _exportAsPdf
                  ? 'Export Scanned PDF (${_pages.length} Pages)'
                  : 'Save Images (${_pages.length} Pages)',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 8),
          // Send to Image to PDF Bridge
          OutlinedButton.icon(
            onPressed: _isProcessingExport ? null : _sendToImageToPdf,
            icon: const Icon(Icons.send_rounded, size: 16),
            label: const Text('Send to Image to PDF Converter'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Quad Overlay Painter
// -----------------------------------------------------------------------------

class _QuadOverlayPainter extends CustomPainter {
  final DocumentQuadCorners corners;
  final bool isDark;

  _QuadOverlayPainter({
    required this.corners,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final p0 = Offset(corners.topLeft.dx * size.width, corners.topLeft.dy * size.height);
    final p1 = Offset(corners.topRight.dx * size.width, corners.topRight.dy * size.height);
    final p2 = Offset(corners.bottomRight.dx * size.width, corners.bottomRight.dy * size.height);
    final p3 = Offset(corners.bottomLeft.dx * size.width, corners.bottomLeft.dy * size.height);

    // Quad Polygon Path
    final quadPath = Path()
      ..moveTo(p0.dx, p0.dy)
      ..lineTo(p1.dx, p1.dy)
      ..lineTo(p2.dx, p2.dy)
      ..lineTo(p3.dx, p3.dy)
      ..close();

    // Darkened Scrim Outside Quad
    final scrimPath = Path.combine(
      PathOperation.difference,
      Path()..addRect(Rect.fromLTWH(0, 0, size.width, size.height)),
      quadPath,
    );
    canvas.drawPath(
      scrimPath,
      Paint()..color = Colors.black.withValues(alpha: 0.50),
    );

    // Subtle Highlight inside quad
    canvas.drawPath(
      quadPath,
      Paint()..color = const Color(0xFF10B981).withValues(alpha: 0.08),
    );

    // Border lines
    final linePaint = Paint()
      ..color = const Color(0xFF10B981)
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke;
    canvas.drawPath(quadPath, linePaint);

    // Draw Corner Pins
    final pinPoints = [p0, p1, p2, p3];
    for (final p in pinPoints) {
      // Outer glow ring
      canvas.drawCircle(
        p,
        14,
        Paint()..color = const Color(0xFF10B981).withValues(alpha: 0.35),
      );
      // Inner circle
      canvas.drawCircle(
        p,
        8,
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
    return oldDelegate.corners != corners || oldDelegate.isDark != isDark;
  }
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
      // Mobile clean horizontal card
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

    // Desktop card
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
