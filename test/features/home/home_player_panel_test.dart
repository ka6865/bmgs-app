import 'package:bgms_mobile_app/core/storage/local_player_store.dart';
import 'package:bgms_mobile_app/features/home/widgets/home_player_panel.dart';
import 'package:bgms_mobile_app/features/stats/player_stats_models.dart';
import 'package:bgms_mobile_app/features/stats/player_stats_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _RetryRepository extends Fake implements PlayerStatsRepository {
  int calls = 0;

  @override
  Future<PlayerStatsBundle> fetchPlayerStats({
    required String nickname,
    required String platform,
    String? season,
    bool refresh = false,
    bool includeSummaries = true,
    int summaryLimit = 20,
  }) async {
    calls++;
    return PlayerStatsBundle(
      profile: PlayerStatsProfile.fromJson({
        'nickname': nickname,
        'platform': platform,
        'stats': {},
      }),
      matches: const [],
      summaryFallback: calls == 1,
      summaryError: calls == 1 ? 'timeout' : null,
    );
  }
}

void main() {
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
