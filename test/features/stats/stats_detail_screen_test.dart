import 'package:bgms_mobile_app/core/widgets/app_panels.dart';
import 'package:bgms_mobile_app/core/widgets/tier_icon.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bgms_mobile_app/features/stats/stats_detail_screen.dart';
import 'package:bgms_mobile_app/features/stats/ai_coaching_card.dart';
import 'package:bgms_mobile_app/features/stats/ai_coaching_models.dart';
import 'package:bgms_mobile_app/features/stats/ai_coaching_repository.dart';
import 'package:bgms_mobile_app/features/stats/widgets/match_card.dart';
import 'package:bgms_mobile_app/features/stats/match_detail_screen.dart';
import 'package:bgms_mobile_app/features/stats/match_detail_models.dart';
import 'package:bgms_mobile_app/features/stats/match_detail_repository.dart';
import 'package:bgms_mobile_app/features/stats/player_stats_models.dart';
import 'package:bgms_mobile_app/features/stats/player_match_history_repository.dart';
import 'package:bgms_mobile_app/features/stats/player_match_history_models.dart';
import 'package:bgms_mobile_app/features/stats/player_stats_repository.dart';
import 'package:bgms_mobile_app/features/stats/widgets/radar_chart_widget.dart';
import 'package:bgms_mobile_app/navigation/app_router.dart';

class MockPlayerStatsRepository extends Fake implements PlayerStatsRepository {
  bool lastRefresh = false;
  final List<bool> refreshRequests = [];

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
  }) {
    lastRefresh = refresh;
    refreshRequests.add(refresh);
    final modeStats = {
      'ranked': {
        'squad': const GameModeStats(
          roundsPlayed: 10,
          wins: 2,
          top10s: 5,
          losses: 8,
          kills: 15,
          assists: 5,
          damageDealt: 2500.0,
          timeSurvived: 9000.0, // 9000s total -> 900s avg
          currentTier: {'tier': 'Gold', 'subTier': 'III'},
          currentRankPoint: 2200,
          bestTier: {'tier': 'Gold', 'subTier': 'I'},
          bestRankPoint: 2400,
          headshotKills: 3,
          longestKill: 350.0,
        ),
        'duo': const GameModeStats(
          roundsPlayed: 0,
          wins: 0,
          top10s: 0,
          losses: 0,
          kills: 0,
          assists: 0,
          damageDealt: 0,
          timeSurvived: 0,
          currentTier: null,
          currentRankPoint: 0,
          bestTier: null,
          bestRankPoint: 0,
          headshotKills: 0,
          longestKill: 0,
        ),
      },
      'normal': {
        'squad': const GameModeStats(
          roundsPlayed: 5,
          wins: 1,
          top10s: 2,
          losses: 4,
          kills: 8,
          assists: 2,
          damageDealt: 1200.0,
          timeSurvived: 4500.0,
          currentTier: null,
          currentRankPoint: 0,
          bestTier: null,
          bestRankPoint: 0,
          headshotKills: 2,
          longestKill: 200.0,
        ),
      },
    };

    final profile = PlayerStatsProfile(
      nickname: nickname,
      platform: platform,
      seasonId: 'division.bro.official.pc-2024-01',
      kd: 1.5,
      adr: 250.0,
      winRate: 20.0,
      averageRank: 5.0,
      roundsPlayed: 15,
      recentMatches: const ['match-1', 'match-2'],
      matchModes: const {'match-1': 'squad', 'match-2': 'squad'},
      seasonsList: const ['division.bro.official.pc-2024-01'],
      updatedAt: DateTime(2026, 7, 7, 12, 0, 0),
      modeStats: modeStats,
    );

    return SynchronousFuture(
      PlayerStatsBundle(
        profile: profile,
        matches: [
          MatchSummary(
            matchId: 'match-1',
            mapName: 'Erangel',
            gameMode: 'squad',
            kills: 3,
            damage: 450.0,
            rank: 1,
            isFallback: false,
            tier: const {'tier': 'Diamond', 'subTier': 'I'},
            createdAt: DateTime.now().subtract(const Duration(minutes: 5)),
          ),
          MatchSummary(
            matchId: 'match-2',
            mapName: 'Miramar',
            gameMode: 'squad',
            kills: 1,
            damage: 150.0,
            rank: 4,
            isFallback: false,
            createdAt: DateTime.now().subtract(const Duration(hours: 3)),
          ),
        ],
        summaryFallback: false,
      ),
    );
  }
}

