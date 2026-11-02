import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../settings/data/settings_controller.dart';

class LegalDisclaimerDialog extends ConsumerStatefulWidget {
  final bool isMandatory;

  const LegalDisclaimerDialog({
    super.key,
    this.isMandatory = false,
  });

  static Future<bool?> show(
    BuildContext context, {
    bool isMandatory = false,
  }) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: !isMandatory,
      builder: (context) => LegalDisclaimerDialog(isMandatory: isMandatory),
    );
  }

  @override
  ConsumerState<LegalDisclaimerDialog> createState() =>
      _LegalDisclaimerDialogState();
}

class _LegalDisclaimerDialogState extends ConsumerState<LegalDisclaimerDialog> {
  bool _agreed = false;

  void _onAccept() {
    ref.read(settingsProvider.notifier).setDisclaimerAccepted(true);
    Navigator.of(context).pop(true);
  }

  void _onDecline() {
    if (widget.isMandatory) {
      if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
        exit(0);
      } else {
        SystemNavigator.pop();
      }
    } else {
      Navigator.of(context).pop(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return PopScope(
      canPop: !widget.isMandatory,
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        backgroundColor: theme.colorScheme.surface,
        elevation: 16,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620, maxHeight: 680),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Obsidian Studio Header
              Container(
                padding: const EdgeInsets.fromLTRB(24, 22, 24, 18),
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
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(24),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [
                            AppColors.primaryBlue,
                            AppColors.accentCyan,
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.gavel_rounded,
                        color: Colors.white,
                        size: 23,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Legal Disclaimer & Privacy Notice',
                            style: TextStyle(
                              fontSize: 17.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${AppConstants.appName} Pro • Terms of Service',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Colors.white.withValues(alpha: 0.68),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!widget.isMandatory)
                      IconButton(
                        icon: const Icon(Icons.close_rounded,
                            color: Colors.white70),
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(context).pop(false),
                      ),
                  ],
                ),
              ),

              const Divider(height: 1),

              // Scrollable Policy Content
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 18, 24, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildPolicyItem(
                        context,
                        icon: Icons.shield_outlined,
                        iconColor: AppColors.primaryBlue,
                        title: '1. 100% Offline & Private Processing',
                        badge: 'Zero Cloud Uploads • Telemetry-Free',
                        description:
                            'All image conversions, PDF creations, dimensions resizing, file optimizations, and cryptographic password operations execute entirely in-memory and on your local device. The software never collects, stores, transmits, or uploads any files, images, documents, metadata, or telemetry to any external server or third-party service.',
                      ),
                      const SizedBox(height: 14),
                      _buildPolicyItem(
                        context,
                        icon: Icons.verified_user_outlined,
                        iconColor: AppColors.successGreen,
                        title: '2. User Ownership & Copyright Compliance',
                        badge: 'Full Ownership & Responsibility',
                        description:
                            'You retain 100% full ownership, copyright, and control over all files you import, convert, or export using this application. You represent, warrant, and agree that you possess all legal rights, permissions, and licenses for any materials, photos, or documents you process.',
                      ),
                      const SizedBox(height: 14),
                      _buildPolicyItem(
                        context,
                        icon: Icons.assignment_late_outlined,
                        iconColor: AppColors.warningOrange,
                        title: '3. Software Provided "AS IS" (No Warranty)',
                        badge: 'Open Source • Limitation of Liability',
                        description:
                            'This application is provided "AS IS", without warranty of any kind, express or implied, including but not limited to the warranties of merchantability, fitness for a particular purpose, and non-infringement. In no event shall the author(s) or copyright holders be liable for any claim, damages, loss of data, corrupted files, or other liability arising from or in connection with the software.',
                      ),
                      const SizedBox(height: 14),
                      _buildPolicyItem(
                        context,
                        icon: Icons.backup_outlined,
                        iconColor: AppColors.accentPurple,
                        title: '4. Backup Recommendation & Safe Usage',
                        badge: 'Always Retain Original Backups',
                        description:
                            'Users are advised to always keep backup copies of critical documents prior to batch operations, compression, or format transformations. Output files are saved locally to your selected destination directory.',
                      ),
                    ],
                  ),
                ),
              ),

              const Divider(height: 1),

              // Bottom Action Bar
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 14, 24, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.isMandatory) ...[
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => setState(() => _agreed = !_agreed),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Checkbox(
                                value: _agreed,
                                activeColor: AppColors.primaryBlue,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                onChanged: (val) =>
                                    setState(() => _agreed = val ?? false),
                              ),
                              Expanded(
                                child: Text(
                                  'I have read, understood, and agree to the Terms of Use & Offline Privacy Guarantee.',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: isDark
                                        ? AppColors.darkTextPrimary
                                        : AppColors.lightTextPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _onDecline,
                              style: OutlinedButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              child: const Text('Decline & Exit'),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            flex: 2,
                            child: FilledButton(
                              onPressed: _agreed ? _onAccept : null,
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.primaryBlue,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              child: const Text(
                                'Agree & Get Started',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ] else ...[
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: () => Navigator.of(context).pop(true),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primaryBlue,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text(
                            'Acknowledged & Understood',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPolicyItem(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String title,
    required String badge,
    required String description,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark
            ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3)
            : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: iconColor, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: iconColor.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        badge,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: iconColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            description,
            style: TextStyle(
              fontSize: 12,
              height: 1.45,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.75),
            ),
          ),
        ],
      ),
    );
  }
}
