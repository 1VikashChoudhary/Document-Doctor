import 'package:flutter/material.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import 'about_app_dialog.dart';

class NavSection {
  final String title;
  final IconData icon;
  final IconData activeIcon;
  final String routeName;

  const NavSection({
    required this.title,
    required this.icon,
    required this.activeIcon,
    required this.routeName,
  });
}

class AppScaffold extends StatefulWidget {
  final int selectedIndex;
  final Function(int index) onDestinationSelected;
  final List<Widget> children;
  final Widget? floatingActionButton;
  final PreferredSizeWidget? appBar;

  const AppScaffold({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.children,
    this.floatingActionButton,
    this.appBar,
  });

  static const List<NavSection> sections = [
    NavSection(
      title: 'Home',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
      routeName: '/home',
    ),
    NavSection(
      title: 'Doc Scanner',
      icon: Icons.document_scanner_outlined,
      activeIcon: Icons.document_scanner_rounded,
      routeName: '/scanner',
    ),
    NavSection(
      title: 'Image to PDF',
      icon: Icons.picture_as_pdf_outlined,
      activeIcon: Icons.picture_as_pdf_rounded,
      routeName: '/image-to-pdf',
    ),
    NavSection(
      title: 'Image Tools',
      icon: Icons.photo_library_outlined,
      activeIcon: Icons.photo_library_rounded,
      routeName: '/image-tools',
    ),
    NavSection(
      title: 'PDF Tools',
      icon: Icons.tune_outlined,
      activeIcon: Icons.tune_rounded,
      routeName: '/pdf-tools',
    ),
    NavSection(
      title: 'History',
      icon: Icons.history_outlined,
      activeIcon: Icons.history_rounded,
      routeName: '/history',
    ),
    NavSection(
      title: 'Settings',
      icon: Icons.settings_outlined,
      activeIcon: Icons.settings_rounded,
      routeName: '/settings',
    ),
  ];

  @override
  State<AppScaffold> createState() => _AppScaffoldState();
}

class _AppScaffoldState extends State<AppScaffold> {
  bool _isSidebarCollapsed = false;

