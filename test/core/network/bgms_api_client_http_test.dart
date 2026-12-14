import 'package:bgms_mobile_app/core/network/api_exception.dart';
import 'package:bgms_mobile_app/core/network/bgms_api_client.dart';
import 'package:bgms_mobile_app/features/board/board_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http_adapter.dart';

void main() {
  late FakeHttpAdapter adapter;

  setUp(() {
    adapter = FakeHttpAdapter();
  });

  BgmsApiClient buildClient({AuthTokenProvider? authTokenProvider}) {
    return BgmsApiClient(
      baseUrl: 'https://bgms.kr',
      dio: createFakeDio(adapter),
      authTokenProvider: authTokenProvider,
    );
  }

  test('정상 JSON 응답을 맵으로 돌려준다', () async {
    adapter.stub('/api/pubg/player', {'nickname': 'tester'});

    final json = await buildClient().fetchPlayer(
      nickname: 'tester',
      platform: 'steam',
    );

    expect(json['nickname'], 'tester');
  });

  test('최신 갱신은 서버 실행 시간을 기다리고 캐시 조회는 기본 시간을 사용한다', () async {
    adapter.stub('/api/pubg/player', {'nickname': 'KangHeeSung_'});
    final client = buildClient();
    await client.fetchPlayer(nickname: 'KangHeeSung_', platform: 'steam');
    await client.fetchPlayer(
      nickname: 'KangHeeSung_',
      platform: 'steam',
      autoRefresh: true,
    );
    expect(
      adapter.recordedRequests.first.receiveTimeout,
      BgmsApiClient.receiveTimeout,
    );
    expect(
      adapter.recordedRequests.last.receiveTimeout,
      const Duration(seconds: 40),
    );
    expect(
      adapter.recordedRequests.last.uri.queryParameters['refresh'],
      'auto',
    );
  });

  test('요약 조회와 계정별 경기 수집 요청을 구분한다', () async {
    adapter.stub('/api/pubg/matches-summary', {'summaries': {}});
    adapter.stub('/api/pubg/player/matches', {
      'collection': {'saved': 1},
    });
    final client = buildClient();
    await client.fetchMatchesSummary(
      matchIds: ['m'],
      nickname: 'MiaeQ_Q',
      platform: 'steam',
    );
    await client.collectPlayerMatches(nickname: 'MiaeQ_Q', platform: 'steam');
    expect(adapter.recordedRequests.first.data, {
      'matchIds': ['m'],
      'nickname': 'MiaeQ_Q',
      'platform': 'steam',
      'collect': false,
    });
    expect(adapter.recordedRequests.last.method, 'POST');
    expect(adapter.recordedRequests.last.data, {
      'nickname': 'MiaeQ_Q',
      'platform': 'steam',
    });
  });

  test('게시글 강제 갱신은 서버 캐시를 우회하는 refresh 계약을 전달한다', () async {
    adapter.stub('/api/mobile/board/posts/42', {
      'id': 42,
      'title': '테스트 게시글',
      'comments': [],
    });
    final repository = BoardRepository(client: buildClient());
    await repository.fetchPost(42);
    await repository.fetchPost(42, refresh: true);

    expect(Uri.parse(adapter.requestedPaths.first).queryParameters, isEmpty);
    expect(
      Uri.parse(adapter.requestedPaths.last).queryParameters['refresh'],
      '1',
    );
  });

  test('404 응답을 notFound ApiException으로 정규화한다', () async {
    adapter.stub('/api/rankings', {'error': '아직 준비되지 않았습니다.'}, statusCode: 404);

    await expectLater(
      buildClient().fetchRankings(tab: 'damage'),
      throwsA(
        isA<ApiException>()
            .having((e) => e.kind, 'kind', ApiErrorKind.notFound)
            .having((e) => e.message, 'message', '아직 준비되지 않았습니다.'),
      ),
    );
  });

  test('500 응답은 재시도 가능한 server 오류가 된다', () async {
    adapter.stub('/api/maps/Erangel/markers', {}, statusCode: 500);

    await expectLater(
      buildClient().fetchMapMarkers(mapId: 'Erangel'),
      throwsA(
        isA<ApiException>()
            .having((e) => e.kind, 'kind', ApiErrorKind.server)
            .having((e) => e.isRetryable, 'isRetryable', isTrue),
      ),
    );
  });

  test('AI 요약은 토큰이 없으면 호출 전에 unauthorized로 끊는다', () async {
    await expectLater(
      buildClient().fetchAiSummary(
        matchIds: const ['m1'],
        nickname: 'tester',
        platform: 'steam',
      ),
      throwsA(
        isA<ApiException>().having(
          (e) => e.kind,
          'kind',
          ApiErrorKind.unauthorized,
        ),
      ),
    );
    expect(adapter.requestedPaths, isEmpty);
  });

  test('AI 요약은 authTokenProvider의 토큰으로 호출한다', () async {
    adapter.stub('/api/pubg/ai-summary', '{"advice":"근거리 교전을 줄이세요"}');

    final summary =
        await buildClient(
          authTokenProvider: () async => 'token-abc',
        ).fetchAiSummary(
          matchIds: const ['m1'],
          nickname: 'tester',
          platform: 'steam',
        );

    expect(summary, contains('근거리 교전'));
    expect(adapter.requestedPaths.single, contains('/api/pubg/ai-summary'));
  });

  test('명시 토큰이 authTokenProvider보다 우선한다', () async {
    adapter.stub('/api/pubg/ai-summary', '{}');

    await buildClient(authTokenProvider: () async => null).fetchAiSummary(
      matchIds: const ['m1'],
      nickname: 'tester',
      platform: 'steam',
      accessToken: 'explicit-token',
    );

    expect(adapter.requestedPaths, hasLength(1));
  });

  test('JSON 객체가 아닌 응답은 parse 오류로 처리한다', () async {
    adapter.stub('/api/pubg/player', '[1, 2, 3]');

    await expectLater(
      buildClient().fetchPlayer(nickname: 'tester', platform: 'steam'),
      throwsA(
        isA<ApiException>().having((e) => e.kind, 'kind', ApiErrorKind.parse),
      ),
    );
  });

  test('suggest 응답에서 닉네임과 플랫폼을 추출한다', () async {
    adapter.stub('/api/pubg/suggest', {
      'suggestions': [
        {'nickname': 'alpha', 'platform': 'kakao'},
        {'name': 'beta'},
        'gamma',
        {'nickname': '  '},
      ],
    });

    final suggestions = await buildClient().fetchSuggestions('a');

    expect(suggestions.map((s) => s.nickname), ['alpha', 'beta', 'gamma']);
    // platform이 없거나 문자열 항목이면 steam으로 채운다.
    expect(suggestions.map((s) => s.platform), ['kakao', 'steam', 'steam']);
  });

  test('맵 카테고리 설정을 파싱한다', () async {
    adapter.stub('/api/maps/settings', {
      'mapCategories': {
        'Erangel': ['Garage', 'Esports', 'SecretRoom'],
        'Taego': ['Garage', ' Porter ', ''],
        'Broken': 'not-a-list',
        'Empty': <String>[],
      },
    });

    final categories = await buildClient().fetchMapCategories();

    expect(categories['Erangel'], ['Garage', 'Esports', 'SecretRoom']);
    // 공백은 정리하고 빈 항목은 제외한다.
    expect(categories['Taego'], ['Garage', 'Porter']);
    // 배열이 아니거나 비어 있으면 키를 만들지 않는다.
    expect(categories.containsKey('Broken'), isFalse);
    expect(categories.containsKey('Empty'), isFalse);
  });

  test('mapCategories가 없으면 빈 맵을 준다', () async {
    adapter.stub('/api/maps/settings', {'success': true});

    expect(await buildClient().fetchMapCategories(), isEmpty);
  });

  test('전적 목록 아케이드 필터와 꿀자리 조건을 쿼리로 보낸다', () async {
    adapter.stub('/api/pubg/player/matches', {'matches': []});
    adapter.stub('/api/pubg/hold-spots', <String, dynamic>{});
    final client = buildClient();
    await client.fetchPlayerMatches(
      nickname: 'MiaeQ_Q',
      platform: 'steam',
      filter: 'arcade',
    );
    await client.fetchHoldSpots(map: 'Sanhok', size: 2, mode: 'competitive');
    expect(adapter.requestedPaths, [
      contains('filter=arcade'),
      endsWith('/api/pubg/hold-spots?map=sanhok&size=2&mode=competitive'),
    ]);
  });
}
