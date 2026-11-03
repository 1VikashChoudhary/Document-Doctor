import 'package:flutter/material.dart';

enum PdfToolCategory {
  all('All Tools', Icons.grid_view_rounded),
  organize('Organize & Pages', Icons.layers_outlined),
  edit('Edit & Enhance', Icons.auto_fix_high_rounded),
  security('Security & Optimize', Icons.shield_outlined);

  final String label;
  final IconData icon;
  const PdfToolCategory(this.label, this.icon);
}

enum PdfToolType {
  merge(
    'Merge PDFs',
    'Combine multiple PDF files into a single unified document',
    Icons.call_merge_rounded,
    category: PdfToolCategory.organize,
    accentColor: Color(0xFF2563EB),
    badge: 'Popular',
    keywords: ['merge', 'combine', 'join', 'append', 'batch', 'union'],
  ),
  split(
    'Split PDF',
    'Split a PDF into separate files by page or range',
    Icons.call_split_rounded,
    category: PdfToolCategory.organize,
    accentColor: Color(0xFF8B5CF6),
    keywords: ['split', 'divide', 'separate', 'break', 'cut'],
  ),
  pdfToImage(
    'PDF to Image',
    'Convert PDF pages into high-resolution JPG, PNG, or WEBP images',
    Icons.photo_library_outlined,
    category: PdfToolCategory.organize,
    accentColor: Color(0xFF0284C7),
    badge: 'Popular',
    keywords: ['pdf to image', 'extract images', 'jpg', 'png', 'webp', 'render', 'pages', 'convert'],
  ),
  compress(
    'Compress PDF',
    'Reduce PDF to exact KB/MB ceiling for Indian Gov portals (UPSC, SSC, EPFO, GST)',
    Icons.tune_rounded,
    category: PdfToolCategory.security,
    accentColor: Color(0xFF10B981),
    badge: 'Gov Portal',
    keywords: [
      'compress',
      'shrink',
      'reduce',
      'optimize',
      'size',
      'kb',
      'mb',
      'upsc',
      'ssc',
      'epfo',
      'gst',
      'portal',
      'target',
      '1mb',
      '200kb',
    ],
  ),
  organizePages(
    'Organize & Reorder',
    'Visually drag, rotate, and delete PDF pages interactively',
    Icons.dashboard_customize_outlined,
    category: PdfToolCategory.organize,
    accentColor: Color(0xFF06B6D4),
    badge: 'Interactive',
    keywords: ['organize', 'reorder', 'sort', 'arrange', 'rotate', 'delete', 'visual'],
  ),
  extractPages(
    'Extract Pages',
    'Extract selected page numbers (e.g. 1, 3-5) into a new PDF',
    Icons.filter_none_rounded,
    category: PdfToolCategory.organize,
    accentColor: Color(0xFFF59E0B),
    keywords: ['extract', 'select', 'pages', 'export', 'pull'],
  ),
  rotatePages(
    'Rotate Pages',
    'Rotate individual or all pages clockwise or counter-clockwise',
    Icons.rotate_right_rounded,
    category: PdfToolCategory.organize,
    accentColor: Color(0xFF0EA5E9),
    keywords: ['rotate', 'turn', 'orientation', 'landscape', 'portrait'],
  ),
  removePages(
    'Remove Pages',
    'Delete unwanted pages from a PDF document',
    Icons.delete_sweep_rounded,
    category: PdfToolCategory.organize,
    accentColor: Color(0xFFF43F5E),
    keywords: ['remove', 'delete', 'drop', 'exclude', 'trash'],
  ),
  addPageNumbers(
    'Add Page Numbers',
    'Insert customizable page numbers in header or footer',
    Icons.format_list_numbered_rounded,
    category: PdfToolCategory.edit,
    accentColor: Color(0xFF6366F1),
    keywords: ['page numbers', 'paginate', 'numbering', 'footer', 'header'],
  ),
  addWatermark(
    'Add Watermark',
    'Add a diagonal or horizontal text watermark to every page',
    Icons.branding_watermark_outlined,
    category: PdfToolCategory.edit,
    accentColor: Color(0xFFEC4899),
    keywords: ['watermark', 'stamp', 'text', 'confidential', 'draft', 'brand'],
  ),
  protect(
    'Password Protect',
    'Encrypt PDF with a user opening password',
    Icons.lock_outline_rounded,
    category: PdfToolCategory.security,
    accentColor: Color(0xFF14B8A6),
    badge: 'Security',
    keywords: ['protect', 'password', 'encrypt', 'lock', 'secure', 'privacy'],
  ),
  removePassword(
    'Remove Password',
    'Decrypt password-protected PDF with authorized password',
    Icons.lock_open_rounded,
    category: PdfToolCategory.security,
    accentColor: Color(0xFFE11D48),
    keywords: ['unlock', 'remove password', 'decrypt', 'unprotect'],
  ),
  signPdf(
    'Sign & Stamp PDF',
    'Draw and stamp your handwritten signature directly on a PDF',
    Icons.draw_outlined,
    category: PdfToolCategory.edit,
    accentColor: Color(0xFFF97316),
    badge: 'Signature',
    keywords: ['sign', 'stamp', 'signature', 'handwritten', 'initials', 'contract'],
  ),
  ocrSearchablePdf(
    'OCR Searchable PDF',
    'Create selectable & searchable text layer on scanned PDFs and images',
    Icons.document_scanner_outlined,
    category: PdfToolCategory.edit,
    accentColor: Color(0xFF6366F1),
    badge: 'OCR',
    keywords: ['ocr', 'searchable', 'text', 'recognize', 'scan', 'copy', 'ctrl+f', 'pdf'],
  ),
  viewMetadata(
    'PDF Metadata',
    'Inspect document title, author, creation date, and properties',
    Icons.info_outline_rounded,
    category: PdfToolCategory.security,
    accentColor: Color(0xFF64748B),
    keywords: ['metadata', 'info', 'author', 'title', 'properties', 'inspect'],
  ),
  batesNumbering(
    'Bates Numbering',
    'Sequential legal & audit page numbering with custom prefixes',
    Icons.gavel_rounded,
    category: PdfToolCategory.organize,
    accentColor: Color(0xFF0284C7),
    badge: 'Legal',
    keywords: ['bates', 'legal', 'exhibit', 'law', 'audit', 'numbering', 'sequence', 'bundle'],
  ),
  documentScanner(
    'Document Scanner',
    '4-corner perspective rectification & clean document filters',
    Icons.crop_free_rounded,
    category: PdfToolCategory.edit,
    accentColor: Color(0xFF10B981),
    badge: 'HD Scan',
    keywords: ['scan', 'scanner', 'perspective', 'crop', 'dewarp', 'filter', 'magic color', 'camera'],
  );

  final String title;
  final String description;
  final IconData icon;
  final PdfToolCategory category;
  final Color accentColor;
  final String? badge;
  final List<String> keywords;

  const PdfToolType(
    this.title,
    this.description,
    this.icon, {
    required this.category,
    required this.accentColor,
    this.badge,
    this.keywords = const [],
  });
}

class PdfMetadataInfo {
  final String title;
  final String author;
  final String subject;
  final String keywords;
  final String creator;
  final String producer;
  final int pageCount;
  final int fileSizeBytes;
  final DateTime? creationDate;

  const PdfMetadataInfo({
    required this.title,
    required this.author,
    required this.subject,
    required this.keywords,
    required this.creator,
    required this.producer,
    required this.pageCount,
    required this.fileSizeBytes,
    this.creationDate,
  });
}