class _RefreshFailureRepository extends MockPlayerStatsRepository {
  final refreshGate = Completer<void>();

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
  }) {
    if (refresh) {
      return refreshGate.future.then(
        (_) => throw const PlayerStatsException(
          '호출 한도 초과',
          retryAfter: Duration(seconds: 60),
        ),
      );
    }
    return super.fetchPlayerStats(
      nickname: nickname,
      platform: platform,
      season: season,
    );
  }
}

class _RecordingPlayerStatsRepository extends MockPlayerStatsRepository {
  final List<String> platforms = [];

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
  }) {
    platforms.add(platform);
    return super.fetchPlayerStats(
      nickname: nickname,
      platform: platform,
      season: season,
      refresh: refresh,
    );
  }
}

class _RecordingAiCoachingRepository extends Fake
    implements AiCoachingRepository {
  int calls = 0;

  @override
  Future<AiCoachingSummary> summarize({
    required PlayerStatsProfile profile,
    required List<MatchSummary> matches,
    bool allowRemote = true,
  }) async {
    calls++;
    return AiCoachingSummary.unavailable('이전 매치 코칭 결과');
  }
}

class _SlowSummary extends MockPlayerStatsRepository {
  final ready = Completer<void>();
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
    expect(collect, isTrue);
    final bundle = await super.fetchPlayerStats(
      nickname: nickname,
      platform: platform,
    );
    onProgress!(
      PlayerStatsBundle(
        profile: bundle.profile,
        matches: const [],
        summaryFallback: false,
        collectionMessage: '최근 경기 확인 중',
      ),
    );
    await ready.future;
    return PlayerStatsBundle(
      profile: bundle.profile,
      matches: bundle.matches,
      summaryFallback: false,
      historyRevision: 1,
    );
  }
}

class _EmptyHistory extends Fake implements PlayerMatchHistoryRepository {
  final filters = <String>[];

  @override
  Future<PlayerMatchHistoryPage> fetchPage({
    required String nickname,
    required String platform,
    int page = 1,
    String filter = 'all',
  }) async {
    filters.add(filter);
    return const PlayerMatchHistoryPage(
      matches: [],
      page: 1,
      totalCount: 0,
      totalPages: 0,
    );
  }
}

class _NoRecentMatchesRepository extends Fake implements PlayerStatsRepository {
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
  }) async => PlayerStatsBundle(
    profile: PlayerStatsProfile.fromJson({
      'nickname': nickname,
      'platform': platform,
      'recentMatches': [],
      'stats': {},
    }),
    matches: const [],
    summaryFallback: false,
  );
}

class _UnavailableStatsRepository extends Fake
    implements PlayerStatsRepository {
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
  }) async => PlayerStatsBundle(
    profile: PlayerStatsProfile.fromJson({
      'nickname': nickname,
      'platform': platform,
      'statsAvailability': {
        'ranked': {'status': 'unavailable'},
      },
    }),
    matches: const [],
    summaryFallback: false,
  );
}

class _StatusStatsRepository extends Fake implements PlayerStatsRepository {
  _StatusStatsRepository(this.status);
  final String status;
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
  }) async => PlayerStatsBundle(
    profile: PlayerStatsProfile.fromJson({
      'nickname': nickname,
      'platform': platform,
      'syncStatus': status,
      'historyDiscoveryStatus': 'queued',
    }),
    matches: const [],
    summaryFallback: false,
  );
}

