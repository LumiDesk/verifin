import 'package:flutter_test/flutter_test.dart';
import 'package:verifin/app/text_preview.dart';

void main() {
  test('短文本原样返回', () {
    expect(notePreview('午饭'), '午饭');
  });

  test('超长文本只保留前 N 个码点并加省略号', () {
    final preview = notePreview('长' * 500);
    expect(preview.endsWith('…'), isTrue);
    expect(preview.replaceAll('…', ''), '长' * 120);
  });

  test('按码点截断，不会把代理对劈开', () {
    final preview = notePreview('😀' * 200);
    expect(preview.endsWith('…'), isTrue);
    expect(preview.runes.length, 121);
    expect(preview.runes.take(120).every((rune) => rune == 0x1F600), isTrue);
  });
}
