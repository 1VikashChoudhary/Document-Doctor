import 'dart:io';
import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/file_utils.dart';
import '../../../../core/services/file_service.dart';
import '../../../../core/services/haptic_service.dart';
import '../../domain/models/pdf_target_compression_config.dart';
import '../../domain/services/pdf_target_compressor_service.dart';

/// Interactive Obsidian Studio modal for optimizing PDF file size strictly to
/// Indian Government portal limits (100KB, 200KB, 500KB, 1MB, 2MB, Custom).
class PdfTargetCompressDialog extends StatefulWidget {
  final String inputPath;
  final String outputPath;
  final VoidCallback? onCompleted;

  const PdfTargetCompressDialog({
    super.key,
    required this.inputPath,
    required this.outputPath,
    this.onCompleted,
  });

  static Future<PdfTargetCompressResult?> show({
    required BuildContext context,
    required String inputPath,
    required String outputPath,
  }) {
    return showDialog<PdfTargetCompressResult>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PdfTargetCompressDialog(
        inputPath: inputPath,
        outputPath: outputPath,
      ),
    );
  }

  @override
  State<PdfTargetCompressDialog> createState() =>
      _PdfTargetCompressDialogState();
}

class _PdfTargetCompressDialogState extends State<PdfTargetCompressDialog> {
  late int _selectedTargetKb;
  bool _isCustom = false;
  final TextEditingController _customCtrl = TextEditingController(text: '200');
  String _customUnit = 'KB'; // 'KB' or 'MB'

  PdfColorStrategy _strategy = PdfColorStrategy.smartAuto;

  // File stats
  int _originalSizeBytes = 0;
  String _fileName = '';

  // Processing state
  bool _isProcessing = false;
  double _progress = 0.0;
  String _statusMessage = 'Preparing document...';
  PdfTargetCompressResult? _result;

  @override
  void initState() {
    super.initState();
    _fileName = FileUtils.getFileName(widget.inputPath);
    try {
      _originalSizeBytes = File(widget.inputPath).lengthSync();
    } catch (_) {
      _originalSizeBytes = 0;
    }

    // Default to 200 KB (most common UPSC/SSC marksheet limit) or 500 KB if original > 5MB
    if (_originalSizeBytes > 5 * 1024 * 1024) {
      _selectedTargetKb = 1024; // 1 MB default for very large files
    } else {
      _selectedTargetKb = 200; // 200 KB default
    }
  }

  @override
  void dispose() {
    _customCtrl.dispose();
    super.dispose();
  }

  int get _effectiveTargetKb {
    if (!_isCustom) return _selectedTargetKb;
    final val = int.tryParse(_customCtrl.text.trim()) ?? 200;
    if (_customUnit == 'MB') {
      return val * 1024;
    }
    return val;
  }

  void _onSelectPreset(GovPortalPreset preset) {
    HapticService.light();
    setState(() {
      _isCustom = false;
      _selectedTargetKb = preset.targetSizeKb;
    });
  }

  void _onToggleCustom() {
    HapticService.light();
    setState(() {
      _isCustom = true;
    });
  }

