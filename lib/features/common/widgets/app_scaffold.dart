import 'about_app_dialog.dart';
import 'package:flutter/material.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/app_colors.dart';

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
      activeIcon: Icons.home,
      routeName: '/home',
    ),
    NavSection(
      title: 'Doc Scanner',
      icon: Icons.document_scanner_outlined,
      activeIcon: Icons.document_scanner,
      routeName: '/scanner',
    ),
    NavSection(
      title: 'Image to PDF',
      icon: Icons.picture_as_pdf_outlined,
      activeIcon: Icons.picture_as_pdf,
      routeName: '/image-to-pdf',
    ),
    NavSection(
      title: 'Image Tools',
      icon: Icons.photo_library_outlined,
      activeIcon: Icons.photo_library,
      routeName: '/image-tools',
    ),
    NavSection(
      title: 'PDF Tools',
      icon: Icons.build_circle_outlined,
      activeIcon: Icons.build_circle,
      routeName: '/pdf-tools',
    ),
    NavSection(
      title: 'History',
      icon: Icons.history_outlined,
      activeIcon: Icons.history,
      routeName: '/history',
    ),
    NavSection(
      title: 'Settings',
      icon: Icons.settings_outlined,
      activeIcon: Icons.settings,
      routeName: '/settings',
    ),
  ];

  @override
  State<AppScaffold> createState() => _AppScaffoldState();
}

class _AppScaffoldState extends State<AppScaffold> {
  bool _isSidebarCollapsed = false;

  String _getSectionTitle(BuildContext context, int index, {bool isShort = false}) {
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

    if (!isDesktop) {
      // Mobile / Compact Layout
      return Scaffold(
        appBar:
            widget.appBar ??
            AppBar(
              leading: Padding(
                padding: const EdgeInsets.all(8.0),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.asset(
                    'asset/icon.png',
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.picture_as_pdf,
                      color: AppColors.primaryBlue,
                    ),
                  ),
                ),
              ),
              title: Text(_getSectionTitle(context, widget.selectedIndex)),
              actions: [
                IconButton(
                  icon: const Icon(Icons.info_outline),
                  tooltip: l10n.aboutApp,
                  onPressed: () => AboutAppDialog.show(context),
                ),
                IconButton(
                  icon: const Icon(Icons.settings_outlined),
                  tooltip: l10n.settings,
                  onPressed: () => widget.onDestinationSelected(6),
                ),
              ],
            ),
        body: IndexedStack(
          index: widget.selectedIndex,
          children: widget.children,
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: widget.selectedIndex > 5 ? 0 : widget.selectedIndex,
          onDestinationSelected: (idx) {
            widget.onDestinationSelected(idx);
          },
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.home_outlined),
              selectedIcon: const Icon(Icons.home),
              label: _getSectionTitle(context, 0, isShort: true),
            ),
            NavigationDestination(
              icon: const Icon(Icons.document_scanner_outlined),
              selectedIcon: const Icon(Icons.document_scanner),
              label: _getSectionTitle(context, 1, isShort: true),
            ),
            NavigationDestination(
              icon: const Icon(Icons.picture_as_pdf_outlined),
              selectedIcon: const Icon(Icons.picture_as_pdf),
              label: _getSectionTitle(context, 2, isShort: true),
            ),
            NavigationDestination(
              icon: const Icon(Icons.photo_library_outlined),
              selectedIcon: const Icon(Icons.photo_library),
              label: _getSectionTitle(context, 3, isShort: true),
            ),
            NavigationDestination(
              icon: const Icon(Icons.build_circle_outlined),
              selectedIcon: const Icon(Icons.build_circle),
              label: _getSectionTitle(context, 4, isShort: true),
            ),
            NavigationDestination(
              icon: const Icon(Icons.history_outlined),
              selectedIcon: const Icon(Icons.history),
              label: _getSectionTitle(context, 5, isShort: true),
            ),
          ],
        ),
        floatingActionButton: widget.floatingActionButton,
      );
    }

    // Desktop / Tablet Wide Layout
    final sidebarWidth = _isSidebarCollapsed ? 76.0 : 240.0;

    return Scaffold(
      body: Row(
        children: [
          // Elegant Desktop Sidebar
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
                // App Brand Header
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
                          color: AppColors.primaryBlue.withOpacity(0.1),
                          child: Image.asset(
                            'asset/icon.png',
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    AppColors.primaryBlue,
                                    AppColors.accentCyan,
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.picture_as_pdf_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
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
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                l10n.proSuite,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.primaryBlue,
                                  fontWeight: FontWeight.w600,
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
                      if (idx == 3) {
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
                        borderRadius: BorderRadius.circular(10),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          padding: EdgeInsets.symmetric(
                            horizontal: _isSidebarCollapsed ? 14 : 14,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? (isDark
                                      ? AppColors.primaryBlue.withOpacity(0.2)
                                      : AppColors.primaryBlue.withOpacity(0.1))
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isSelected
                                  ? AppColors.primaryBlue.withOpacity(0.4)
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
                                    ? AppColors.primaryBlue
                                    : theme.colorScheme.onSurface.withOpacity(
                                        0.7,
                                      ),
                              ),
                              if (!_isSidebarCollapsed) ...[
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    _getSectionTitle(context, index),
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: isSelected
                                          ? FontWeight.w600
                                          : FontWeight.normal,
                                      color: isSelected
                                          ? AppColors.primaryBlue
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
                                      horizontal: 5,
                                      vertical: 1.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF10B981).withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'HD',
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.bold,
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
                // Sidebar Collapse Toggle & Footer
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
                                    Icons.info_outline,
                                    size: 13,
                                    color: theme.colorScheme.onSurface
                                        .withOpacity(0.5),
                                  ),
                                  const SizedBox(width: 5),
                                  Expanded(
                                    child: Text(
                                      'v${AppConstants.appVersion} • ${l10n.about}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                        color: theme.colorScheme.onSurface
                                            .withOpacity(0.55),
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
                              ? Icons.chevron_right
                              : Icons.chevron_left,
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
