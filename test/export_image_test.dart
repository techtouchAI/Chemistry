import 'dart:typed_data';

import 'package:chemistry_intermediate/exam_exports.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  test('flattenOnWhite paints a transparent page white and fully opaque', () {
    final transparent = img.Image(width: 6, height: 4, numChannels: 4);
    expect(transparent.getPixel(0, 0).a, 0);
    final png = Uint8List.fromList(img.encodePng(transparent));

    final decoded = img.decodeImage(ExamExports.flattenOnWhite(png))!;
    expect(decoded.width, 6);
    expect(decoded.height, 4);
    final pixel = decoded.getPixel(3, 2);
    expect(pixel.r, 255);
    expect(pixel.g, 255);
    expect(pixel.b, 255);
    expect(pixel.a, 255);
  });

  test('flattenOnWhite keeps opaque dark content dark over the white page', () {
    final dark = img.Image(width: 4, height: 4);
    img.fillRect(dark, x1: 0, y1: 0, x2: 3, y2: 3, color: img.ColorRgb8(10, 10, 10));
    final png = Uint8List.fromList(img.encodePng(dark));

    final pixel = img.decodeImage(ExamExports.flattenOnWhite(png))!.getPixel(1, 1);
    expect(pixel.r, 10);
    expect(pixel.g, 10);
    expect(pixel.b, 10);
    expect(pixel.a, 255);
  });

  test('flattenOnWhite returns the input untouched when undecodable', () {
    final bogus = Uint8List.fromList([1, 2, 3]);
    expect(ExamExports.flattenOnWhite(bogus), bogus);
  });
}