  Future<void> _startOptimization() async {
    HapticService.medium();
    setState(() {
      _isProcessing = true;
      _progress = 0.05;
      _statusMessage = 'Analyzing PDF structure & pages...';
    });

    try {
      final params = PdfTargetCompressParams(
        inputPath: widget.inputPath,
        outputPath: widget.outputPath,
        targetSizeKb: _effectiveTargetKb,
        colorStrategy: _strategy,
      );

      final res = await PdfTargetCompressorService.compressToTargetSize(
        params,
        onProgress: (p, status) {
          if (mounted) {
            setState(() {
              _progress = p;
              _statusMessage = status;
            });
          }
        },
      );

      if (mounted) {
        setState(() {
          _isProcessing = false;
          _result = res;
        });
        if (res.targetAchieved) {
          HapticService.success();
        } else {
          HapticService.medium();
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _statusMessage = 'Error during compression: $e';
        });
        HapticService.medium();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      backgroundColor: theme.colorScheme.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      elevation: 24,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580, maxHeight: 720),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Obsidian Studio Header ─────────────────────────────────────
            _buildHeader(context, isDark),

            // ── Scrollable Body ───────────────────────────────────────────
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: _isProcessing
                    ? _buildProgressView(context, isDark)
                    : (_result != null
                        ? _buildResultView(context, isDark)
                        : _buildConfigurationView(context, isDark)),
              ),
            ),

            const Divider(height: 1),

            // ── Bottom Action Bar ──────────────────────────────────────────
            _buildBottomBar(context),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, bool isDark) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 16, 16),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Color(0xFF0B1120),
            Color(0xFF131E33),
            Color(0xFF0F252E),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.primaryBlue, AppColors.accentCyan],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(13),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primaryBlue.withValues(alpha: 0.35),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: const Icon(
              Icons.tune_rounded,
              color: Colors.white,
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Target-Size PDF Compressor',
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Indian Gov & Institutional Portal Limit Optimizer',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.white.withValues(alpha: 0.70),
                  ),
                ),
              ],
            ),
          ),
          if (!_isProcessing)
            IconButton(
              icon: const Icon(Icons.close_rounded, color: Colors.white70),
              tooltip: 'Close',
              onPressed: () => Navigator.of(context).pop(_result),
            ),
        ],
      ),
    );
  }

  Widget _buildConfigurationView(BuildContext context, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Selected Document Card ─────────────────────────────────────────
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF161F30)
                : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.primaryBlue.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.picture_as_pdf_rounded,
                  color: AppColors.primaryBlue,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Original Size: ${FileUtils.formatBytes(_originalSizeBytes)}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.65)
                            : const Color(0xFF475569),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 18),

        // ── Target Size Selector ───────────────────────────────────────────
        Row(
          children: [
            const Icon(Icons.verified_outlined,
                size: 16, color: AppColors.primaryBlue),
            const SizedBox(width: 6),
            const Expanded(
              child: Text(
                'Target Ceiling (Strict Limit)',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.primaryBlue.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text(
                'Hard Ceiling',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryBlue,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Official Gov Portal Presets Grid
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ...GovPortalPreset.officialPresets.map((p) {
              final isSelected = !_isCustom && _selectedTargetKb == p.targetSizeKb;
              return _buildPresetChip(p, isSelected, isDark);
            }),
            _buildCustomChip(isDark),
          ],
        ),

        // Custom Numeric Input (When Selected)
        if (_isCustom) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF1E293B)
                  : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.primaryBlue.withValues(alpha: 0.4),
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.edit_outlined, size: 18, color: AppColors.primaryBlue),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _customCtrl,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                    decoration: const InputDecoration(
                      hintText: 'Enter exact size limit',
                      border: InputBorder.none,
                      isDense: true,
                    ),
                    onChanged: (val) => setState(() {}),
                  ),
                ),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'KB', label: Text('KB')),
                    ButtonSegment(value: 'MB', label: Text('MB')),
                  ],
                  selected: {_customUnit},
                  onSelectionChanged: (set) {
                    setState(() => _customUnit = set.first);
                  },
                  style: SegmentedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 18),

        // ── Quality & Color Preservation Strategy ──────────────────────────
        const Text(
          'Quality & Ink Legibility Mode',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),

        ...PdfColorStrategy.values.map((strat) {
          final isSelected = _strategy == strat;
          return Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: InkWell(
              onTap: () {
                HapticService.light();
                setState(() => _strategy = strat);
              },
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppColors.primaryBlue.withValues(alpha: isDark ? 0.15 : 0.08)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isSelected
                        ? AppColors.primaryBlue
                        : (isDark ? AppColors.darkBorder : AppColors.lightBorder),
                    width: isSelected ? 1.5 : 1.0,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      strat.icon,
                      size: 18,
                      color: isSelected
                          ? AppColors.primaryBlue
                          : (isDark ? Colors.white70 : Colors.black54),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            strat.label,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight:
                                  isSelected ? FontWeight.w700 : FontWeight.w600,
                              color: isSelected ? AppColors.primaryBlue : null,
                            ),
                          ),
                          Text(
                            strat.description,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: isDark ? Colors.white60 : Colors.black45,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      isSelected
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      size: 20,
                      color: isSelected ? AppColors.primaryBlue : Colors.grey,
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildPresetChip(GovPortalPreset p, bool isSelected, bool isDark) {
    return InkWell(
      onTap: () => _onSelectPreset(p),
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primaryBlue
              : (isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? AppColors.primaryBlue
                : (isDark ? AppColors.darkBorder : AppColors.lightBorder),
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: AppColors.primaryBlue.withValues(alpha: 0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  p.label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: isSelected ? Colors.white : null,
                  ),
                ),
                const SizedBox(width: 4),
                if (isSelected)
                  const Icon(Icons.check_circle_rounded,
                      size: 14, color: Colors.white),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              p.tag,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: isSelected
                    ? Colors.white.withValues(alpha: 0.85)
                    : (isDark ? Colors.white60 : const Color(0xFF64748B)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCustomChip(bool isDark) {
    return InkWell(
      onTap: _onToggleCustom,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: _isCustom
              ? AppColors.primaryBlue
              : (isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _isCustom
                ? AppColors.primaryBlue
                : (isDark ? AppColors.darkBorder : AppColors.lightBorder),
          ),
          boxShadow: _isCustom
              ? [
                  BoxShadow(
                    color: AppColors.primaryBlue.withValues(alpha: 0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.tune_rounded, size: 14),
                const SizedBox(width: 4),
                Text(
                  'Custom',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: _isCustom ? Colors.white : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              'Any KB / MB',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: _isCustom
                    ? Colors.white.withValues(alpha: 0.85)
                    : (isDark ? Colors.white60 : const Color(0xFF64748B)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressView(BuildContext context, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 8),
      child: Column(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.primaryBlue, AppColors.accentCyan],
              ),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: AppColors.primaryBlue.withValues(alpha: 0.35),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const Center(
              child: SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Optimizing Document...',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            _statusMessage,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              color: isDark ? Colors.white70 : Colors.black54,
            ),
          ),
          const SizedBox(height: 18),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: _progress.clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: isDark ? Colors.white12 : Colors.black12,
              valueColor:
                  const AlwaysStoppedAnimation<Color>(AppColors.primaryBlue),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Target Ceiling: ${_effectiveTargetKb >= 1024 ? "${(_effectiveTargetKb / 1024).toStringAsFixed(1)} MB" : "$_effectiveTargetKb KB"}',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.primaryBlue,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultView(BuildContext context, bool isDark) {
    final res = _result!;
    final isTargetAchieved = res.targetAchieved;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Result Banner ─────────────────────────────────────────────────
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: (isTargetAchieved ? AppColors.successGreen : AppColors.warningOrange)
                .withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: (isTargetAchieved ? AppColors.successGreen : AppColors.warningOrange)
                  .withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: [
              Icon(
                isTargetAchieved
                    ? Icons.verified_rounded
                    : Icons.info_outline_rounded,
                color: isTargetAchieved
                    ? AppColors.successGreen
                    : AppColors.warningOrange,
                size: 24,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isTargetAchieved
                          ? 'Eligible for Government Portal Upload'
                          : 'Target Size Optimization Complete',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: isTargetAchieved
                            ? AppColors.successGreen
                            : AppColors.warningOrange,
                      ),
                    ),
                    Text(
                      isTargetAchieved
                          ? 'Guaranteed <= $_effectiveTargetKb KB official ceiling'
                          : 'Achieved smallest legible text size for ${res.totalPages} pages',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // ── Before vs After Metrics Grid ──────────────────────────────────
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF161F30) : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
            ),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'ORIGINAL FILE',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Colors.grey,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          FileUtils.formatBytes(res.originalSizeBytes),
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.arrow_forward_rounded,
                      size: 20, color: AppColors.primaryBlue),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text(
                          'OPTIMIZED OUTPUT',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: AppColors.successGreen,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          FileUtils.formatBytes(res.finalSizeBytes),
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppColors.successGreen,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Reduction: -${res.reductionPercentage.toStringAsFixed(1)}%',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${res.totalPages} Pages • ${res.duration.inMilliseconds} ms',
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // Strategy info caption
        Text(
          'Applied Strategy: ${res.strategyUsed}',
          style: TextStyle(
            fontSize: 11,
            color: isDark ? Colors.white54 : Colors.black45,
          ),
        ),

        const SizedBox(height: 16),

        // Quick Actions (Open / Share)
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () => FileService.openFile(res.outputPath),
                icon: const Icon(Icons.visibility_outlined, size: 16),
                label: const Text('Open PDF'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryBlue,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => FileService.shareFile(res.outputPath),
                icon: const Icon(Icons.share_outlined, size: 16),
                label: const Text('Share / Save'),
                style: OutlinedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBottomBar(BuildContext context) {
    if (_isProcessing) {
      return const SizedBox.shrink();
    }

    if (_result != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: FilledButton(
          onPressed: () => Navigator.of(context).pop(_result),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.successGreen,
            padding: const EdgeInsets.symmetric(vertical: 13),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const Text(
            'Done',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
          ),
        ),
      );
    }

    final targetLabel = _effectiveTargetKb >= 1024
        ? '${(_effectiveTargetKb / 1024).toStringAsFixed(1)} MB'
        : '$_effectiveTargetKb KB';

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text('Cancel'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: FilledButton.icon(
              onPressed: _startOptimization,
              icon: const Icon(Icons.bolt_rounded, size: 18),
              label: Text(
                'Optimize (<= $targetLabel)',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryBlue,
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
