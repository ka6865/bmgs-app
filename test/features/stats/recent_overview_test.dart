import 'dart:convert';
import 'dart:io';

import 'package:bgms_mobile_app/features/stats/player_stats_models.dart';
import 'package:bgms_mobile_app/features/stats/recent_overview.dart';
import 'package:flutter_test/flutter_test.dart';

MatchSummary _match(
  String id, {
  required DateTime at,
  int? rank = 10,
  double? damage = 100,
  int? kills = 1,
  String map = 'Baltic_Main',
  String matchType = 'official',
  String gameMode = 'squad',
  List<String> teammates = const [],
  String? killer,
  bool bot = false,
}) => MatchSummary(
  matchId: id,
  mapName: map,
  gameMode: gameMode,
  kills: kills,
  damage: damage,
  rank: rank,
  isFallback: false,
  createdAt: at,
  matchType: matchType,
  teammateNames: teammates,
  death: killer == null
      ? null
      : MatchDeath(
          timeMs: 60000,
          type: 'outfought',
          killer: killer,
          killerIsBot: bot,
        ),
);

void main() {
  test('운영 경기 요약의 사망 판정과 팀원을 읽는다', () {
    final json =
        jsonDecode(
              File(
                'test/fixtures/matches_summary_death_response.json',
              ).readAsStringSync(),
            )
            as Map<String, dynamic>;
    final matches = [
      for (final row
          in (json['summaries'] as List).cast<Map<String, dynamic>>())
        MatchSummary.fromJson(row['matchId'] as String, row),
    ];
    final withDeath = matches.firstWhere(
      (m) => m.matchId == '153cf21f-50b9-413e-b3c5-fc2d68c91ccc',
    );
    expect(withDeath.death?.killer, 'Koqi973hotu');
    expect(withDeath.death?.typeLabel, '다른 팀 개입');
    expect(withDeath.death?.clock, '19:05');
    expect(withDeath.death?.weapon, 'WeapUMP_C');
    expect(withDeath.teammateNames, ['MiaeQ_Q', 'da_young_m', 'ckadmfdls__']);
    expect(matches.where((m) => m.death != null), hasLength(13));
    // 운영 데이터로 세 요약이 모두 계산된다.
    expect(buildRecentMapOverview(matches), isNotEmpty);
    expect(buildRecentTeammateOverview(matches), isNotEmpty);
    expect(buildRecentSession(matches), isNotNull);
  });

  test('맵별 성적은 관측되지 않은 값과 TDM을 빼고 경기 수 순으로 정렬한다', () {
    final t = DateTime.utc(2026, 12, 1);
    final rows = buildRecentMapOverview([
      _match('a', at: t, rank: 1, damage: 300),
      _match('b', at: t, rank: 11, damage: 100),
      _match('c', at: t, map: 'Desert_Main', rank: 5, damage: 200),
      _match('d', at: t, rank: null),
      _match('e', at: t, gameMode: 'tdm', map: 'Baltic_Main'),
      _match('f', at: t, matchType: 'unknown'),
    ]);
    expect(rows.map((r) => r.mapName), ['에란겔', '미라마']);
    expect(rows.first.games, 2);
    expect(rows.first.averageRank, 6);
    expect(rows.first.top10Rate, 0.5);
    expect(rows.first.averageDamage, 200);
  });

  test('팀원은 2경기 이상만, 대소문자를 합쳐 센다', () {
    final t = DateTime.utc(2026, 12, 1);
    final rows = buildRecentTeammateOverview([
      _match('a', at: t, rank: 2, teammates: ['Alpha', 'Solo']),
      _match('b', at: t, rank: 4, teammates: ['alpha']),
      _match('c', at: t, rank: null, teammates: ['ALPHA']),
    ]);
    expect(rows, hasLength(1));
    expect(rows.single.name, 'Alpha');
    expect(rows.single.games, 3);
    expect(rows.single.averageRank, 3);
  });

  test('세션은 1시간 넘게 벌어지면 끊고 가장 최근 묶음을 요약한다', () {
    final t = DateTime.utc(2026, 12, 1, 10);
    final session = buildRecentSession([
      _match('new2', at: t.add(const Duration(minutes: 90)), rank: 1, kills: 4),
      _match('new1', at: t.add(const Duration(minutes: 61)), rank: 7, kills: 2),
      _match('old', at: t, kills: 9),
    ])!;
    expect(session.games, 2);
    expect(session.sessionCount, 2);
    expect(session.killsByMatch, [2, 4]);
    expect(session.wins, 1);
    expect(session.bestRank, 1);
  });

  test('같은 사람에게 두 번째 사망부터 순번을 붙이고 봇은 세지 않는다', () {
    final t = DateTime.utc(2026, 12, 1);
    final ordinals = buildRepeatKillerOrdinals([
      _match('3', at: t.add(const Duration(hours: 2)), killer: 'enemy'),
      _match('1', at: t, killer: 'Enemy'),
      _match(
        '2',
        at: t.add(const Duration(hours: 1)),
        killer: 'bot',
        bot: true,
      ),
      _match(
        '4',
        at: t.add(const Duration(hours: 3)),
        killer: 'bot',
        bot: true,
      ),
    ]);
    expect(ordinals, {'3': 2});
  });

  test('경기 종류를 웹과 같은 순서로 분류한다', () {
    final t = DateTime.utc(2026, 12, 1);
    MatchQueue q(String type, [String mode = 'squad']) =>
        _match('x', at: t, matchType: type, gameMode: mode).queue;
    expect(q('official'), MatchQueue.normal);
    expect(q('competitive'), MatchQueue.ranked);
    expect(q('airoyale'), MatchQueue.casual);
    expect(q('competitive', 'squad-ai'), MatchQueue.casual);
    expect(q('seasonal'), MatchQueue.casual);
    expect(q('official', 'tdm'), MatchQueue.tdm);
    expect(q('event', 'mordor-fpp'), MatchQueue.demolition);
    expect(q('official', 'squad-fpp'), MatchQueue.normal);
    expect(
      _match('x', at: t, map: 'Hacienda_M_Main', gameMode: 'squad-fpp').queue,
      MatchQueue.demolition,
    );
    expect(q('event', 'ibr'), MatchQueue.ibr);
    expect(q('event'), MatchQueue.arcade);
    expect(q('airoyale', 'mordor-fpp'), MatchQueue.casual);
    expect(q('unknown'), MatchQueue.unknown);
    expect(q('unavailable'), MatchQueue.unavailable);
  });
}
