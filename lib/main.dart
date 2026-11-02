import 'core/services/file_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/constants/app_constants.dart';
import 'core/localization/app_localizations.dart';
import 'core/theme/app_theme.dart';
import 'features/common/widgets/app_scaffold.dart';
import 'features/common/widgets/legal_disclaimer_dialog.dart';
import 'features/dashboard/presentation/dashboard_screen.dart';
import 'features/document_scanner/presentation/document_scanner_screen.dart';
import 'features/history/presentation/history_screen.dart';
import 'features/image_tools/presentation/image_tools_screen.dart';
import 'features/image_to_pdf/presentation/image_to_pdf_screen.dart';
import 'features/pdf_tools/presentation/pdf_tools_screen.dart';
import 'features/settings/data/settings_controller.dart';
import 'features/settings/presentation/settings_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  var initialSettings = await SettingsRepository.loadSettings();

  // Guarantee that defaultOutputDirectory is resolved and initialized immediately
  if (initialSettings.defaultOutputDirectory.trim().isEmpty) {
    try {
      final defaultDir = await FileService.getDefaultOutputDirectory();
      initialSettings = initialSettings.copyWith(
        defaultOutputDirectory: defaultDir,
      );
      await SettingsRepository.saveSettings(initialSettings);
    } catch (_) {}
  }

  // Startup maintenance: purge stale cache and temporary buffers from previous sessions
  await FileService.clearAllCache();

  runApp(
    ProviderScope(
      overrides: [
        settingsProvider.overrideWith(() => SettingsNotifier(initialSettings)),
      ],
      child: const DocumentDoctorApp(),
    ),
  );
}

typedef ImageToPdfApp = DocumentDoctorApp;

class DocumentDoctorApp extends ConsumerWidget {
  const DocumentDoctorApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);

    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.getLightTheme(
        accentColor: Color(settings.accentColorValue),
      ),
      darkTheme: AppTheme.getDarkTheme(
        accentColor: Color(settings.accentColorValue),
        isOled: settings.isOledBlack,
      ),
      themeMode: settings.themeMode,
      locale: settings.languageCode == 'system'
          ? null
          : Locale(settings.languageCode),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: const MainNavigationHost(),
    );
  }
}

class MainNavigationHost extends ConsumerStatefulWidget {
  const MainNavigationHost({super.key});

  @override
  ConsumerState<MainNavigationHost> createState() => _MainNavigationHostState();
}

class _MainNavigationHostState extends ConsumerState<MainNavigationHost>
    with WidgetsBindingObserver {
  int _selectedIndex = 0;
  int _imageToolsTabIndex = 0;
  List<String>? _queuedImportFiles;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkLegalDisclaimer();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      FileService.clearTemporaryPickerFiles().ignore();
      FileService.cleanTempProcessingDirectory().ignore();
    }
  }

  void _checkLegalDisclaimer() {
    final settings = ref.read(settingsProvider);
    if (!settings.hasAcceptedDisclaimer && mounted) {
      LegalDisclaimerDialog.show(context, isMandatory: true);
    }
  }

  void _navigateToTab(int index, {int subTab = 0}) {
    setState(() {
      _selectedIndex = index;
      if (index == 3) {
        _imageToolsTabIndex = subTab;
      }
    });
  }

  void _handleQuickImport(List<String> paths) {
    if (paths.isEmpty) return;
    setState(() {
      _queuedImportFiles = List<String>.from(paths);
      _selectedIndex = 2; // Jump to Image to PDF
    });
  }

  void _clearQueuedImport() {
    setState(() {
      _queuedImportFiles = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final children = [
      DashboardScreen(
        onNavigate: _navigateToTab,
        onQuickImport: _handleQuickImport,
      ),
      DocumentScannerScreen(
        onNavigate: _navigateToTab,
        onSendToPdf: _handleQuickImport,
      ),
      ImageToPdfScreen(
        initialFiles: _queuedImportFiles,
        onInitialFilesConsumed: _clearQueuedImport,
      ),
      ImageToolsScreen(
        initialTabIndex: _imageToolsTabIndex,
        onInitialTabConsumed: () {
          // Sub-tab consumed
        },
      ),
      PdfToolsScreen(
        onNavigate: _navigateToTab,
      ),
      const HistoryScreen(),
      const SettingsScreen(),
    ];

    final scaffold = AppScaffold(
      selectedIndex: _selectedIndex,
      onDestinationSelected: (idx) {
        setState(() {
          _selectedIndex = idx;
        });
      },
      children: children,
    );

    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent) {
          final isControlOrMeta = HardwareKeyboard.instance.isControlPressed ||
              HardwareKeyboard.instance.isMetaPressed;
          if (isControlOrMeta) {
            if (event.logicalKey == LogicalKeyboardKey.keyO) {
              FileService.pickImages().then((files) {
                if (files.isNotEmpty && mounted) {
                  _handleQuickImport(files);
                }
              });
              return KeyEventResult.handled;
            } else if (event.logicalKey == LogicalKeyboardKey.digit1) {
              _navigateToTab(0);
              return KeyEventResult.handled;
            } else if (event.logicalKey == LogicalKeyboardKey.digit2) {
              _navigateToTab(1);
              return KeyEventResult.handled;
            } else if (event.logicalKey == LogicalKeyboardKey.digit3) {
              _navigateToTab(2);
              return KeyEventResult.handled;
            } else if (event.logicalKey == LogicalKeyboardKey.digit4) {
              _navigateToTab(3);
              return KeyEventResult.handled;
            } else if (event.logicalKey == LogicalKeyboardKey.digit5) {
              _navigateToTab(4);
              return KeyEventResult.handled;
            } else if (event.logicalKey == LogicalKeyboardKey.digit6) {
              _navigateToTab(5);
              return KeyEventResult.handled;
            } else if (event.logicalKey == LogicalKeyboardKey.digit7) {
              _navigateToTab(6);
              return KeyEventResult.handled;
            }
          }
        }
        return KeyEventResult.ignored;
      },
      child: scaffold,
    );
  }
}
