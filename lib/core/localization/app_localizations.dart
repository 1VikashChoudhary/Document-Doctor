import 'package:flutter/material.dart';

class AppLocalizations {
  final Locale locale;

  AppLocalizations(this.locale);

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        AppLocalizations(const Locale('en'));
  }

  static const List<Locale> supportedLocales = [
    Locale('en'), // English
    Locale('es'), // Spanish
    Locale('fr'), // French
    Locale('de'), // German
    Locale('hi'), // Hindi
    Locale('ja'), // Japanese
  ];

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static final Map<String, Map<String, String>> _localizedValues = {
    'en': {
      'appName': 'Image to PDF Pro',
      'home': 'Home',
      'toPdf': 'Image to PDF',
      'convert': 'Image Converter',
      'resize': 'Image Resizer',
      'compress': 'Image Compressor',
      'pdfTools': 'PDF Tools',
      'history': 'History',
      'settings': 'Settings',
      'addImages': 'Add Images',
      'camera': 'Camera',
      'browseFiles': 'Browse Files',
      'browseFolder': 'Browse Folder',
      'clearAll': 'Clear All',
      'generatePdf': 'Generate PDF',
      'livePreview': 'Live Preview',
      'close': 'Close',
      'share': 'Share',
      'openPdf': 'Open PDF',
      'startNew': 'Start New',
      'language': 'Language',
      'appearance': 'Appearance',
      'system': 'System',
      'light': 'Light',
      'dark': 'Dark',
      'defaultFolder': 'Default Destination Directory',
      'clearCache': 'Clear Cache',
      'temporaryStorage': 'Temporary Storage & Cache',
      'legalDisclaimer': 'Legal Disclaimer & Terms',
      'aboutApp': 'About Image to PDF Pro',
    },
    'es': {
      'appName': 'Imagen a PDF Pro',
      'home': 'Inicio',
      'toPdf': 'Imagen a PDF',
      'convert': 'Convertir',
      'resize': 'Redimensionar',
      'compress': 'Comprimir',
      'pdfTools': 'Herramientas PDF',
      'history': 'Historial',
      'settings': 'Ajustes',
      'addImages': 'Añadir imágenes',
      'camera': 'Cámara',
      'browseFiles': 'Examinar archivos',
      'browseFolder': 'Examinar carpeta',
      'clearAll': 'Borrar todo',
      'generatePdf': 'Generar PDF',
      'livePreview': 'Vista previa',
      'close': 'Cerrar',
      'share': 'Compartir',
      'openPdf': 'Abrir PDF',
      'startNew': 'Empezar nuevo',
      'language': 'Idioma',
      'appearance': 'Apariencia',
      'system': 'Sistema',
      'light': 'Claro',
      'dark': 'Oscuro',
      'defaultFolder': 'Carpeta de destino predeterminada',
      'clearCache': 'Limpiar caché',
      'temporaryStorage': 'Almacenamiento temporal y caché',
      'legalDisclaimer': 'Aviso legal y términos',
      'aboutApp': 'Acerca de Imagen a PDF Pro',
    },
    'fr': {
      'appName': 'Image en PDF Pro',
      'home': 'Accueil',
      'toPdf': 'Image en PDF',
      'convert': 'Convertir',
      'resize': 'Redimensionner',
      'compress': 'Compresser',
      'pdfTools': 'Outils PDF',
      'history': 'Historique',
      'settings': 'Paramètres',
      'addImages': 'Ajouter des images',
      'camera': 'Caméra',
      'browseFiles': 'Parcourir les fichiers',
      'browseFolder': 'Parcourir le dossier',
      'clearAll': 'Tout effacer',
      'generatePdf': 'Générer le PDF',
      'livePreview': 'Aperçu',
      'close': 'Fermer',
      'share': 'Partager',
      'openPdf': 'Ouvrir le PDF',
      'startNew': 'Recommencer',
      'language': 'Langue',
      'appearance': 'Apparence',
      'system': 'Système',
      'light': 'Clair',
      'dark': 'Sombre',
      'defaultFolder': 'Dossier de destination par défaut',
      'clearCache': 'Vider le cache',
      'temporaryStorage': 'Stockage temporaire et cache',
      'legalDisclaimer': 'Mentions légales et conditions',
      'aboutApp': 'À propos de Image en PDF Pro',
    },
    'de': {
      'appName': 'Bild zu PDF Pro',
      'home': 'Startseite',
      'toPdf': 'Bild zu PDF',
      'convert': 'Konverter',
      'resize': 'Skalieren',
      'compress': 'Komprimieren',
      'pdfTools': 'PDF-Tools',
      'history': 'Verlauf',
      'settings': 'Einstellungen',
      'addImages': 'Bilder hinzufügen',
      'camera': 'Kamera',
      'browseFiles': 'Dateien durchsuchen',
      'browseFolder': 'Ordner durchsuchen',
      'clearAll': 'Alles löschen',
      'generatePdf': 'PDF erstellen',
      'livePreview': 'Live-Vorschau',
      'close': 'Schließen',
      'share': 'Teilen',
      'openPdf': 'PDF öffnen',
      'startNew': 'Neu starten',
      'language': 'Sprache',
      'appearance': 'Erscheinungsbild',
      'system': 'System',
      'light': 'Hell',
      'dark': 'Dunkel',
      'defaultFolder': 'Standard-Zielordner',
      'clearCache': 'Cache leeren',
      'temporaryStorage': 'Zwischenspeicher & Cache',
      'legalDisclaimer': 'Rechtliche Hinweise & AGB',
      'aboutApp': 'Über Bild zu PDF Pro',
    },
    'hi': {
      'appName': 'इमेज से पीडीएफ प्रो',
      'home': 'होम',
      'toPdf': 'इमेज से पीडीएफ',
      'convert': 'कनवर्टर',
      'resize': 'आकार बदलें',
      'compress': 'कंप्रेस करें',
      'pdfTools': 'पीडीएफ टूल्स',
      'history': 'इतिहास',
      'settings': 'सेटिंग्स',
      'addImages': 'फोटो जोड़ें',
      'camera': 'कैमरा',
      'browseFiles': 'फ़ाइलें चुनें',
      'browseFolder': 'फ़ोल्डर चुनें',
      'clearAll': 'सब हटाएं',
      'generatePdf': 'पीडीएफ बनाएं',
      'livePreview': 'पूर्वावलोकन',
      'close': 'बंद करें',
      'share': 'शेयर करें',
      'openPdf': 'पीडीएफ खोलें',
      'startNew': 'नया बनाएं',
      'language': 'भाषा (Language)',
      'appearance': 'दिखावट',
      'system': 'सिस्टम',
      'light': 'लाइट',
      'dark': 'डार्क',
      'defaultFolder': 'डिफ़ॉल्ट सेव फ़ोल्डर',
      'clearCache': 'कैश साफ करें',
      'temporaryStorage': 'टेम्परेरी स्टोरेज और कैश',
      'legalDisclaimer': 'कानूनी अस्वीकरण और शर्तें',
      'aboutApp': 'ऐप के बारे में',
    },
    'ja': {
      'appName': '画像からPDFへ Pro',
      'home': 'ホーム',
      'toPdf': '画像からPDF',
      'convert': '画像変換',
      'resize': 'サイズ変更',
      'compress': '圧縮',
      'pdfTools': 'PDFツール',
      'history': '履歴',
      'settings': '設定',
      'addImages': '画像を追加',
      'camera': 'カメラ',
      'browseFiles': 'ファイルを選択',
      'browseFolder': 'フォルダを選択',
      'clearAll': 'すべてクリア',
      'generatePdf': 'PDFを作成',
      'livePreview': 'プレビュー',
      'close': '閉じる',
      'share': '共有',
      'openPdf': 'PDFを開く',
      'startNew': '新規作成',
      'language': '言語',
      'appearance': '外観',
      'system': 'システム',
      'light': 'ライト',
      'dark': 'ダーク',
      'defaultFolder': 'デフォルト保存先',
      'clearCache': 'キャッシュを削除',
      'temporaryStorage': '一時ストレージとキャッシュ',
      'legalDisclaimer': '免責事項および利用規約',
      'aboutApp': 'アプリについて',
    },
  };

  String translate(String key) {
    final lang = locale.languageCode;
    return _localizedValues[lang]?[key] ??
        _localizedValues['en']?[key] ??
        key;
  }

  String get appName => translate('appName');
  String get home => translate('home');
  String get toPdf => translate('toPdf');
  String get convert => translate('convert');
  String get resize => translate('resize');
  String get compress => translate('compress');
  String get pdfTools => translate('pdfTools');
  String get history => translate('history');
  String get settings => translate('settings');
  String get addImages => translate('addImages');
  String get camera => translate('camera');
  String get browseFiles => translate('browseFiles');
  String get browseFolder => translate('browseFolder');
  String get clearAll => translate('clearAll');
  String get generatePdf => translate('generatePdf');
  String get livePreview => translate('livePreview');
  String get close => translate('close');
  String get share => translate('share');
  String get openPdf => translate('openPdf');
  String get startNew => translate('startNew');
  String get language => translate('language');
  String get appearance => translate('appearance');
  String get system => translate('system');
  String get light => translate('light');
  String get dark => translate('dark');
  String get defaultFolder => translate('defaultFolder');
  String get clearCache => translate('clearCache');
  String get temporaryStorage => translate('temporaryStorage');
  String get legalDisclaimer => translate('legalDisclaimer');
  String get aboutApp => translate('aboutApp');
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) {
    return ['en', 'es', 'fr', 'de', 'hi', 'ja'].contains(locale.languageCode);
  }

  @override
  Future<AppLocalizations> load(Locale locale) async {
    return AppLocalizations(locale);
  }

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}
