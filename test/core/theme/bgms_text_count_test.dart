import 'package:bgms_mobile_app/core/theme/bgms_theme.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('천 단위 쉼표를 넣고 소수는 반올림한다', () {
    expect(BgmsText.count(0), '0');
    expect(BgmsText.count(999), '999');
    expect(BgmsText.count(3408), '3,408');
    expect(BgmsText.count(1234567.6), '1,234,568');
  });
}
