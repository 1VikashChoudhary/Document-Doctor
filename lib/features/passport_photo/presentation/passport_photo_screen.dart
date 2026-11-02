import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/models/app_image_file.dart';
import '../../../core/services/file_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/services/review_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/file_utils.dart';
import '../../../core/utils/image_utils.dart';
import '../../batch_engine/data/batch_engine_controller.dart';
import '../../batch_engine/domain/models/batch_task.dart';
import '../../common/widgets/app_card.dart';
import '../../common/widgets/drop_target_zone.dart';
import '../../common/widgets/metric_badge.dart';
import '../../history/data/history_repository.dart';
import '../../history/domain/models/history_entry.dart';
import '../../settings/data/settings_controller.dart';
import '../domain/models/passport_preset.dart';
import '../domain/services/passport_photo_service.dart';

class PassportPhotoScreen extends ConsumerStatefulWidget {
  final String? initialImagePath;

  const PassportPhotoScreen({super.key, this.initialImagePath});

  @override
  ConsumerState<PassportPhotoScreen> createState() => _PassportPhotoScreenState();
}

class _PassportPhotoScreenState extends ConsumerState<PassportPhotoScreen> {
  AppImageFile? _loadedImage;
  bool _isLoading = false;
  bool _isProcessing = false;
  bool _showBiometricGuide = true;
  bool _showSheetPreview = false;

  PassportPreset _selectedPreset = PassportPreset.defaultPresets.first;
  late PaperSizePreset _selectedPaperSize;
  StudioBackgroundTone _selectedTone = StudioBackgroundTone.defaultTones.first;
  int _selectedDpi = 300;
  bool _drawCutLines = true;
  int _rotationAngle = 0; // 0, 90, 180, 270
  double _tiltDegrees = 0.0; // -15 to +15
  double _zoomScale = 1.0; // 1.0 to 3.0
  Offset _panOffset = Offset.zero; // Pixel pan offset
  double _viewportW = 350.0;
  double _viewportH = 450.0;
  double _scaleStartZoom = 1.0;
  Offset _lastFocalPoint = Offset.zero;
  bool _isInteractingWithViewport = false;

  // Color & Brightness Adjustments
  double _brightness = 0.0; // -50.0 to +50.0
  double _contrast = 0.0; // -50.0 to +50.0
  double _saturation = 0.0; // -50.0 to +50.0
  double _warmth = 0.0; // -50.0 to +50.0
  bool _showColorAdjustments = false;

  int? _targetKb; // optional target KB for digital online portals
  bool _exportSinglePhoto = false; // Optional single photo when grid sheet is selected
  bool _exportPdfSheet = false; // Optional PDF sheet when grid sheet is selected
  bool _isolateBackground = true; // Smart flood-fill edge isolation on solid wall backgrounds
  double _backgroundTolerance = 28.0; // Color Euclidean tolerance (15.0 - 50.0)

  final TextEditingController _customWidthController =
      TextEditingController(text: '35.0');
  final TextEditingController _customHeightController =
      TextEditingController(text: '45.0');

