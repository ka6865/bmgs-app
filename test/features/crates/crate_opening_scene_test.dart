import 'package:bgms_mobile_app/features/crates/crate_models.dart';
import 'package:bgms_mobile_app/features/crates/widgets/crate_opening_scene.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

CrateTemplate _crate(String? type) =>
    CrateTemplate(id: 'c', name: '테스트 화물', items: const [], type: type);

Future<void> _open(WidgetTester tester, CrateTemplate crate) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => showCrateOpening(
            context,
            crate: crate,
            best: CrateRarity.legendary,
          ),
          child: const Text('열기'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('열기'));
  await tester.pump(const Duration(milliseconds: 200));
}

void main() {
  test('보급고 화물만 낙하 연출 대상으로 본다', () {
    expect(_crate('loot_crate').isLootCrate, isTrue);
    expect(_crate('contraband').isLootCrate, isFalse);
    expect(_crate(null).isLootCrate, isFalse);
  });

  testWidgets('보급고 연출은 낙하 시간이 지나면 스스로 닫힌다', (tester) async {
    await _open(tester, _crate('loot_crate'));
    expect(find.byType(CrateOpeningScene), findsOneWidget);
    expect(find.text('레전더리 신호 감지'), findsOneWidget);
    // Material 바탕이 없으면 글자에 노란 이중 밑줄이 생긴다.
    final style = DefaultTextStyle.of(
      tester.element(find.text('테스트 화물')),
    ).style;
    expect(style.decoration, isNot(TextDecoration.underline));
    await tester.pump(cargoDropDuration);
    await tester.pumpAndSettle();
    expect(find.byType(CrateOpeningScene), findsNothing);
  });

  testWidgets('화면을 누르면 연출을 건너뛴다', (tester) async {
    await _open(tester, _crate('contraband'));
    await tester.tap(find.byType(CrateOpeningScene));
    await tester.pumpAndSettle();
    expect(find.byType(CrateOpeningScene), findsNothing);
  });
}
