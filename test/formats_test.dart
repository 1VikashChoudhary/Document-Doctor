import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  test('Verify multiple image formats encoding and decoding', () {
    final image = img.Image(width: 50, height: 50);
    img.fill(image, color: img.ColorRgb8(0, 150, 255));

    // PNG
    final png = img.encodePng(image);
    final decodedPng = img.decodeImage(png);
    expect(decodedPng != null, true);
    expect(decodedPng!.width, 50);

    // JPG
    final jpg = img.encodeJpg(image);
    final decodedJpg = img.decodeImage(jpg);
    expect(decodedJpg != null, true);

    // BMP
    final bmp = img.encodeBmp(image);
    final decodedBmp = img.decodeImage(bmp);
    expect(decodedBmp != null, true);

    // GIF
    final gif = img.encodeGif(image);
    final decodedGif = img.decodeImage(gif);
    expect(decodedGif != null, true);

    // TIFF
    final tiff = img.encodeTiff(image);
    final decodedTiff = img.decodeImage(tiff);
    expect(decodedTiff != null, true);
  });
}
