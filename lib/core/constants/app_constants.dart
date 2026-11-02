class AppConstants {
  static const String appName = 'Document Doctor';
  static const String appTagline = 'AI Document Scanner, PDF & Image Studio';
  static const String appVersion = '1.0.0';
  static const String appAuthor = 'Vikash Choudhary';
  static const String appGithubUrl = 'https://github.com/1VikashChoudhary/Document-Doctor';

  // Supported image formats
  static const List<String> supportedImageExtensions = [
    'jpg',
    'jpeg',
    'png',
    'webp',
    'bmp',
    'gif',
    'tiff',
    'tif',
    'heic',
    'heif',
    'avif',
  ];

  static const List<String> fullySupportedExtensions = [
    'jpg',
    'jpeg',
    'png',
    'webp',
    'bmp',
    'gif',
    'tiff',
    'tif',
  ];

  // Preset file sizes for Target PDF Optimizer
  static const List<int> targetSizePresetsKb = [
    100, // 100 KB
    250, // 250 KB
    500, // 500 KB
    1024, // 1 MB
    2048, // 2 MB
    5120, // 5 MB
    10240, // 10 MB
    20480, // 20 MB
    51200, // 50 MB
  ];

  // Dimension presets for Image Resizer
  static const List<Map<String, dynamic>> resizerPresets = [
    {'label': 'Square 64 × 64', 'width': 64, 'height': 64},
    {'label': 'Square 128 × 128', 'width': 128, 'height': 128},
    {'label': 'Icon 256 × 256', 'width': 256, 'height': 256},
    {'label': 'Medium 512 × 512', 'width': 512, 'height': 512},
    {'label': 'Avatar 1024 × 1024', 'width': 1024, 'height': 1024},
    {'label': 'HD 1280 × 720', 'width': 1280, 'height': 720},
    {'label': 'Full HD 1920 × 1080', 'width': 1920, 'height': 1080},
    {'label': 'Instagram Post 1080 × 1080', 'width': 1080, 'height': 1080},
    {'label': 'Instagram Portrait 1080 × 1350', 'width': 1080, 'height': 1350},
    {'label': 'Instagram Story 1080 × 1920', 'width': 1080, 'height': 1920},
    {'label': 'Passport Photo (600 × 600)', 'width': 600, 'height': 600},
    {'label': 'ID Card Photo (413 × 531)', 'width': 413, 'height': 531},
  ];
}
