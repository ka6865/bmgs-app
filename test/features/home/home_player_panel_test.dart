import 'package:bgms_mobile_app/core/storage/local_player_store.dart';
import 'package:bgms_mobile_app/features/home/widgets/home_player_panel.dart';
import 'package:bgms_mobile_app/features/stats/player_stats_models.dart';
import 'package:bgms_mobile_app/features/stats/player_stats_repository.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_test/flutter_test.dart';

class _RetryRepository extends Fake implements PlayerStatsRepository {
  int calls = 0;
  List<MatchSummary> matches = const [];

  @override
  Future<PlayerStatsBundle> fetchPlayerStats({
    required String nickname,
    required String platform,
    String? season,
    bool refresh = false,
    bool includeSummaries = true,
    int summaryLimit = 20,
    bool collect = false,
    bool Function(PlayerStatsBundle)? onProgress,
  }) async {
    calls++;
    return PlayerStatsBundle(
      profile: PlayerStatsProfile.fromJson({
        'nickname': nickname,
        'platform': platform,
        'stats': {},
      }),
      matches: matches,
      summaryFallback: calls == 1,
      summaryError: calls == 1 ? 'timeout' : null,
    );
  }
}

void main() {
  testWidgets('홈에서 사망 기록과 지원 맵이 모두 있을 때만 복기로 이동한다', (tester) async {
    final repo = _RetryRepository()
      ..calls = 1
      ..matches = [
        for (final map in ['Baltic_Main', 'Summerland_Main', 'Savage_Main'])
          MatchSummary.fromJson(map, {
            'mapName': map,
            'rank': 5,
            if (map != 'Savage_Main') 'death': {'timeMs': 31000},
          }),
      ];
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(
            body: HomePlayerPanel(
              player: const StoredPlayer(nickname: 'player', platform: 'kakao'),
              repository: repo,
              isFavorite: false,
              onOpen: () => fail('경기 대신 프로필을 열었습니다'),
              onFavoriteTap: () {},
            ),
          ),
        ),
        for (final path in ['/stats/match/:id', '/replay/:id'])
          GoRoute(
            path: path,
            builder: (_, state) => Scaffold(body: Text(state.uri.path)),
          ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    for (final row in [
      ('에란겔', '/replay/Baltic_Main'),
      ('카라킨', '/stats/match/Summerland_Main'),
      ('사녹', '/stats/match/Savage_Main'),
    ]) {
      await tester.tap(find.text(row.$1));
      await tester.pumpAndSettle();
      expect(find.text(row.$2), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('경기 요약 실패 시 시즌 지표를 유지하고 재시도 후 빈 기록을 구별한다', (tester) async {
    final repository = _RetryRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomePlayerPanel(
            player: const StoredPlayer(nickname: 'player', platform: 'steam'),
            repository: repository,
            isFavorite: false,
            onOpen: () => fail('재시도 시 상세로 이동하면 안 됩니다'),
            onFavoriteTap: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('평균 딜'), findsOneWidget);
    expect(find.text('최근 경기 기록이 없습니다.'), findsNothing);
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(repository.calls, 2);
    expect(find.text('최근 경기 기록이 없습니다.'), findsOneWidget);
    expect(find.text('다시 시도'), findsNothing);
  });
}
