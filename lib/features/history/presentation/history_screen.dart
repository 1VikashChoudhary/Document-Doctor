import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/file_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/file_utils.dart';
import '../../common/widgets/app_card.dart';
import '../../common/widgets/metric_badge.dart';
import '../data/history_repository.dart';
import '../domain/models/history_entry.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  static const List<String> _filters = [
    'All',
    'PDF',
    'Scan',
    'Convert',
    'Resize',
    'Compress',
    'Passport',
  ];

  String _selectedFilter = 'All';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _exportReport() async {
    final repo = ref.read(historyRepositoryProvider);
    final reportText = await repo.exportReportAsText();

    final tempDir = await FileService.getTempProcessingDirectory();
    final reportFile = File('$tempDir/processing_report.txt');
    await reportFile.writeAsString(reportText);

    await FileService.shareFile(
      reportFile.path,
      text: 'Image to PDF Pro - Processing Report',
    );
  }

  Future<void> _confirmClearAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Row(
          children: [
            Icon(Icons.delete_sweep_rounded, color: AppColors.errorRed),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Clear Processing History?',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: const Text(
          'This removes the local activity log entries. Your saved PDFs and images on disk will NOT be deleted.',
          style: TextStyle(fontSize: 13.5, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.errorRed,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.delete_outline_rounded, size: 16),
            label: const Text('Clear Log'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      HapticService.medium();
      await ref.read(historyListProvider.notifier).clearAll();
    }
  }

  bool _matchesFilter(HistoryEntry item) {
    if (_selectedFilter != 'All') {
      final op = item.operationType.toLowerCase();
      final needle = _selectedFilter.toLowerCase();
      if (!op.contains(needle)) {
        return false;
      }
    }

    final query = _searchQuery.trim().toLowerCase();
    if (query.isNotEmpty) {
      final fileName = FileUtils.getFileName(item.outputFile).toLowerCase();
      final op = item.operationType.toLowerCase();
      final notes = (item.notes ?? '').toLowerCase();
      if (!fileName.contains(query) &&
          !op.contains(query) &&
          !notes.contains(query)) {
        return false;
      }
    }
    return true;
  }

  (IconData, Color) _operationVisuals(String operationType, bool isSuccess) {
    if (!isSuccess) {
      return (Icons.error_outline_rounded, AppColors.errorRed);
    }
    final op = operationType.toLowerCase();
    if (op.contains('scan')) {
      return (Icons.document_scanner_rounded, const Color(0xFF10B981));
    }
    if (op.contains('passport')) {
      return (Icons.badge_outlined, const Color(0xFFF59E0B));
    }
    if (op.contains('convert')) {
      return (Icons.transform_rounded, const Color(0xFF06B6D4));
    }
    if (op.contains('resize')) {
      return (Icons.photo_size_select_large_rounded, const Color(0xFF8B5CF6));
    }
    if (op.contains('compress')) {
      return (Icons.compress_rounded, const Color(0xFF14B8A6));
    }
    return (Icons.picture_as_pdf_rounded, AppColors.primaryBlue);
  }

  String _formatTimestamp(DateTime dt) {
    final local = dt.toLocal();
    final now = DateTime.now();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    final isToday =
        local.year == now.year &&
        local.month == now.month &&
        local.day == now.day;
    if (isToday) {
      return 'Today, $hh:$mm';
    }
    final yesterday = now.subtract(const Duration(days: 1));
    final isYesterday =
        local.year == yesterday.year &&
        local.month == yesterday.month &&
        local.day == yesterday.day;
    if (isYesterday) {
      return 'Yesterday, $hh:$mm';
    }
    final y = local.year.toString();
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final history = ref.watch(historyListProvider);
    final screenWidth = MediaQuery.of(context).size.width;
    final isCompact = screenWidth < 600;

    final filtered = history.where(_matchesFilter).toList();

    int totalSavedBytes = 0;
    int successCount = 0;
    for (final entry in history) {
      if (entry.isSuccess) successCount++;
      final diff = entry.inputTotalBytes - entry.outputBytes;
      if (diff > 0) totalSavedBytes += diff;
    }

    return Scaffold(
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: isCompact ? 16 : 24,
          vertical: isCompact ? 16 : 24,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildStudioHeader(
              historyCount: history.length,
              successCount: successCount,
              totalSavedBytes: totalSavedBytes,
              isCompact: isCompact,
            ),
            const SizedBox(height: 18),

            // Search + Filter Control Bar
            AppCard(
              padding: EdgeInsets.all(isCompact ? 12 : 16),
              borderRadius: 16,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _searchController,
                    onChanged: (value) => setState(() => _searchQuery = value),
                    style: const TextStyle(fontSize: 13.5),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText:
                          'Search by file name, tool type, or processing notes...',
                      hintStyle: TextStyle(
                        fontSize: 13,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.45,
                        ),
                      ),
                      prefixIcon: const Icon(Icons.search_rounded, size: 19),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              tooltip: 'Clear search',
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _filters.map((f) {
                      final isSelected = _selectedFilter == f;
                      return ChoiceChip(
                        label: Text(
                          f,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                        selected: isSelected,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) {
                          HapticService.selection();
                          setState(() => _selectedFilter = f);
                        },
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            if (filtered.isEmpty)
              AppCard(
                padding: const EdgeInsets.symmetric(
                  vertical: 48,
                  horizontal: 24,
                ),
                borderRadius: 18,
                child: Center(
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withValues(
                            alpha: 0.08,
                          ),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: theme.colorScheme.primary.withValues(
                              alpha: 0.18,
                            ),
                          ),
                        ),
                        child: Icon(
                          Icons.history_toggle_off_rounded,
                          size: 38,
                          color: theme.colorScheme.primary.withValues(
                            alpha: 0.75,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'No history records found',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.85,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        history.isEmpty
                            ? 'Scan documents, convert images, or run PDF tools to see detailed local logs here.'
                            : 'No records match your active filter or search query.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.55,
                          ),
                        ),
                      ),
                      if (history.isNotEmpty &&
                          (_selectedFilter != 'All' ||
                              _searchQuery.trim().isNotEmpty)) ...[
                        const SizedBox(height: 14),
                        OutlinedButton.icon(
                          onPressed: () {
                            _searchController.clear();
                            setState(() {
                              _selectedFilter = 'All';
                              _searchQuery = '';
                            });
                          },
                          icon: const Icon(Icons.filter_alt_off_rounded, size: 16),
                          label: const Text('Reset Filters'),
                        ),
                      ],
                    ],
                  ),
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: filtered.length,
                separatorBuilder: (context, index) =>
                    const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final item = filtered[index];
                  final fileExists = File(item.outputFile).existsSync();
                  final (opIcon, opColor) = _operationVisuals(
                    item.operationType,
                    item.isSuccess,
                  );

                  return Dismissible(
                    key: ValueKey(item.id),
                    direction: DismissDirection.horizontal,
                    background: Container(
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      decoration: BoxDecoration(
                        color: AppColors.successGreen,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.share_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Share',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    secondaryBackground: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      decoration: BoxDecoration(
                        color: AppColors.errorRed,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            'Delete',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(width: 8),
                          Icon(
                            Icons.delete_outline_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                    confirmDismiss: (direction) async {
                      HapticService.medium();
                      if (direction == DismissDirection.startToEnd) {
                        if (fileExists) {
                          FileService.shareFile(item.outputFile);
                        } else {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'File not found or has been moved.',
                              ),
                              duration: Duration(seconds: 2),
                            ),
                          );
                        }
                        return false;
                      } else {
                        ref
                            .read(historyListProvider.notifier)
                            .deleteEntry(item.id);
                        return true;
                      }
                    },
                    child: AppCard(
                      borderRadius: 16,
                      padding: EdgeInsets.symmetric(
                        horizontal: isCompact ? 13 : 16,
                        vertical: 14,
                      ),
                      onTap: fileExists
                          ? () => FileService.openFile(item.outputFile)
                          : null,
                      border: Border.all(
                        color: isDark
                            ? AppColors.darkBorder
                            : AppColors.lightBorder,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(11),
                                decoration: BoxDecoration(
                                  color: opColor.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: opColor.withValues(alpha: 0.25),
                                  ),
                                ),
                                child: Icon(opIcon, color: opColor, size: 21),
                              ),
                              const SizedBox(width: 13),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            FileUtils.getFileName(
                                              item.outputFile,
                                            ),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 14,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (!fileExists) ...[
                                          const SizedBox(width: 8),
                                          MetricBadge(
                                            label: 'Moved / Deleted',
                                            color: Colors.amber.withValues(
                                              alpha: 0.14,
                                            ),
                                            textColor: isDark
                                                ? Colors.amber.shade300
                                                : Colors.amber.shade900,
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 5,
                                      children: [
                                        MetricBadge(
                                          label: item.operationType,
                                          color: opColor.withValues(
                                            alpha: 0.12,
                                          ),
                                          textColor: opColor,
                                        ),
                                        MetricBadge(
                                          label: FileUtils.formatBytes(
                                            item.outputBytes,
                                          ),
                                        ),
                                        if (item.reductionPercentage > 0)
                                          MetricBadge(
                                            label:
                                                '-${item.reductionPercentage.toStringAsFixed(1)}%',
                                            color: AppColors.successGreen
                                                .withValues(alpha: 0.14),
                                            textColor: isDark
                                                ? const Color(0xFF34D399)
                                                : Colors.green.shade800,
                                          ),
                                        MetricBadge(
                                          label:
                                              '${item.duration.inMilliseconds} ms',
                                        ),
                                        MetricBadge(
                                          label: _formatTimestamp(
                                            item.timestamp,
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (item.notes != null &&
                                        item.notes!.trim().isNotEmpty) ...[
                                      const SizedBox(height: 5),
                                      Text(
                                        item.notes!,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: theme.colorScheme.onSurface
                                              .withValues(alpha: 0.62),
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              if (!isCompact) ...[
                                const SizedBox(width: 8),
                                _buildItemActions(item, fileExists),
                              ],
                            ],
                          ),
                          if (isCompact) ...[
                            const SizedBox(height: 10),
                            const Divider(height: 1),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [_buildItemActions(item, fileExists)],
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildItemActions(HistoryEntry item, bool fileExists) {
    return Wrap(
      spacing: 2,
      children: [
        if (fileExists) ...[
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.folder_open_outlined, size: 18),
            tooltip: 'Open in Folder',
            onPressed: () => FileService.openContainingFolder(item.outputFile),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.share_outlined, size: 18),
            tooltip: 'Share File',
            onPressed: () => FileService.shareFile(item.outputFile),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.open_in_new_rounded, size: 18),
            tooltip: 'Open File',
            onPressed: () => FileService.openFile(item.outputFile),
          ),
        ],
        IconButton(
          visualDensity: VisualDensity.compact,
          icon: Icon(
            Icons.delete_outline_rounded,
            size: 18,
            color: AppColors.errorRed.withValues(alpha: 0.85),
          ),
          tooltip: 'Remove Log Entry',
          onPressed: () {
            HapticService.selection();
            ref.read(historyListProvider.notifier).deleteEntry(item.id);
          },
        ),
      ],
    );
  }

  Widget _buildStudioHeader({
    required int historyCount,
    required int successCount,
    required int totalSavedBytes,
    required bool isCompact,
  }) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(isCompact ? 18 : 22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0B1120), Color(0xFF131E33), Color(0xFF0F252E)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0B1120).withValues(alpha: 0.18),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildHeaderPill(
                icon: Icons.verified_user_outlined,
                label: 'LOCAL AUDIT LOG',
                accent: const Color(0xFF38BDF8),
              ),
              _buildHeaderPill(
                icon: Icons.layers_outlined,
                label: '$historyCount JOBS ($successCount OK)',
                accent: const Color(0xFF818CF8),
              ),
              if (totalSavedBytes > 0)
                _buildHeaderPill(
                  icon: Icons.trending_down_rounded,
                  label: 'SAVED ${FileUtils.formatBytes(totalSavedBytes)}',
                  accent: const Color(0xFF34D399),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: const Color(0xFF38BDF8).withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFF38BDF8).withValues(alpha: 0.32),
                  ),
                ),
                child: const Icon(
                  Icons.history_edu_rounded,
                  color: Color(0xFF38BDF8),
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Processing History',
                      style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'All local operations, scans, and generated documents are logged privately on-device.',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: Colors.white.withValues(alpha: 0.72),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (historyCount > 0) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _exportReport,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: 0.25),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.download_outlined, size: 16),
                  label: const Text('Export Report'),
                ),
                OutlinedButton.icon(
                  onPressed: _confirmClearAll,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFFCA5A5),
                    side: BorderSide(
                      color: const Color(0xFFF87171).withValues(alpha: 0.35),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.delete_sweep_outlined, size: 16),
                  label: const Text('Clear All'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHeaderPill({
    required IconData icon,
    required String label,
    required Color accent,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: accent.withValues(alpha: 0.30)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12.5, color: accent),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
                color: accent,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