class _SummaryErrorRepository extends MockPlayerStatsRepository {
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
    final bundle = await super.fetchPlayerStats(
      nickname: nickname,
      platform: platform,
      season: season,
      refresh: refresh,
    );
    return PlayerStatsBundle(
      profile: bundle.profile,
      matches: [
        for (final match in bundle.matches)
          MatchSummary.fallback(
            matchId: match.matchId,
            gameMode: match.gameMode,
          ),
      ],
      summaryFallback: true,
      summaryError: '요약 서버가 일시적으로 응답하지 않습니다.',
    );
  }
}

/// 전적 화면의 '매치' 구역을 연다. 기본 구역은 '요약'이다.
Future<void> _openSummary(WidgetTester tester) async {
  await tester.tap(find.text('요약'));
  await tester.pumpAndSettle();
}

Future<void> _openMatches(WidgetTester tester) async {
  await tester.tap(find.text('매치'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('요약이 늦어도 이력 요청을 시작하고 수집 후 선택한 필터로 다시 읽는다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final stats = _SlowSummary();
    final history = _EmptyHistory();
    await tester.pumpWidget(
      MaterialApp(
        home: StatsDetailScreen(
          nickname: 'TestUser',
          platform: 'steam',
          repository: stats,
          historyRepository: history,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('최근 경기 확인 중'), findsOneWidget);
    expect(history.filters, ['all']);
    await tester.tap(find.widgetWithText(ChoiceChip, '경쟁전'));
    await tester.pump();
    stats.ready.complete();
    await tester.pumpAndSettle();
    expect(history.filters, ['all', 'ranked', 'ranked']);
    expect(find.text('최근 경기 확인 중'), findsNothing);
  });

  testWidgets('최근 경기와 시즌 기록이 없으면 저장된 경기 없음 안내를 보여준다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        home: StatsDetailScreen(
          nickname: 'PastPlayer',
          platform: 'steam',
          repository: _NoRecentMatchesRepository(),
          historyRepository: _EmptyHistory(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _openMatches(tester);
    expect(find.textContaining('저장된 경기가 없습니다'), findsOneWidget);
    expect(find.byType(MatchCard), findsNothing);
  });

  testWidgets('조회 실패를 해당 모드 플레이 기록 없음으로 안내하지 않는다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        home: StatsDetailScreen(
          nickname: 'Player',
          platform: 'steam',
          repository: _UnavailableStatsRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _openSummary(tester);
    expect(find.text('시즌 지표 조회 불가'), findsOneWidget);
    expect(find.text('해당 모드 플레이 기록 없음'), findsNothing);
    await _openMatches(tester);
    expect(find.text('무기 숙련도'), findsOneWidget);
  });

  testWidgets('cached는 안내 없이 표시하고 partial·save_failed만 실패 안내한다', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    for (final scenario in [
      (status: 'cached', text: null),
      (status: 'partial', text: '일부 전적 갱신 실패 · 저장된 기록 기준 시각을 확인할 수 없습니다.'),
      (
        status: 'save_failed',
        text: 'DB 저장 실패 · 새 저장이 완료되지 않았습니다. 저장된 기록 기준 시각을 확인할 수 없습니다.',
      ),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: StatsDetailScreen(
            key: ValueKey(scenario.status),
            nickname: 'Player',
            platform: 'steam',
            repository: _StatusStatsRepository(scenario.status),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final text = scenario.text;
      if (text == null) {
        expect(find.textContaining('실패'), findsNothing);
      } else {
        expect(find.text(text), findsOneWidget);
      }
      expect(find.textContaining('시즌 지표 새 저장 완료'), findsNothing);
      expect(find.textContaining('시즌 기록 기준:'), findsNothing);
      await _openMatches(tester);
      expect(find.text('무기 숙련도'), findsOneWidget);
    }
  });

  testWidgets('최근 매치 요약 오류는 시즌 전적과 별도로 표시한다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatsDetailScreen(
            nickname: 'TestUser',
            platform: 'steam',
            repository: _SummaryErrorRepository(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _openSummary(tester);
    expect(find.text('Gold III'), findsOneWidget);
    await _openMatches(tester);
    final error = find.text('최근 매치 요약을 불러오지 못했습니다. 요약 서버가 일시적으로 응답하지 않습니다.');
    await tester.scrollUntilVisible(
      error,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(error, findsOneWidget);
    expect(find.text('일부 매치의 서버 기록을 찾지 못했습니다.'), findsNothing);
    expect(find.byType(MatchCard), findsNWidgets(2));
  });

  testWidgets('같은 플레이어의 매치가 바뀌면 AI 결과를 지우고 수동 실행을 기다린다', (tester) async {
    final repository = _RecordingAiCoachingRepository();
    Widget card(List<String> matchIds) => MaterialApp(
      home: Scaffold(
        body: AiCoachingCard(
          repository: repository,
          bundle: PlayerStatsBundle(
            profile: PlayerStatsProfile.fromJson({
              'nickname': 'TestUser',
              'platform': 'steam',
              'recentMatches': matchIds,
            }),
            matches: const [],
            summaryFallback: false,
          ),
        ),
      ),
    );

    await tester.pumpWidget(card(['match-1']));
    await tester.tap(find.text('최근 경기 AI 코칭 받기'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('이전 매치 코칭 결과'), findsOneWidget);
    expect(repository.calls, 1);

    await tester.pumpWidget(card(['match-1']));
    await tester.pumpAndSettle();
    expect(find.text('이전 매치 코칭 결과'), findsOneWidget);

    await tester.pumpWidget(card(['match-2', 'match-1']));
    await tester.pumpAndSettle();
    expect(find.text('이전 매치 코칭 결과'), findsNothing);
    expect(find.text('최근 경기 AI 코칭 받기'), findsOneWidget);
    expect(repository.calls, 1);
  });

  testWidgets(
    'StatsDetailScreen normalizes an invalid deep-link platform to steam',
    (WidgetTester tester) async {
      final repository = _RecordingPlayerStatsRepository();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatsDetailScreen(
              nickname: 'DeepLinkPlayer',
              platform: 'invalid-platform',
              repository: repository,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(repository.platforms, ['steam']);
    },
  );

  testWidgets(
    'match deep link normalizes an invalid platform at the router boundary',
    (WidgetTester tester) async {
      final router = createAppRouter(
        statsRepository: MockPlayerStatsRepository(),
        matchDetailRepository: _NoopMatchDetailRepository(),
      );
      router.go(
        '/stats/match/match-1?nickname=DeepLinkPlayer&platform=invalid',
      );

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pump();

      expect(
        tester
            .widget<MatchDetailScreen>(find.byType(MatchDetailScreen))
            .platform,
        'steam',
      );
    },
  );

  testWidgets(
    'StatsDetailScreen delayed search does not replace navigation after moving tabs',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final preferencesReady = Completer<SharedPreferences>();
      final router = createAppRouter(
        statsPreferencesLoader: () => preferencesReady.future,
      );
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));

      await tester.tap(find.byIcon(Icons.query_stats));
      await tester.pump();

      await tester.enterText(find.byType(TextField), 'statsDelayedPlayer');
      await tester.tap(find.byKey(const Key('player_search_submit')));
      await tester.pump();

      await tester.tap(find.byIcon(Icons.map_outlined).last);
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/maps');

      preferencesReady.complete(prefs);
      await tester.pumpAndSettle();

      expect(router.routeInformationProvider.value.uri.path, '/maps');
    },
  );

  testWidgets('좁은 화면에서 글자를 키우면 주요 지표가 한 열로 바뀐다', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatsDetailScreen(
            nickname: 'TestUser',
            platform: 'steam',
            repository: MockPlayerStatsRepository(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _openSummary(tester);
    final metrics = tester.widget<SectionBand>(
      find.widgetWithText(SectionBand, '주요 지표'),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
            child: SizedBox(
              width: 288,
              child: SingleChildScrollView(child: metrics),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('ADR')).dy,
      greaterThan(tester.getTopLeft(find.text('KDA')).dy),
    );
    expect(tester.widget<Text>(find.text('최근 경쟁전 헤드샷')).maxLines, isNull);
  });

  testWidgets('StatsDetailScreen UI 개편 검증 - 탭 필터링, 레이더 차트, 티어 및 그리드', (
    WidgetTester tester,
  ) async {
    final mockRepo = MockPlayerStatsRepository();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatsDetailScreen(
            nickname: 'TestUser',
            platform: 'steam',
            repository: mockRepo,
          ),
        ),
      ),
    );

    // 로딩 대기
    await tester.pumpAndSettle();
    await _openSummary(tester);

    // 1. 큐 세그먼트 필터 및 모드 칩 렌더링 확인
    expect(find.text('경쟁전'), findsOneWidget);
    expect(find.text('일반전'), findsOneWidget);
    // 매치 리스트에도 같은 라벨의 모드 필터가 있으므로 존재만 확인한다.
    expect(find.text('스쿼드'), findsWidgets);
    expect(find.text('듀오'), findsWidgets);
    expect(find.text('솔로'), findsWidgets);

    // 2. 경쟁전 기본 선택 상태에서 티어 정보 (Gold III) 및 랭크포인트 진척도 바 노출 확인
    expect(find.text('Gold III'), findsOneWidget);
    expect(find.byType(TierIcon), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    // 3. 레이더 차트 렌더링 확인
    expect(find.byType(RadarChartWidget), findsOneWidget);

    // 4. 확장된 6개 메트릭 그리드 항목 노출 확인 (KDA, ADR, 승률, 평균 생존 시간, Top 10, 헤드샷 비율)
    expect(find.text('KDA'), findsOneWidget);
    expect(find.text('평균 생존 시간'), findsOneWidget);
    expect(find.text('Top 10'), findsOneWidget);
    expect(find.text('최근 경쟁전 헤드샷'), findsOneWidget);

    // 5. 기록이 없는 '듀오' 모드 선택 시 Empty State 확인
    await tester.tap(find.text('듀오'));
    await tester.pumpAndSettle();

    expect(find.text('해당 모드 플레이 기록 없음'), findsOneWidget);
  });

  testWidgets('StatsDetailScreen - 매치 리스트 아이템 UI 고도화 검증 (우승 하이라이트 및 티어 뱃지)', (
    WidgetTester tester,
  ) async {
    final mockRepo = MockPlayerStatsRepository();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatsDetailScreen(
            nickname: 'TestUser',
            platform: 'steam',
            repository: mockRepo,
          ),
        ),
      ),
    );

    // 로딩 대기
    await tester.pumpAndSettle();
    await _openMatches(tester);

    // 1. 우승 카드 하이라이트 검증
    // 리본 문구 대신 순위와 트로피 아이콘으로 1등을 표시한다.
    expect(find.text('#1'), findsOneWidget);
    final winnerCard = find
        .ancestor(of: find.text('#1'), matching: find.byType(MatchCard))
        .first;
    expect(
      find.descendant(of: winnerCard, matching: find.text('치킨')),
      findsOneWidget,
    );

    // 2. 매치 티어 뱃지 검증
    // match-1 에는 Diamond I 이 부여되었으므로, Diamond I 텍스트가 화면에 존재해야 함
    expect(find.text('Diamond I'), findsOneWidget);

    // 3. 맵 배경 및 맵 종류 정보 노출 검증
    expect(find.textContaining('에란겔'), findsWidgets);
    expect(find.textContaining('미라마'), findsWidgets);
  });

  testWidgets('StatsDetailScreen - 플레이어 변경 시 내부 필터 탭 초기화 검증 (ValueKey 테스트)', (
    WidgetTester tester,
  ) async {
    final mockRepo = MockPlayerStatsRepository();

    // 1. 처음 TestUser로 빌드
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatsDetailScreen(
            nickname: 'TestUser',
            platform: 'steam',
            repository: mockRepo,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _openSummary(tester);

    // 기본적으로 '스쿼드'가 선택되어 있으므로 Gold III 티어 노출됨
    expect(find.text('Gold III'), findsOneWidget);

    // 2. 모드를 '듀오'로 변경
    await tester.tap(find.text('듀오'));
    await tester.pumpAndSettle();

    // 듀오는 기록이 없으므로 '해당 모드 플레이 기록 없음'이 노출됨
    expect(find.text('해당 모드 플레이 기록 없음'), findsOneWidget);
    expect(find.text('Gold III'), findsNothing);

    // 3. 닉네임을 'TestUser2'로 변경하여 다시 pumpWidget 실행
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatsDetailScreen(
            nickname: 'TestUser2',
            platform: 'steam',
            repository: mockRepo,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 닉네임이 변경되었을 때 key가 바르게 작동한다면,
    // _StatsContent의 State가 새로 생성되어 다시 기본 모드인 '스쿼드'가 선택되어야 함.
    // 따라서 다시 'Gold III' 티어가 노출되어야 하고, '해당 모드 플레이 기록 없음'은 사라져야 함.
    await _openSummary(tester);
    expect(find.text('Gold III'), findsOneWidget);
    expect(find.text('해당 모드 플레이 기록 없음'), findsNothing);
  });

  testWidgets('StatsDetailScreen - 매치 리스트 아이템 UI 경과 시간 표시 검증', (
    WidgetTester tester,
  ) async {
    final mockRepo = MockPlayerStatsRepository();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatsDetailScreen(
            nickname: 'TestUser',
            platform: 'steam',
            repository: mockRepo,
          ),
        ),
      ),
    );

    // 로딩 대기
    await tester.pumpAndSettle();
    await _openMatches(tester);

    // match-1의 경과 시간(5분 전) 표시 검증
    expect(find.text('5분 전'), findsOneWidget);

    // match-2의 경과 시간(3시간 전) 표시 검증
    expect(find.text('3시간 전'), findsOneWidget);
  });

  testWidgets('경쟁전 시즌 지표에 큐가 확인되지 않은 최근 경기를 섞지 않는다', (
    WidgetTester tester,
  ) async {
    final mockRepo = MockRankedStatsSupplementRepository();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatsDetailScreen(
            nickname: 'SupplementUser',
            platform: 'steam',
            repository: mockRepo,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _openSummary(tester);

    // 시즌 합계의 생존 시간·Top 10을 사용하고 큐 미확인 헤드샷은 비워 둔다.
    expect(find.text('15분 0초'), findsOneWidget);
    expect(find.text('50.0%'), findsOneWidget);
    expect(find.text('최근 경쟁전 헤드샷'), findsOneWidget);
    expect(find.text('-'), findsOneWidget);
    expect(find.text('25.0%'), findsNothing);

    // 2. 일반전 탭으로 전환
    await tester.tap(find.text('일반전'));
    await tester.pumpAndSettle();

    // 일반전일 때는 PUBG API 제공 값을 그대로 사용
    // normal squad stats: roundsPlayed: 5, top10s: 2 (40.0%), kills: 8, headshotKills: 2 (25.0%), timeSurvived: 4500.0 (평균 900초 -> 15분 0초)
    // top10Rate: stats.top10Rate -> 2 / 5 = 40.0%
    expect(find.text('40.0%'), findsOneWidget);
  });

  testWidgets('수동 갱신은 refresh:true로 요청하고 선택 모드를 유지한다', (
    WidgetTester tester,
  ) async {
    final mockRepo = MockPlayerStatsRepository();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatsDetailScreen(
            nickname: 'TestUser',
            platform: 'steam',
            repository: mockRepo,
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(mockRepo.refreshRequests, [false]);
    expect(find.text('요약'), findsOneWidget);
    await _openSummary(tester);
    await tester.tap(find.text('일반전'));
    await tester.pumpAndSettle();

    // 새로고침 아이콘 탭
    final refreshButton = find.byTooltip('새로고침');
    expect(refreshButton, findsOneWidget);
    await tester.tap(refreshButton);
    await tester.pumpAndSettle();

    expect(mockRepo.refreshRequests, [false, true]);
    expect(mockRepo.lastRefresh, isTrue);
    final normalTab = find.ancestor(
      of: find.text('일반전'),
      matching: find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.selected == true,
      ),
    );
    expect(normalTab, findsOneWidget);
  });

  testWidgets('갱신 실패 시 이전 경기와 모드를 유지하고 재시도 대기를 표시한다', (tester) async {
    final repository = _RefreshFailureRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: StatsDetailScreen(
          nickname: 'Player',
          platform: 'steam',
          repository: repository,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _openSummary(tester);
    await tester.tap(find.text('일반전'));
    await tester.pumpAndSettle();
    await _openMatches(tester);
    await tester.tap(find.byTooltip('새로고침'));
    await tester.pump();
    expect(find.byType(MatchCard), findsNWidgets(2));
    repository.refreshGate.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining('최신 갱신 실패 · 이전 기록을 유지합니다.'), findsOneWidget);
    final coolingButton = find.byWidgetPredicate(
      (widget) =>
          widget is IconButton &&
          (widget.tooltip?.contains('초 후 새로고침 가능') ?? false),
    );
    expect(coolingButton, findsOneWidget);
    expect(tester.widget<IconButton>(coolingButton).onPressed, isNull);
    // 새로고침 뒤에도 보던 매치 구역과 일반전 선택을 유지한다.
    expect(find.byType(MatchCard), findsNWidgets(2));
    await tester.tap(find.text('요약'));
    await tester.pumpAndSettle();
    expect(find.text('Gold III'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('StatsDetailScreen - Miramar 맵코드 대소문자 믹스 매칭 검증', (
    WidgetTester tester,
  ) async {
    final mockRepo = MockMiramarMapNameStatsRepository();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatsDetailScreen(
            nickname: 'TestUser',
            platform: 'steam',
            repository: mockRepo,
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await _openMatches(tester);

    final matchCards = find.byType(MatchCard);
    expect(matchCards, findsNWidgets(3));

    // 맵별 그라디언트는 제거했고, 서버 맵 별칭은 한국어 표시 이름으로 변환한다.
    // 화면에 보이는 카드만 검증한다(나머지는 스크롤 밖).
    expect(find.text('미라마'), findsWidgets);
  });
}

class _NoopMatchDetailRepository extends Fake implements MatchDetailRepository {
  @override
  Future<MatchDetail> fetchMatchDetail({
    required MatchSummary summary,
    required String nickname,
    required String platform,
  }) {
    return SynchronousFuture(
      MatchDetail.fromSummary(summary, nickname: nickname),
    );
  }
}

class MockMiramarMapNameStatsRepository extends Fake
    implements PlayerStatsRepository {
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
  }) {
    final modeStats = {
      'ranked': {
        'squad': const GameModeStats(
          roundsPlayed: 10,
          wins: 0,
          top10s: 5,
          losses: 8,
          kills: 15,
          assists: 5,
          damageDealt: 2500.0,
          timeSurvived: 9000.0,
          currentTier: {'tier': 'Gold', 'subTier': 'III'},
          currentRankPoint: 2200,
          bestTier: {'tier': 'Gold', 'subTier': 'I'},
          bestRankPoint: 2400,
          headshotKills: 3,
          longestKill: 350.0,
        ),
      },
    };

    final profile = PlayerStatsProfile(
      nickname: nickname,
      platform: platform,
      seasonId: 'division.bro.official.pc-2024-01',
      kd: 1.5,
      adr: 250.0,
      winRate: 20.0,
      averageRank: 5.0,
      roundsPlayed: 15,
      recentMatches: const ['match-1', 'match-2', 'match-3'],
      matchModes: const {
        'match-1': 'squad',
        'match-2': 'squad',
        'match-3': 'squad',
      },
      seasonsList: const ['division.bro.official.pc-2024-01'],
      updatedAt: DateTime(2026, 7, 7, 12, 0, 0),
      modeStats: modeStats,
    );

    return SynchronousFuture(
      PlayerStatsBundle(
        profile: profile,
        matches: [
          MatchSummary(
            matchId: 'match-1',
            mapName: 'Desert_Main',
            gameMode: 'squad',
            kills: 3,
            damage: 450.0,
            rank: 5,
            isFallback: false,
            createdAt: DateTime.now().subtract(const Duration(minutes: 5)),
          ),
          MatchSummary(
            matchId: 'match-2',
            mapName: 'desert_main',
            gameMode: 'squad',
            kills: 1,
            damage: 150.0,
            rank: 15,
            isFallback: false,
            createdAt: DateTime.now().subtract(const Duration(hours: 3)),
          ),
          MatchSummary(
            matchId: 'match-3',
            mapName: 'Miramar',
            gameMode: 'squad',
            kills: 5,
            damage: 500.0,
            rank: 2,
            isFallback: false,
            createdAt: DateTime.now().subtract(const Duration(hours: 4)),
          ),
        ],
        summaryFallback: false,
      ),
    );
  }
}

class MockRankedStatsSupplementRepository extends Fake
    implements PlayerStatsRepository {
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
  }) {
    final modeStats = {
      'ranked': {
        'squad': const GameModeStats(
          roundsPlayed: 10,
          wins: 2,
          top10s: 5,
          losses: 8,
          kills: 15,
          assists: 5,
          damageDealt: 2500.0,
          timeSurvived: 9000.0,
          currentTier: {'tier': 'Gold', 'subTier': 'III'},
          currentRankPoint: 2200,
          bestTier: {'tier': 'Gold', 'subTier': 'I'},
          bestRankPoint: 2400,
          headshotKills: 3,
          longestKill: 350.0,
        ),
      },
      'normal': {
        'squad': const GameModeStats(
          roundsPlayed: 5,
          wins: 1,
          top10s: 2, // 2 / 5 -> 40.0%
          losses: 4,
          kills: 8,
          assists: 2,
          damageDealt: 1200.0,
          timeSurvived: 4500.0,
          currentTier: null,
          currentRankPoint: 0,
          bestTier: null,
          bestRankPoint: 0,
          headshotKills: 2,
          longestKill: 200.0,
        ),
      },
    };

    final profile = PlayerStatsProfile(
      nickname: nickname,
      platform: platform,
      seasonId: 'division.bro.official.pc-2024-01',
      kd: 1.5,
      adr: 250.0,
      winRate: 20.0,
      averageRank: 5.0,
      roundsPlayed: 15,
      recentMatches: const ['match-1', 'match-2', 'match-3'],
      matchModes: const {
        'match-1': 'squad',
        'match-2': 'squad',
        'match-3': 'squad',
      },
      seasonsList: const ['division.bro.official.pc-2024-01'],
      updatedAt: DateTime(2026, 7, 7, 12, 0, 0),
      modeStats: modeStats,
    );

    return SynchronousFuture(
      PlayerStatsBundle(
        profile: profile,
        matches: [
          MatchSummary(
            matchId: 'match-1',
            mapName: 'Erangel',
            gameMode: 'squad',
            kills: 3,
            damage: 450.0,
            rank: 5, // Top 10
            isFallback: false,
            createdAt: DateTime.now().subtract(const Duration(minutes: 5)),
            headshotKills: 1,
            timeSurvived: 1200.0, // 20 min
          ),
          MatchSummary(
            matchId: 'match-2',
            mapName: 'Miramar',
            gameMode: 'squad',
            kills: 1,
            damage: 150.0,
            rank: 15, // Not Top 10
            isFallback: false,
            createdAt: DateTime.now().subtract(const Duration(hours: 3)),
            headshotKills: 0,
            timeSurvived: 600.0, // 10 min
          ),
          MatchSummary(
            matchId: 'match-3',
            mapName: 'Sanhok',
            gameMode: 'squad',
            kills: 5,
            damage: 500.0,
            rank: 2,
            isFallback: true, // fallback -> 제외됨
            createdAt: DateTime.now().subtract(const Duration(hours: 4)),
            headshotKills: 2,
            timeSurvived: 900.0,
          ),
        ],
        summaryFallback: false,
      ),
    );
  }
}
