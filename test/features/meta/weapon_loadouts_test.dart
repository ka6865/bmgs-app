import 'dart:convert';
import 'dart:io';

import 'package:bgms_mobile_app/core/network/bgms_api_client.dart';
import 'package:bgms_mobile_app/features/meta/ranker_loadout_models.dart';
import 'package:bgms_mobile_app/features/meta/weapon_loadouts_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http_adapter.dart';

/// 운영 GET /api/pubg/meta?matchType=competitive 응답(무기 수만 줄임).
Map<String, dynamic> _fixture() =>
    jsonDecode(File('test/fixtures/meta_response.json').readAsStringSync())
        as Map<String, dynamic>;

Future<FakeHttpAdapter> _pump(WidgetTester tester, Object body) async {
  final adapter = FakeHttpAdapter(responses: {'/api/pubg/meta': body});
  await tester.pumpWidget(
    MaterialApp(
      home: WeaponLoadoutsScreen(
        client: BgmsApiClient(
          baseUrl: 'https://example.test',
          dio: createFakeDio(adapter),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return adapter;
}

void main() {
  group('운영 랭커 파츠 응답 계약', () {
    final raw = _fixture();

    test('지원 무기와 표본이 있는 조합만 읽는다', () {
      final loadouts = RankerLoadout.listFromJson(raw['rankerLoadouts'])!;
      expect(loadouts.map((w) => w.weaponName), ['AUG', 'M416']);
      final aug = loadouts.first;
      expect(aug.sampleCount, 1918);
      expect(aug.combinations.first.votes, 292);
      final (:cells, :other) = RankerLoadout.columns(
        aug.combinations.first.parts,
      );
      expect(cells, [
        ['보정기'],
        ['수직 손잡이'],
        ['대용량 퀵드로우 탄창'],
        <String>[],
        ['레드 도트 사이트'],
      ]);
      expect(other, isEmpty);
    });

    test('파츠별 명중률은 총구 합계 평균과 표본 기준을 쓴다', () {
      final aug = PartAccuracyReport.listFromJson(
        raw['rankerPartAccuracy'],
      )!.firstWhere((r) => r.raw['weapon_name'] == 'AUG');
      expect(aug.average, 9.7);
      final compensator = aug
          .partRows('Muzzle')
          .firstWhere(
            (r) => r.parts.first == 'Item_Attach_Weapon_Muzzle_Compensator_C',
          );
      expect(compensator.rate, 9.8);
      expect(compensator.diff, 0.1);
      expect(aug.comboRows('Muzzle,Lower'), isNotEmpty);
    });

    test('첫 1초 피해는 거리 구간을 합치고 표본 부족은 null이다', () {
      final reports = PartBurstReport.listFromJson(raw['rankerPartBurst'])!;
      final aug = PartBurstReport.weaponRows(
        reports,
        null,
      ).firstWhere((r) => r.key == 'AUG');
      expect(aug.engagements, 393);
      expect(aug.damage, 51.0);
      expect(aug.knockRate, 33.1);
      final far = PartBurstReport.weaponRows(
        reports,
        'far',
      ).firstWhere((r) => r.key == 'AUG');
      expect(far.engagements, lessThan(300));
      expect(far.damage, isNull);
    });

    test('랭커 키가 없으면(일반전·수집 전) null로 구분한다', () {
      expect(RankerLoadout.listFromJson(null), isNull);
      expect(PartAccuracyReport.listFromJson(null), isNull);
      expect(PartBurstReport.listFromJson(null), isNull);
    });

    test('조합 이름은 빈 슬롯을 "~ 없음"으로, 전체 조합은 슬롯 순서로 쓴다', () {
      expect(
        comboName([
          'Item_Attach_Weapon_Muzzle_Compensator_C',
          null,
        ], 'Muzzle,Lower'),
        '보정기 + 손잡이 없음',
      );
      expect(
        comboName([
          'Item_Attach_Weapon_Upper_DotSight_01_C',
          'Item_Attach_Weapon_Muzzle_Compensator_Large_C',
        ], ''),
        '보정기 + 레드 도트 사이트',
      );
    });
  });

  testWidgets('경쟁전 응답으로 조합을 보이고 명중률·첫 1초는 접어 둔다', (tester) async {
    // dio는 50KB가 넘는 응답을 별도 isolate로 파싱해 테스트 시계로 끝나지 않으므로,
    // 화면에 필요한 키만 실제 응답에서 골라 보낸다.
    final raw = _fixture();
    final adapter = await _pump(tester, {
      for (final key in [
        'success',
        'patches',
        'patchVersion',
        'rankerLoadouts',
        'rankerPartBurst',
      ])
        key: raw[key],
      'rankerPartAccuracy': [(raw['rankerPartAccuracy'] as List).first],
    });
    expect(adapter.requestedPaths.single, contains('matchType=competitive'));
    expect(find.text('표본 1,918건'), findsOneWidget);
    expect(find.text('1위'), findsOneWidget);
    expect(find.text('보정기'), findsWidgets);
    expect(find.text('전체 거리'), findsNothing);

    await tester.tap(find.text('첫 1초 피해'));
    await tester.pumpAndSettle();
    expect(find.text('전체 거리'), findsOneWidget);
    expect(find.text('무기별'), findsOneWidget);
  });

  testWidgets('랭커 키가 없으면 가짜 표 대신 서버 문구를 보인다', (tester) async {
    await _pump(tester, {
      'success': true,
      'message': '집계 준비 중입니다.',
      'patches': [],
    });
    expect(find.text('집계 준비 중입니다.'), findsOneWidget);
    expect(find.text('다시 불러오기'), findsOneWidget);
    expect(find.text('1위'), findsNothing);
  });

  testWidgets('서버 오류는 상태와 메시지를 보인다', (tester) async {
    final adapter = FakeHttpAdapter(
      responses: {
        '/api/pubg/meta': {'success': false, 'message': '서버 점검 중'},
      },
      statusCodes: {'/api/pubg/meta': 503},
    );
    await tester.pumpWidget(
      MaterialApp(
        home: WeaponLoadoutsScreen(
          client: BgmsApiClient(
            baseUrl: 'https://example.test',
            dio: createFakeDio(adapter),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('파츠 조합을 불러오지 못했습니다'), findsOneWidget);
    expect(find.textContaining('서버 점검 중'), findsOneWidget);
  });
}
