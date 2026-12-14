import 'package:bgms_mobile_app/core/network/bgms_api_client.dart';
import 'package:bgms_mobile_app/core/theme/app_theme.dart';
import 'package:bgms_mobile_app/features/rankings/rankings_repository.dart';
import 'package:bgms_mobile_app/features/rankings/rankings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http_adapter.dart';

Map<String, Object> _rankingsResponse() {
  return {
    'entries': [
      {'rank': 1, 'nickname': 'alpha', 'platform': 'steam', 'damage': 812.5},
      {'rank': 2, 'nickname': 'beta', 'platform': 'kakao', 'damage': 640.0},
      {'rank': 4, 'nickname': 'delta', 'platform': 'steam', 'damage': 320.0},
    ],
  };
}

Future<void> _pumpRankings(WidgetTester tester, FakeHttpAdapter adapter) async {
  final repository = RankingsRepository(
    client: BgmsApiClient(
      baseUrl: 'https://bgms.kr',
      dio: createFakeDio(adapter),
    ),
  );

  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(body: RankingsScreen(repository: repository)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('좁은 화면에서 긴 닉네임과 등급, 큰 수치를 세로 목록으로 읽는다', (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(320, 568);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final adapter = FakeHttpAdapter()
      ..stub('/api/rankings', {
        'entries': [
          for (int i = 1; i <= 4; i++)
            {
              'rank': i,
              'nickname': 'Player_LongName_$i',
              'platform': 'steam',
              'damage': 123456,
              'label': 'DIAMOND III',
            },
        ],
      });
    await _pumpRankings(tester, adapter);
    expect(find.text('Player_LongName_1'), findsOneWidget);
    expect(find.text('DIAMOND III'), findsWidgets);
  });

  testWidgets('1~3위가 모두 있으면 시상대에, 나머지는 목록에 둔다', (tester) async {
    final adapter = FakeHttpAdapter();
    adapter.stub('/api/rankings', {
      'entries': [
        for (final (i, name) in ['alpha', 'beta', 'gamma', 'delta'].indexed)
          {
            'rank': i + 1,
            'nickname': name,
            'platform': 'steam',
            'damage': 800.0 - i * 100,
          },
      ],
    });

    await _pumpRankings(tester, adapter);

    for (final name in ['alpha', 'beta', 'gamma', 'delta']) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.text('800 딜'), findsOneWidget);
    expect(find.text('500 딜'), findsOneWidget);
  });

  testWidgets('랭킹 응답을 순위 목록으로 렌더링한다', (tester) async {
    final adapter = FakeHttpAdapter();
    adapter.stub('/api/rankings', _rankingsResponse());

    await _pumpRankings(tester, adapter);

    expect(find.text('주간 딜량 랭킹'), findsOneWidget);
    expect(find.text('alpha'), findsOneWidget);
    expect(find.text('813 딜'), findsOneWidget);
    expect(find.text('KAKAO'), findsOneWidget);
  });

  testWidgets('탭을 바꾸면 해당 지표 단위로 표시한다', (tester) async {
    final adapter = FakeHttpAdapter();
    adapter.stub('/api/rankings', {
      'entries': [
        {'rank': 1, 'nickname': 'alpha', 'platform': 'steam', 'kills': 12},
      ],
    });

    await _pumpRankings(tester, adapter);
    await tester.tap(find.text('킬'));
    await tester.pumpAndSettle();

    expect(find.text('주간 킬 랭킹'), findsOneWidget);
    expect(find.text('12 킬'), findsOneWidget);
  });

  testWidgets('BGMS 최고 경기의 점수·티어와 경기 근거를 함께 표시한다', (tester) async {
    final adapter = FakeHttpAdapter();
    adapter.stub('/api/rankings', {
      'entries': [
        {
          'nickname': 'alpha',
          'platform': 'steam',
          'value': 92.5,
          'label': 'Master',
          'secondary': 9,
          'gameMode': 'squad-fpp',
          'mapName': 'Erangel',
          'createdAt': '2026-10-01T12:30:00Z',
          'matchCount': 4,
        },
      ],
    });
    await _pumpRankings(tester, adapter);
    await tester.tap(find.text('BGMS 점수'));
    await tester.pumpAndSettle();
    expect(find.text('BGMS 최고 경기'), findsOneWidget);
    expect(find.text('92.5 점'), findsOneWidget);
    expect(find.text('Master'), findsOneWidget);
    expect(find.text('에란겔 · 스쿼드(1인칭) · 9딜'), findsOneWidget);
    expect(find.textContaining('2026-10-01'), findsNothing);
    expect(find.text('4경기'), findsNothing);
    expect(find.textContaining('시즌 RP'), findsOneWidget);
  });

  testWidgets('필터를 고르면 쿼리에 반영하고 초기화 버튼이 나온다', (tester) async {
    final adapter = FakeHttpAdapter();
    adapter.stub('/api/rankings', _rankingsResponse());

    await _pumpRankings(tester, adapter);
    expect(find.text('필터 초기화'), findsNothing);
    expect(find.widgetWithText(ChoiceChip, '스쿼드'), findsNothing);

    await tester.tap(find.text('필터'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '스쿼드'));
    await tester.pumpAndSettle();

    expect(adapter.requestedPaths.last, contains('mode=squad'));
    expect(find.text('필터 초기화'), findsOneWidget);

    await tester.tap(find.text('필터 초기화'));
    await tester.pumpAndSettle();

    expect(adapter.requestedPaths.last, contains('mode=all'));
    expect(find.text('필터 초기화'), findsNothing);
  });

  testWidgets('시점은 3인칭/1인칭, 매치는 일반으로 표시하고 서버 값으로 보낸다', (tester) async {
    final adapter = FakeHttpAdapter();
    adapter.stub('/api/rankings', _rankingsResponse());

    await _pumpRankings(tester, adapter);
    await tester.tap(find.text('필터'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(ChoiceChip, '공식'), findsNothing);
    await tester.tap(find.widgetWithText(ChoiceChip, '1인칭'));
    await tester.pumpAndSettle();
    expect(adapter.requestedPaths.last, contains('perspective=fpp'));

    await tester.tap(find.widgetWithText(ChoiceChip, '3인칭'));
    await tester.pumpAndSettle();
    expect(adapter.requestedPaths.last, contains('perspective=tpp'));

    await tester.tap(find.widgetWithText(ChoiceChip, '일반'));
    await tester.pumpAndSettle();
    expect(adapter.requestedPaths.last, contains('matchType=official'));
  });

  testWidgets('API가 없으면 준비 중 안내와 재시도를 보여준다', (tester) async {
    final adapter = FakeHttpAdapter();
    adapter.stub('/api/rankings', {'error': 'not found'}, statusCode: 404);

    await _pumpRankings(tester, adapter);

    expect(find.textContaining('준비 중'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, '다시 시도'), findsOneWidget);
  });

  testWidgets('재시도를 누르면 랭킹을 다시 요청한다', (tester) async {
    final adapter = FakeHttpAdapter();
    adapter.stub('/api/rankings', {}, statusCode: 500);

    await _pumpRankings(tester, adapter);
    final requestsBefore = adapter.requestedPaths.length;

    adapter.stub('/api/rankings', _rankingsResponse());
    await tester.tap(find.widgetWithText(FilledButton, '다시 시도'));
    await tester.pumpAndSettle();

    expect(adapter.requestedPaths.length, greaterThan(requestsBefore));
    expect(find.text('alpha'), findsOneWidget);
  });

  test('랭킹 모드에 시점을 괄호로 붙인다', () {
    expect(rankingModeLabel('스쿼드'), '스쿼드(3인칭)');
    expect(rankingModeLabel('스쿼드 FPP'), '스쿼드(1인칭)');
    expect(rankingModeLabel('duo-fpp'), '듀오(1인칭)');
    expect(rankingModeLabel('solo'), '솔로(3인칭)');
  });
}
