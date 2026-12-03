import 'package:bgms_mobile_app/features/crates/crate_models.dart';
import 'package:bgms_mobile_app/features/crates/crate_rarity_style.dart';
import 'package:bgms_mobile_app/features/crates/widgets/crate_showcase.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

CrateItem _item(String name, CrateRarity rarity) => CrateItem(
  id: name,
  name: name,
  rarity: rarity,
  probability: 0.002,
  imageUrl: null,
);

void main() {
  test('얼티밋 전체와 웹 지정 대표 구성품만 축하 화면을 띄운다', () {
    expect(
      shouldShowcase(_item('아이브 안유진 세트 도안', CrateRarity.legendary)),
      isTrue,
    );
    expect(shouldShowcase(_item('아무 얼티밋', CrateRarity.ultimate)), isTrue);
    expect(shouldShowcase(_item('평범한 레전더리', CrateRarity.legendary)), isFalse);
    // 지정 구성품은 등급이 낮아도 금색 연출을 받는다.
    expect(hasFlipEffect(_item('글라시아 도안', CrateRarity.epic)), isTrue);
    expect(hasFlipEffect(_item('평범한 에픽', CrateRarity.epic)), isFalse);
  });

  testWidgets('축하 화면은 등급·종류·이름을 보이고 확인으로 닫힌다', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showCrateShowcase(
              context,
              _item('아이브 안유진 세트 도안', CrateRarity.legendary),
            ),
            child: const Text('열기'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pump(const Duration(milliseconds: 1400));
    expect(find.text('축하합니다!'), findsOneWidget);
    expect(find.text('레전더리 도안'), findsOneWidget);
    expect(find.text('아이브 안유진 세트 도안'), findsOneWidget);
    await tester.tap(find.text('확인'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('축하합니다!'), findsNothing);
  });
}
