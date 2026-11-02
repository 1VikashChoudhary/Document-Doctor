import 'dart:io';
import 'dart:math' as math;

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart';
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
import '../domain/services/id_card_stitcher_service.dart';
import 'smart_camera_scanner_screen.dart';

enum _StudioCanvasMode { adjustEdges, enhancedPreview }

class DocumentScannerScreen extends ConsumerStatefulWidget {
  final void Function(int tabIndex, {int subTab})? onNavigate;
  final void Function(List<String> paths)? onSendToPdf;

  const DocumentScannerScreen({
    super.key,
    this.onNavigate,
    this.onSendToPdf,
  });

  @override
  ConsumerState<DocumentScannerScreen> createState() =>
      _DocumentScannerScreenState();
}

class _DocumentScannerScreenState extends ConsumerState<DocumentScannerScreen> {
  final List<ScannedDocumentPage> _pages = [];
  final Map<String, bool> _pageDetectedMap = {};
  final Map<String, double> _pageConfidenceMap = {};

  // LRU cache of live perspective-flattened + filtered previews
  final Map<String, Uint8List> _previewCache = {};
  bool _isRenderingPreview = false;
  int _previewJobToken = 0;

  int _activePageIndex = 0;
  _StudioCanvasMode _canvasMode = _StudioCanvasMode.adjustEdges;

  bool _isAutoDetecting = false;
  bool _isProcessingExport = false;
  bool _isDraggingFiles = false;

  /// 0..3 = corners (TL, TR, BR, BL), 4..7 = mid-edges (Top, Right, Bottom, Left)
  int? _activeHandleIndex;
  Offset? _lastPanNorm;

  DocumentPageExportFormat _selectedPageFormat = DocumentPageExportFormat.a4;
  bool _exportAsPdf = false; // Default to JPG, with 1-tap toggle right in bottom dock
  bool _isIdCard2in1Mode = false; // Auto-stitch Front & Back cards to 300-DPI A4 sheet on save

  ScannedDocumentPage? get _currentPage =>
      _pages.isNotEmpty && _activePageIndex < _pages.length
          ? _pages[_activePageIndex]
          : null;

  String _previewKeyFor(ScannedDocumentPage p) =>
      '${p.id}_${p.corners.hashCode}_${p.rotationDegrees}_${p.filter.name}';

  // ---------------------------------------------------------------------------
  // Camera & Gallery Scanning Workflows
  // ---------------------------------------------------------------------------

  Future<void> _startSmartCameraScan({
    ScannerCapturePreset preset = ScannerCapturePreset.multiPageDoc,
  }) async {
    HapticService.selection();

    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      if (preset == ScannerCapturePreset.receipt) {
        _selectedPageFormat = DocumentPageExportFormat.auto;
      }

      final captured = await Navigator.of(context).push<List<SmartCameraCapturedPage>>(
        PageRouteBuilder(
          fullscreenDialog: true,
          transitionDuration: const Duration(milliseconds: 240),
          pageBuilder: (ctx, anim, _) => FadeTransition(
            opacity: anim,
            child: SmartCameraScannerScreen(initialPreset: preset),
          ),
        ),
      );

      if (captured != null && captured.isNotEmpty && mounted) {
        final newPages = <ScannedDocumentPage>[];
        for (int i = 0; i < captured.length; i++) {
          final item = captured[i];
          final id = '${DateTime.now().microsecondsSinceEpoch}_$i';
          _pageDetectedMap[id] = item.wasDetected;
          _pageConfidenceMap[id] = item.confidence;
          newPages.add(
            ScannedDocumentPage(
              id: id,
              originalImagePath: item.imagePath,
              corners: item.corners,
              filter: item.suggestedFilter,
              originalWidth: item.imageWidth,
              originalHeight: item.imageHeight,
            ),
          );
        }

        setState(() {
          _pages.addAll(newPages);
          _activePageIndex = _pages.length - newPages.length;
          if (preset == ScannerCapturePreset.idCard && newPages.length >= 2) {
            _isIdCard2in1Mode = true;
          } else if (_pages.length > 1) {
            _exportAsPdf = true;
          }
        });
        HapticService.success();
        _ensurePreviewRendered();
      }
      return;
    }

