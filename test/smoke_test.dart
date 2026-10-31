import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

void main() {
  test('Image and PDF libraries smoke test', () async {
    // 1. Create a test image with pure dart image package
    final image = img.Image(width: 100, height: 100);
    img.fill(image, color: img.ColorRgb8(255, 0, 0));
    final jpgBytes = img.encodeJpg(image, quality: 80);
    expect(jpgBytes.isNotEmpty, true);

    // 2. Test PDF package with pw.MemoryImage
    final pdfDoc = pw.Document();
    final pdfImage = pw.MemoryImage(jpgBytes);
    pdfDoc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (context) => pw.Center(
          child: pw.Image(pdfImage),
        ),
      ),
    );
    final pdfBytes = await pdfDoc.save();
    expect(pdfBytes.isNotEmpty, true);

    // 3. Test Syncfusion PDF package
    final sfDoc = sf.PdfDocument();
    final page = sfDoc.pages.add();
    page.graphics.drawString(
      'Hello World',
      sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 12),
    );
    final sfBytes = sfDoc.saveSync();
    sfDoc.dispose();
    expect(sfBytes.isNotEmpty, true);
  });
}
