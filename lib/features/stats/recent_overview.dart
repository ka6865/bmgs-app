import '../maps/map_models.dart';
import 'player_stats_models.dart';

// 웹 lib/stats/recent*Overview.ts, repeatKillerDeaths.ts를 옮긴 계산.
// 모두 최근 20경기 요약(PlayerStatsBundle.matches)과 같은 경기 집합을 쓴다.

const _recentLimit = 20;
const _overviewLimit = 5;
const sessionGap = Duration(hours: 1);

/// 배틀로얄 기록만 남긴다. TDM·모드 미확인·요약 없는 경기는 집계하지 않는다.
List<MatchSummary> selectRecentMatches(List<MatchSummary> matches) {
  final seen = <String>{};
  return matches
      .where((match) => seen.add(match.matchId))
      .take(_recentLimit)
      .where((match) {
        if (match.isFallback) return false;
        final type = match.matchType?.trim().toLowerCase() ?? '';
        if (type.isEmpty || type == 'unknown' || type == 'unavailable') {
          return false;
        }
        return !match.gameMode.toLowerCase().contains('tdm') &&
            !bgmsMapDisplayName(match.mapName).contains('TDM');
      })
      .toList();
}

bool _isBattleRoyaleMap(String name) =>
    name != '맵 정보 없음' && name != '훈련장' && !name.contains('TDM');

class RecentMapRow {
  const RecentMapRow({
    required this.mapName,
    required this.games,
    required this.averageRank,
    required this.top10Rate,
    required this.averageDamage,
  });

  final String mapName;
  final int games;
  final double averageRank;
  final double top10Rate;
  final double averageDamage;
}

/// 맵별 성적. 순위·피해가 관측되지 않은 경기는 0으로 채우지 않고 뺀다.
List<RecentMapRow> buildRecentMapOverview(List<MatchSummary> matches) {
  final groups = <String, List<MatchSummary>>{};
  for (final match in selectRecentMatches(matches)) {
    final name = bgmsMapDisplayName(match.mapName);
    final rank = match.rank;
    final damage = match.damage;
    if (!_isBattleRoyaleMap(name) || rank == null || rank < 1) continue;
    if (damage == null || damage < 0) continue;
    groups.putIfAbsent(name, () => []).add(match);
  }
  final rows =
      groups.entries.map((entry) {
        final games = entry.value;
        return RecentMapRow(
          mapName: entry.key,
          games: games.length,
          averageRank:
              games.fold<int>(0, (sum, m) => sum + m.rank!) / games.length,
          top10Rate: games.where((m) => m.rank! <= 10).length / games.length,
          averageDamage:
              games.fold<double>(0, (sum, m) => sum + m.damage!) / games.length,
        );
      }).toList()..sort(
        (a, b) => b.games != a.games
            ? b.games - a.games
            : a.mapName.compareTo(b.mapName),
      );
  return rows.take(_overviewLimit).toList();
}

class RecentTeammateRow {
  const RecentTeammateRow({
    required this.name,
    required this.games,
    this.averageRank,
  });

  final String name;
  final int games;
  final double? averageRank;
}

/// 2경기 이상 같은 팀이었던 공개 참가자.
List<RecentTeammateRow> buildRecentTeammateOverview(
  List<MatchSummary> matches,
) {
  final groups =
      <String, ({String name, int games, int rankSum, int ranked})>{};
  for (final match in selectRecentMatches(matches)) {
    final rank = match.rank != null && match.rank! >= 1 ? match.rank : null;
    final names = {for (final name in match.teammateNames) name.trim()}
      ..removeWhere((name) => name.isEmpty);
    for (final name in names) {
      final key = name.toLowerCase();
      final prev = groups[key];
      groups[key] = (
        name: prev?.name ?? name,
        games: (prev?.games ?? 0) + 1,
        rankSum: (prev?.rankSum ?? 0) + (rank ?? 0),
        ranked: (prev?.ranked ?? 0) + (rank == null ? 0 : 1),
      );
    }
  }
  final rows = groups.entries.where((entry) => entry.value.games >= 2).toList()
    ..sort(
      (a, b) => b.value.games != a.value.games
          ? b.value.games - a.value.games
          : a.key.compareTo(b.key),
    );
  return rows
      .take(_overviewLimit)
      .map(
        (entry) => RecentTeammateRow(
          name: entry.value.name,
          games: entry.value.games,
          averageRank: entry.value.ranked == 0
              ? null
              : entry.value.rankSum / entry.value.ranked,
        ),
      )
      .toList();
}

