import 'package:flutter/material.dart';

enum PdfToolType {
  merge(
    'Merge PDFs',
    'Combine multiple PDF files into a single unified document',
    Icons.call_merge,
  ),
  split(
    'Split PDF',
    'Split a PDF into separate files by page or range',
    Icons.call_split,
  ),
  compress(
    'Compress PDF',
    'Reduce PDF document file size with content stream optimization',
    Icons.compress,
  ),
  extractPages(
    'Extract Pages',
    'Extract selected page numbers (e.g. 1, 3-5) into a new PDF',
    Icons.filter_none,
  ),
  rotatePages(
    'Rotate Pages',
    'Rotate individual or all pages clockwise or counter-clockwise',
    Icons.rotate_right,
  ),
  removePages(
    'Remove Pages',
    'Delete unwanted pages from a PDF document',
    Icons.delete_sweep,
  ),
  addPageNumbers(
    'Add Page Numbers',
    'Insert customizable page numbers in header or footer',
    Icons.format_list_numbered,
  ),
  addWatermark(
    'Add Watermark',
    'Add a diagonal or horizontal text watermark to every page',
    Icons.branding_watermark_outlined,
  ),
  protect(
    'Password Protect',
    'Encrypt PDF with a user opening password',
    Icons.lock_outline,
  ),
  removePassword(
    'Remove Password',
    'Decrypt password-protected PDF with authorized password',
    Icons.lock_open,
  ),
  organizePages(
    'Organize & Reorder',
    'Visually drag, rotate, and delete PDF pages interactively',
    Icons.dashboard_customize_outlined,
  ),
  signPdf(
    'Sign & Stamp PDF',
    'Draw and stamp your handwritten signature directly on a PDF',
    Icons.draw_outlined,
  ),
  viewMetadata(
    'PDF Metadata',
    'Inspect document title, author, creation date, and properties',
    Icons.info_outline,
  );

  final String title;
  final String description;
  final IconData icon;
  const PdfToolType(this.title, this.description, this.icon);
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
