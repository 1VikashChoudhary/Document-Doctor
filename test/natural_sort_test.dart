import 'package:flutter_test/flutter_test.dart';
import 'package:image_to_pdf/core/utils/file_utils.dart';

void main() {
  test(
    'FileUtils.naturalCompare accurately sorts numerical and mixed file names',
    () {
      final fileNames = [
        '10.jpg',
        '1.png',
        '15.jpg',
        '2.png',
        '11.jpg',
        '3.png',
        '7.jpg',
        '14.jpg',
        '4.png',
        '5.jpg',
        '6.jpg',
        '12.jpg',
        '13.jpg',
      ];

      fileNames.sort(FileUtils.naturalCompare);

      expect(fileNames, [
        '1.png',
        '2.png',
        '3.png',
        '4.png',
        '5.jpg',
        '6.jpg',
        '7.jpg',
        '10.jpg',
        '11.jpg',
        '12.jpg',
        '13.jpg',
        '14.jpg',
        '15.jpg',
      ]);
    },
  );

  test(
    'FileUtils.naturalCompare handles prefixed names and case sensitivity',
    () {
      final names = [
        'Page_10.png',
        'Page_1.png',
        'page_2.png',
        'Page_20.png',
        'Page_3.png',
      ];
      names.sort(FileUtils.naturalCompare);

      expect(names, [
        'Page_1.png',
        'page_2.png',
        'Page_3.png',
        'Page_10.png',
        'Page_20.png',
      ]);
    },
  );
}
