import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';

enum AppPdfPageSize {
  a4('A4 (210 × 297 mm)'),
  a3('A3 (297 × 420 mm)'),
  a5('A5 (148 × 210 mm)'),
  letter('Letter (8.5 × 11 in)'),
  legal('Legal (8.5 × 14 in)'),
  fitImage('Fit to Image Dimensions');

  final String label;
  const AppPdfPageSize(this.label);
}

enum AppPdfOrientation {
  automatic('Auto (Match Image)'),
  portrait('Portrait'),
  landscape('Landscape');

  final String label;
  const AppPdfOrientation(this.label);
}

enum AppPdfMargins {
  none('No Margins (0 pt)', 0.0),
  small('Small (12 pt)', 12.0),
  normal('Normal (24 pt)', 24.0),
  large('Large (36 pt)', 36.0);

  final String label;
  final double value;
  const AppPdfMargins(this.label, this.value);
}

enum AppPdfImageFit {
  contain('Fit to Page (Maintain Aspect Ratio)'),
  cover('Fill Page (Crop Overflow)'),
  stretch('Stretch to Fill (Ignore Ratio)');

  final String label;
  const AppPdfImageFit(this.label);
}

enum AppPdfImagesPerPage {
  one('1 Image per Page', 1, 1),
  two('2 Images per Page', 1, 2),
  four('4 Images per Page (2×2)', 2, 2),
  six('6 Images per Page (2×3)', 2, 3);

  final String label;
  final int cols;
  final int rows;
  const AppPdfImagesPerPage(this.label, this.cols, this.rows);
}

enum PdfCompressionMode {
  bestQuality('Best Quality (High-Res)', 92),
  balanced('Balanced (Recommended)', 80),
  smallestSize('Smallest Size (Aggressive)', 55),
  targetSize('Target File Size (Intelligent Optimizer)', 0);

  final String label;
  final int defaultQuality;
  const PdfCompressionMode(this.label, this.defaultQuality);
}

class PdfCreationConfig {
  final String outputFileName;
  final AppPdfPageSize pageSize;
  final AppPdfOrientation orientation;
  final AppPdfMargins margins;
  final AppPdfImageFit imageFit;
  final AppPdfImagesPerPage imagesPerPage;
  final Color backgroundColor;
  final bool showPageNumbers;
  final bool grayscale;
  final String title;
  final String author;
  final String subject;
  final String keywords;
  final PdfCompressionMode compressionMode;
  final int targetSizeKb;
  final bool searchablePdf;

  const PdfCreationConfig({
    this.outputFileName = 'Converted_Document',
    this.pageSize = AppPdfPageSize.a4,
    this.orientation = AppPdfOrientation.automatic,
    this.margins = AppPdfMargins.normal,
    this.imageFit = AppPdfImageFit.contain,
    this.imagesPerPage = AppPdfImagesPerPage.one,
    this.backgroundColor = Colors.white,
    this.showPageNumbers = true,
    this.grayscale = false,
    this.title = 'Image Document',
    this.author = 'Document Doctor',
    this.subject = 'Created with Document Doctor',
    this.keywords = 'PDF, Images, Document',
    this.compressionMode = PdfCompressionMode.balanced,
    this.targetSizeKb = 5120,
    this.searchablePdf = false,
  });

  PdfCreationConfig copyWith({
    String? outputFileName,
    AppPdfPageSize? pageSize,
    AppPdfOrientation? orientation,
    AppPdfMargins? margins,
    AppPdfImageFit? imageFit,
    AppPdfImagesPerPage? imagesPerPage,
    Color? backgroundColor,
    bool? showPageNumbers,
    bool? grayscale,
    String? title,
    String? author,
    String? subject,
    String? keywords,
    PdfCompressionMode? compressionMode,
    int? targetSizeKb,
    bool? searchablePdf,
  }) {
    return PdfCreationConfig(
      outputFileName: outputFileName ?? this.outputFileName,
      pageSize: pageSize ?? this.pageSize,
      orientation: orientation ?? this.orientation,
      margins: margins ?? this.margins,
      imageFit: imageFit ?? this.imageFit,
      imagesPerPage: imagesPerPage ?? this.imagesPerPage,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      showPageNumbers: showPageNumbers ?? this.showPageNumbers,
      grayscale: grayscale ?? this.grayscale,
      title: title ?? this.title,
      author: author ?? this.author,
      subject: subject ?? this.subject,
      keywords: keywords ?? this.keywords,
      compressionMode: compressionMode ?? this.compressionMode,
      targetSizeKb: targetSizeKb ?? this.targetSizeKb,
      searchablePdf: searchablePdf ?? this.searchablePdf,
    );
  }

  PdfPageFormat getPdfPageFormat() {
    switch (pageSize) {
      case AppPdfPageSize.a3:
        return orientation == AppPdfOrientation.landscape
            ? PdfPageFormat.a3.landscape
            : PdfPageFormat.a3;
      case AppPdfPageSize.a5:
        return orientation == AppPdfOrientation.landscape
            ? PdfPageFormat.a5.landscape
            : PdfPageFormat.a5;
      case AppPdfPageSize.letter:
        return orientation == AppPdfOrientation.landscape
            ? PdfPageFormat.letter.landscape
            : PdfPageFormat.letter;
      case AppPdfPageSize.legal:
        return orientation == AppPdfOrientation.landscape
            ? PdfPageFormat.legal.landscape
            : PdfPageFormat.legal;
      case AppPdfPageSize.fitImage:
      case AppPdfPageSize.a4:
        return orientation == AppPdfOrientation.landscape
            ? PdfPageFormat.a4.landscape
            : PdfPageFormat.a4;
    }
  }
}