class RecentSession {
  const RecentSession({
    required this.startedAt,
    required this.games,
    required this.wins,
    required this.kills,
    required this.averageDamage,
    required this.bestRank,
    required this.killsByMatch,
    required this.teammates,
    required this.sessionCount,
  });

  final DateTime startedAt;
  final int games;
  final int wins;
  final int kills;
  final int averageDamage;
  final int? bestRank;

  /// 세션 안 경기별 킬, 오래된 경기부터.
  final List<int> killsByMatch;
  final List<({String name, int games})> teammates;

  /// 최근 20경기 안의 세션 수.
  final int sessionCount;
}

/// 앞 경기 시작과 1시간 넘게 벌어지면 다른 세션으로 보고, 가장 최근 세션을 요약한다.
RecentSession? buildRecentSession(List<MatchSummary> matches) {
  final timed =
      selectRecentMatches(
          matches,
        ).where((match) => match.createdAt != null).toList()
        ..sort((a, b) => a.createdAt!.compareTo(b.createdAt!));
  if (timed.isEmpty) return null;
  final sessions = <List<MatchSummary>>[];
  for (final match in timed) {
    final current = sessions.isEmpty ? null : sessions.last;
    if (current != null &&
        match.createdAt!.difference(current.last.createdAt!) <= sessionGap) {
      current.add(match);
    } else {
      sessions.add([match]);
    }
  }
  final latest = sessions.last;
  final ranks = latest
      .map((match) => match.rank)
      .whereType<int>()
      .where((rank) => rank >= 1)
      .toList();
  final killsByMatch = [
    for (final match in latest) (match.kills ?? 0) < 0 ? 0 : match.kills ?? 0,
  ];
  final damage = latest.fold<double>(
    0,
    (sum, match) => sum + ((match.damage ?? 0) < 0 ? 0 : match.damage ?? 0),
  );
  final teammateGames = <String, ({String name, int games})>{};
  for (final match in latest) {
    for (final name in {for (final n in match.teammateNames) n.trim()}) {
      if (name.isEmpty) continue;
      final key = name.toLowerCase();
      final prev = teammateGames[key];
      teammateGames[key] = (
        name: prev?.name ?? name,
        games: (prev?.games ?? 0) + 1,
      );
    }
  }
  final teammates = teammateGames.values.where((row) => row.games >= 2).toList()
    ..sort(
      (a, b) =>
          b.games != a.games ? b.games - a.games : a.name.compareTo(b.name),
    );
  return RecentSession(
    startedAt: latest.first.createdAt!,
    games: latest.length,
    wins: ranks.where((rank) => rank == 1).length,
    kills: killsByMatch.fold(0, (sum, value) => sum + value),
    averageDamage: (damage / latest.length).round(),
    bestRank: ranks.isEmpty ? null : ranks.reduce((a, b) => a < b ? a : b),
    killsByMatch: killsByMatch,
    teammates: teammates.take(4).toList(),
    sessionCount: sessions.length,
  );
}

/// 같은 사람(봇 제외)에게 죽은 경기마다 몇 번째 사망인지. 2번째부터만 담는다.
/// shortcut: 지금 화면에 불러온 경기 안에서만 센다(웹과 같음). 기간 전체 집계가 필요하면 서버 교전 기록으로 옮긴다.
Map<String, int> buildRepeatKillerOrdinals(List<MatchSummary> matches) {
  final deaths =
      matches
          .where(
            (match) =>
                match.death?.killer != null && match.death?.killerIsBot != true,
          )
          .toList()
        ..sort(
          (a, b) => (a.createdAt ?? DateTime(0)).compareTo(
            b.createdAt ?? DateTime(0),
          ),
        );
  final seen = <String, int>{};
  final ordinals = <String, int>{};
  for (final match in deaths) {
    final key = match.death!.killer!.toLowerCase();
    final count = (seen[key] ?? 0) + 1;
    seen[key] = count;
    if (count >= 2) ordinals[match.matchId] = count;
  }
  return ordinals;
}