    // Desktop fallback
    try {
      final capturedPaths =
          await DocumentScannerService.captureLiveDocuments();
      if (capturedPaths.isNotEmpty && mounted) {
        if (preset == ScannerCapturePreset.idCard &&
            capturedPaths.length >= 2) {
          await _addImages(
            capturedPaths.sublist(0, 2),
            defaultFilter: DocumentScanFilter.colorPro,
          );
          if (mounted) {
            setState(() {
              _isIdCard2in1Mode = true;
            });
          }
          return;
        }

        await _addImages(
          capturedPaths,
          defaultFilter: preset.defaultFilter,
        );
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
    HapticService.selection();
    final paths = await FileService.pickImages();
    if (paths.isNotEmpty && mounted) {
      await _addImages(paths);
    }
  }

  Future<void> _addImages(
    List<String> paths, {
    DocumentScanFilter defaultFilter = DocumentScanFilter.magicColor,
  }) async {
    final validPaths = paths.where((p) => File(p).existsSync()).toList();
    if (validPaths.isEmpty) return;

    setState(() => _isAutoDetecting = true);
    HapticService.selection();

    final List<ScannedDocumentPage> newPages = [];
    for (int i = 0; i < validPaths.length; i++) {
      final path = validPaths[i];
      final docInfo = await DocumentScannerService.autoDetectDocument(path);
      final id = '${DateTime.now().microsecondsSinceEpoch}_$i';
      _pageDetectedMap[id] = docInfo.wasDetected;
      _pageConfidenceMap[id] = docInfo.confidence;
      newPages.add(
        ScannedDocumentPage(
          id: id,
          originalImagePath: path,
          corners: docInfo.corners,
          filter: defaultFilter,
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
        if (_pages.length > 1) {
          _exportAsPdf = true;
        }
      });
      HapticService.success();
      _ensurePreviewRendered();
    }
  }

  Future<void> _runAutoDetectOnCurrent() async {
    final page = _currentPage;
    if (page == null) return;

    setState(() => _isAutoDetecting = true);
    HapticService.selection();

    final docInfo = await DocumentScannerService.autoDetectDocument(
      page.originalImagePath,
    );

    if (!mounted) return;

    // Rotate detected corners to match current page rotation if rotated
    DocumentQuadCorners adjusted = docInfo.corners;
    final turns = (page.rotationDegrees ~/ 90) % 4;
    for (int t = 0; t < turns; t++) {
      adjusted = adjusted.rotate90Clockwise();
    }

    setState(() {
      _pageDetectedMap[page.id] = docInfo.wasDetected;
      _pageConfidenceMap[page.id] = docInfo.confidence;
      _pages[_activePageIndex] = page.copyWith(
        corners: adjusted,
        originalWidth:
            docInfo.imageWidth > 0 ? docInfo.imageWidth : page.originalWidth,
        originalHeight:
            docInfo.imageHeight > 0 ? docInfo.imageHeight : page.originalHeight,
      );
      _isAutoDetecting = false;
    });

    if (docInfo.wasDetected) {
      HapticService.success();
    } else {
      HapticService.light();
    }
    _ensurePreviewRendered();

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(milliseconds: 1600),
          content: Row(
            children: [
              Icon(
                docInfo.wasDetected
                    ? Icons.auto_awesome_rounded
                    : Icons.crop_free_rounded,
                color: Colors.white,
                size: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  docInfo.wasDetected
                      ? 'Snapped to paper edges (${(docInfo.confidence * 100).round()}% confidence)'
                      : 'Low border contrast — drag corner pins to fine-tune',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          backgroundColor: docInfo.wasDetected
              ? const Color(0xFF059669)
              : const Color(0xFF334155),
        ),
      );
  }

  void _snapCurrentToFullBounds() {
    final page = _currentPage;
    if (page == null) return;
    setState(() {
      _pages[_activePageIndex] =
          page.copyWith(corners: DocumentQuadCorners.fullBounds);
    });
    HapticService.selection();
    _ensurePreviewRendered();
  }

  void _rotateCurrent90() {
    final page = _currentPage;
    if (page == null) return;
    final newAngle = (page.rotationDegrees + 90) % 360;
    setState(() {
      _pages[_activePageIndex] = page.copyWith(
        rotationDegrees: newAngle,
        corners: page.corners.rotate90Clockwise(),
      );
    });
    HapticService.selection();
    _ensurePreviewRendered();
  }

  void _setFilter(DocumentScanFilter filter, {bool applyToAll = false}) {
    if (_pages.isEmpty) return;
    setState(() {
      if (applyToAll) {
        for (int i = 0; i < _pages.length; i++) {
          _pages[i] = _pages[i].copyWith(filter: filter);
        }
      } else {
        _pages[_activePageIndex] =
            _pages[_activePageIndex].copyWith(filter: filter);
      }
    });
    HapticService.selection();
    _ensurePreviewRendered();
  }

  void _removePage(int index) {
    if (index < 0 || index >= _pages.length) return;
    setState(() {
      final removed = _pages.removeAt(index);
      _pageDetectedMap.remove(removed.id);
      _pageConfidenceMap.remove(removed.id);
      if (_activePageIndex >= _pages.length) {
        _activePageIndex = math.max(0, _pages.length - 1);
      }
      if (_pages.length < 2) {
        _isIdCard2in1Mode = false;
      }
    });
    HapticService.selection();
    if (_pages.isNotEmpty) _ensurePreviewRendered();
  }

  void _clearSession() {
    setState(() {
      _pages.clear();
      _pageDetectedMap.clear();
      _pageConfidenceMap.clear();
      _previewCache.clear();
      _activePageIndex = 0;
      _canvasMode = _StudioCanvasMode.adjustEdges;
      _isIdCard2in1Mode = false;
    });
    HapticService.selection();
  }

  // ---------------------------------------------------------------------------
  // Background Live Flattened Preview Renderer
  // ---------------------------------------------------------------------------

  Future<void> _ensurePreviewRendered() async {
    final page = _currentPage;
    if (page == null) return;
    final key = _previewKeyFor(page);
    if (_previewCache.containsKey(key)) return;

    final token = ++_previewJobToken;
    if (_canvasMode == _StudioCanvasMode.enhancedPreview && mounted) {
      setState(() => _isRenderingPreview = true);
    }

    final bytes = await DocumentScannerService.renderLiveDeskewPreview(
      LivePreviewRenderParams(
        inputPath: page.originalImagePath,
        corners: page.corners,
        filter: page.filter,
        rotationDegrees: page.rotationDegrees,
        maxDimension: 1200,
      ),
    );

    if (!mounted) return;
    if (bytes != null) {
      if (_previewCache.length > 16) {
        _previewCache.remove(_previewCache.keys.first);
      }
      _previewCache[key] = bytes;
    }
    if (token == _previewJobToken) {
      setState(() => _isRenderingPreview = false);
    }
  }

  // ---------------------------------------------------------------------------
  // Export & Compilation
  // ---------------------------------------------------------------------------

  Future<void> _exportDocument() async {
    if (_pages.isEmpty) return;

    if (_isIdCard2in1Mode && _pages.length >= 2) {
      await _exportStitchedIdCard();
      return;
    }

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

      final result =
          await DocumentScannerService.batchProcessMultiPageDocument(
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
            (s, p) =>
                s +
                (File(p.originalImagePath).existsSync()
                    ? File(p.originalImagePath).lengthSync()
                    : 0),
          );
          final outBytes = File(result.outputPath).existsSync()
              ? File(result.outputPath).lengthSync()
              : 0;
          await ref.read(historyListProvider.notifier).addEntry(
                HistoryEntry(
                  id: timestamp.toString(),
                  operationType: 'Smart Document Scanner',
                  inputFiles:
                      _pages.map((p) => p.originalImagePath).toList(),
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
              content: Text(
                result.errorMessage ?? 'Error exporting scanned document',
              ),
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

  Future<void> _exportStitchedIdCard() async {
    if (_pages.length < 2) return;

    setState(() => _isProcessingExport = true);
    HapticService.selection();

    try {
      final settings = ref.read(settingsProvider);
      final outDir = await FileService.getEffectiveOutputDirectory(
        settings.defaultOutputDirectory,
      );

      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final ext = _exportAsPdf ? 'pdf' : 'jpg';
      final fileName = 'ID_Card_2in1_$timestamp';
      final finalPath = FileUtils.getSafeUniquePath(outDir, fileName, ext);

      final tempDir = await FileService.getTempProcessingDirectory();
      final tempStitchedJpg = '$tempDir/id_stitch_$timestamp.jpg';

      // Stitch using user's manual quad adjustments, rotations, and filters
      await IdCardStitcherService.stitchIdCardsToA4(
        IdCardStitchParams(
          frontImagePath: _pages[0].originalImagePath,
          backImagePath: _pages[1].originalImagePath,
          frontCorners: _pages[0].corners,
          backCorners: _pages[1].corners,
          frontRotationDegrees: _pages[0].rotationDegrees,
          backRotationDegrees: _pages[1].rotationDegrees,
          frontFilter: _pages[0].filter,
          backFilter: _pages[1].filter,
          outputPath: tempStitchedJpg,
        ),
      );

      BatchDocumentScanResult batchResult;
      if (!_exportAsPdf) {
        await File(tempStitchedJpg).copy(finalPath);
        batchResult = BatchDocumentScanResult(
          isSuccess: true,
          outputPath: finalPath,
          pageCount: 1,
          generatedImagePaths: [finalPath],
          duration: const Duration(milliseconds: 650),
        );
      } else {
        final syntheticPage = ScannedDocumentPage(
          id: 'stitched_a4_$timestamp',
          originalImagePath: tempStitchedJpg,
          corners: DocumentQuadCorners.fullBounds,
          filter: DocumentScanFilter.original,
          originalWidth: IdCardStitcherService.a4Width,
          originalHeight: IdCardStitcherService.a4Height,
        );
        batchResult =
            await DocumentScannerService.batchProcessMultiPageDocument(
          BatchDocumentScanParams(
            pages: [syntheticPage],
            outputPath: finalPath,
            exportAsPdf: true,
            pageFormat: DocumentPageExportFormat.a4,
            targetDpi: 300,
          ),
        );
      }

      if (mounted) {
        setState(() => _isProcessingExport = false);
        if (batchResult.isSuccess) {
          final inBytes = (_pages.take(2)).fold<int>(
            0,
            (s, p) =>
                s +
                (File(p.originalImagePath).existsSync()
                    ? File(p.originalImagePath).lengthSync()
                    : 0),
          );
          final outBytes = File(batchResult.outputPath).existsSync()
              ? File(batchResult.outputPath).lengthSync()
              : 0;

          await ref.read(historyListProvider.notifier).addEntry(
                HistoryEntry(
                  id: timestamp.toString(),
                  operationType: '2-Sided ID Card Auto-Stitch',
                  inputFiles: [
                    _pages[0].originalImagePath,
                    _pages[1].originalImagePath,
                  ],
                  outputFile: batchResult.outputPath,
                  inputTotalBytes: inBytes,
                  outputBytes: outBytes,
                  timestamp: DateTime.now(),
                  duration: batchResult.duration,
                  isSuccess: true,
                ),
              );

          HapticService.success();
          _showExportSuccessDialog(batchResult);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                batchResult.errorMessage ?? 'Error exporting stitched ID card',
              ),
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
            content: Text('ID Stitch export error: $e'),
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
      final tempDir =
          Directory.systemTemp.createTempSync('scanned_pdf_bridge_');
      final List<String> rectifiedImagePaths = [];

      if (_isIdCard2in1Mode && _pages.length >= 2) {
        final outPath = '${tempDir.path}/id_card_2in1_stitched.jpg';
        await IdCardStitcherService.stitchIdCardsToA4(
          IdCardStitchParams(
            frontImagePath: _pages[0].originalImagePath,
            backImagePath: _pages[1].originalImagePath,
            frontCorners: _pages[0].corners,
            backCorners: _pages[1].corners,
            frontRotationDegrees: _pages[0].rotationDegrees,
            backRotationDegrees: _pages[1].rotationDegrees,
            frontFilter: _pages[0].filter,
            backFilter: _pages[1].filter,
            outputPath: outPath,
          ),
        );
        rectifiedImagePaths.add(outPath);
      } else {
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
      }

      if (mounted) {
        setState(() => _isProcessingExport = false);
        if (rectifiedImagePaths.isNotEmpty) {
          widget.onSendToPdf?.call(rectifiedImagePaths);
          widget.onNavigate?.call(2);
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
  // Build Entry
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isDesktop = size.width >= 900;

    if (_pages.isEmpty) {
      return _buildCommercialLandingHub(context, isDesktop);
    }

    return _buildActiveStudio(context, isDesktop);
  }

  // ---------------------------------------------------------------------------
  // Commercial Scanner Landing Hub (Empty State)
  // ---------------------------------------------------------------------------

  Widget _buildCommercialLandingHub(BuildContext context, bool isDesktop) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return DropTarget(
      onDragEntered: (_) => setState(() => _isDraggingFiles = true),
      onDragExited: (_) => setState(() => _isDraggingFiles = false),
      onDragDone: (details) {
        setState(() => _isDraggingFiles = false);
        final paths = details.files
            .map((f) => f.path)
            .where((p) => p.isNotEmpty && FileUtils.isImageFile(p))
            .toList();
        if (paths.isNotEmpty) _addImages(paths);
      },
      child: Stack(
        children: [
          SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: isDesktop ? 36 : 16,
              vertical: isDesktop ? 28 : 16,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. Flagship Obsidian Viewfinder Hero Studio Card
                    _buildHeroScannerCard(context, isDesktop),

                    const SizedBox(height: 22),

                    // 2. Quick Capture Workflow Modes
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Quick Capture Modes',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'AUTO-SHUTTER',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                              color: Color(0xFF10B981),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _buildWorkflowPresetsGrid(context, isDesktop, isDark),

                    const SizedBox(height: 22),

                    // 3. Studio Processing Capabilities
                    Text(
                      'Studio Imaging Engine',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (isDesktop)
                      const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _ScannerFeatureCard(
                              icon: Icons.auto_awesome_rounded,
                              title: 'Smart Edge Detection',
                              description:
                                  'Hough + RANSAC boundary tracking locks onto skewed paper edges automatically.',
                              color: Color(0xFF10B981),
                            ),
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: _ScannerFeatureCard(
                              icon: Icons.auto_fix_high_rounded,
                              title: 'Magic Color Whitening',
                              description:
                                  'Adaptive illumination division removes shadows and warm casts while sharpening ink.',
                              color: AppColors.primaryBlue,
                            ),
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: _ScannerFeatureCard(
                              icon: Icons.dynamic_feed_rounded,
                              title: 'Multi-Page Batch Scan',
                              description:
                                  'Continuous hands-free capture compiles print-ready 300-DPI PDFs or JPG sets.',
                              color: AppColors.accentCyan,
                            ),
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
                                'Hough + RANSAC boundary tracking locks onto skewed paper edges automatically.',
                            color: Color(0xFF10B981),
                          ),
                          SizedBox(height: 10),
                          _ScannerFeatureCard(
                            icon: Icons.auto_fix_high_rounded,
                            title: 'Magic Color Whitening',
                            description:
                                'Adaptive illumination division removes shadows and warm casts while sharpening ink.',
                            color: AppColors.primaryBlue,
                          ),
                          SizedBox(height: 10),
                          _ScannerFeatureCard(
                            icon: Icons.dynamic_feed_rounded,
                            title: 'Multi-Page Batch Scan',
                            description:
                                'Continuous hands-free capture compiles print-ready 300-DPI PDFs or JPG sets.',
                            color: AppColors.accentCyan,
                          ),
                        ],
                      ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
          ),

          if (_isAutoDetecting)
            Container(
              color: Colors.black.withValues(alpha: 0.45),
              child: Center(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.darkSurface : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Row(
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
                      SizedBox(width: 14),
                      Text(
                        'Detecting paper boundaries...',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildHeroScannerCard(BuildContext context, bool isDesktop) {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF0B1120),
            Color(0xFF131E33),
            Color(0xFF0F252E),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: _isDraggingFiles
              ? const Color(0xFF10B981)
              : Colors.white.withValues(alpha: 0.10),
          width: _isDraggingFiles ? 2 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.22),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: CustomPaint(
          painter: _HeroGridBackdropPainter(),
          child: Padding(
            padding: EdgeInsets.all(isDesktop ? 32 : 18),
            child: Column(
              crossAxisAlignment:
                  isDesktop ? CrossAxisAlignment.start : CrossAxisAlignment.center,
              children: [
                // Main Hero Row (Icon Viewfinder Graphic + Title & Subtitle)
                Row(
                  mainAxisAlignment: isDesktop
                      ? MainAxisAlignment.start
                      : MainAxisAlignment.center,
                  children: [
                    // Precision Viewfinder Emblem
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF10B981), Color(0xFF059669)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF10B981)
                                .withValues(alpha: 0.35),
                            blurRadius: 18,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.document_scanner_rounded,
                        color: Colors.white,
                        size: 30,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Smart Document Scanner',
                            style: TextStyle(
                              fontSize: isDesktop ? 26 : 20.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Live boundary detection locks onto paper edges and captures automatically when steady.',
                            style: TextStyle(
                              fontSize: isDesktop ? 13.5 : 12.5,
                              color: Colors.white.withValues(alpha: 0.72),
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // Flagship Side-by-Side Obsidian Studio Hero Buttons
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _HeroActionStudioCard(
                          title: 'Smart Camera Scan (Auto-Capture)',
                          subtitle: 'Live boundary lock',
                          badgeText: 'AUTO',
                          icon: Icons.camera_enhance_rounded,
                          gradient: const LinearGradient(
                            colors: [
                              Color(0xFF047857),
                              Color(0xFF059669),
                              Color(0xFF10B981),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderColor:
                              const Color(0xFF34D399).withValues(alpha: 0.60),
                          shadowColor:
                              const Color(0xFF10B981).withValues(alpha: 0.35),
                          iconBgColor: Colors.white.withValues(alpha: 0.20),
                          iconBorderColor: Colors.white.withValues(alpha: 0.38),
                          iconColor: Colors.white,
                          badgeBgColor: Colors.black.withValues(alpha: 0.24),
                          badgeTextColor: const Color(0xFFA7F3D0),
                          isDesktop: isDesktop,
                          onTap: () => _startSmartCameraScan(),
                        ),
                      ),
                      SizedBox(width: isDesktop ? 14 : 10),
                      Expanded(
                        child: _HeroActionStudioCard(
                          title: 'Browse Images / Pages',
                          subtitle: 'Import photos or files',
                          badgeText: 'FILES',
                          icon: Icons.photo_library_rounded,
                          gradient: LinearGradient(
                            colors: [
                              const Color(0xFF1E293B).withValues(alpha: 0.95),
                              const Color(0xFF0F172A).withValues(alpha: 0.98),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderColor:
                              const Color(0xFF60A5FA).withValues(alpha: 0.38),
                          shadowColor:
                              const Color(0xFF0284C7).withValues(alpha: 0.20),
                          iconBgColor:
                              const Color(0xFF3B82F6).withValues(alpha: 0.22),
                          iconBorderColor:
                              const Color(0xFF60A5FA).withValues(alpha: 0.40),
                          iconColor: const Color(0xFF93C5FD),
                          badgeBgColor:
                              const Color(0xFF1E3A8A).withValues(alpha: 0.45),
                          badgeTextColor: const Color(0xFFBAE6FD),
                          isDesktop: isDesktop,
                          onTap: _pickFromGallery,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWorkflowPresetsGrid(
    BuildContext context,
    bool isDesktop,
    bool isDark,
  ) {
    final presets = [
      (
        preset: ScannerCapturePreset.multiPageDoc,
        title: 'A4 Document',
        tag: 'Batch • Magic Color',
        accent: const Color(0xFF10B981),
      ),
      (
        preset: ScannerCapturePreset.receipt,
        title: 'Receipt / Invoice',
        tag: '1-Page • Crisp B&W',
        accent: AppColors.primaryBlue,
      ),
      (
        preset: ScannerCapturePreset.idCard,
        title: 'ID / Passport',
        tag: '2-in-1 Auto-Stitch • Color',
        accent: AppColors.accentCyan,
      ),
      (
        preset: ScannerCapturePreset.bookNotes,
        title: 'Book / Notes',
        tag: 'Batch • Grayscale',
        accent: AppColors.warningOrange,
      ),
    ];

    if (isDesktop) {
      return Row(
        children: [
          for (int i = 0; i < presets.length; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            Expanded(
              child: _PresetModeTile(
                icon: presets[i].preset.icon,
                title: presets[i].title,
                subtitle: presets[i].tag,
                accent: presets[i].accent,
                onTap: () =>
                    _startSmartCameraScan(preset: presets[i].preset),
              ),
            ),
          ],
        ],
      );
    }

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _PresetModeTile(
                icon: presets[0].preset.icon,
                title: presets[0].title,
                subtitle: presets[0].tag,
                accent: presets[0].accent,
                onTap: () =>
                    _startSmartCameraScan(preset: presets[0].preset),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _PresetModeTile(
                icon: presets[1].preset.icon,
                title: presets[1].title,
                subtitle: presets[1].tag,
                accent: presets[1].accent,
                onTap: () =>
                    _startSmartCameraScan(preset: presets[1].preset),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _PresetModeTile(
                icon: presets[2].preset.icon,
                title: presets[2].title,
                subtitle: presets[2].tag,
                accent: presets[2].accent,
                onTap: () =>
                    _startSmartCameraScan(preset: presets[2].preset),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _PresetModeTile(
                icon: presets[3].preset.icon,
                title: presets[3].title,
                subtitle: presets[3].tag,
                accent: presets[3].accent,
                onTap: () =>
                    _startSmartCameraScan(preset: presets[3].preset),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Active Document Workbench Studio
  // ---------------------------------------------------------------------------

  Widget _buildActiveStudio(BuildContext context, bool isDesktop) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Column(
      children: [
        _buildStudioHeader(context),
        if (_isIdCard2in1Mode && _pages.length >= 2)
          _buildIdCardStudioBanner(context, isDark),
        Expanded(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              isDesktop ? 20 : 10,
              8,
              isDesktop ? 20 : 10,
              8,
            ),
            child: _canvasMode == _StudioCanvasMode.adjustEdges
                ? _buildQuadCanvas(context)
                : _buildEnhancedPreviewCanvas(context),
          ),
        ),
        _buildBottomToolbar(context, isDesktop),
      ],
    );
  }

  Widget _buildIdCardStudioBanner(BuildContext context, bool isDark) {
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 6, 10, 2),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF0F172A).withValues(alpha: 0.92)
            : const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.40 : 0.30),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.badge_outlined,
              size: 16,
              color: Color(0xFF10B981),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Text(
                      '2-Sided ID Card Mode',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        _activePageIndex == 0 ? 'FRONT SIDE' : 'BACK SIDE',
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF10B981),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 1),
                Text(
                  'Adjust edges for both sides • Auto-stitches onto 300-DPI A4 on save',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          // Preview A4 Sheet Button
          OutlinedButton.icon(
            onPressed: () => _showIdCardA4PreviewSheet(context),
            icon: const Icon(Icons.remove_red_eye_rounded, size: 13),
            label: const Text(
              'Preview A4',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
            ),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              foregroundColor: const Color(0xFF10B981),
              side: BorderSide(
                color: const Color(0xFF10B981).withValues(alpha: 0.50),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showIdCardA4PreviewSheet(BuildContext context) async {
    if (_pages.length < 2) return;
    HapticService.selection();

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
              child: Container(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(ctx).size.height * 0.88,
                ),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Handle drag bar
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Header row
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.badge_outlined,
                            size: 19,
                            color: Color(0xFF34D399),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '2-in-1 A4 Sheet Live Preview',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                              Text(
                                'Front (Top) & Back (Bottom) centered on 300-DPI A4 Sheet',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: theme.colorScheme.onSurface
                                      .withValues(alpha: 0.70),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    // Fast in-memory preview
                    Expanded(
                      child: FutureBuilder<Uint8List>(
                        future: IdCardStitcherService.generateA4PreviewBytes(
                          IdCardStitchParams(
                            frontImagePath: _pages[0].originalImagePath,
                            backImagePath: _pages[1].originalImagePath,
                            frontCorners: _pages[0].corners,
                            backCorners: _pages[1].corners,
                            frontRotationDegrees: _pages[0].rotationDegrees,
                            backRotationDegrees: _pages[1].rotationDegrees,
                            frontFilter: _pages[0].filter,
                            backFilter: _pages[1].filter,
                            outputPath: '',
                          ),
                        ),
                        builder: (ctx, snapshot) {
                          if (snapshot.connectionState ==
                              ConnectionState.waiting) {
                            return const Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SizedBox(
                                    width: 32,
                                    height: 32,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.8,
                                      color: Color(0xFF10B981),
                                    ),
                                  ),
                                  SizedBox(height: 12),
                                  Text(
                                    'Rendering 2-in-1 A4 composite...',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.white70,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }
                          if (snapshot.hasError || !snapshot.hasData) {
                            return Center(
                              child: Text(
                                'Preview error: ${snapshot.error}',
                                style: const TextStyle(color: Colors.white70),
                              ),
                            );
                          }

                          return InteractiveViewer(
                            minScale: 0.8,
                            maxScale: 3.5,
                            child: Center(
                              child: Container(
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.20),
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.50),
                                      blurRadius: 20,
                                      offset: const Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: Image.memory(
                                    snapshot.data!,
                                    fit: BoxFit.contain,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Quick Action Bar inside preview sheet
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              _exportDocument();
                            },
                            icon: const Icon(Icons.check_rounded, size: 18),
                            label: Text(
                              _exportAsPdf
                                  ? 'Looks Great • Save as PDF'
                                  : 'Looks Great • Save as JPG',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF10B981),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 13),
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
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildStudioHeader(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final page = _currentPage!;
    final wasDetected = _pageDetectedMap[page.id] ?? false;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        border: Border(
          bottom: BorderSide(
            color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
            width: 1,
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Row 1: Session Navigation & Quick Actions
          Row(
            children: [
              // 1. Dedicated Pro "New Scan" Button
              _buildNewScanHeaderButton(context, isDark),

              const SizedBox(width: 8),

              // 2. Page Counter Badge
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4.5),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: const Color(0xFF10B981).withValues(alpha: 0.28),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      wasDetected
                          ? Icons.auto_awesome_rounded
                          : Icons.document_scanner_rounded,
                      color: const Color(0xFF10B981),
                      size: 13,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      (_isIdCard2in1Mode && _pages.length >= 2)
                          ? (_activePageIndex == 0 ? 'Front (1/2)' : 'Back (2/2)')
                          : '${_activePageIndex + 1} / ${_pages.length}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF10B981),
                      ),
                    ),
                  ],
                ),
              ),

              const Spacer(),

              // 3. Rotate 90°
              _ToolbarIconButton(
                icon: Icons.rotate_right_rounded,
                tooltip: 'Rotate 90°',
                onPressed: _rotateCurrent90,
              ),

              const SizedBox(width: 4),

              // 4. Delete Page / Discard
              _ToolbarIconButton(
                icon: Icons.delete_outline_rounded,
                tooltip:
                    _pages.length > 1 ? 'Delete This Page' : 'Discard Scan',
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

          const SizedBox(height: 6),

          // Row 2: Uncrowded, Full-Width Centered Mode Switch [ Edges & Crop | Enhanced Page ]
          Center(
            child: Container(
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.darkSurfaceSecondary
                    : AppColors.lightSurfaceSecondary,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _ModeSwitchPill(
                    icon: Icons.crop_rounded,
                    label: 'Edges & Crop',
                    selected: _canvasMode == _StudioCanvasMode.adjustEdges,
                    isDark: isDark,
                    onTap: () {
                      HapticService.selection();
                      setState(
                        () => _canvasMode = _StudioCanvasMode.adjustEdges,
                      );
                    },
                  ),
                  _ModeSwitchPill(
                    icon: Icons.auto_fix_high_rounded,
                    label: 'Enhanced Page',
                    selected: _canvasMode == _StudioCanvasMode.enhancedPreview,
                    isDark: isDark,
                    onTap: () {
                      HapticService.selection();
                      setState(
                        () => _canvasMode = _StudioCanvasMode.enhancedPreview,
                      );
                      _ensurePreviewRendered();
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNewScanHeaderButton(BuildContext context, bool isDark) {
    return Tooltip(
      message: 'Start New Scan',
      child: InkWell(
        onTap: () => _promptNewScan(context),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.20 : 0.12),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.45 : 0.35),
              width: 1.1,
            ),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.camera_enhance_rounded,
                size: 14,
                color: Color(0xFF10B981),
              ),
              SizedBox(width: 4),
              Text(
                'New Scan',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF10B981),
                  letterSpacing: -0.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _promptNewScan(BuildContext context) {
    HapticService.selection();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white24 : Colors.black12,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.camera_enhance_rounded,
                        color: Color(0xFF10B981),
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Start New Scan',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          Text(
                            _pages.isNotEmpty
                                ? 'Choose how to begin your next scan'
                                : 'Select a capture workflow',
                            style: TextStyle(
                              fontSize: 12,
                              color: theme.colorScheme.onSurface
                                  .withValues(alpha: 0.65),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // Option 1: Smart Camera Scan (Auto-Capture)
                NewScanOptionTile(
                  icon: Icons.camera_enhance_rounded,
                  iconColor: const Color(0xFF10B981),
                  title: 'Smart Camera Scan',
                  subtitle:
                      'Live edge boundary lock & hands-free auto-capture',
                  badge: 'AUTO',
                  badgeColor: const Color(0xFF10B981),
                  onTap: () {
                    Navigator.pop(ctx);
                    _clearSession();
                    _startSmartCameraScan(
                      preset: ScannerCapturePreset.multiPageDoc,
                    );
                  },
                ),
                const SizedBox(height: 8),

                // Option 2: 2-Sided ID / Passport Card
                NewScanOptionTile(
                  icon: Icons.badge_outlined,
                  iconColor: const Color(0xFF0284C7),
                  title: '2-Sided ID / Card Scan',
                  subtitle:
                      'Captures Front & Back and stitches onto 300-DPI A4',
                  badge: '2-IN-1',
                  badgeColor: const Color(0xFF0284C7),
                  onTap: () {
                    Navigator.pop(ctx);
                    _clearSession();
                    _startSmartCameraScan(preset: ScannerCapturePreset.idCard);
                  },
                ),
                const SizedBox(height: 8),

                // Option 3: Import Photos from Gallery
                NewScanOptionTile(
                  icon: Icons.photo_library_outlined,
                  iconColor: const Color(0xFF8B5CF6),
                  title: 'Import from Gallery / Files',
                  subtitle: 'Select existing photos to deskew and enhance',
                  badge: 'GALLERY',
                  badgeColor: const Color(0xFF8B5CF6),
                  onTap: () {
                    Navigator.pop(ctx);
                    _clearSession();
                    _pickFromGallery();
                  },
                ),
                const SizedBox(height: 8),

                // Option 4: Clear & Return to Landing Hub
                NewScanOptionTile(
                  icon: Icons.home_repair_service_outlined,
                  iconColor: const Color(0xFFF59E0B),
                  title: 'Return to Scanner Hub',
                  subtitle:
                      'Reset studio and view all capture modes & presets',
                  badge: 'HUB',
                  badgeColor: const Color(0xFFF59E0B),
                  onTap: () {
                    Navigator.pop(ctx);
                    _clearSession();
                  },
                ),

                if (_pages.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _exportDocument();
                    },
                    icon: const Icon(Icons.save_alt_rounded, size: 16),
                    label: Text(
                      _exportAsPdf
                          ? 'Save Current Scan First (PDF)'
                          : 'Save Current Scan First (JPG)',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF10B981),
                      side: BorderSide(
                        color: const Color(0xFF10B981).withValues(alpha: 0.40),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Live Enhanced Flattened Paper Preview Canvas
  // ---------------------------------------------------------------------------

  Widget _buildEnhancedPreviewCanvas(BuildContext context) {
    final page = _currentPage!;
    final key = _previewKeyFor(page);
    final cachedBytes = _previewCache[key];

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0B1120),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (cachedBytes != null)
              InteractiveViewer(
                minScale: 0.85,
                maxScale: 4.5,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Container(
                      decoration: BoxDecoration(
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.55),
                            blurRadius: 26,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: Image.memory(
                          cachedBytes,
                          fit: BoxFit.contain,
                          gaplessPlayback: true,
                        ),
                      ),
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
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Color(0xFF10B981),
                      ),
                    ),
                    SizedBox(height: 12),
                    Text(
                      'Deskewing & removing shadows...',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),

            if (_isRenderingPreview && cachedBytes != null)
              Positioned(
                top: 12,
                right: 12,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF34D399),
                        ),
                      ),
                      SizedBox(width: 7),
                      Text(
                        'Updating...',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // Bottom floating badge
            Positioned(
              bottom: 12,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.68),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.14),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        page.filter.icon,
                        size: 13.5,
                        color: const Color(0xFF34D399),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${page.filter.label} • Pinch to inspect text',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Real-time GPU Filter Renderer for Crop Canvas & Thumbnails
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
        return ColorFiltered(
          colorFilter: const ColorFilter.matrix(<double>[
            1.26, 0,    0,    0, -18,
            0,    1.26, 0,    0, -18,
            0,    0,    1.26, 0, -18,
            0,    0,    0,    1,   0,
          ]),
          child: imageWidget,
        );

      case DocumentScanFilter.colorPro:
        return ColorFiltered(
          colorFilter: const ColorFilter.matrix(<double>[
            1.10, 0,    0,    0, -7,
            0,    1.10, 0,    0, -7,
            0,    0,    1.10, 0, -7,
            0,    0,    0,    1,  0,
          ]),
          child: imageWidget,
        );

      case DocumentScanFilter.blackAndWhite:
        return ColorFiltered(
          colorFilter: const ColorFilter.matrix(<double>[
            0.54, 1.06, 0.20, 0, -76,
            0.54, 1.06, 0.20, 0, -76,
            0.54, 1.06, 0.20, 0, -76,
            0,    0,    0,    1,   0,
          ]),
          child: imageWidget,
        );
    }
  }

  // ---------------------------------------------------------------------------
  // Precision Interactive Quad Crop Canvas (4 Corners + 4 Edges + True Loupe)
  // ---------------------------------------------------------------------------

  Widget _buildQuadCanvas(BuildContext context) {
    final page = _currentPage!;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0B1120),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isQuarterTurn = (page.rotationDegrees ~/ 90).isOdd;
            final natW =
                (isQuarterTurn ? page.originalHeight : page.originalWidth)
                    .toDouble();
            final natH =
                (isQuarterTurn ? page.originalWidth : page.originalHeight)
                    .toDouble();
            final imageSize =
                (natW > 0 && natH > 0) ? Size(natW, natH) : constraints.biggest;

            // Leave slight breathing room inside canvas so outer corner pins are never clipped
            final padArea = Size(
              math.max(40, constraints.maxWidth - 20),
              math.max(40, constraints.maxHeight - 56),
            );
            final fitted = applyBoxFit(BoxFit.contain, imageSize, padArea);
            final imageRect = Rect.fromLTWH(
              (constraints.maxWidth - fitted.destination.width) * 0.5,
              (constraints.maxHeight - 36 - fitted.destination.height) * 0.5 +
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
                // 1. Centered Rotated Document Image (Unfiltered in crop view so desk/paper contrast is clear)
                Positioned.fromRect(
                  rect: imageRect,
                  child: RotatedBox(
                    quarterTurns: (page.rotationDegrees ~/ 90),
                    child: Image.file(
                      File(page.originalImagePath),
                      fit: BoxFit.fill,
                    ),
                  ),
                ),

                // 2. High-Precision Quad + Midpoint Handles + Alignment Grid Painter
                Positioned.fill(
                  child: CustomPaint(
                    painter: _QuadOverlayPainter(
                      corners: page.corners,
                      imageRect: imageRect,
                      activeHandle: _activeHandleIndex,
                    ),
                  ),
                ),

                // 3. Touch Gesture Detector for 4 Corners + 4 Edge Midpoints
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanStart: (details) {
                      final touchScreen = details.localPosition;
                      final c = page.corners;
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
                        // Slightly prioritize corners over midpoints when equidistant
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

                      final c = page.corners;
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
                        case 4: // Top edge
                          next = c
                              .copyWith(
                                topLeft: c.topLeft + delta,
                                topRight: c.topRight + delta,
                              )
                              .clamped();
                          break;
                        case 5: // Right edge
                          next = c
                              .copyWith(
                                topRight: c.topRight + delta,
                                bottomRight: c.bottomRight + delta,
                              )
                              .clamped();
                          break;
                        case 6: // Bottom edge
                          next = c
                              .copyWith(
                                bottomRight: c.bottomRight + delta,
                                bottomLeft: c.bottomLeft + delta,
                              )
                              .clamped();
                          break;
                        case 7: // Left edge
                          next = c
                              .copyWith(
                                bottomLeft: c.bottomLeft + delta,
                                topLeft: c.topLeft + delta,
                              )
                              .clamped();
                          break;
                      }

                      setState(() {
                        _pages[_activePageIndex] = page.copyWith(corners: next);
                      });
                    },
                    onPanEnd: (_) {
                      setState(() {
                        _activeHandleIndex = null;
                        _lastPanNorm = null;
                      });
                      HapticFeedback.selectionClick();
                      _ensurePreviewRendered();
                    },
                  ),
                ),

                // 4. Floating Quick Edge Actions Bar at Bottom of Crop Stage
                if (_activeHandleIndex == null)
                  Positioned(
                    bottom: 10,
                    left: 12,
                    right: 12,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.14),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _CanvasPillAction(
                              icon: Icons.auto_awesome_rounded,
                              label: _isAutoDetecting
                                  ? 'Snapping...'
                                  : 'AI Auto-Snap',
                              accent: const Color(0xFF34D399),
                              onTap: _isAutoDetecting
                                  ? null
                                  : _runAutoDetectOnCurrent,
                            ),
                            Container(
                              width: 1,
                              height: 14,
                              margin: const EdgeInsets.symmetric(horizontal: 6),
                              color: Colors.white24,
                            ),
                            _CanvasPillAction(
                              icon: Icons.crop_free_rounded,
                              label: 'Full Page',
                              onTap: _snapCurrentToFullBounds,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // 5. True 1:1 Pixel-Accurate Magnifying Loupe
                if (_activeHandleIndex != null)
                  _buildPixelAccurateLoupe(imageRect, constraints, page),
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
    ScannedDocumentPage page,
  ) {
    final c = page.corners;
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

    const double loupeDiameter = 112.0;
    const double loupeRadius = loupeDiameter * 0.5;
    const double zoom = 2.8;

    // Position loupe cleanly away from user's finger
    double loupeLeft = screenX - loupeRadius;
    double loupeTop = screenY - loupeDiameter - 28.0;
    if (loupeTop < 10.0) {
      // Dock in opposite top corner so finger never occludes it
      loupeTop = 12.0;
      loupeLeft = screenX > constraints.maxWidth * 0.5
          ? 12.0
          : constraints.maxWidth - loupeDiameter - 12.0;
    } else {
      loupeLeft = loupeLeft.clamp(
        10.0,
        math.max(10.0, constraints.maxWidth - loupeDiameter - 10.0),
      );
    }

    // Translate exact imageRect space so (focalX, focalY) lands at (loupeRadius, loupeRadius)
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
            border: Border.all(color: const Color(0xFF10B981), width: 2.8),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.55),
                blurRadius: 18,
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
                          quarterTurns: (page.rotationDegrees ~/ 90),
                          child: Image.file(
                            File(page.originalImagePath),
                            fit: BoxFit.fill,
                          ),
                        ),
                        CustomPaint(
                          painter: _LoupeQuadLinePainter(corners: page.corners),
                        ),
                      ],
                    ),
                  ),
                ),
                Center(
                  child: CustomPaint(
                    size: const Size(28, 28),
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
  // Sleek Commercial Bottom Studio Dock
  // ---------------------------------------------------------------------------

  Widget _buildBottomToolbar(BuildContext context, bool isDesktop) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final page = _currentPage!;

    return Container(
      padding: EdgeInsets.fromLTRB(
        isDesktop ? 20 : 12,
        10,
        isDesktop ? 20 : 12,
        10,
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
          // 1. Filter Studio Selector Row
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
                        child: InkWell(
                          onTap: () => _setFilter(f),
                          borderRadius: BorderRadius.circular(10),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? const Color(0xFF10B981)
                                      .withValues(alpha: isDark ? 0.22 : 0.12)
                                  : (isDark
                                      ? AppColors.darkSurfaceSecondary
                                      : AppColors.lightSurfaceSecondary),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isSelected
                                    ? const Color(0xFF10B981)
                                    : (isDark
                                        ? AppColors.darkBorder
                                        : AppColors.lightBorder),
                                width: isSelected ? 1.3 : 1.0,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  f.icon,
                                  size: 14.5,
                                  color: isSelected
                                      ? const Color(0xFF10B981)
                                      : theme.colorScheme.onSurface
                                          .withValues(alpha: 0.7),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  f.label,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: isSelected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: isSelected
                                        ? const Color(0xFF10B981)
                                        : theme.colorScheme.onSurface,
                                  ),
                                ),
                              ],
                            ),
                          ),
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
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    'Apply All',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ),

          const SizedBox(height: 8),

          // 2. Multi-Page Carousel Strip + Add Page CTA
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 46,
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
                          _ensurePreviewRendered();
                        },
                        child: Container(
                          width: 38,
                          margin: const EdgeInsets.only(right: 8),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isActive
                                  ? const Color(0xFF10B981)
                                  : (isDark
                                      ? AppColors.darkBorder
                                      : AppColors.lightBorder),
                              width: isActive ? 2 : 1,
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                RotatedBox(
                                  quarterTurns: (p.rotationDegrees ~/ 90),
                                  child: _buildFilteredImage(
                                    page: p,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                                Positioned(
                                  right: 2,
                                  bottom: 2,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 3.5,
                                      vertical: 0.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.65),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      (_isIdCard2in1Mode && _pages.length >= 2)
                                          ? (idx == 0
                                              ? 'F'
                                              : (idx == 1 ? 'B' : '${idx + 1}'))
                                          : '${idx + 1}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 9,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),

              PopupMenuButton<String>(
                onSelected: (val) {
                  if (val == 'camera') _startSmartCameraScan();
                  if (val == 'gallery') _pickFromGallery();
                  if (val == 'new_scan') _promptNewScan(context);
                },
                itemBuilder: (ctx) => const [
                  PopupMenuItem(
                    value: 'camera',
                    child: Row(
                      children: [
                        Icon(Icons.camera_enhance_outlined, size: 18),
                        SizedBox(width: 9),
                        Text('Add Page (Camera)'),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'gallery',
                    child: Row(
                      children: [
                        Icon(Icons.photo_library_outlined, size: 18),
                        SizedBox(width: 9),
                        Text('Add Page (Gallery)'),
                      ],
                    ),
                  ),
                  PopupMenuDivider(),
                  PopupMenuItem(
                    value: 'new_scan',
                    child: Row(
                      children: [
                        Icon(
                          Icons.restart_alt_rounded,
                          size: 18,
                          color: Color(0xFF10B981),
                        ),
                        SizedBox(width: 9),
                        Text(
                          'Start New Scan...',
                          style: TextStyle(
                            color: Color(0xFF10B981),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0xFF10B981).withValues(alpha: 0.28),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add_rounded, size: 17, color: Color(0xFF10B981)),
                      SizedBox(width: 4),
                      Text(
                        'Add Page',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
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

          // 3. Direct Format Pill [JPG | PDF] + Primary Export Button + Options
          Row(
            children: [
              // Quick Format Toggle Pill
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.darkSurfaceSecondary
                      : AppColors.lightSurfaceSecondary,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _FormatPillOption(
                      label: 'JPG',
                      selected: !_exportAsPdf,
                      isDark: isDark,
                      onTap: () {
                        HapticService.selection();
                        setState(() => _exportAsPdf = false);
                      },
                    ),
                    _FormatPillOption(
                      label: 'PDF',
                      selected: _exportAsPdf,
                      isDark: isDark,
                      onTap: () {
                        HapticService.selection();
                        setState(() => _exportAsPdf = true);
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // Primary Export CTA
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _isProcessingExport ? null : _exportDocument,
                  icon: _isProcessingExport
                      ? const SizedBox(
                          width: 17,
                          height: 17,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : Icon(
                          _exportAsPdf
                              ? Icons.picture_as_pdf_rounded
                              : Icons.download_done_rounded,
                          size: 18,
                        ),
                  label: Text(
                    (_isIdCard2in1Mode && _pages.length >= 2)
                        ? (_exportAsPdf
                            ? 'Save 2-in-1 ID (PDF)'
                            : 'Save 2-in-1 ID (JPG)')
                        : (_exportAsPdf
                            ? 'Export PDF (${_pages.length}p)'
                            : (_pages.length == 1
                                ? 'Save Image (JPG)'
                                : 'Save ${_pages.length} JPGs')),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // Layout & Bridge Options
              IconButton.filledTonal(
                onPressed: () => _showExportOptionsSheet(context),
                icon: const Icon(Icons.tune_rounded, size: 18),
                tooltip: 'Paper Size & PDF Converter Bridge',
                style: IconButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.all(12),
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
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Export & Paper Settings',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 14),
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
                    if (_pages.length >= 2) ...[
                      const SizedBox(height: 12),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          '2-in-1 A4 ID Sheet Stitching',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: const Text(
                          'Combines Front (P1) & Back (P2) onto a single 300-DPI A4 sheet',
                          style: TextStyle(fontSize: 11.5),
                        ),
                        value: _isIdCard2in1Mode,
                        activeTrackColor: const Color(0xFF10B981),
                        onChanged: (val) {
                          setState(() => _isIdCard2in1Mode = val);
                          setModalState(() {});
                        },
                      ),
                    ],
                    if (_exportAsPdf) ...[
                      const SizedBox(height: 14),
                      DropdownButtonFormField<DocumentPageExportFormat>(
                        initialValue: _selectedPageFormat,
                        decoration: const InputDecoration(
                          labelText: 'PDF Paper Size',
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                        ),
                        items: DocumentPageExportFormat.values.map((f) {
                          return DropdownMenuItem(
                            value: f,
                            child: Text(
                              f.label,
                              style: const TextStyle(fontSize: 13.5),
                            ),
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
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _sendToImageToPdf();
                      },
                      icon: const Icon(Icons.send_rounded, size: 16),
                      label: const Text(
                        'Open Pages in Image to PDF Studio (OCR / Target Size)',
                      ),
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
              color: isDark ? const Color(0xFF151C28) : Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
              ),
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
                    size: 36,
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
                      : 'Saved as crisp shadow-free document image (JPG)',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    _MetricBadge(
                      icon: _exportAsPdf
                          ? Icons.picture_as_pdf_rounded
                          : Icons.image_rounded,
                      label: _exportAsPdf
                          ? '${result.pageCount} ${result.pageCount == 1 ? 'Page' : 'Pages'} (PDF)'
                          : '${result.pageCount} ${result.pageCount == 1 ? 'Image' : 'Images'} (JPG)',
                      color: AppColors.primaryBlue,
                    ),
                    _MetricBadge(
                      icon: Icons.timer_outlined,
                      label:
                          '${(result.duration.inMilliseconds / 1000).toStringAsFixed(1)}s',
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
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _clearSession();
                      _startSmartCameraScan();
                    },
                    icon: const Icon(
                      Icons.camera_enhance_rounded,
                      size: 17,
                      color: Color(0xFF10B981),
                    ),
                    label: const Text(
                      'Start New Scan',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                        color: Color(0xFF10B981),
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(
                        color: const Color(0xFF10B981).withValues(alpha: 0.50),
                        width: 1.3,
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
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
                        label: const Text(
                          'Folder',
                          style: TextStyle(fontSize: 12.5),
                        ),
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
                          final targetPath =
                              File(result.outputPath).existsSync()
                                  ? result.outputPath
                                  : (result.generatedImagePaths.isNotEmpty
                                      ? result.generatedImagePaths.first
                                      : result.outputPath);
                          FileService.shareFile(targetPath);
                        },
                        icon: const Icon(Icons.share_rounded, size: 16),
                        label: const Text(
                          'Share',
                          style: TextStyle(fontSize: 12.5),
                        ),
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
                      onPressed: () {
                        Navigator.pop(ctx);
                        _clearSession();
                      },
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text(
                        'Done',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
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
// Studio Sub-Widgets & Precision CustomPainters
// -----------------------------------------------------------------------------

class _ModeSwitchPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  const _ModeSwitchPill({
    required this.icon,
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? (isDark ? const Color(0xFF10B981) : Colors.white)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
          boxShadow: selected && !isDark
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13.5,
              color: selected
                  ? (isDark ? Colors.white : const Color(0xFF059669))
                  : (isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.lightTextSecondary),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected
                    ? (isDark ? Colors.white : AppColors.lightTextPrimary)
                    : (isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.lightTextSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FormatPillOption extends StatelessWidget {
  final String label;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  const _FormatPillOption({
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? (isDark ? AppColors.primaryBlue : Colors.white)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          boxShadow: selected && !isDark
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 4,
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            color: selected
                ? (isDark ? Colors.white : AppColors.primaryBlue)
                : (isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary),
          ),
        ),
      ),
    );
  }
}

class _CanvasPillAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color accent;

  const _CanvasPillAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.accent = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: accent),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: accent,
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

class _HeroActionStudioCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String badgeText;
  final IconData icon;
  final Gradient gradient;
  final Color borderColor;
  final Color shadowColor;
  final Color iconBgColor;
  final Color iconBorderColor;
  final Color iconColor;
  final Color badgeBgColor;
  final Color badgeTextColor;
  final bool isDesktop;
  final VoidCallback onTap;

  const _HeroActionStudioCard({
    required this.title,
    required this.subtitle,
    required this.badgeText,
    required this.icon,
    required this.gradient,
    required this.borderColor,
    required this.shadowColor,
    required this.iconBgColor,
    required this.iconBorderColor,
    required this.iconColor,
    required this.badgeBgColor,
    required this.badgeTextColor,
    required this.isDesktop,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: gradient,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: borderColor, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: shadowColor,
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            HapticService.selection();
            onTap();
          },
          borderRadius: BorderRadius.circular(15),
          splashColor: Colors.white.withValues(alpha: 0.20),
          highlightColor: Colors.white.withValues(alpha: 0.08),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: isDesktop ? 16 : 10,
              vertical: isDesktop ? 15 : 11,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Top Row: Glowing Icon Pod + Flexible Micro Badge
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      width: isDesktop ? 38 : 32,
                      height: isDesktop ? 38 : 32,
                      decoration: BoxDecoration(
                        color: iconBgColor,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: iconBorderColor, width: 1),
                      ),
                      child: Icon(
                        icon,
                        size: isDesktop ? 20 : 17,
                        color: iconColor,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5.5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: badgeBgColor,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            badgeText,
                            style: TextStyle(
                              fontSize: isDesktop ? 9.5 : 8.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                              color: badgeTextColor,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: isDesktop ? 12 : 8),

                // Main Title (Fixed height block to guarantee baseline alignment)
                SizedBox(
                  height: isDesktop ? 38 : 34,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: isDesktop ? 13.5 : 11.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: -0.2,
                        height: 1.22,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 3),

                // Subtitle + Directional Arrow
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: isDesktop ? 11 : 9.5,
                          fontWeight: FontWeight.w500,
                          color: Colors.white.withValues(alpha: 0.72),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: isDesktop ? 13 : 11,
                      color: Colors.white.withValues(alpha: 0.65),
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
}

class _PresetModeTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;
  final VoidCallback onTap;

  const _PresetModeTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
      borderRadius: 14,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8.5),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: accent, size: 19),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.15,
                  ),
                ),
                const SizedBox(height: 1.5),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    color:
                        theme.colorScheme.onSurface.withValues(alpha: 0.58),
                  ),
                ),
              ],
            ),
          ),
          Icon(
            Icons.chevron_right_rounded,
            size: 16,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.35),
          ),
        ],
      ),
    );
  }
}

class _HeroGridBackdropPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.035)
      ..strokeWidth = 1.0;

    const step = 34.0;
    for (double x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), linePaint);
    }
    for (double y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
    }

    // Subtle ambient emerald glow orb top-right
    final glowRect = Rect.fromCircle(
      center: Offset(size.width * 0.88, size.height * 0.18),
      radius: 130,
    );
    canvas.drawCircle(
      glowRect.center,
      130,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFF10B981).withValues(alpha: 0.18),
            Colors.transparent,
          ],
        ).createShader(glowRect),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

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
    return IconButton(
      onPressed: onPressed,
      icon: Icon(icon, size: 20, color: color),
      tooltip: tooltip,
      constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
      padding: const EdgeInsets.all(7),
    );
  }
}

class _QuadOverlayPainter extends CustomPainter {
  final DocumentQuadCorners corners;
  final Rect imageRect;
  final int? activeHandle;

  _QuadOverlayPainter({
    required this.corners,
    required this.imageRect,
    this.activeHandle,
  });

  @override
  void paint(Canvas canvas, Size size) {
    Offset pt(Offset n) => Offset(
          imageRect.left + n.dx * imageRect.width,
          imageRect.top + n.dy * imageRect.height,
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

    // Darkened exterior scrim
    final scrimPath = Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      quadPath,
    );
    canvas.drawPath(
      scrimPath,
      Paint()..color = Colors.black.withValues(alpha: 0.56),
    );

    final isValid = corners.isConvex;
    final accent =
        isValid ? const Color(0xFF10B981) : AppColors.warningOrange;

    // 3x3 perspective alignment grid while actively dragging
    if (activeHandle != null) {
      final gridPaint = Paint()
        ..color = accent.withValues(alpha: 0.32)
        ..strokeWidth = 1.0;
      for (final f in [1 / 3, 2 / 3]) {
        final top = Offset.lerp(p0, p1, f)!;
        final bot = Offset.lerp(p3, p2, f)!;
        final left = Offset.lerp(p0, p3, f)!;
        final right = Offset.lerp(p1, p2, f)!;
        canvas.drawLine(top, bot, gridPaint);
        canvas.drawLine(left, right, gridPaint);
      }
    }

    // Outer glow
    canvas.drawPath(
      quadPath,
      Paint()
        ..color = accent.withValues(alpha: 0.36)
        ..strokeWidth = 5.5
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );

    // Sharp boundary stroke
    canvas.drawPath(
      quadPath,
      Paint()
        ..color = accent
        ..strokeWidth = 2.2
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );

    // 4 Edge Midpoint Pill Handles
    final mids = [
      (p0 + p1) * 0.5,
      (p1 + p2) * 0.5,
      (p2 + p3) * 0.5,
      (p3 + p0) * 0.5,
    ];
    for (int i = 0; i < 4; i++) {
      final isAct = activeHandle == i + 4;
      canvas.drawCircle(
        mids[i],
        isAct ? 7.5 : 5.2,
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(
        mids[i],
        isAct ? 5.0 : 3.2,
        Paint()..color = accent,
      );
    }

    // 4 Corner Precision Handles
    final pins = [p0, p1, p2, p3];
    for (int i = 0; i < 4; i++) {
      final isAct = activeHandle == i;
      canvas.drawCircle(
        pins[i],
        isAct ? 17 : 13,
        Paint()..color = accent.withValues(alpha: isAct ? 0.42 : 0.28),
      );
      canvas.drawCircle(
        pins[i],
        isAct ? 9.5 : 8.0,
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(
        pins[i],
        isAct ? 5.8 : 4.8,
        Paint()..color = accent,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _QuadOverlayPainter oldDelegate) {
    return oldDelegate.corners != corners ||
        oldDelegate.imageRect != imageRect ||
        oldDelegate.activeHandle != activeHandle;
  }
}

class _LoupeQuadLinePainter extends CustomPainter {
  final DocumentQuadCorners corners;
  const _LoupeQuadLinePainter({required this.corners});

  @override
  void paint(Canvas canvas, Size size) {
    Offset pt(Offset n) => Offset(n.dx * size.width, n.dy * size.height);
    final path = Path()
      ..moveTo(pt(corners.topLeft).dx, pt(corners.topLeft).dy)
      ..lineTo(pt(corners.topRight).dx, pt(corners.topRight).dy)
      ..lineTo(pt(corners.bottomRight).dx, pt(corners.bottomRight).dy)
      ..lineTo(pt(corners.bottomLeft).dx, pt(corners.bottomLeft).dy)
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF10B981).withValues(alpha: 0.85)
        ..strokeWidth = 0.9
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _LoupeQuadLinePainter oldDelegate) =>
      oldDelegate.corners != corners;
}

class _CrosshairPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0xFF10B981)
      ..strokeWidth = 1.4;
    final cx = size.width / 2;
    final cy = size.height / 2;
    canvas.drawLine(Offset(cx, 0), Offset(cx, cy - 4), p);
    canvas.drawLine(Offset(cx, cy + 4), Offset(cx, size.height), p);
    canvas.drawLine(Offset(0, cy), Offset(cx - 4, cy), p);
    canvas.drawLine(Offset(cx + 4, cy), Offset(size.width, cy), p);
    canvas.drawCircle(
      Offset(cx, cy),
      2.2,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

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
    return AppCard(
      padding: const EdgeInsets.all(14),
      borderRadius: 14,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.15,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 12,
                    color:
                        theme.colorScheme.onSurface.withValues(alpha: 0.62),
                    height: 1.38,
                  ),
                ),
              ],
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
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class NewScanOptionTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final String badge;
  final Color badgeColor;
  final VoidCallback onTap;

  const NewScanOptionTile({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.badgeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticService.selection();
          onTap();
        },
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF1E293B).withValues(alpha: 0.60)
                : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isDark
                  ? const Color(0xFF334155).withValues(alpha: 0.70)
                  : const Color(0xFFE2E8F0),
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: iconColor, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            badge,
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: badgeColor,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color:
                            theme.colorScheme.onSurface.withValues(alpha: 0.60),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.35),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
