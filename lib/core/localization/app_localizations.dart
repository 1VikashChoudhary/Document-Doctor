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
      'appName': 'Document Doctor',
      'proSuite': 'AI Scanner & PDF Suite',
      'home': 'Home',
      'toPdf': 'To PDF',
      'convert': 'Convert',
      'resize': 'Resize',
      'compress': 'Compress',
      'documentScanner': 'Document Scanner',
      'scanner': 'Scanner',
      'pdfTools': 'PDF Tools',
      'imageToPdf': 'Image to PDF',
      'imageTools': 'Image Tools',
      'imageConverter': 'Image Converter',
      'imageResizer': 'Image Resizer',
      'imageCompressor': 'Image Compressor',
      'passportPhoto': 'Passport Photo',
      'passportPhotoStudio': 'Passport & ID Photo Studio',
      'passport': 'Passport',
      'defaultPassportPaperSize': 'Default Passport Paper Size',
      'defaultPassportPaperSizeSubtitle': 'Default paper layout for passport and ID print sheets',
      'lightingAndColor': 'Lighting & Color Adjustments',
      'brightness': 'Brightness',
      'contrast': 'Contrast',
      'saturation': 'Color Saturation',
      'warmth': 'Color Warmth',
      'resetColors': 'Reset Colors',
      'setAsDefault': 'Set as Default',
      'defaultPageSize': 'Default Page Size',
      'history': 'History',
      'settings': 'Settings',
      'about': 'About',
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
      'languageSubtitle': 'Choose your preferred application display language',
      'appearance': 'Appearance',
      'appearanceSubtitle': 'Choose how Document Doctor looks on your device',
      'system': 'System',
      'light': 'Light',
      'dark': 'Dark',
      'defaultFolder': 'Default Destination Directory',
      'defaultFolderSubtitle': 'Converted files and generated PDFs are saved here by default',
      'autoOpenFile': 'Auto-open file after processing',
      'maintenancePrivacy': 'Maintenance & Privacy',
      'maintenanceSubtitle': '100% offline application. No analytics, tracking, or cloud uploads.',
      'temporaryStorage': 'Temporary Storage & Cache',
      'clearCache': 'Clear Cache',
      'legalDisclaimer': 'Legal Disclaimer & Terms',
      'legalSubtitle': 'Privacy policy, licensing terms, and liability limits',
      'aboutApp': 'About Document Doctor',
      'aboutSubtitle': 'Version, credits, and architecture overview',
      'settingsTitle': 'Settings & Preferences',
      'settingsSubtitle': 'Configure appearance, output directories, and default processing options',
      'resetDefault': 'Reset to Default Folder',
      'changeFolder': 'Change Destination Folder',
      'folderResetToast': 'Destination folder reset to system default.',
      'imageToPdfTitle': 'Image to PDF Converter',
      'dropMoreImages': 'Drop More Images Here',
      'dropMoreImagesSubtitle': 'Supports JPG, PNG, WEBP, BMP, GIF, TIFF, and more',
      'pageOrder': 'Page Order (Drag to Reorder)',
      'autoArrange': 'Auto Arrange',
      'pdfConfig': 'PDF Configuration',
      'outputFilename': 'Output Filename',
      'pageSize': 'Page Size',
      'orientation': 'Orientation',
      'margins': 'Margins',
      'imageFit': 'Image Fit Mode',
      'imagesPerPage': 'Images per Page',
      'addPageNumbers': 'Add Page Numbers',
      'convertToGrayscale': 'Convert to Grayscale',
      'searchablePdf': 'Searchable PDF (Offline OCR)',
      'searchablePdfSubtitle': 'Embeds searchable, selectable text layer locally',
      'fileSizeOptimizer': 'File Size Optimizer',
      'compressionStrategy': 'Compression Strategy',
    },
    'hi': {
      'appName': 'Document Doctor',
      'proSuite': 'एआई स्कैनर एवं पीडीएफ सुइट',
      'home': 'होम',
      'toPdf': 'पीडीएफ में',
      'convert': 'कन्वर्ट',
      'resize': 'रीसाइज़',
      'compress': 'कंप्रेस',
      'documentScanner': 'दस्तावेज़ स्कैनर',
      'scanner': 'स्कैनर',
      'pdfTools': 'पीडीएफ टूल्स',
      'imageToPdf': 'इमेज से पीडीएफ',
      'imageTools': 'इमेज टूल्स',
      'imageConverter': 'इमेज कनवर्टर',
      'imageResizer': 'इमेज रिसाइज़र',
      'imageCompressor': 'इमेज कंप्रेसर',
      'passportPhoto': 'पासपोर्ट फोटो',
      'passportPhotoStudio': 'पासपोर्ट एवं आईडी फोटो स्टूडियो',
      'passport': 'पासपोर्ट',
      'defaultPassportPaperSize': 'डिफ़ॉल्ट पासपोर्ट पेपर साइज़',
      'defaultPassportPaperSizeSubtitle': 'पासपोर्ट प्रिंट शीट के लिए डिफ़ॉल्ट लेआउट',
      'lightingAndColor': 'लाइटिंग एवं कलर समायोजन',
      'brightness': 'ब्राइटनेस (चमक)',
      'contrast': 'कंट्रास्ट',
      'saturation': 'कलर संतृप्ति (Saturation)',
      'warmth': 'कलर वॉर्मथ (तापमान)',
      'resetColors': 'कलर रीसेट करें',
      'setAsDefault': 'डिफ़ॉल्ट बनाएं',
      'defaultPageSize': 'डिफ़ॉल्ट पेज साइज़',
      'history': 'इतिहास',
      'settings': 'सेटिंग्स',
      'about': 'ऐप परिचय',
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
      'languageSubtitle': 'अपनी पसंदीदा एप्लिकेशन भाषा चुनें',
      'appearance': 'दिखावट',
      'appearanceSubtitle': 'चुनें कि ऐप आपके डिवाइस पर कैसा दिखे',
      'system': 'सिस्टम',
      'light': 'लाइट',
      'dark': 'डार्क',
      'defaultFolder': 'डिफ़ॉल्ट सेव फ़ोल्डर',
      'defaultFolderSubtitle': 'परिवर्तित फ़ाइलें और पीडीएफ यहां सुरक्षित होती हैं',
      'autoOpenFile': 'प्रोसेसिंग के बाद फ़ाइल अपने आप खोलें',
      'maintenancePrivacy': 'रखरखाव और गोपनीयता',
      'maintenanceSubtitle': '100% ऑफ़लाइन ऐप। कोई ट्रैकिंग या क्लाउड अपलोड नहीं।',
      'temporaryStorage': 'अस्थायी स्टोरेज और कैश',
      'clearCache': 'कैश साफ करें',
      'legalDisclaimer': 'कानूनी अस्वीकरण और शर्तें',
      'legalSubtitle': 'गोपनीयता नीति, लाइसेंसिंग और नियम व शर्तें',
      'aboutApp': 'ऐप के बारे में',
      'aboutSubtitle': 'संस्करण, क्रेडिट और विवरण',
      'settingsTitle': 'सेटिंग्स और प्राथमिकताएं',
      'settingsSubtitle': 'दिखावट, सेव फ़ोल्डर और प्रोसेसिंग विकल्प कॉन्फ़िगर करें',
      'resetDefault': 'डिफ़ॉल्ट फ़ोल्डर पर रीसेट करें',
      'changeFolder': 'सेव फ़ोल्डर बदलें',
      'folderResetToast': 'सेव फ़ोल्डर सिस्टम डिफ़ॉल्ट पर रीसेट हो गया।',
      'imageToPdfTitle': 'इमेज से पीडीएफ कनवर्टर',
      'dropMoreImages': 'यहां और फोटो खींचकर लाएं',
      'dropMoreImagesSubtitle': 'JPG, PNG, WEBP, BMP, GIF, TIFF समर्थित हैं',
      'pageOrder': 'पेज क्रम (बदलने के लिए ड्रैग करें)',
      'autoArrange': 'ऑटो व्यवस्थित करें',
      'pdfConfig': 'पीडीएफ कॉन्फ़िगरेशन',
      'outputFilename': 'आउटपुट फ़ाइल का नाम',
      'pageSize': 'पेज का आकार',
      'orientation': 'दिशा (Orientation)',
      'margins': 'मार्जिन',
      'imageFit': 'इमेज फ़िट मोड',
      'imagesPerPage': 'प्रति पेज इमेज',
      'addPageNumbers': 'पेज नंबर जोड़ें',
      'convertToGrayscale': 'ग्रेस्केल (ब्लैक एंड व्हाइट) करें',
      'searchablePdf': 'सर्च करने योग्य पीडीएफ (ऑफलाइन OCR)',
      'searchablePdfSubtitle': 'लोकल रूप से कॉपी और सर्च करने योग्य टेक्स्ट जोड़ें',
      'fileSizeOptimizer': 'फ़ाइल आकार ऑप्टिमाइज़र',
      'compressionStrategy': 'कंप्रेशन रणनीति',
    },
    'es': {
      'appName': 'Document Doctor',
      'proSuite': 'Suite Escáner IA y PDF',
      'home': 'Inicio',
      'toPdf': 'A PDF',
      'convert': 'Convertir',
      'resize': 'Redimensionar',
      'compress': 'Comprimir',
      'documentScanner': 'Escáner de Documentos',
      'scanner': 'Escáner',
      'pdfTools': 'Herramientas PDF',
      'imageToPdf': 'Imagen a PDF',
      'imageTools': 'Herramientas de imagen',
      'imageConverter': 'Convertidor de imágenes',
      'imageResizer': 'Redimensionador de imágenes',
      'imageCompressor': 'Compresor de imágenes',
      'passportPhoto': 'Foto de pasaporte',
      'passportPhotoStudio': 'Estudio de fotos para pasaporte e identificación',
      'passport': 'Pasaporte',
      'defaultPassportPaperSize': 'Tamaño de papel de pasaporte predeterminado',
      'defaultPassportPaperSizeSubtitle': 'Diseño de papel predeterminado para fotos de pasaporte',
      'lightingAndColor': 'Ajustes de iluminación y color',
      'brightness': 'Brillo',
      'contrast': 'Contraste',
      'saturation': 'Saturación',
      'warmth': 'Calidez',
      'resetColors': 'Restablecer colores',
      'setAsDefault': 'Establecer predeterminado',
      'defaultPageSize': 'Tamaño predeterminado',
      'history': 'Historial',
      'settings': 'Ajustes',
      'about': 'Acerca de',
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
      'languageSubtitle': 'Selecciona tu idioma preferido para la aplicación',
      'appearance': 'Apariencia',
      'appearanceSubtitle': 'Elige cómo se ve Document Doctor en tu dispositivo',
      'system': 'Sistema',
      'light': 'Claro',
      'dark': 'Oscuro',
      'defaultFolder': 'Carpeta de destino predeterminada',
      'defaultFolderSubtitle': 'Los archivos convertidos se guardan aquí de forma predeterminada',
      'autoOpenFile': 'Abrir archivo automáticamente tras procesar',
      'maintenancePrivacy': 'Mantenimiento y Privacidad',
      'maintenanceSubtitle': '100% fuera de línea. Sin rastreo ni subidas a la nube.',
      'temporaryStorage': 'Almacenamiento temporal y caché',
      'clearCache': 'Limpiar caché',
      'legalDisclaimer': 'Aviso legal y términos',
      'legalSubtitle': 'Política de privacidad, términos de licencia y límites',
      'aboutApp': 'Acerca de Document Doctor',
      'aboutSubtitle': 'Versión, créditos y descripción',
      'settingsTitle': 'Ajustes y Preferencias',
      'settingsSubtitle': 'Configurar apariencia, carpetas y opciones de procesamiento',
      'resetDefault': 'Restablecer carpeta predeterminada',
      'changeFolder': 'Cambiar carpeta de destino',
      'folderResetToast': 'Carpeta restablecida a los valores predeterminados.',
      'imageToPdfTitle': 'Convertidor de Imagen a PDF',
      'dropMoreImages': 'Arrastra más imágenes aquí',
      'dropMoreImagesSubtitle': 'Admite JPG, PNG, WEBP, BMP, GIF, TIFF y más',
      'pageOrder': 'Orden de páginas (Arrastra para reordenar)',
      'autoArrange': 'Autoorganizar',
      'pdfConfig': 'Configuración de PDF',
      'outputFilename': 'Nombre del archivo',
      'pageSize': 'Tamaño de página',
      'orientation': 'Orientación',
      'margins': 'Márgenes',
      'imageFit': 'Modo de ajuste',
      'imagesPerPage': 'Imágenes por página',
      'addPageNumbers': 'Añadir números de página',
      'convertToGrayscale': 'Convertir a escala de grises',
      'searchablePdf': 'PDF con búsqueda (OCR sin conexión)',
      'searchablePdfSubtitle': 'Incrusta texto seleccionable localmente',
      'fileSizeOptimizer': 'Optimizador de tamaño',
      'compressionStrategy': 'Estrategia de compresión',
    },
    'fr': {
      'appName': 'Document Doctor',
      'proSuite': 'Suite Scanner IA & PDF',
      'home': 'Accueil',
      'toPdf': 'En PDF',
      'convert': 'Convertir',
      'resize': 'Redimensionner',
      'compress': 'Compresser',
      'documentScanner': 'Scanner de Documents',
      'scanner': 'Scanner',
      'pdfTools': 'Outils PDF',
      'imageToPdf': 'Image en PDF',
      'imageTools': 'Outils d\'image',
      'imageConverter': 'Convertisseur d\'images',
      'imageResizer': 'Redimensionneur d\'images',
      'imageCompressor': 'Compresseur d\'images',
      'passportPhoto': 'Photo de passeport',
      'passportPhotoStudio': 'Studio photo passeport & identité',
      'passport': 'Passeport',
      'defaultPassportPaperSize': 'Format de papier passeport par défaut',
      'defaultPassportPaperSizeSubtitle': 'Disposition par défaut pour les planches photos',
      'lightingAndColor': 'Ajustements de lumière et couleur',
      'brightness': 'Luminosité',
      'contrast': 'Contraste',
      'saturation': 'Saturation',
      'warmth': 'Chaleur',
      'resetColors': 'Réinitialiser couleurs',
      'setAsDefault': 'Définir par défaut',
      'defaultPageSize': 'Format par défaut',
      'history': 'Historique',
      'settings': 'Paramètres',
      'about': 'À propos',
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
      'languageSubtitle': 'Choisissez votre langue d\'affichage préférée',
      'appearance': 'Apparence',
      'appearanceSubtitle': 'Choisissez l\'apparence de l\'application sur votre appareil',
      'system': 'Système',
      'light': 'Clair',
      'dark': 'Sombre',
      'defaultFolder': 'Dossier de destination par défaut',
      'defaultFolderSubtitle': 'Les fichiers convertis sont enregistrés ici par défaut',
      'autoOpenFile': 'Ouvrir automatiquement le fichier après traitement',
      'maintenancePrivacy': 'Maintenance et Confidentialité',
      'maintenanceSubtitle': '100% hors ligne. Aucun suivi ni envoi sur le cloud.',
      'temporaryStorage': 'Stockage temporaire et cache',
      'clearCache': 'Vider le cache',
      'legalDisclaimer': 'Mentions légales et conditions',
      'legalSubtitle': 'Politique de confidentialité, termes de licence',
      'aboutApp': 'À propos de Document Doctor',
      'aboutSubtitle': 'Version, crédits et présentation',
      'settingsTitle': 'Paramètres et Préférences',
      'settingsSubtitle': 'Configurer l\'apparence, les dossiers et les options',
      'resetDefault': 'Réinitialiser le dossier par défaut',
      'changeFolder': 'Changer le dossier de destination',
      'folderResetToast': 'Dossier réinitialisé à l\'emplacement par défaut.',
      'imageToPdfTitle': 'Convertisseur Image en PDF',
      'dropMoreImages': 'Déposez d\'autres images ici',
      'dropMoreImagesSubtitle': 'Prend en charge JPG, PNG, WEBP, BMP, GIF, TIFF, etc.',
      'pageOrder': 'Ordre des pages (Glisser pour réorganiser)',
      'autoArrange': 'Réorganisation auto',
      'pdfConfig': 'Configuration PDF',
      'outputFilename': 'Nom du fichier de sortie',
      'pageSize': 'Format de page',
      'orientation': 'Orientation',
      'margins': 'Marges',
      'imageFit': 'Ajustement d\'image',
      'imagesPerPage': 'Images par page',
      'addPageNumbers': 'Ajouter numéros de page',
      'convertToGrayscale': 'Convertir en niveaux de gris',
      'searchablePdf': 'PDF interrogeable (OCR hors ligne)',
      'searchablePdfSubtitle': 'Intègre une couche de texte sélectionnable localement',
      'fileSizeOptimizer': 'Optimiseur de taille',
      'compressionStrategy': 'Stratégie de compression',
    },
    'de': {
      'appName': 'Document Doctor',
      'proSuite': 'KI-Scanner & PDF-Suite',
      'home': 'Home',
      'toPdf': 'Zu PDF',
      'convert': 'Konvertieren',
      'resize': 'Größe ändern',
      'compress': 'Komprimieren',
      'documentScanner': 'Dokumenten-Scanner',
      'scanner': 'Scanner',
      'pdfTools': 'PDF-Tools',
      'imageToPdf': 'Bild zu PDF',
      'imageTools': 'Bildwerkzeuge',
      'imageConverter': 'Bildkonverter',
      'imageResizer': 'Bildgröße ändern',
      'imageCompressor': 'Bildkompressor',
      'passportPhoto': 'Passfoto',
      'passportPhotoStudio': 'Pass- & Ausweisfoto-Studio',
      'passport': 'Passfoto',
      'defaultPassportPaperSize': 'Standard-Passfoto-Papierformat',
      'defaultPassportPaperSizeSubtitle': 'Standard-Papierlayout für Passfoto-Druckbögen',
      'lightingAndColor': 'Beleuchtungs- & Farbanpassung',
      'brightness': 'Helligkeit',
      'contrast': 'Kontrast',
      'saturation': 'Sättigung',
      'warmth': 'Wärme',
      'resetColors': 'Farben zurücksetzen',
      'setAsDefault': 'Als Standard festlegen',
      'defaultPageSize': 'Standardgröße',
      'history': 'Verlauf',
      'settings': 'Einstellungen',
      'about': 'Über',
      'addImages': 'Bilder hinzufügen',
      'camera': 'Kamera',
      'browseFiles': 'Dateien durchsuchen',
      'browseFolder': 'Ordner durchsuchen',
      'clearAll': 'Alles löschen',
      'generatePdf': 'PDF erstellen',
      'livePreview': 'Vorschau',
      'close': 'Schließen',
      'share': 'Teilen',
      'openPdf': 'PDF öffnen',
      'startNew': 'Neu starten',
      'language': 'Sprache',
      'languageSubtitle': 'Wählen Sie Ihre bevorzugte Anzeigesprache',
      'appearance': 'Erscheinungsbild',
      'appearanceSubtitle': 'Wählen Sie das Erscheinungsbild für Ihr Gerät',
      'system': 'System',
      'light': 'Hell',
      'dark': 'Dunkel',
      'defaultFolder': 'Standard-Zielordner',
      'defaultFolderSubtitle': 'Konvertierte Dateien werden standardmäßig hier gespeichert',
      'autoOpenFile': 'Datei nach Verarbeitung automatisch öffnen',
      'maintenancePrivacy': 'Wartung & Datenschutz',
      'maintenanceSubtitle': '100% offline. Kein Tracking oder Cloud-Upload.',
      'temporaryStorage': 'Temporärer Speicher & Cache',
      'clearCache': 'Cache leeren',
      'legalDisclaimer': 'Rechtliche Hinweise & Bedingungen',
      'legalSubtitle': 'Datenschutz, Lizenzbedingungen und Haftungsausschluss',
      'aboutApp': 'Über Document Doctor',
      'aboutSubtitle': 'Version, Credits und Architektur',
      'settingsTitle': 'Einstellungen & Präferenzen',
      'settingsSubtitle': 'Erscheinungsbild, Speicherorte und Optionen konfigurieren',
      'resetDefault': 'Standardordner wiederherstellen',
      'changeFolder': 'Zielordner ändern',
      'folderResetToast': 'Zielordner auf Systemstandard zurückgesetzt.',
      'imageToPdfTitle': 'Bild zu PDF Konverter',
      'dropMoreImages': 'Weitere Bilder hier ablegen',
      'dropMoreImagesSubtitle': 'Unterstützt JPG, PNG, WEBP, BMP, GIF, TIFF und mehr',
      'pageOrder': 'Seitenreihenfolge (Ziehen zum Neuanordnen)',
      'autoArrange': 'Automatisch anordnen',
      'pdfConfig': 'PDF-Konfiguration',
      'outputFilename': 'Ausgabedateiname',
      'pageSize': 'Seitengröße',
      'orientation': 'Ausrichtung',
      'margins': 'Ränder',
      'imageFit': 'Bildanpassung',
      'imagesPerPage': 'Bilder pro Seite',
      'addPageNumbers': 'Seitenzahlen hinzufügen',
      'convertToGrayscale': 'In Graustufen umwandeln',
      'searchablePdf': 'Durchsuchbares PDF (Offline-OCR)',
      'searchablePdfSubtitle': 'Bettet lokale durchsuchbare Textebene ein',
      'fileSizeOptimizer': 'Dateigrößen-Optimierer',
      'compressionStrategy': 'Komprimierungsstrategie',
    },
    'ja': {
      'appName': 'Document Doctor',
      'proSuite': 'AIスキャナー＆PDFスイート',
      'home': 'ホーム',
      'toPdf': 'PDFへ',
      'convert': '変換',
      'resize': 'リサイズ',
      'compress': '圧縮',
      'documentScanner': 'ドキュメントスキャナー',
      'scanner': 'スキャナー',
      'pdfTools': 'PDFツール',
      'imageToPdf': '画像をPDFに',
      'imageTools': '画像ツール',
      'imageConverter': '画像変換',
      'imageResizer': '画像リサイズ',
      'imageCompressor': '画像圧縮',
      'passportPhoto': '証明写真',
      'passportPhotoStudio': 'パスポート・身分証写真スタジオ',
      'passport': 'パスポート',
      'defaultPassportPaperSize': '既定の証明写真用紙サイズ',
      'defaultPassportPaperSizeSubtitle': '印刷シート用の標準用紙レイアウト',
      'lightingAndColor': '明るさ・色調整',
      'brightness': '明るさ',
      'contrast': 'コントラスト',
      'saturation': '彩度',
      'warmth': '色温度（暖かみ）',
      'resetColors': '色をリセット',
      'setAsDefault': '既定に設定',
      'defaultPageSize': '既定のサイズ',
      'history': '履歴',
      'settings': '設定',
      'about': '情報',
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
      'languageSubtitle': '表示言語を選択',
      'appearance': '外観',
      'appearanceSubtitle': 'デバイスでのアプリの外観を選択',
      'system': 'システム',
      'light': 'ライト',
      'dark': 'ダーク',
      'defaultFolder': 'デフォルト保存先',
      'defaultFolderSubtitle': '変換されたファイルはデフォルトでここに保存されます',
      'autoOpenFile': '処理後に自動でファイルを開く',
      'maintenancePrivacy': 'メンテナンスとプライバシー',
      'maintenanceSubtitle': '完全オフライン。追跡やクラウド送信はありません。',
      'temporaryStorage': '一時ストレージとキャッシュ',
      'clearCache': 'キャッシュを削除',
      'legalDisclaimer': '免責事項および利用規約',
      'legalSubtitle': 'プライバシーポリシー、ライセンス条項',
      'aboutApp': 'アプリについて',
      'aboutSubtitle': 'バージョン、クレジット、概要',
      'settingsTitle': '設定と環境設定',
      'settingsSubtitle': '外観、保存先フォルダ、処理オプションを設定',
      'resetDefault': '初期フォルダに戻す',
      'changeFolder': '保存先フォルダを変更',
      'folderResetToast': '保存先フォルダが初期設定に戻りました。',
      'imageToPdfTitle': '画像からPDFへの変換',
      'dropMoreImages': 'ここに画像を追加でドロップ',
      'dropMoreImagesSubtitle': 'JPG、PNG、WEBP、BMP、GIF、TIFF等に対応',
      'pageOrder': 'ページ順序（ドラッグして並べ替え）',
      'autoArrange': '自動整列',
      'pdfConfig': 'PDF設定',
      'outputFilename': '出力ファイル名',
      'pageSize': 'ページサイズ',
      'orientation': '向き',
      'margins': '余白',
      'imageFit': '画像フィット',
      'imagesPerPage': '1ページあたりの画像数',
      'addPageNumbers': 'ページ番号を追加',
      'convertToGrayscale': 'グレースケールに変換',
      'searchablePdf': '検索可能なPDF（オフラインOCR）',
      'searchablePdfSubtitle': '端末内で選択・検索可能なテキスト層を埋め込みます',
      'fileSizeOptimizer': 'ファイルサイズ最適化',
      'compressionStrategy': '圧縮設定',
    },
  };

  String translate(String key) {
    final lang = locale.languageCode;
    return _localizedValues[lang]?[key] ??
        _localizedValues['en']?[key] ??
        key;
  }

  String get appName => translate('appName');
  String get proSuite => translate('proSuite');
  String get home => translate('home');
  String get toPdf => translate('toPdf');
  String get convert => translate('convert');
  String get resize => translate('resize');
  String get compress => translate('compress');
  String get documentScanner => translate('documentScanner');
  String get scanner => translate('scanner');
  String get imageToPdf => translate('imageToPdf');
  String get imageTools => translate('imageTools');
  String get imageConverter => translate('imageConverter');
  String get imageResizer => translate('imageResizer');
  String get imageCompressor => translate('imageCompressor');
  String get passportPhoto => translate('passportPhoto');
  String get passportPhotoStudio => translate('passportPhotoStudio');
  String get passport => translate('passport');
  String get defaultPassportPaperSize => translate('defaultPassportPaperSize');
  String get defaultPassportPaperSizeSubtitle => translate('defaultPassportPaperSizeSubtitle');
  String get lightingAndColor => translate('lightingAndColor');
  String get brightness => translate('brightness');
  String get contrast => translate('contrast');
  String get saturation => translate('saturation');
  String get warmth => translate('warmth');
  String get resetColors => translate('resetColors');
  String get setAsDefault => translate('setAsDefault');
  String get defaultPageSize => translate('defaultPageSize');
  String get pdfTools => translate('pdfTools');
  String get history => translate('history');
  String get settings => translate('settings');
  String get about => translate('about');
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
  String get languageSubtitle => translate('languageSubtitle');
  String get appearance => translate('appearance');
  String get appearanceSubtitle => translate('appearanceSubtitle');
  String get system => translate('system');
  String get light => translate('light');
  String get dark => translate('dark');
  String get defaultFolder => translate('defaultFolder');
  String get defaultFolderSubtitle => translate('defaultFolderSubtitle');
  String get autoOpenFile => translate('autoOpenFile');
  String get maintenancePrivacy => translate('maintenancePrivacy');
  String get maintenanceSubtitle => translate('maintenanceSubtitle');
  String get temporaryStorage => translate('temporaryStorage');
  String get clearCache => translate('clearCache');
  String get legalDisclaimer => translate('legalDisclaimer');
  String get legalSubtitle => translate('legalSubtitle');
  String get aboutApp => translate('aboutApp');
  String get aboutSubtitle => translate('aboutSubtitle');
  String get settingsTitle => translate('settingsTitle');
  String get settingsSubtitle => translate('settingsSubtitle');
  String get resetDefault => translate('resetDefault');
  String get changeFolder => translate('changeFolder');
  String get folderResetToast => translate('folderResetToast');
  String get imageToPdfTitle => translate('imageToPdfTitle');
  String get dropMoreImages => translate('dropMoreImages');
  String get dropMoreImagesSubtitle => translate('dropMoreImagesSubtitle');
  String get pageOrder => translate('pageOrder');
  String get autoArrange => translate('autoArrange');
  String get pdfConfig => translate('pdfConfig');
  String get outputFilename => translate('outputFilename');
  String get pageSize => translate('pageSize');
  String get orientation => translate('orientation');
  String get margins => translate('margins');
  String get imageFit => translate('imageFit');
  String get imagesPerPage => translate('imagesPerPage');
  String get addPageNumbers => translate('addPageNumbers');
  String get convertToGrayscale => translate('convertToGrayscale');
  String get searchablePdf => translate('searchablePdf');
  String get searchablePdfSubtitle => translate('searchablePdfSubtitle');
  String get fileSizeOptimizer => translate('fileSizeOptimizer');
  String get compressionStrategy => translate('compressionStrategy');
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
