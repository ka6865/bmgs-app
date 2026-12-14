import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:bgms_mobile_app/core/network/bgms_api_client.dart';
import 'package:bgms_mobile_app/features/stats/player_stats_models.dart';
import 'package:bgms_mobile_app/features/stats/player_stats_repository.dart';

import '../../support/fake_http_adapter.dart';

class MockBgmsApiClient extends Fake implements BgmsApiClient {
  String? lastNickname;
  String? lastPlatform;
  String? lastSeason;
  bool? lastRefresh;
  bool? lastAutoRefresh;
  @override
  Future<Map<String, dynamic>> fetchPlayer({
    required String nickname,
    required String platform,
    String? season,
    bool refresh = false,
    bool autoRefresh = false,
  }) async {
    lastNickname = nickname;
    lastPlatform = platform;
    lastSeason = season;
    lastRefresh = refresh;
    lastAutoRefresh = autoRefresh;
    return {
      'nickname': nickname,
      'platform': platform,
      'seasonId': season,
      'stats': {},
      'recentMatches': [],
      'matchModes': {},
      'seasonsList': [],
    };
  }
}

void main() {
  group('PlayerStatsRepository Tests', () {
    test(
      'fetchPlayerStats forwards refresh parameter to BgmsApiClient',
      () async {
        final mockClient = MockBgmsApiClient();
        final repository = PlayerStatsRepository(client: mockClient);

        await repository.fetchPlayerStats(
          nickname: 'TestUser',
          platform: 'steam',
          refresh: true,
        );

        expect(mockClient.lastRefresh, isTrue);
        expect(mockClient.lastAutoRefresh, isFalse);
      },
    );

    test('동시 조회와 같은 수집 배치는 한 번만 실행하고 완료 뒤 다시 조회한다', () async {
      final adapter = FakeHttpAdapter()
        ..stub('/api/pubg/player', {
          'nickname': 'Player',
          'platform': 'steam',
          'recentMatches': ['m1'],
        })
        ..stub('/api/pubg/matches-summary', {
          'summaries': {},
          'missingMatchIds': [],
          'ingestedMatchIds': ['m1'],
        });
      final repo = PlayerStatsRepository(
        client: BgmsApiClient(
          baseUrl: 'https://bgms.kr',
          dio: createFakeDio(adapter),
        ),
      );
      Future<PlayerStatsBundle> load() => repo.fetchPlayerStats(
        nickname: 'Player',
        platform: 'steam',
        collect: true,
      );
      final results = await Future.wait([load(), load()]);
      expect(adapter.recordedRequests, hasLength(2));
      expect(results.last.collectionMessage, isNull);
      expect(results.first.historyRevision, 1);
      await load();
      expect(adapter.recordedRequests, hasLength(4));
    });

    test('수집 제한 중 다른 배치도 멈추고 읽기 전용 요약은 유지한다', () async {
      final adapter = FakeHttpAdapter()
        ..stub('/api/pubg/player', {
          'nickname': 'Player',
          'platform': 'steam',
          'recentMatches': ['m1'],
        })
        ..stub('/api/pubg/matches-summary', {}, statusCode: 429);
      final repo = PlayerStatsRepository(
        client: BgmsApiClient(
          baseUrl: 'https://bgms.kr',
          dio: createFakeDio(adapter),
        ),
      );
      Future<PlayerStatsBundle> load(bool collect) => repo.fetchPlayerStats(
        nickname: 'Player',
        platform: 'steam',
        collect: collect,
      );
      expect((await load(true)).summaryError, contains('제한'));
      adapter.stub('/api/pubg/player', {
        'nickname': 'Player',
        'platform': 'steam',
        'recentMatches': ['m2'],
      });
      adapter.stub('/api/pubg/matches-summary', {
        'summaries': {
          'm2': {'kills': 0},
        },
      });
      expect((await load(true)).summaryError, contains('제한'));
      expect((await load(false)).matches.single.kills, 0);
      expect(adapter.recordedRequests, hasLength(5));
    });

    test('새로고침 제한은 저장 이력 조회와 다른 플랫폼을 막지 않는다', () async {
      final adapter = FakeHttpAdapter()
        ..stub('/api/pubg/player', {}, statusCode: 429);
      final repo = PlayerStatsRepository(
        client: BgmsApiClient(
          baseUrl: 'https://bgms.kr',
          dio: createFakeDio(adapter),
        ),
      );
      Future<PlayerStatsBundle> load(String platform, bool refresh) =>
          repo.fetchPlayerStats(
            nickname: 'Player',
            platform: platform,
            refresh: refresh,
          );
      await expectLater(
        load('steam', true),
        throwsA(isA<PlayerStatsException>()),
      );
      adapter.stub('/api/pubg/player', {'nickname': 'Player'});
      await expectLater(
        load('steam', true),
        throwsA(
          isA<PlayerStatsException>().having(
            (e) => e.retryAfter,
            '대기 시간',
            isNotNull,
          ),
        ),
      );
      await load('steam', false);
      await load('kakao', true);
      expect(adapter.recordedRequests, hasLength(3));
    });

    test('웹처럼 새로고침 전에는 자동 갱신 없이 DB만 읽는다', () async {
      final client = MockBgmsApiClient();
      final repository = PlayerStatsRepository(client: client);
      await repository.fetchPlayerStats(nickname: 'Player', platform: 'steam');
      expect(client.lastAutoRefresh, isFalse);
      await repository.fetchPlayerStats(
        nickname: 'Player',
        platform: 'steam',
        includeSummaries: false,
      );
      expect(client.lastAutoRefresh, isFalse);
      await repository.fetchPlayerStats(
        nickname: 'Player',
        platform: 'steam',
        season: 'division.bro.official.pc-2018-41',
      );
      expect(client.lastAutoRefresh, isFalse);
    });

    test('시즌을 먼저 게시하고 최근 20경기 밖의 발견 ID와 다음 묶음도 중복 없이 수집한다', () async {
      final ids = List.generate(24, (i) => 'm$i');
      final adapter = FakeHttpAdapter()
        ..stub('/api/pubg/player', {
          'nickname': 'Player',
          'platform': 'steam',
          'recentMatches': ids.take(20).toList(),
          'collectionMatchIds': [...ids, 'steam:m1', ''],
        })
        ..stub('/api/pubg/matches-summary', {
          'summaries': {
            for (final id in ids.take(19)) id: {'kills': 0},
          },
          'nextMatchIds': ['m19', 'other'],
          'missingMatchIds': ['m19'],
          'ingestedMatchIds': ['m1'],
        });
      final repo = PlayerStatsRepository(
        client: BgmsApiClient(
          baseUrl: 'https://bgms.kr',
          dio: createFakeDio(adapter),
        ),
      );
      final progress = <int>[];
      final result = await repo.fetchPlayerStats(
        nickname: 'Player',
        platform: 'steam',
        refresh: true,
        collect: true,
        onProgress: (bundle) {
          progress.add(bundle.matches.length);
          if (progress.length == 2) {
            adapter.stub('/api/pubg/matches-summary', {
              'summaries': {
                for (final id in ids.skip(19)) id: {'kills': 2},
              },
            });
          }
          return true;
        },
      );
      expect(progress, [0, 19]);
      expect(result.historyRevision, 1);
      expect(result.summaryFallback, isFalse);
      expect(result.matches.last.kills, 2);
      expect(result.matches.length, 20);
      expect(adapter.recordedRequests.length, 3);
      expect(
        adapter.recordedRequests.last.data['matchIds'],
        ids.skip(19).toList(),
      );
      expect(adapter.recordedRequests.last.data['collect'], isTrue);
    });

    test('수집 중단이면 성공한 기록을 유지하고 추가 요청을 보내지 않는다', () async {
      final adapter = FakeHttpAdapter()
        ..stub('/api/pubg/player', {
          'nickname': 'Player',
          'platform': 'steam',
          'recentMatches': ['m1', 'm2'],
        })
        ..stub('/api/pubg/matches-summary', {
          'summaries': {
            'm1': {'kills': 2},
          },
          'collectionStopped': true,
          'nextMatchIds': ['m2'],
        });
      final repo = PlayerStatsRepository(
        client: BgmsApiClient(
          baseUrl: 'https://bgms.kr',
          dio: createFakeDio(adapter),
        ),
      );
      final bundle = await repo.fetchPlayerStats(
        nickname: 'Player',
        platform: 'steam',
        collect: true,
      );
      expect(bundle.matches.first.kills, 2);
      expect(bundle.summaryError, contains('중단'));
      expect(adapter.recordedRequests.length, 2);
    });

    test('홈은 다섯 경기만 읽으며 자동 수집하지 않는다', () async {
      final adapter = FakeHttpAdapter()
        ..stub('/api/pubg/player', {
          'nickname': 'Player',
          'platform': 'steam',
          'syncStatus': 'saved',
          'recentMatches': List.generate(6, (i) => 'm$i'),
        })
        ..stub('/api/pubg/matches-summary', {'summaries': {}});
      final repo = PlayerStatsRepository(
        client: BgmsApiClient(
          baseUrl: 'https://bgms.kr',
          dio: createFakeDio(adapter),
        ),
      );
      await repo.fetchPlayerStats(
        nickname: 'Player',
        platform: 'steam',
        summaryLimit: 5,
      );
      expect(adapter.recordedRequests.length, 2);
      expect(adapter.recordedRequests.last.data['collect'], isFalse);
      expect(adapter.recordedRequests.last.data['matchIds'], hasLength(5));
    });

    test('요약 API 503은 시즌 전적을 유지하고 상세 자동 조회 없이 fallback을 표시한다', () async {
      final playerJson = Map<String, dynamic>.from(
        jsonDecode(
              File('test/fixtures/player_response.json').readAsStringSync(),
            )
            as Map,
      );
      final expectedProfile = PlayerStatsProfile.fromJson(playerJson);
      final adapter = FakeHttpAdapter()
        ..stub('/api/pubg/player', playerJson)
        ..stub('/api/pubg/matches-summary', {
          'error': '요약 서버가 일시적으로 응답하지 않습니다.',
          'diagnostic': 'internal server trace',
        }, statusCode: 503);
      final repository = PlayerStatsRepository(
        client: BgmsApiClient(
          baseUrl: 'https://bgms.kr',
          dio: createFakeDio(adapter),
        ),
      );

      final bundle = await repository.fetchPlayerStats(
        nickname: 'TGLTN',
        platform: 'steam',
      );

      expect(bundle.profile.nickname, expectedProfile.nickname);
      expect(bundle.profile.roundsPlayed, expectedProfile.roundsPlayed);
      expect(bundle.profile.adr, expectedProfile.adr);
      expect(bundle.profile.seasonId, expectedProfile.seasonId);
      expect(
        bundle.matches.map((match) => match.matchId),
        expectedProfile.recentMatches.take(20),
      );
      expect(bundle.matches, isNotEmpty);
      expect(bundle.matches.every((match) => match.isFallback), isTrue);
      expect(bundle.summaryFallback, isTrue);
      expect(bundle.summaryError, '요약 서버가 일시적으로 응답하지 않습니다.');
      expect(adapter.requestedPaths.map((path) => Uri.parse(path).path), [
        '/api/pubg/player',
        '/api/pubg/matches-summary',
      ]);
    });
  });
}
