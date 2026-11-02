import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/services/file_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/file_utils.dart';
import '../../common/widgets/about_app_dialog.dart';
import '../../common/widgets/app_card.dart';
import '../../common/widgets/legal_disclaimer_dialog.dart';
import '../../common/widgets/metric_badge.dart';
import '../../passport_photo/domain/models/passport_preset.dart';
import '../data/settings_controller.dart';

final cacheSizeProvider = FutureProvider.autoDispose<int>((ref) async {
  return await FileService.getCacheSizeBytes();
});

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final settings = ref.watch(settingsProvider);
    final cacheSizeAsync = ref.watch(cacheSizeProvider);
    final isCompact = MediaQuery.of(context).size.width < 600;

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
              title: l10n.settingsTitle,
              subtitle: l10n.settingsSubtitle,
              isCompact: isCompact,
            ),
            const SizedBox(height: 18),

            // Appearance Theme Section
            AppCard(
              borderRadius: 16,
              padding: EdgeInsets.all(isCompact ? 15 : 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSectionHeader(
                    context: context,
                    icon: Icons.palette_outlined,
                    accent: theme.colorScheme.primary,
                    title: l10n.appearance,
                    subtitle: l10n.appearanceSubtitle,
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: SegmentedButton<ThemeMode>(
                        segments: [
                          ButtonSegment(
                            value: ThemeMode.system,
                            label: Text(l10n.system),
                            icon: const Icon(Icons.brightness_auto, size: 16),
                          ),
                          ButtonSegment(
                            value: ThemeMode.light,
                            label: Text(l10n.light),
                            icon: const Icon(Icons.light_mode, size: 16),
                          ),
                          ButtonSegment(
                            value: ThemeMode.dark,
                            label: Text(l10n.dark),
                            icon: const Icon(Icons.dark_mode, size: 16),
                          ),
                        ],
                        selected: {settings.themeMode},
                        onSelectionChanged: (set) {
                          HapticService.selection();
                          ref
                              .read(settingsProvider.notifier)
                              .setThemeMode(set.first);
                        },
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),
                  const Divider(height: 1),
                  const SizedBox(height: 12),

                  // OLED Pure Black Switch
                  Material(
                    type: MaterialType.transparency,
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text(
                        'True OLED Pure Black (#000000)',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        'Disables background pixels for infinite contrast and AMOLED battery savings',
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.62,
                          ),
                        ),
                      ),
                      value: settings.isOledBlack,
                      onChanged: (val) {
                        ref
                            .read(settingsProvider.notifier)
                            .toggleOledBlack(val);
                        HapticService.selection();
                      },
                    ),
                  ),

                  const SizedBox(height: 14),
                  const Text(
                    'Theme Accent Palette',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Customize the primary brand color across tools, buttons, and highlights',
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.62,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children:
                        [
                          (0xFF2563EB, 'Royal Indigo', const Color(0xFF2563EB)),
                          (
                            0xFF10B981,
                            'Emerald Green',
                            const Color(0xFF10B981),
                          ),
                          (0xFF06B6D4, 'Cyan Sky', const Color(0xFF06B6D4)),
                          (0xFF8B5CF6, 'Royal Violet', const Color(0xFF8B5CF6)),
                          (0xFFF59E0B, 'Sunset Amber', const Color(0xFFF59E0B)),
                        ].map((palette) {
                          final isSelected =
                              settings.accentColorValue == palette.$1;
                          return InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () {
                              ref
                                  .read(settingsProvider.notifier)
                                  .setAccentColor(palette.$1);
                              HapticService.selection();
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: palette.$3.withValues(
                                  alpha: isSelected ? 0.16 : 0.06,
                                ),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: isSelected
                                      ? palette.$3
                                      : palette.$3.withValues(alpha: 0.25),
                                  width: isSelected ? 1.8 : 1.0,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 14,
                                    height: 14,
                                    decoration: BoxDecoration(
                                      color: palette.$3,
                                      shape: BoxShape.circle,
                                    ),
                                    child: isSelected
                                        ? const Icon(
                                            Icons.check,
                                            size: 10,
                                            color: Colors.white,
                                          )
                                        : null,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    palette.$2,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: isSelected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: theme.colorScheme.onSurface,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Language Selection Section
            AppCard(
              borderRadius: 16,
              padding: EdgeInsets.all(isCompact ? 15 : 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSectionHeader(
                    context: context,
                    icon: Icons.translate_rounded,
                    accent: const Color(0xFF06B6D4),
                    title: l10n.language,
                    subtitle: l10n.languageSubtitle,
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    key: ValueKey(settings.languageCode),
                    isExpanded: true,
                    initialValue: settings.languageCode,
                    decoration: InputDecoration(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                      prefixIcon: const Icon(Icons.language_outlined, size: 20),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'system',
                        child: Text('System Default (Auto)'),
                      ),
                      DropdownMenuItem(
                        value: 'en',
                        child: Text('English (US / UK)'),
                      ),
                      DropdownMenuItem(
                        value: 'es',
                        child: Text('Español (Spanish)'),
                      ),
                      DropdownMenuItem(
                        value: 'fr',
                        child: Text('Français (French)'),
                      ),
                      DropdownMenuItem(
                        value: 'de',
                        child: Text('Deutsch (German)'),
                      ),
                      DropdownMenuItem(
                        value: 'hi',
                        child: Text('हिन्दी (Hindi)'),
                      ),
                      DropdownMenuItem(
                        value: 'ja',
                        child: Text('日本語 (Japanese)'),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        HapticService.selection();
                        ref
                            .read(settingsProvider.notifier)
                            .setLanguageCode(val);
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Storage & File System Section
            AppCard(
              borderRadius: 16,
              padding: EdgeInsets.all(isCompact ? 15 : 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSectionHeader(
                    context: context,
                    icon: Icons.folder_special_outlined,
                    accent: AppColors.primaryBlue,
                    title: l10n.defaultFolder,
                    subtitle: l10n.defaultFolderSubtitle,
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.42),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant.withValues(
                          alpha: 0.4,
                        ),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.primaryBlue.withValues(
                              alpha: 0.12,
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.folder_open_rounded,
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
                                FileService.getFriendlyDirectoryLabel(
                                  settings.defaultOutputDirectory,
                                ),
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                settings.defaultOutputDirectory.isNotEmpty
                                    ? settings.defaultOutputDirectory
                                    : 'Default System Storage Location',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: theme.colorScheme.onSurface.withValues(
                                    alpha: 0.62,
                                  ),
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.restore_rounded, size: 20),
                          tooltip: l10n.resetDefault,
                          onPressed: () async {
                            await ref
                                .read(settingsProvider.notifier)
                                .resetOutputDirectory();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(l10n.folderResetToast),
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            }
                          },
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.edit_outlined, size: 20),
                          tooltip: l10n.changeFolder,
                          onPressed: () async {
                            final chosen =
                                await FileService.pickOutputDirectory();
                            if (chosen != null && chosen.isNotEmpty) {
                              ref
                                  .read(settingsProvider.notifier)
                                  .setOutputDirectory(chosen);
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Material(
                    color: Colors.transparent,
                    child: SwitchListTile(
                      title: Text(
                        l10n.autoOpenFile,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      value: settings.autoOpenAfterProcessing,
                      onChanged: (v) {
                        HapticService.selection();
                        ref.read(settingsProvider.notifier).setAutoOpen(v);
                      },
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  const Divider(height: 1),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          'Default Export Compression Quality',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      MetricBadge(
                        label: '${settings.defaultCompressionQuality}%',
                        color: AppColors.primaryBlue.withValues(alpha: 0.14),
                        textColor: AppColors.primaryBlue,
                      ),
                    ],
                  ),
                  Slider(
                    value: settings.defaultCompressionQuality
                        .clamp(10, 100)
                        .toDouble(),
                    min: 10,
                    max: 100,
                    divisions: 18,
                    label: '${settings.defaultCompressionQuality}%',
                    onChanged: (val) => ref
                        .read(settingsProvider.notifier)
                        .setDefaultQuality(val.round()),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Passport Studio Defaults Section
            AppCard(
              borderRadius: 16,
              padding: EdgeInsets.all(isCompact ? 15 : 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSectionHeader(
                    context: context,
                    icon: Icons.badge_outlined,
                    accent: const Color(0xFFF59E0B),
                    title: l10n.defaultPassportPaperSize,
                    subtitle: l10n.defaultPassportPaperSizeSubtitle,
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    key: ValueKey(settings.defaultPassportPaperSize),
                    initialValue: settings.defaultPassportPaperSize,
                    isExpanded: true,
                    decoration: InputDecoration(
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    items: PaperSizePreset.defaultPaperSizes.map((paper) {
                      return DropdownMenuItem<String>(
                        value: paper.id,
                        child: Text(
                          paper.name,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        HapticService.selection();
                        ref
                            .read(settingsProvider.notifier)
                            .setDefaultPassportPaperSize(val);
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Cache & Maintenance
            AppCard(
              borderRadius: 16,
              padding: EdgeInsets.all(isCompact ? 15 : 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSectionHeader(
                    context: context,
                    icon: Icons.shield_outlined,
                    accent: const Color(0xFF10B981),
                    title: l10n.maintenancePrivacy,
                    subtitle: l10n.maintenanceSubtitle,
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.42),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant.withValues(
                          alpha: 0.4,
                        ),
                      ),
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final isNarrow = constraints.maxWidth < 340;
                        final cacheInfo = Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(
                                  0xFF10B981,
                                ).withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.storage_outlined,
                                size: 20,
                                color: Color(0xFF10B981),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l10n.temporaryStorage,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  cacheSizeAsync.when(
                                    data: (bytes) => Text(
                                      bytes == 0
                                          ? '0 B • Clean (No temporary cache)'
                                          : '${FileUtils.formatBytes(bytes)} used for processing cache',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: theme.colorScheme.onSurface
                                            .withValues(alpha: 0.62),
                                      ),
                                    ),
                                    loading: () => const Text(
                                      'Calculating cache size...',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey,
                                      ),
                                    ),
                                    error: (err, stack) => const Text(
                                      '0 B • Clean',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );

                        final clearButton = OutlinedButton.icon(
                          onPressed: () async {
                            final freed = await FileService.clearAllCache();
                            ref.invalidate(cacheSizeProvider);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    freed > 0
                                        ? 'Cleared ${FileUtils.formatBytes(freed)} of temporary cache.'
                                        : 'Temporary cache is already completely clean.',
                                  ),
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            }
                          },
                          icon: const Icon(
                            Icons.cleaning_services_outlined,
                            size: 16,
                          ),
                          label: Text(l10n.clearCache),
                        );

                        if (isNarrow) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              cacheInfo,
                              const SizedBox(height: 12),
                              clearButton,
                            ],
                          );
                        }

                        return Row(
                          children: [
                            Expanded(child: cacheInfo),
                            const SizedBox(width: 12),
                            clearButton,
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // About & Legal Section
            AppCard(
              borderRadius: 16,
              padding: EdgeInsets.all(isCompact ? 15 : 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSectionHeader(
                    context: context,
                    icon: Icons.verified_outlined,
                    accent: const Color(0xFF8B5CF6),
                    title: l10n.aboutApp,
                    subtitle: l10n.aboutSubtitle,
                  ),
                  const SizedBox(height: 12),
                  Material(
                    color: Colors.transparent,
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.primaryBlue.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: const Icon(
                          Icons.info_outline_rounded,
                          color: AppColors.primaryBlue,
                          size: 20,
                        ),
                      ),
                      title: Text(
                        '${AppConstants.appName} v${AppConstants.appVersion}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                      subtitle: Text(
                        l10n.aboutSubtitle,
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                      ),
                      onTap: () => AboutAppDialog.show(context),
                    ),
                  ),
                  const Divider(height: 1),
                  Material(
                    color: Colors.transparent,
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: const Icon(
                          Icons.gavel_rounded,
                          color: Colors.amber,
                          size: 20,
                        ),
                      ),
                      title: Text(
                        l10n.legalDisclaimer,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                      subtitle: Text(
                        l10n.legalSubtitle,
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                      ),
                      onTap: () => LegalDisclaimerDialog.show(
                        context,
                        isMandatory: false,
                      ),
                    ),
                  ),
                  const Divider(height: 1),
                  Material(
                    color: Colors.transparent,
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.purple.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: const Icon(
                          Icons.code_rounded,
                          color: Colors.purple,
                          size: 20,
                        ),
                      ),
                      title: const Text(
                        'GitHub Repository',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                      subtitle: const Text(
                        '1VikashChoudhary/Document-Doctor • Open Source',
                        style: TextStyle(fontSize: 12),
                      ),
                      trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                      onTap: () => AboutAppDialog.launchGithubUrl(context),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader({
    required BuildContext context,
    required IconData icon,
    required Color accent,
    required String title,
    required String subtitle,
  }) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: accent.withValues(alpha: 0.25)),
          ),
          child: Icon(icon, color: accent, size: 19),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15.5,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12.5,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.62),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStudioHeader({
    required String title,
    required String subtitle,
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
                icon: Icons.lock_outline_rounded,
                label: '100% OFFLINE • PRIVACY FIRST',
                accent: const Color(0xFF34D399),
              ),
              _buildHeaderPill(
                icon: Icons.tune_rounded,
                label: 'STUDIO WORKSPACE',
                accent: const Color(0xFF38BDF8),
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
                  color: const Color(0xFF818CF8).withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFF818CF8).withValues(alpha: 0.32),
                  ),
                ),
                child: const Icon(
                  Icons.settings_suggest_rounded,
                  color: Color(0xFF818CF8),
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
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
