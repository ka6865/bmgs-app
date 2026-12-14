import 'package:bgms_mobile_app/features/stats/ai_coaching_card.dart';
import 'package:bgms_mobile_app/features/stats/ai_coaching_models.dart';
import 'package:bgms_mobile_app/features/stats/ai_coaching_repository.dart';
import 'package:bgms_mobile_app/features/stats/player_stats_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _V2Repository extends AiCoachingRepository {
  @override
  Future<AiCoachingSummary> summarize({
    required PlayerStatsProfile profile,
    required List<MatchSummary> matches,
    bool allowRemote = true,
  }) async => AiCoachingSummary.fromJson({
    'schemaVersion': 2,
    'signature': '경기 코치',
    'signatureSub': '확인한 경기의 사실과 해석',
    'finalVerdict': '교전 위치를 점검하세요',
    'cards': [
      {
        'topicId': 'firepower',
        'topic': '화력',
        'question': '화력은 어떤가?',
        'context': {
          'gameMode': 'squad-fpp',
          'matchType': 'competitive',
          'userMatchCount': 3,
        },
        'evidenceIds': ['damage'],
        'evidence': [
          {
            'id': 'damage',
            'label': '평균 화력',
            'userValue': '240',
            'status': 'user_only',
          },
        ],
        'analysisStatus': 'ready',
        'kindOpinion': '엄폐를 확보하세요',
      },
    ],
    'actionItems': [
      {'title': '위치 점검', 'desc': '다음 경기에서 엄폐를 확인하세요'},
    ],
  });
}

void main() {
  testWidgets('성향 집계는 미확인과 아케이드를 제외하고 요청 대상과 구분한다', (tester) async {
    final ids = List.generate(7, (i) => 'id$i');
    final bundle = PlayerStatsBundle(
      profile: PlayerStatsProfile.fromJson({
        'nickname': 'sample',
        'platform': 'steam',
        'recentMatches': ids,
      }),
      matches: [
        for (final id in ids.take(6))
          MatchSummary.fromJson(id, {
            'matchType': id == 'id5' ? 'arcade' : 'competitive',
            'rank': 3,
            'damage': 120,
          }),
      ],
      summaryFallback: true,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AiCoachingCard(bundle: bundle)),
      ),
    );
    expect(find.textContaining('5경기 중 Top 10 5회'), findsOneWidget);
    expect(find.text('AI 요청 대상 7경기 · 요약 6개'), findsOneWidget);
  });

  testWidgets('v2 카드와 함께 부제·질문·추천 액션도 표시한다', (tester) async {
    final bundle = PlayerStatsBundle(
      profile: PlayerStatsProfile.fromJson({
        'nickname': 'tester',
        'platform': 'steam',
        'recentMatches': ['m1'],
      }),
      matches: const [],
      summaryFallback: false,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AiCoachingCard(bundle: bundle, repository: _V2Repository()),
          ),
        ),
      ),
    );
    await tester.tap(find.text('최근 경기 AI 코칭 받기'));
    await tester.pumpAndSettle();
    expect(find.text('확인한 경기의 사실과 해석'), findsOneWidget);
    expect(find.text('화력은 어떤가?'), findsOneWidget);
    expect(find.text('추천 액션'), findsOneWidget);
    expect(find.text('위치 점검 - 다음 경기에서 엄폐를 확인하세요'), findsOneWidget);
    expect(find.text('평균 화력'), findsOneWidget);
    expect(find.text('240'), findsOneWidget);
  });

  test('판정은 비교 가능하고 해석이 끝난 카드에서만 쓴다', () {
    Map<String, dynamic> card(String dataStatus, String analysisStatus) => {
      'topicId': 'duel',
      'topic': '1:1 결정력',
      'context': {'gameMode': 'squad', 'matchType': 'official'},
      'evidenceIds': <String>[],
      'evidence': <Map<String, dynamic>>[],
      'dataStatus': dataStatus,
      'analysisStatus': analysisStatus,
      'winner': 'spicy',
      'counterOpinion': ' 그래도 마무리는 좋았어요 ',
      'scene': {'matchId': 'm1', 'clock': '12:30', 'text': '최근 2번째 에란겔 5위'},
    };
    final ready = AiCoachingFactCard.parseList([
      card('comparable', 'ready'),
    ]).single;
    expect(ready.winner, 'spicy');
    expect(ready.counterOpinion, '그래도 마무리는 좋았어요');
    expect(ready.sceneText, '최근 2번째 에란겔 5위');
    expect(
      AiCoachingFactCard.parseList([card('user_only', 'ready')]).single.winner,
      isNull,
    );
    expect(
      AiCoachingFactCard.parseList([
        card('comparable', 'pending'),
      ]).single.winner,
      isNull,
    );
  });
}