  String _getSectionTitle(
    BuildContext context,
    int index, {
    bool isShort = false,
  }) {
    final l10n = AppLocalizations.of(context);
    switch (index) {
      case 0:
        return l10n.home;
      case 1:
        return isShort ? l10n.scanner : l10n.documentScanner;
      case 2:
        return isShort ? l10n.toPdf : l10n.imageToPdf;
      case 3:
        return l10n.imageTools;
      case 4:
        return l10n.pdfTools;
      case 5:
        return l10n.history;
      case 6:
        return l10n.settings;
      default:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final size = MediaQuery.of(context).size;
    final isDesktop = size.width >= 900;
    final primary = theme.colorScheme.primary;

    if (!isDesktop) {
      // Mobile / Compact Commercial Layout
      return Scaffold(
        appBar: widget.appBar ??
            AppBar(
              titleSpacing: 0,
              leadingWidth: 54,
              leading: Padding(
                padding: const EdgeInsets.only(left: 14, right: 6, top: 10, bottom: 10),
                child: Container(
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.94)
                        : primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: primary.withValues(alpha: 0.22),
                    ),
                  ),
                  padding: const EdgeInsets.all(2.5),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(7),
                    child: Image.asset(
                      'asset/icon.png',
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => Icon(
                        Icons.document_scanner_rounded,
                        size: 18,
                        color: primary,
                      ),
                    ),
                  ),
                ),
              ),
              title: Row(
                children: [
                  Flexible(
                    child: Text(
                      _getSectionTitle(context, widget.selectedIndex),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 17.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.35,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                  if (widget.selectedIndex == 1) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: const Color(0xFF10B981).withValues(alpha: 0.30),
                        ),
                      ),
                      child: const Text(
                        'AI PRO',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                          color: Color(0xFF10B981),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                IconButton(
                  icon: const Icon(Icons.info_outline_rounded, size: 20),
                  tooltip: l10n.aboutApp,
                  onPressed: () => AboutAppDialog.show(context),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: IconButton(
                    icon: Icon(
                      widget.selectedIndex == 6
                          ? Icons.settings_rounded
                          : Icons.settings_outlined,
                      size: 20,
                      color: widget.selectedIndex == 6 ? primary : null,
                    ),
                    tooltip: l10n.settings,
                    onPressed: () => widget.onDestinationSelected(6),
                  ),
                ),
              ],
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(1),
                child: Container(
                  height: 1,
                  color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                ),
              ),
            ),
        body: IndexedStack(
          index: widget.selectedIndex,
          children: widget.children,
        ),
        bottomNavigationBar: _CommercialBottomNavBar(
          selectedIndex: widget.selectedIndex,
          isDark: isDark,
          primaryColor: primary,
          onSelect: (idx) {
            HapticService.selection();
            widget.onDestinationSelected(idx);
          },
          items: [
            for (int i = 0; i < 6; i++)
              _BottomNavItemData(
                icon: AppScaffold.sections[i].icon,
                activeIcon: AppScaffold.sections[i].activeIcon,
                label: _getSectionTitle(context, i, isShort: true),
              ),
          ],
        ),
        floatingActionButton: widget.floatingActionButton,
      );
    }

    // Desktop / Tablet Wide Layout
    final sidebarWidth = _isSidebarCollapsed ? 76.0 : 244.0;

    return Scaffold(
      body: Row(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: sidebarWidth,
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSurface : Colors.white,
              border: Border(
                right: BorderSide(
                  color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                  width: 1,
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Brand Header
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: _isSidebarCollapsed ? 14 : 20,
                    vertical: 20,
                  ),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          width: 36,
                          height: 36,
                          padding: const EdgeInsets.all(2.5),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.94)
                                : primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: primary.withValues(alpha: 0.22),
                            ),
                          ),
                          child: Image.asset(
                            'asset/icon.png',
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) => Icon(
                              Icons.document_scanner_rounded,
                              color: primary,
                              size: 20,
                            ),
                          ),
                        ),
                      ),
                      if (!_isSidebarCollapsed) ...[
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.appName,
                                style: const TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                l10n.proSuite,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const Divider(height: 1),

                // Nav Items
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 10,
                    ),
                    itemCount: AppScaffold.sections.length,
                    separatorBuilder: (_, idx) {
                      if (idx == 4) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Divider(height: 1),
                        );
                      }
                      return const SizedBox(height: 4);
                    },
                    itemBuilder: (context, index) {
                      final item = AppScaffold.sections[index];
                      final isSelected = widget.selectedIndex == index;

                      return InkWell(
                        onTap: () => widget.onDestinationSelected(index),
                        borderRadius: BorderRadius.circular(11),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? primary.withValues(alpha: isDark ? 0.18 : 0.10)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(
                              color: isSelected
                                  ? primary.withValues(alpha: 0.35)
                                  : Colors.transparent,
                              width: 1,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: _isSidebarCollapsed
                                ? MainAxisAlignment.center
                                : MainAxisAlignment.start,
                            children: [
                              Icon(
                                isSelected ? item.activeIcon : item.icon,
                                size: 20,
                                color: isSelected
                                    ? primary
                                    : theme.colorScheme.onSurface
                                        .withValues(alpha: 0.68),
                              ),
                              if (!_isSidebarCollapsed) ...[
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    _getSectionTitle(context, index),
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: isSelected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: isSelected
                                          ? primary
                                          : theme.colorScheme.onSurface,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (index == 1) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5.5,
                                      vertical: 1.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF10B981)
                                          .withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    child: const Text(
                                      'AI',
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF10B981),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),

                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    mainAxisAlignment: _isSidebarCollapsed
                        ? MainAxisAlignment.center
                        : MainAxisAlignment.spaceBetween,
                    children: [
                      if (!_isSidebarCollapsed)
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: () => AboutAppDialog.show(context),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 4,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.info_outline_rounded,
                                    size: 13,
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.5),
                                  ),
                                  const SizedBox(width: 5),
                                  Expanded(
                                    child: Text(
                                      'v${AppConstants.appVersion} • ${l10n.about}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                        color: theme.colorScheme.onSurface
                                            .withValues(alpha: 0.55),
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      IconButton(
                        icon: Icon(
                          _isSidebarCollapsed
                              ? Icons.chevron_right_rounded
                              : Icons.chevron_left_rounded,
                          size: 18,
                        ),
                        onPressed: () {
                          setState(() {
                            _isSidebarCollapsed = !_isSidebarCollapsed;
                          });
                        },
                        tooltip: _isSidebarCollapsed ? 'Expand' : 'Collapse',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Main Screen Content Area
          Expanded(
            child: IndexedStack(
              index: widget.selectedIndex,
              children: widget.children,
            ),
          ),
        ],
      ),
      floatingActionButton: widget.floatingActionButton,
    );
  }
}

class _BottomNavItemData {
  final IconData icon;
  final IconData activeIcon;
  final String label;

  const _BottomNavItemData({
    required this.icon,
    required this.activeIcon,
    required this.label,
  });
}

/// Strictly baseline-aligned, single-line commercial bottom navigation bar.
/// Eliminates multi-line label wrapping and vertical icon misalignment on 6-tab mobile views.
class _CommercialBottomNavBar extends StatelessWidget {
  final int selectedIndex;
  final bool isDark;
  final Color primaryColor;
  final ValueChanged<int> onSelect;
  final List<_BottomNavItemData> items;

  const _CommercialBottomNavBar({
    required this.selectedIndex,
    required this.isDark,
    required this.primaryColor,
    required this.onSelect,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    final surfaceColor = isDark ? AppColors.darkSurface : Colors.white;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final inactiveColor =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

    return Container(
      decoration: BoxDecoration(
        color: surfaceColor,
        border: Border(top: BorderSide(color: borderColor, width: 1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: List.generate(items.length, (idx) {
                final item = items[idx];
                final isSelected = selectedIndex == idx;

                return Expanded(
                  child: InkWell(
                    onTap: () => onSelect(idx),
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 2,
                        vertical: 6,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          // Fixed 28px height pill container guarantees identical horizontal icon baseline
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            curve: Curves.easeOutCubic,
                            height: 28,
                            width: isSelected ? 46 : 32,
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? primaryColor.withValues(
                                      alpha: isDark ? 0.22 : 0.12,
                                    )
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              isSelected ? item.activeIcon : item.icon,
                              size: 20,
                              color: isSelected ? primaryColor : inactiveColor,
                            ),
                          ),
                          const SizedBox(height: 4),
                          // Fixed 14px single-line label box prevents wrapping on compact 360px screens
                          SizedBox(
                            height: 14,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                item.label,
                                maxLines: 1,
                                softWrap: false,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: isSelected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  letterSpacing: -0.15,
                                  color: isSelected
                                      ? primaryColor
                                      : inactiveColor,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}