  @override
  void initState() {
    super.initState();
    final defaultPaperId = ref.read(settingsProvider).defaultPassportPaperSize;
    _selectedPaperSize = PaperSizePreset.defaultPaperSizes.firstWhere(
      (p) => p.id == defaultPaperId,
      orElse: () => PaperSizePreset.defaultPaperSizes[1], // 4x6" 4R
    );
    if (widget.initialImagePath != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadImage(widget.initialImagePath!);
      });
    }
  }

  @override
  void dispose() {
    _customWidthController.dispose();
    _customHeightController.dispose();
    super.dispose();
  }

  void _resetColors() {
    setState(() {
      _brightness = 0.0;
      _contrast = 0.0;
      _saturation = 0.0;
      _warmth = 0.0;
    });
    HapticService.selection();
  }

  List<double> _buildColorFilterMatrix() {
    final cFactor = _contrast >= 0
        ? 1.0 + (_contrast / 50.0) * 0.8
        : 1.0 + (_contrast / 50.0) * 0.5;
    final cOff = 128.0 * (1.0 - cFactor);
    final bOff = (_brightness / 50.0) * 80.0;
    final wShift = (_warmth / 50.0) * 25.0;

    final sFactor = _saturation >= 0
        ? 1.0 + (_saturation / 50.0) * 1.0
        : 1.0 + (_saturation / 50.0) * 1.0;
    final invS = 1.0 - sFactor;

    const lr = 0.299;
    const lg = 0.587;
    const lb = 0.114;

    return <double>[
      (invS * lr + sFactor) * cFactor, (invS * lg) * cFactor, (invS * lb) * cFactor, 0, cOff + bOff + wShift,
      (invS * lr) * cFactor, (invS * lg + sFactor) * cFactor, (invS * lb) * cFactor, 0, cOff + bOff,
      (invS * lr) * cFactor, (invS * lg) * cFactor, (invS * lb + sFactor) * cFactor, 0, cOff + bOff - wShift,
      0, 0, 0, 1, 0,
    ];
  }

  Widget _buildColorSlider({
    required IconData icon,
    required String label,
    required double value,
    required ValueChanged<double> onChanged,
    bool isCompact = false,
  }) {
    final valInt = value.round();
    final formattedVal = valInt > 0 ? '+$valInt' : '$valInt';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(icon, size: isCompact ? 16 : 18, color: AppColors.primaryBlue),
          SizedBox(width: isCompact ? 6 : 8),
          SizedBox(
            width: isCompact ? 68 : 78,
            child: Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: isCompact ? 11.5 : 12,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(
            child: Slider(
              value: value,
              min: -50.0,
              max: 50.0,
              divisions: 100,
              label: formattedVal,
              onChanged: onChanged,
            ),
          ),
          SizedBox(
            width: 34,
            child: Text(
              formattedVal,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: isCompact ? 11 : 11.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _loadImage(String path) async {
    setState(() => _isLoading = true);
    try {
      final img = await ImageUtils.inspectAndLoadImage(path);
      if (mounted) {
        setState(() {
          _loadedImage = img;
          _zoomScale = 1.0;
          _panOffset = Offset.zero;
          _rotationAngle = 0;
          _tiltDegrees = 0.0;
          _brightness = 0.0;
          _contrast = 0.0;
          _saturation = 0.0;
          _warmth = 0.0;
          _isLoading = false;
        });
        HapticService.selection();
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _resetFraming() {
    setState(() {
      _zoomScale = 1.0;
      _panOffset = Offset.zero;
      _rotationAngle = 0;
      _tiltDegrees = 0.0;
      _brightness = 0.0;
      _contrast = 0.0;
      _saturation = 0.0;
      _warmth = 0.0;
    });
    HapticService.selection();
  }

  void _rotateClockwise() {
    setState(() {
      _rotationAngle = (_rotationAngle + 90) % 360;
    });
    HapticService.selection();
  }

  /// Computes mathematically exact normalized crop rectangle matching the viewport 1:1.
  Rect _calculateCropRect() {
    if (_loadedImage == null) return const Rect.fromLTWH(0, 0, 1, 1);

    final isRotated90 = (_rotationAngle % 180 != 0);
    final imgOrigW = _loadedImage!.width > 0 ? _loadedImage!.width.toDouble() : 1000.0;
    final imgOrigH = _loadedImage!.height > 0 ? _loadedImage!.height.toDouble() : 1000.0;
    final imgW = isRotated90 ? imgOrigH : imgOrigW;
    final imgH = isRotated90 ? imgOrigW : imgOrigH;

    final s0 = math.max(_viewportW / imgW, _viewportH / imgH);
    final currentScale = s0 * _zoomScale;
    final dispW = imgW * currentScale;
    final dispH = imgH * currentScale;

    final centerX = _viewportW / 2 + _panOffset.dx;
    final centerY = _viewportH / 2 + _panOffset.dy;
    final imgLeft = centerX - dispW / 2;
    final imgTop = centerY - dispH / 2;

    // Viewport box in display space is (0, 0, _viewportW, _viewportH).
    // Relative to image top-left (imgLeft, imgTop):
    final cropXDisplay = -imgLeft;
    final cropYDisplay = -imgTop;

    // In normalized coordinates of the rotated image:
    final normLeft = cropXDisplay / dispW;
    final normTop = cropYDisplay / dispH;
    final normWidth = _viewportW / dispW;
    final normHeight = _viewportH / dispH;

    return Rect.fromLTWH(normLeft, normTop, normWidth, normHeight);
  }

  Future<void> _generatePassportPhotos() async {
    if (_loadedImage == null) return;

    final settings = ref.read(settingsProvider);
    final outDir = await FileService.getEffectiveOutputDirectory(
      settings.defaultOutputDirectory,
    );

    final customW = double.tryParse(_customWidthController.text) ?? 35.0;
    final customH = double.tryParse(_customHeightController.text) ?? 45.0;

    final config = PassportConfig(
      preset: _selectedPreset,
      customWidthMm: customW,
      customHeightMm: customH,
      dpi: _selectedDpi,
      paperSize: _selectedPaperSize,
      backgroundTone: _selectedTone,
      drawCutLines: _drawCutLines,
      rotationAngle: _rotationAngle,
      tiltDegrees: _tiltDegrees,
      exportTargetKb: _targetKb,
      cropRect: _calculateCropRect(),
      brightness: _brightness,
      contrast: _contrast,
      saturation: _saturation,
      warmth: _warmth,
      exportSinglePhoto: _exportSinglePhoto,
      exportPdfSheet: _exportPdfSheet,
      isolateBackground: _isolateBackground,
      backgroundTolerance: _backgroundTolerance,
    );

    final baseName = FileUtils.getFileNameWithoutExtension(_loadedImage!.name);
    final taskId = 'passport_${DateTime.now().millisecondsSinceEpoch}';

    setState(() => _isProcessing = true);

    ref.read(batchEngineProvider.notifier).addTask(
          BatchTask(
            id: taskId,
            title: 'Passport Photo: ${_selectedPreset.name}',
            inputFilePath: _loadedImage!.path,
            inputSizeBytes: _loadedImage!.sizeBytes,
            outputFormat: 'PASSPORT',
            createdAt: DateTime.now(),
          ),
        );

    final result = await PassportPhotoService.processPassportPhoto(
      PassportPhotoParams(
        inputPath: _loadedImage!.path,
        outputDirectory: outDir,
        outputBaseName: '${baseName}_passport',
        config: config,
      ),
    );

    if (mounted) {
      setState(() => _isProcessing = false);
    }

    if (result.isSuccess) {
      final primaryPath = result.printSheetPdfPath ??
          result.printSheetImagePath ??
          result.singlePhotoPath!;
      final primaryBytes = result.printSheetPdfBytes > 0
          ? result.printSheetPdfBytes
          : (result.printSheetImageBytes > 0
              ? result.printSheetImageBytes
              : result.singlePhotoBytes);

      ref.read(batchEngineProvider.notifier).completeTask(
            taskId: taskId,
            outputFilePath: primaryPath,
            outputSizeBytes: primaryBytes,
          );

      await ref.read(historyListProvider.notifier).addEntry(
            HistoryEntry(
              id: taskId,
              operationType: 'Passport Photo: ${_selectedPreset.name}',
              inputFiles: [_loadedImage!.path],
              outputFile: primaryPath,
              inputTotalBytes: _loadedImage!.sizeBytes,
              outputBytes: primaryBytes,
              timestamp: DateTime.now(),
              duration: result.duration,
              isSuccess: true,
            ),
          );

      HapticService.success();
      if (settings.autoOpenAfterProcessing) {
        final primaryOut = result.printSheetImagePath ??
            result.printSheetPdfPath ??
            result.singlePhotoPath;
        if (primaryOut != null) {
          OpenFilex.open(primaryOut);
        }
      }
      ref
          .read(settingsProvider.notifier)
          .incrementConversionCount()
          .then(ReviewService.checkAndPromptReview)
          .ignore();

      if (mounted) {
        _showSuccessDialog(result, outDir);
      }
    } else {
      ref.read(batchEngineProvider.notifier).failTask(
            taskId: taskId,
            errorMessage: result.errorMessage ?? 'Failed to generate photos',
          );
      HapticService.medium();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result.errorMessage ?? 'Failed to generate photos'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      }
    }
  }

  void _showSuccessDialog(PassportPhotoResult result, String outputDir) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (context) {
        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;

        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.successGreen.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.successGreen,
                  size: 26,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Photos Generated Successfully!',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '100% offline studio rendering completed at ${result.dpi} DPI with Lanczos-3 resampling.',
                  style: TextStyle(
                    fontSize: 13,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (result.printSheetImagePath != null) ...[
                      MetricBadge(
                        label: '${result.photoCount} photos',
                        icon: Icons.filter_rounded,
                        color: AppColors.primaryBlue.withValues(alpha: 0.12),
                        textColor: AppColors.primaryBlue,
                      ),
                      MetricBadge(
                        label: 'Sheet: ${result.sheetWidthPx} × ${result.sheetHeightPx} px',
                        icon: Icons.aspect_ratio_rounded,
                        color: AppColors.accentCyan.withValues(alpha: 0.12),
                        textColor: AppColors.accentCyan,
                      ),
                      MetricBadge(
                        label: 'Photo: ${result.photoWidthPx} × ${result.photoHeightPx} px',
                        icon: Icons.crop_portrait_rounded,
                        color: AppColors.warningOrange.withValues(alpha: 0.12),
                        textColor: AppColors.warningOrange,
                      ),
                      MetricBadge(
                        label: '${result.dpi} DPI',
                        icon: Icons.high_quality_rounded,
                        color: AppColors.accentPurple.withValues(alpha: 0.12),
                        textColor: AppColors.accentPurple,
                      ),
                    ] else ...[
                      MetricBadge(
                        label: '1 photo',
                        icon: Icons.person_rounded,
                        color: AppColors.primaryBlue.withValues(alpha: 0.12),
                        textColor: AppColors.primaryBlue,
                      ),
                      MetricBadge(
                        label: '${result.photoWidthPx} × ${result.photoHeightPx} px',
                        icon: Icons.aspect_ratio_rounded,
                        color: AppColors.accentCyan.withValues(alpha: 0.12),
                        textColor: AppColors.accentCyan,
                      ),
                      MetricBadge(
                        label: '${result.dpi} DPI',
                        icon: Icons.high_quality_rounded,
                        color: AppColors.accentPurple.withValues(alpha: 0.12),
                        textColor: AppColors.accentPurple,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                    ),
                  ),
                  child: Column(
                    children: [
                      if (result.printSheetImagePath != null)
                        _buildFileRow(
                          icon: Icons.image_rounded,
                          title: 'High-Res Print Grid Sheet (JPG)',
                          subtitle:
                              '${FileUtils.formatBytes(result.printSheetImageBytes)} • ${result.sheetWidthPx} × ${result.sheetHeightPx} px • ${result.dpi} DPI ready for photo lab print',
                          onTap: () => OpenFilex.open(result.printSheetImagePath!),
                        ),
                      if (result.singlePhotoPath != null) ...[
                        if (result.printSheetImagePath != null) const Divider(height: 16),
                        _buildFileRow(
                          icon: Icons.person_rounded,
                          title: 'Single Digital Photo',
                          subtitle:
                              '${FileUtils.formatBytes(result.singlePhotoBytes)} • ${result.photoWidthPx} × ${result.photoHeightPx} px • Ready for official portal upload',
                          onTap: () => OpenFilex.open(result.singlePhotoPath!),
                        ),
                      ],
                      if (result.printSheetPdfPath != null) ...[
                        if (result.printSheetImagePath != null || result.singlePhotoPath != null)
                          const Divider(height: 16),
                        _buildFileRow(
                          icon: Icons.picture_as_pdf_rounded,
                          title: '1:1 Print-Ready PDF Sheet',
                          subtitle:
                              '${FileUtils.formatBytes(result.printSheetPdfBytes)} • Perfect physical scale on photo paper',
                          onTap: () => OpenFilex.open(result.printSheetPdfPath!),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton.icon(
              onPressed: () {
                FileService.openDirectory(outputDir);
              },
              icon: const Icon(Icons.folder_open_rounded, size: 18),
              label: const Text('Open Folder'),
            ),
            if (result.printSheetImagePath != null ||
                result.printSheetPdfPath != null ||
                result.singlePhotoPath != null)
              TextButton.icon(
                onPressed: () {
                  final sharePath = result.printSheetImagePath ??
                      result.printSheetPdfPath ??
                      result.singlePhotoPath!;
                  FileService.shareFile(sharePath);
                },
                icon: const Icon(Icons.share_rounded, size: 18),
                label: const Text('Share'),
              ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Done'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildFileRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.primaryBlue.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 20, color: AppColors.primaryBlue),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.open_in_new_rounded, size: 18, color: AppColors.primaryBlue),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final size = MediaQuery.of(context).size;
    final isWide = size.width >= 900;
    final isCompact = size.width < 600;

    return Scaffold(
      backgroundColor: isDark ? AppColors.darkBg : AppColors.lightBg,
      body: SafeArea(
        child: SingleChildScrollView(
          physics: _isInteractingWithViewport
              ? const NeverScrollableScrollPhysics()
              : const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          padding: EdgeInsets.all(isCompact ? 12 : 20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1300),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeader(theme, isCompact),
                  if (_isLoading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: LinearProgressIndicator(),
                    ),
                  SizedBox(height: isCompact ? 12 : 18),
                  if (_loadedImage == null)
                    _buildEmptyUploadState(isCompact)
                  else if (isWide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 5, child: _buildPreviewAndViewportCard(theme, isCompact)),
                        const SizedBox(width: 20),
                        Expanded(flex: 4, child: _buildControlsPanel(theme, isCompact)),
                      ],
                    )
                  else
                    Column(
                      children: [
                        _buildPreviewAndViewportCard(theme, isCompact),
                        const SizedBox(height: 16),
                        _buildControlsPanel(theme, isCompact),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(ThemeData theme, bool isCompact) {
    final l10n = AppLocalizations.of(context);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(isCompact ? 16 : 22),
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
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.10),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                decoration: BoxDecoration(
                  color: AppColors.warningOrange.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppColors.warningOrange.withValues(alpha: 0.45),
                  ),
                ),
                child: Text(
                  '${_selectedPreset.dimensionLabel} • $_selectedDpi DPI',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.45,
                    color: Color(0xFFFCD34D),
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Text(
                  'ICAO BIOMETRIC STUDIO',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Colors.white70,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Container(
                padding: EdgeInsets.all(isCompact ? 9 : 10),
                decoration: BoxDecoration(
                  color: AppColors.warningOrange.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.badge_outlined,
                  color: const Color(0xFFFCD34D),
                  size: isCompact ? 20 : 23,
                ),
              ),
              SizedBox(width: isCompact ? 10 : 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.passportPhotoStudio,
                      style: TextStyle(
                        fontSize: isCompact ? 17.5 : 21,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                        color: Colors.white,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isCompact
                          ? '100% Offline • Biometric • 300/600 DPI'
                          : '100% Offline • ICAO Biometric Framing • 300/600 DPI Studio Quality • 4R & A4 Print Grids',
                      style: TextStyle(
                        fontSize: isCompact ? 11 : 12.3,
                        color: Colors.white.withValues(alpha: 0.72),
                      ),
                      maxLines: isCompact ? 1 : 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (_loadedImage != null) ...[
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () => setState(() => _loadedImage = null),
                  icon: const Icon(Icons.refresh_rounded, size: 15),
                  label: Text(
                    isCompact ? 'New' : 'New Image',
                    style: TextStyle(fontSize: isCompact ? 11.5 : 13),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: 0.28),
                    ),
                    padding: EdgeInsets.symmetric(
                      horizontal: isCompact ? 10 : 14,
                      vertical: isCompact ? 6 : 10,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyUploadState(bool isCompact) {
    return Column(
      children: [
        DropTargetZone(
          title: 'Drag & Drop Portrait or Selfie Here',
          subtitle: 'Supports JPG, PNG, WEBP, BMP, HEIC • Completely Offline',
          showFolderButton: false,
          cameraLabel: 'Take Photo',
          browseFilesLabel: 'Browse Photo',
          onFilesDropped: (paths) {
            if (paths.isNotEmpty && FileUtils.isImageFile(paths.first)) {
              _loadImage(paths.first);
            }
          },
        ),
        SizedBox(height: isCompact ? 20 : 28),
        _buildFeaturesOverview(),
      ],
    );
  }

  Widget _buildFeaturesOverview() {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Built-in Studio Standards',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: const [
              _StudioFeatureChip(
                icon: Icons.shield_outlined,
                title: '100% Offline & Private',
                desc: 'Zero cloud upload. Processed strictly in device RAM.',
              ),
              _StudioFeatureChip(
                icon: Icons.face_retouching_natural_rounded,
                title: 'ICAO Biometric Guides',
                desc: 'Standardized 70-80% face coverage & eye-level overlay.',
              ),
              _StudioFeatureChip(
                icon: Icons.high_quality_rounded,
                title: 'True 300 & 600 DPI',
                desc: 'Lab-grade print sharpness with Lanczos-3 interpolation.',
              ),
              _StudioFeatureChip(
                icon: Icons.grid_view_rounded,
                title: '4R, 5R & A4 Print Sheets',
                desc: 'Direct 1:1 scale printable PDF & JPG with cutting marks.',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewAndViewportCard(ThemeData theme, bool isCompact) {
    final l10n = AppLocalizations.of(context);
    final aspect = _selectedPreset.id == 'custom'
        ? ((double.tryParse(_customWidthController.text) ?? 35.0) /
            (double.tryParse(_customHeightController.text) ?? 45.0))
        : _selectedPreset.aspectRatio;

    return AppCard(
      padding: EdgeInsets.all(isCompact ? 12 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isCompact) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    _showSheetPreview ? 'Print Sheet Layout' : 'Biometric Framing',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  _selectedPreset.dimensionLabel,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryBlue,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: false,
                    icon: Icon(Icons.crop_rounded, size: 16),
                    label: Text('Crop View'),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.grid_on_rounded, size: 16),
                    label: Text('Sheet Grid'),
                  ),
                ],
                selected: {_showSheetPreview},
                onSelectionChanged: (val) {
                  setState(() => _showSheetPreview = val.first);
                  HapticService.selection();
                },
                showSelectedIcon: false,
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ),
          ] else ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _showSheetPreview ? 'Print Sheet Layout Preview' : 'Interactive Biometric Framing',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: false,
                      icon: Icon(Icons.crop_rounded, size: 16),
                      label: Text('Crop View'),
                    ),
                    ButtonSegment(
                      value: true,
                      icon: Icon(Icons.grid_on_rounded, size: 16),
                      label: Text('Sheet Grid'),
                    ),
                  ],
                  selected: {_showSheetPreview},
                  onSelectionChanged: (val) {
                    setState(() => _showSheetPreview = val.first);
                    HapticService.selection();
                  },
                  showSelectedIcon: false,
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),

          // Main Viewport
          Center(
            child: _showSheetPreview
                ? _buildSheetGridPreview()
                : _buildInteractiveCropViewport(aspect),
          ),

          const SizedBox(height: 14),

          // Framing adjustments toolbar
          if (!_showSheetPreview) ...[
            Row(
              children: [
                const Icon(Icons.zoom_in_rounded, size: 20),
                const SizedBox(width: 8),
                const Text('Zoom', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                Expanded(
                  child: Slider(
                    value: _zoomScale,
                    min: 1.0,
                    max: 3.0,
                    divisions: 40,
                    label: '${_zoomScale.toStringAsFixed(1)}x',
                    onChanged: (val) {
                      setState(() => _zoomScale = val);
                    },
                  ),
                ),
                Text(
                  '${_zoomScale.toStringAsFixed(1)}x',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                ),
              ],
            ),
            Row(
              children: [
                const Icon(Icons.rotate_right_rounded, size: 20),
                const SizedBox(width: 8),
                const Text('Tilt', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                Expanded(
                  child: Slider(
                    value: _tiltDegrees,
                    min: -15.0,
                    max: 15.0,
                    divisions: 60,
                    label: '${_tiltDegrees.toStringAsFixed(1)}°',
                    onChanged: (val) {
                      setState(() => _tiltDegrees = val);
                    },
                  ),
                ),
                Text(
                  '${_tiltDegrees.toStringAsFixed(1)}°',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                ),
                IconButton(
                  onPressed: () => setState(() => _tiltDegrees = 0.0),
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  tooltip: 'Reset Tilt',
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilterChip(
                  selected: _showBiometricGuide,
                  onSelected: (val) => setState(() => _showBiometricGuide = val),
                  avatar: Icon(
                    _showBiometricGuide
                        ? Icons.visibility_rounded
                        : Icons.visibility_off_rounded,
                    size: 15,
                  ),
                  label: const Text('ICAO Guides', style: TextStyle(fontSize: 11.5)),
                  visualDensity: VisualDensity.compact,
                ),
                OutlinedButton.icon(
                  onPressed: _rotateClockwise,
                  icon: const Icon(Icons.rotate_90_degrees_cw_rounded, size: 15),
                  label: const Text('Rotate 90°', style: TextStyle(fontSize: 11.5)),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                ),
                TextButton.icon(
                  onPressed: _resetFraming,
                  icon: const Icon(Icons.center_focus_strong_rounded, size: 15),
                  label: const Text('Reset Framing', style: TextStyle(fontSize: 11.5)),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  ),
                ),
              ],
            ),
          ] else ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: (theme.brightness == Brightness.dark
                    ? AppColors.darkSurfaceSecondary
                    : AppColors.lightSurfaceSecondary),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: (theme.brightness == Brightness.dark
                      ? AppColors.darkBorder
                      : AppColors.lightBorder),
                  width: 1,
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.auto_awesome_rounded, size: 18, color: AppColors.primaryBlue),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Live 1:1 Print Sheet: All photos automatically mirror your framing, zoom, tilt & color adjustments.',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Theme(
            data: theme.copyWith(dividerColor: Colors.transparent),
            child: Material(
              type: MaterialType.transparency,
              child: ExpansionTile(
                initiallyExpanded: _showColorAdjustments,
                onExpansionChanged: (val) => setState(() => _showColorAdjustments = val),
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(top: 4, bottom: 8),
              leading: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.accentPurple.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.tune_rounded, size: 18, color: AppColors.accentPurple),
              ),
              title: Text(
                l10n.lightingAndColor,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_brightness != 0 || _contrast != 0 || _saturation != 0 || _warmth != 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.accentPurple.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        'Modified',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.accentPurple,
                        ),
                      ),
                    ),
                  const SizedBox(width: 4),
                  Icon(
                    _showColorAdjustments ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                    size: 20,
                  ),
                ],
              ),
              children: [
                _buildColorSlider(
                  icon: Icons.brightness_6_rounded,
                  label: l10n.brightness,
                  value: _brightness,
                  onChanged: (val) => setState(() => _brightness = val),
                  isCompact: isCompact,
                ),
                _buildColorSlider(
                  icon: Icons.contrast_rounded,
                  label: l10n.contrast,
                  value: _contrast,
                  onChanged: (val) => setState(() => _contrast = val),
                  isCompact: isCompact,
                ),
                _buildColorSlider(
                  icon: Icons.color_lens_outlined,
                  label: l10n.saturation,
                  value: _saturation,
                  onChanged: (val) => setState(() => _saturation = val),
                  isCompact: isCompact,
                ),
                _buildColorSlider(
                  icon: Icons.wb_sunny_outlined,
                  label: l10n.warmth,
                  value: _warmth,
                  onChanged: (val) => setState(() => _warmth = val),
                  isCompact: isCompact,
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: (_brightness != 0 || _contrast != 0 || _saturation != 0 || _warmth != 0)
                        ? _resetColors
                        : null,
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: Text(l10n.resetColors, style: const TextStyle(fontSize: 12)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
      ),
    );
  }

  Widget _buildInteractiveCropViewport(double targetAspect) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const maxViewportHeight = 440.0;
        final maxViewportWidth = constraints.maxWidth;

        double vW = maxViewportWidth;
        double vH = vW / targetAspect;

        if (vH > maxViewportHeight) {
          vH = maxViewportHeight;
          vW = vH * targetAspect;
        }

        _viewportW = vW;
        _viewportH = vH;

        final isRotated90 = (_rotationAngle % 180 != 0);
        final imgOrigW =
            _loadedImage!.width > 0 ? _loadedImage!.width.toDouble() : 1000.0;
        final imgOrigH =
            _loadedImage!.height > 0 ? _loadedImage!.height.toDouble() : 1000.0;
        final imgW = isRotated90 ? imgOrigH : imgOrigW;
        final imgH = isRotated90 ? imgOrigW : imgOrigH;

        final s0 = math.max(vW / imgW, vH / imgH);
        final currentScale = s0 * _zoomScale;
        final dispW = imgW * currentScale;
        final dispH = imgH * currentScale;

        final centerX = vW / 2 + _panOffset.dx;
        final centerY = vH / 2 + _panOffset.dy;
        final imgLeft = centerX - dispW / 2;
        final imgTop = centerY - dispH / 2;

        final studioBgColor = _selectedTone.color ?? Colors.white;
        final isDark = Theme.of(context).brightness == Brightness.dark;

        return Container(
          width: vW,
          height: vH,
          decoration: BoxDecoration(
            color: studioBgColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10.5),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Solid Studio Background Backdrop
                Container(color: studioBgColor),

                // Interactive Image Positioned with Direct 1:1 Pixel Mapping
                Positioned(
                  left: imgLeft,
                  top: imgTop,
                  width: dispW,
                  height: dispH,
                  child: Transform.rotate(
                    angle: (_rotationAngle + _tiltDegrees) * math.pi / 180,
                    child: SizedBox(
                      width: isRotated90 ? dispH : dispW,
                      height: isRotated90 ? dispW : dispH,
                      child: ColorFiltered(
                        colorFilter: ColorFilter.matrix(_buildColorFilterMatrix()),
                        child: Image.file(
                          File(_loadedImage!.path),
                          fit: BoxFit.fill,
                        ),
                      ),
                    ),
                  ),
                ),

                // Pan & Pinch Gesture Detector covering the entire viewport with scroll-lock
                Listener(
                  onPointerDown: (_) {
                    if (!_isInteractingWithViewport) {
                      setState(() => _isInteractingWithViewport = true);
                    }
                  },
                  onPointerUp: (_) {
                    if (_isInteractingWithViewport) {
                      setState(() => _isInteractingWithViewport = false);
                    }
                  },
                  onPointerCancel: (_) {
                    if (_isInteractingWithViewport) {
                      setState(() => _isInteractingWithViewport = false);
                    }
                  },
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onScaleStart: (details) {
                      _scaleStartZoom = _zoomScale;
                      _lastFocalPoint = details.localFocalPoint;
                    },
                    onScaleUpdate: (details) {
                      setState(() {
                        final delta = details.localFocalPoint - _lastFocalPoint;
                        _lastFocalPoint = details.localFocalPoint;
                        _panOffset += delta;

                        if (details.scale != 1.0) {
                          _zoomScale =
                              (_scaleStartZoom * details.scale).clamp(0.8, 3.5);
                        }
                      });
                    },
                    onScaleEnd: (_) {
                      if (_isInteractingWithViewport) {
                        setState(() => _isInteractingWithViewport = false);
                      }
                    },
                  ),
                ),

                // Biometric Guidelines Overlay (head oval, eye line, chin line)
                if (_showBiometricGuide)
                  IgnorePointer(
                    child: CustomPaint(
                      painter: IcaoBiometricOverlayPainter(isDark: isDark),
                    ),
                  ),

                // Subtle studio viewfinder corner crop brackets
                IgnorePointer(
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: AppColors.primaryBlue.withValues(alpha: 0.35),
                        width: 1,
                      ),
                      borderRadius: BorderRadius.circular(10.5),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSheetGridPreview() {
    final customW = double.tryParse(_customWidthController.text) ?? 35.0;
    final customH = double.tryParse(_customHeightController.text) ?? 45.0;
    final photoW = _selectedPreset.id == 'custom' ? customW : _selectedPreset.widthMm;
    final photoH = _selectedPreset.id == 'custom' ? customH : _selectedPreset.heightMm;

    final grid = _selectedPaperSize.calculateGrid(
      photoWidthMm: photoW,
      photoHeightMm: photoH,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        const maxH = 400.0;
        final paperAspect = grid.paperWidthMm / grid.paperHeightMm;
        double w = math.min(constraints.maxWidth, 480.0);
        double h = w / paperAspect;

        if (h > maxH) {
          h = maxH;
          w = h * paperAspect;
        }

        return Container(
          width: w,
          height: h,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey.shade400, width: 1),
            boxShadow: const [
              BoxShadow(color: Colors.black12, blurRadius: 8, offset: Offset(0, 3)),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (int r = 0; r < grid.rows; r++)
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (int c = 0; c < grid.cols; c++)
                        Expanded(
                          child: Center(
                            child: AspectRatio(
                              aspectRatio: photoW / photoH,
                              child: Container(
                                margin: const EdgeInsets.all(1.5),
                                decoration: BoxDecoration(
                                  color: _selectedTone.color ?? Colors.white,
                                  border: _drawCutLines
                                      ? Border.all(color: Colors.grey.shade300, width: 0.5)
                                      : null,
                                ),
                                child: _buildAdjustedPhotoCell(photoW / photoH),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAdjustedPhotoCell(double photoAspect) {
    final isRotated90 = (_rotationAngle % 180 != 0);
    final imgOrigW =
        _loadedImage!.width > 0 ? _loadedImage!.width.toDouble() : 1000.0;
    final imgOrigH =
        _loadedImage!.height > 0 ? _loadedImage!.height.toDouble() : 1000.0;
    final imgW = isRotated90 ? imgOrigH : imgOrigW;
    final imgH = isRotated90 ? imgOrigW : imgOrigH;
    final studioBgColor = _selectedTone.color ?? Colors.white;

    return LayoutBuilder(
      builder: (context, constraints) {
        final cellW = constraints.maxWidth;
        final cellH = constraints.maxHeight;

        if (cellW <= 0 || cellH <= 0) return const SizedBox.shrink();

        // 1:1 scale matching Crop View
        final s0 = math.max(cellW / imgW, cellH / imgH);
        final currentScale = s0 * _zoomScale;
        final dispW = imgW * currentScale;
        final dispH = imgH * currentScale;

        // Scale pan offset according to ratio of cell size to viewport size
        final refW = _viewportW > 0 ? _viewportW : 350.0;
        final scaleRatio = cellW / refW;
        final centerX = cellW / 2 + (_panOffset.dx * scaleRatio);
        final centerY = cellH / 2 + (_panOffset.dy * scaleRatio);
        final imgLeft = centerX - dispW / 2;
        final imgTop = centerY - dispH / 2;

        return ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Studio background color backdrop
              Container(color: studioBgColor),

              // Live adjusted image positioned with 1:1 mapped coordinates
              Positioned(
                left: imgLeft,
                top: imgTop,
                width: dispW,
                height: dispH,
                child: Transform.rotate(
                  angle: (_rotationAngle + _tiltDegrees) * math.pi / 180,
                  child: SizedBox(
                    width: isRotated90 ? dispH : dispW,
                    height: isRotated90 ? dispW : dispH,
                    child: ColorFiltered(
                      colorFilter: ColorFilter.matrix(_buildColorFilterMatrix()),
                      child: Image.file(
                        File(_loadedImage!.path),
                        fit: BoxFit.fill,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildControlsPanel(ThemeData theme, bool isCompact) {
    return AppCard(
      padding: EdgeInsets.all(isCompact ? 14 : 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Specifications & Settings',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),

          // 1. Country & ID Preset Selector
          const Text(
            'Passport / ID Standard',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          DropdownButtonFormField<PassportPreset>(
            key: ValueKey(_selectedPreset.id),
            initialValue: _selectedPreset,
            isExpanded: true,
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
            items: [
              ...PassportPreset.defaultPresets.map(
                (p) => DropdownMenuItem(
                  value: p,
                  child: Text(
                    '${p.name} (${p.dimensionLabel})',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const DropdownMenuItem(
                value: PassportPreset.customPreset,
                child: Text(
                  'Custom Dimensions (mm)',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ],
            onChanged: (val) {
              if (val != null) {
                setState(() {
                  _selectedPreset = val;
                  if (val.recommendedKbLimit != null) {
                    _targetKb = val.recommendedKbLimit;
                  }
                });
                HapticService.selection();
              }
            },
          ),

          // Custom Width & Height fields
          if (_selectedPreset.id == 'custom') ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _customWidthController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Width (mm)',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _customHeightController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Height (mm)',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
          ],

          const SizedBox(height: 18),

          // 2. Paper Size & Print Grid
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Paper Size / Output Layout',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              Consumer(
                builder: (context, ref, _) {
                  final defaultPaperId =
                      ref.watch(settingsProvider).defaultPassportPaperSize;
                  final isCurrentDefault =
                      _selectedPaperSize.id == defaultPaperId;
                  final l10n = AppLocalizations.of(context);
                  return Tooltip(
                    message: isCurrentDefault
                        ? '${_selectedPaperSize.name} is saved as default'
                        : 'Set ${_selectedPaperSize.name} as default paper size',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: isCurrentDefault
                          ? null
                          : () {
                              ref
                                  .read(settingsProvider.notifier)
                                  .setDefaultPassportPaperSize(_selectedPaperSize.id);
                              HapticService.selection();
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    '${_selectedPaperSize.name} saved as default paper size',
                                  ),
                                  duration: const Duration(seconds: 2),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isCurrentDefault
                                  ? Icons.star_rounded
                                  : Icons.star_border_rounded,
                              size: 16,
                              color: isCurrentDefault
                                  ? AppColors.warningOrange
                                  : theme.colorScheme.onSurface.withValues(alpha: 0.5),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              isCurrentDefault ? 'Default' : l10n.setAsDefault,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: isCurrentDefault
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: isCurrentDefault
                                    ? AppColors.warningOrange
                                    : theme.colorScheme.onSurface.withValues(alpha: 0.7),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          DropdownButtonFormField<PaperSizePreset>(
            key: ValueKey(_selectedPaperSize.id),
            initialValue: _selectedPaperSize,
            isExpanded: true,
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
            items: PaperSizePreset.defaultPaperSizes.map((paper) {
              final customW = double.tryParse(_customWidthController.text) ?? 35.0;
              final customH = double.tryParse(_customHeightController.text) ?? 45.0;
              final pW = _selectedPreset.id == 'custom' ? customW : _selectedPreset.widthMm;
              final pH = _selectedPreset.id == 'custom' ? customH : _selectedPreset.heightMm;
              final grid = paper.calculateGrid(photoWidthMm: pW, photoHeightMm: pH);

              final countLabel = paper.isSinglePhoto
                  ? '1 photo (Digital upload)'
                  : '${grid.totalPhotos} photos grid';

              return DropdownMenuItem(
                value: paper,
                child: Text(
                  '${paper.name} • $countLabel',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              );
            }).toList(),
            onChanged: (val) {
              if (val != null) {
                setState(() => _selectedPaperSize = val);
                HapticService.selection();
              }
            },
          ),

          const SizedBox(height: 18),

          // 3. Resolution & Print Quality (300 vs 600 DPI)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Resolution / DPI Quality',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              Text(
                _selectedDpi == 300 ? 'Standard Lab (300 DPI)' : 'Ultra HD Studio (600 DPI)',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primaryBlue,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SegmentedButton<int>(
            segments: [
              ButtonSegment(
                value: 300,
                label: Text(
                  isCompact
                      ? '300 DPI\n${_selectedPreset.getWidthPx(300)}×${_selectedPreset.getHeightPx(300)} px'
                      : '300 DPI (${_selectedPreset.getWidthPx(300)}×${_selectedPreset.getHeightPx(300)} px)',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: isCompact ? 11 : 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              ButtonSegment(
                value: 600,
                label: Text(
                  isCompact
                      ? '600 DPI\n${_selectedPreset.getWidthPx(600)}×${_selectedPreset.getHeightPx(600)} px'
                      : '600 DPI (${_selectedPreset.getWidthPx(600)}×${_selectedPreset.getHeightPx(600)} px)',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: isCompact ? 11 : 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            selected: {_selectedDpi},
            onSelectionChanged: (val) {
              setState(() => _selectedDpi = val.first);
              HapticService.selection();
            },
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
          ),

          const SizedBox(height: 18),

          // 4. Studio Background Tone
          const Text(
            'Studio Background Color',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 3),
          Text(
            'Fills canvas backdrop for transparent cutouts and framed margins. Keep "Original" for natural photo backgrounds.',
            style: TextStyle(
              fontSize: 11,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.62),
              height: 1.25,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: StudioBackgroundTone.defaultTones.map((tone) {
              final isSelected = _selectedTone.id == tone.id;
              return ChoiceChip(
                selected: isSelected,
                avatar: tone.isOriginal
                    ? const Icon(Icons.palette_outlined, size: 16)
                    : Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          color: tone.color,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.grey.shade400, width: 0.5),
                        ),
                      ),
                label: Text(tone.name, style: const TextStyle(fontSize: 12)),
                onSelected: (_) {
                  setState(() => _selectedTone = tone);
                  HapticService.selection();
                },
              );
            }).toList(),
          ),

          if (!_selectedTone.isOriginal) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text(
                      'Replace Wall / Studio Backdrop',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'Smart edge-aware isolation with biometric skin protection',
                      style: TextStyle(fontSize: 11),
                    ),
                    value: _isolateBackground,
                    onChanged: (val) => setState(() => _isolateBackground = val),
                  ),
                  if (_isolateBackground) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Text(
                          'Edge Sensitivity',
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500),
                        ),
                        const Spacer(),
                        Text(
                          '${_backgroundTolerance.toInt()}',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    Slider(
                      value: _backgroundTolerance,
                      min: 15.0,
                      max: 50.0,
                      divisions: 35,
                      label: '${_backgroundTolerance.toInt()}',
                      onChanged: (val) => setState(() => _backgroundTolerance = val),
                    ),
                  ],
                ],
              ),
            ),
          ],

          const SizedBox(height: 14),

          // 5. Cut lines switch
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text(
                'Add Scissors / Cut Lines',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'Subtle guidelines between photos for clean cutting',
                style: TextStyle(fontSize: 11.5),
              ),
              value: _drawCutLines,
              onChanged: (val) => setState(() => _drawCutLines = val),
            ),
          ),

          // 6. Online Portal Target Size limit (Optional)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Digital Upload Max File Size',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              Text(
                _targetKb == null ? 'Original High Quality' : 'Max $_targetKb KB',
                style: const TextStyle(fontSize: 11.5, color: AppColors.primaryBlue),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            children: [
              ChoiceChip(
                selected: _targetKb == null,
                label: const Text('No Limit', style: TextStyle(fontSize: 11.5)),
                onSelected: (_) => setState(() => _targetKb = null),
              ),
              ChoiceChip(
                selected: _targetKb == 50,
                label: const Text('Max 50 KB', style: TextStyle(fontSize: 11.5)),
                onSelected: (_) => setState(() => _targetKb = 50),
              ),
              ChoiceChip(
                selected: _targetKb == 100,
                label: const Text('Max 100 KB', style: TextStyle(fontSize: 11.5)),
                onSelected: (_) => setState(() => _targetKb = 100),
              ),
              ChoiceChip(
                selected: _targetKb == 200,
                label: const Text('Max 200 KB', style: TextStyle(fontSize: 11.5)),
                onSelected: (_) => setState(() => _targetKb = 200),
              ),
            ],
          ),

          if (!_selectedPaperSize.isSinglePhoto) ...[
            const SizedBox(height: 14),
            Material(
              type: MaterialType.transparency,
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 6),
                shape: const Border(),
                collapsedShape: const Border(),
                dense: true,
                title: const Text(
                  'Additional Output Files (Optional)',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  _exportSinglePhoto && _exportPdfSheet
                      ? 'Also exporting: Single Photo & PDF Sheet'
                      : _exportSinglePhoto
                          ? 'Also exporting: Single Photo'
                          : _exportPdfSheet
                              ? 'Also exporting: PDF Sheet'
                              : 'Default: High-Res Print Grid Sheet only',
                  style: TextStyle(
                    fontSize: 11,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
                children: [
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: _exportSinglePhoto,
                    onChanged: (val) => setState(() => _exportSinglePhoto = val ?? false),
                    title: const Text(
                      'Also export Single Digital Photo',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'Standalone cropped single photo for online portal uploads',
                      style: TextStyle(fontSize: 11),
                    ),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: _exportPdfSheet,
                    onChanged: (val) => setState(() => _exportPdfSheet = val ?? false),
                    title: const Text(
                      'Also export 1:1 Print-Ready PDF Sheet',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'Vector scaled PDF document for paper printing',
                      style: TextStyle(fontSize: 11),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 24),

          // Generate Action Button
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton.icon(
              onPressed: _isProcessing ? null : _generatePassportPhotos,
              icon: _isProcessing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.print_rounded, size: 20),
              label: Text(
                _isProcessing
                    ? 'Processing Studio Photos...'
                    : (_selectedPaperSize.isSinglePhoto
                        ? 'Generate Digital Photo'
                        : 'Generate Print Grid Sheet (${_selectedPaperSize.name.split(' ').first})'),
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Feature chip for empty state.
class _StudioFeatureChip extends StatelessWidget {
  final IconData icon;
  final String title;
  final String desc;

  const _StudioFeatureChip({
    required this.icon,
    required this.title,
    required this.desc,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 250,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppColors.primaryBlue),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                ),
                const SizedBox(height: 2),
                Text(
                  desc,
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65),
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

/// Official ICAO Biometric Face Overlay Guidelines Painter
class IcaoBiometricOverlayPainter extends CustomPainter {
  final bool isDark;

  IcaoBiometricOverlayPainter({required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final guideColor = isDark
        ? Colors.cyanAccent.withValues(alpha: 0.6)
        : AppColors.primaryBlue.withValues(alpha: 0.65);

    final paintLine = Paint()
      ..color = guideColor
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    final paintDashed = Paint()
      ..color = guideColor.withValues(alpha: 0.4)
      ..strokeWidth = 0.8
      ..style = PaintingStyle.stroke;

    // 1. Biometric Oval Head Guide (70% - 80% coverage)
    final ovalRect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height * 0.45),
      width: size.width * 0.58,
      height: size.height * 0.68,
    );
    canvas.drawOval(ovalRect, paintLine);

    // 2. Crown / Top of head level
    final crownY = size.height * 0.12;
    _drawHorizontalLine(canvas, crownY, size.width, paintDashed);

    // 3. Eye Level Guideline (ICAO standard ~50-60% from bottom)
    final eyeY = size.height * 0.42;
    _drawHorizontalLine(canvas, eyeY, size.width, paintLine);

    // Eye crosses
    final leftEyeX = size.width * 0.40;
    final rightEyeX = size.width * 0.60;
    canvas.drawLine(Offset(leftEyeX - 6, eyeY), Offset(leftEyeX + 6, eyeY), paintLine);
    canvas.drawLine(Offset(leftEyeX, eyeY - 6), Offset(leftEyeX, eyeY + 6), paintLine);
    canvas.drawLine(Offset(rightEyeX - 6, eyeY), Offset(rightEyeX + 6, eyeY), paintLine);
    canvas.drawLine(Offset(rightEyeX, eyeY - 6), Offset(rightEyeX, eyeY + 6), paintLine);

    // 4. Chin Level Guideline
    final chinY = size.height * 0.79;
    _drawHorizontalLine(canvas, chinY, size.width, paintDashed);

    // 5. Vertical Center Guideline
    canvas.drawLine(
      Offset(size.width / 2, 0),
      Offset(size.width / 2, size.height),
      paintDashed,
    );

    // 6. Corner crop brackets
    const bracketLen = 16.0;
    final bPaint = Paint()
      ..color = guideColor
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    // Top-left
    canvas.drawLine(const Offset(4, 4), const Offset(4 + bracketLen, 4), bPaint);
    canvas.drawLine(const Offset(4, 4), const Offset(4, 4 + bracketLen), bPaint);
    // Top-right
    canvas.drawLine(Offset(size.width - 4, 4), Offset(size.width - 4 - bracketLen, 4), bPaint);
    canvas.drawLine(Offset(size.width - 4, 4), Offset(size.width - 4, 4 + bracketLen), bPaint);
    // Bottom-left
    canvas.drawLine(Offset(4, size.height - 4), Offset(4 + bracketLen, size.height - 4), bPaint);
    canvas.drawLine(Offset(4, size.height - 4), Offset(4, size.height - 4 - bracketLen), bPaint);
    // Bottom-right
    canvas.drawLine(Offset(size.width - 4, size.height - 4), Offset(size.width - 4 - bracketLen, size.height - 4), bPaint);
    canvas.drawLine(Offset(size.width - 4, size.height - 4), Offset(size.width - 4, size.height - 4 - bracketLen), bPaint);
  }

  void _drawHorizontalLine(Canvas canvas, double y, double width, Paint paint) {
    const dashW = 4.0;
    const spaceW = 3.0;
    double x = 0.0;
    while (x < width) {
      canvas.drawLine(Offset(x, y), Offset(math.min(x + dashW, width), y), paint);
      x += dashW + spaceW;
    }
  }

  @override
  bool shouldRepaint(covariant IcaoBiometricOverlayPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}
