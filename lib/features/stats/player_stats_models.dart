/// `division.bro.official.pc-2018-42` 형태의 시즌 ID를 `시즌 42`로 표기한다.
///
/// 웹의 `Season ${id.split('-').pop()}` 규칙과 같은 번호를 사용한다.
/// 번호를 해석할 수 없으면 원본 ID를 그대로 보여준다.
String seasonLabel(String seasonId) {
  final trimmed = seasonId.trim();
  if (trimmed.isEmpty) return '기본 시즌';
  final number = int.tryParse(trimmed.split('-').last);
  if (number == null) return trimmed;
  return '시즌 $number';
}

int? _positiveIntOrNull(Object? value) {
  final parsed = value is num
      ? value.toInt()
      : int.tryParse(value?.toString() ?? '');
  return parsed != null && parsed > 0 ? parsed : null;
}

class GameModeStats {
  const GameModeStats({
    required this.roundsPlayed,
    required this.wins,
    required this.top10s,
    required this.losses,
    required this.kills,
    required this.assists,
    required this.damageDealt,
    required this.timeSurvived,
    required this.currentTier,
    required this.currentRankPoint,
    required this.bestTier,
    required this.bestRankPoint,
    required this.headshotKills,
    required this.longestKill,
  });

  final int roundsPlayed;
  final int wins;
  final int top10s;
  final int losses;
  final int kills;
  final int assists;
  final double damageDealt;
  final double timeSurvived;
  final Map<String, dynamic>? currentTier;
  final int currentRankPoint;
  final Map<String, dynamic>? bestTier;
  final int bestRankPoint;
  final int headshotKills;
  final double longestKill;

  double get kd => losses > 0 ? kills / losses : kills.toDouble();
  double get kda =>
      losses > 0 ? (kills + assists) / losses : (kills + assists).toDouble();
  double get adr => roundsPlayed > 0 ? damageDealt / roundsPlayed : 0.0;
  double get winRate => roundsPlayed > 0 ? (wins / roundsPlayed) * 100.0 : 0.0;
  double get top10Rate =>
      roundsPlayed > 0 ? (top10s / roundsPlayed) * 100.0 : 0.0;

  String get currentTierName {
    if (currentTier == null) return 'Unranked';
    final tier = currentTier!['tier']?.toString() ?? 'Unranked';
    final sub = currentTier!['subTier']?.toString() ?? '';
    return sub.isEmpty ? tier : '$tier $sub';
  }

  static GameModeStats fromJson(Map<String, dynamic> json) {
    final roundsPlayed = _asInt(json['roundsPlayed']);

    // 경쟁전(ranked) 응답은 top10s/timeSurvived 대신 top10Ratio(0~1)와
    // avgSurvivalTime(라운드당 초)을 내려준다. 일반전과 동일한 지표로 환산한다.
    final top10s = json['top10s'] != null
        ? _asInt(json['top10s'])
        : (_asDouble(json['top10Ratio']) * roundsPlayed).round();
    final timeSurvived = json['timeSurvived'] != null
        ? _asDouble(json['timeSurvived'])
        : _asDouble(json['avgSurvivalTime']) * roundsPlayed;

    return GameModeStats(
      roundsPlayed: roundsPlayed,
      wins: _asInt(json['wins']),
      top10s: top10s,
      losses: _asInt(json['losses'] ?? json['deaths']),
      kills: _asInt(json['kills']),
      assists: _asInt(json['assists']),
      damageDealt: _asDouble(json['damageDealt']),
      timeSurvived: timeSurvived,
      currentTier: json['currentTier'] is Map
          ? Map<String, dynamic>.from(json['currentTier'])
          : null,
      currentRankPoint: _asInt(json['currentRankPoint'] ?? json['rankPoints']),
      bestTier: json['bestTier'] is Map
          ? Map<String, dynamic>.from(json['bestTier'])
          : null,
      bestRankPoint: _asInt(json['bestRankPoint'] ?? json['bestRankPoints']),
      headshotKills: _asInt(json['headshotKills']),
      longestKill: _asDouble(json['longestKill']),
    );
  }

  static int _asInt(dynamic v) {
    if (v is num) return v.round();
    return int.tryParse(v?.toString() ?? '') ?? 0;
  }

  static double _asDouble(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString() ?? '') ?? 0.0;
  }
}

/// 강제 갱신에서 서버가 각 큐의 실제 조회 결과를 함께 내려준다.
///
/// 캐시 일반 조회에는 이 필드가 없을 수 있으므로 [unknown]을 별도로 둔다.
enum StatsAvailabilityStatus { ready, stale, unavailable, unknown }

class StatsAvailability {
  const StatsAvailability({required this.status, this.updatedAt});

  final StatsAvailabilityStatus status;
  final DateTime? updatedAt;

  bool get hasUsableStats =>
      status == StatsAvailabilityStatus.ready ||
      status == StatsAvailabilityStatus.stale;

  static StatsAvailability fromJson(Object? raw) {
    if (raw is! Map) {
      return const StatsAvailability(status: StatsAvailabilityStatus.unknown);
    }
    final value = raw['status']?.toString().trim().toLowerCase();
    final status = switch (value) {
      'ready' => StatsAvailabilityStatus.ready,
      'stale' => StatsAvailabilityStatus.stale,
      'unavailable' => StatsAvailabilityStatus.unavailable,
      _ => StatsAvailabilityStatus.unknown,
    };
    return StatsAvailability(
      status: status,
      updatedAt: DateTime.tryParse(raw['updatedAt']?.toString() ?? ''),
    );
  }
}

enum PlayerSyncStatus {
  saved,
  cached,
  partial,
  saveFailed,
  unknown;

  static PlayerSyncStatus fromJson(Object? value) => switch (value) {
    'saved' => saved,
    'cached' => cached,
    'partial' => partial,
    'save_failed' => saveFailed,
    _ => unknown,
  };
}

enum HistoryDiscoveryStatus {
  queued,
  failed,
  unknown;

  static HistoryDiscoveryStatus fromJson(Object? value) => switch (value) {
    'queued' => queued,
    'failed' => failed,
    _ => unknown,
  };
}

class PlayerStatsProfile {
  const PlayerStatsProfile({
    required this.nickname,
    required this.platform,
    required this.seasonId,
    required this.kd,
    required this.adr,
    required this.winRate,
    required this.averageRank,
    required this.roundsPlayed,
    required this.recentMatches,
    required this.matchModes,
    required this.seasonsList,
    required this.updatedAt,
    required this.modeStats,
    this.statsAvailability = const {},
    this.retryAfterSeconds,
    this.syncStatus = PlayerSyncStatus.unknown,
    this.historyDiscoveryStatus = HistoryDiscoveryStatus.unknown,
  });

  final String nickname;
  final String platform;
  final String? seasonId;
  final double kd;
  final double adr;
  final double winRate;
  final double averageRank;
  final int roundsPlayed;
  final List<String> recentMatches;
  final Map<String, String> matchModes;
  final List<String> seasonsList;
  final DateTime? updatedAt;
  final Map<String, Map<String, GameModeStats>> modeStats;

  /// refresh 응답에서만 제공된다. 캐시 응답에는 없을 수 있다.
  final Map<String, StatsAvailability> statsAvailability;
  final int? retryAfterSeconds;
  final PlayerSyncStatus syncStatus;
  final HistoryDiscoveryStatus historyDiscoveryStatus;

  bool get hasSeasonStats => roundsPlayed > 0;

  ({String queue, String mode}) get firstPlayedMode {
    for (final queue in const ['ranked', 'normal']) {
      for (final mode in const ['squad', 'duo', 'solo']) {
        if ((modeStats[queue]?[mode]?.roundsPlayed ?? 0) > 0) {
          return (queue: queue, mode: mode);
        }
      }
    }
    return (queue: 'ranked', mode: 'squad');
  }

  static PlayerStatsProfile fromJson(Map<String, dynamic> json) {
    final stats = json['stats'];
    final Map<String, Map<String, GameModeStats>> parsedModeStats = {};

    if (stats is Map) {
      for (final queue in const ['ranked', 'normal']) {
        final queueStats = stats[queue];
        if (queueStats is Map) {
          final Map<String, GameModeStats> modeMap = {};
          for (final mode in const ['squad', 'duo', 'solo']) {
            final mStats = queueStats[mode];
            if (mStats is Map) {
              modeMap[mode] = GameModeStats.fromJson(
                Map<String, dynamic>.from(mStats),
              );
            }
          }
          if (modeMap.isNotEmpty) {
            parsedModeStats[queue] = modeMap;
          }
        }
      }
    }

    int totalRounds = 0;
    int losses = 0;
    int wins = 0;
    int kills = 0;
    double damage = 0;
    double rankPoints = 0;
    double bestRankPoint = 0;

    for (final queue in parsedModeStats.values) {
      for (final stats in queue.values) {
        totalRounds += stats.roundsPlayed;
        losses += stats.losses;
        wins += stats.wins;
        kills += stats.kills;
        damage += stats.damageDealt;
        rankPoints += stats.currentRankPoint;
        bestRankPoint += stats.bestRankPoint;
      }
    }

    // 서버는 `seasons: [{id, name}]` 형태로 내려준다.
    // 과거 문자열 배열(`seasonsList`)도 계속 지원한다.
    final rawSeasons = json['seasons'] ?? json['seasonsList'];
    final List<String> parsedSeasons = rawSeasons is List
        ? rawSeasons
              .map(
                (season) => season is Map
                    ? (season['id']?.toString() ?? '')
                    : season.toString(),
              )
              .where((id) => id.isNotEmpty)
              .toList()
        : const <String>[];

    final availability = <String, StatsAvailability>{};
    final rawAvailability = json['statsAvailability'];
    if (rawAvailability is Map) {
      for (final mode in const ['ranked', 'normal']) {
        if (rawAvailability.containsKey(mode)) {
          availability[mode] = StatsAvailability.fromJson(
            rawAvailability[mode],
          );
        }
      }
    }

    return PlayerStatsProfile(
      nickname: json['nickname']?.toString() ?? '',
      platform: json['platform']?.toString() ?? 'steam',
      seasonId: json['seasonId']?.toString(),
      kd: losses > 0 ? kills / losses : kills.toDouble(),
      adr: totalRounds > 0 ? damage / totalRounds : 0,
      winRate: totalRounds > 0 ? wins / totalRounds * 100 : 0,
      averageRank: totalRounds > 0
          ? (rankPoints > 0 ? rankPoints : bestRankPoint) / totalRounds
          : 0,
      roundsPlayed: totalRounds,
      recentMatches: (json['recentMatches'] as List? ?? const [])
          .map((matchId) => matchId.toString())
          .where((matchId) => matchId.isNotEmpty)
          .toList(),
      matchModes: (json['matchModes'] as Map? ?? const {}).map(
        (key, value) => MapEntry(key.toString(), value.toString()),
      ),
      seasonsList: parsedSeasons,
      updatedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? ''),
      modeStats: parsedModeStats,
      statsAvailability: availability,
      retryAfterSeconds: _positiveIntOrNull(json['retryAfterSeconds']),
      syncStatus: PlayerSyncStatus.fromJson(json['syncStatus']),
      historyDiscoveryStatus: HistoryDiscoveryStatus.fromJson(
        json['historyDiscoveryStatus'],
      ),
    );
  }
}

class MatchSummary {
  const MatchSummary({
    required this.matchId,
    required this.mapName,
    this.mapId,
    required this.gameMode,
    required this.kills,
    required this.damage,
    required this.rank,
    required this.isFallback,
    this.tier,
    required this.createdAt,
    this.matchType,
    this.headshotKills = 0,
    this.timeSurvived = 0.0,
    this.deathPhase,
    this.teammateNames = const [],
    this.death,
  });

  final String matchId;
  final String mapName;
  final String? mapId;
  final String gameMode;

  /// 서버에 경기 요약이 없거나 사용할 수 없는 경우 null이다. 0으로 대체하지 않는다.
  final int? kills;
  final double? damage;
  final int? rank;
  final bool isFallback;
  final Map<String, dynamic>? tier;

  /// 서버 관측 시간이 없으면 null이다. 현재 시각을 넣어 "방금 전"으로 보이지 않게 한다.
  final DateTime? createdAt;
  final String? matchType;
  final int headshotKills;
  final double timeSurvived;

  /// 사망 시점 자기장 페이즈(0은 첫 자기장 전). 서버 분석이 없으면 null이다.
  final int? deathPhase;

  /// 같은 팀 공개 참가자 닉네임. 관측하지 못하면 비어 있다.
  final List<String> teammateNames;

  /// 분석된 경기의 사망 판정. 우승했거나 분석 전 경기에는 없다.
  final MatchDeath? death;

  /// 웹 statsPageModel.classifyMatchMode와 같은 분류:
  /// casual(AI·봇·시즌 이벤트) > 아케이드(tdm·폭파·ibr·이벤트) > ranked > unknown/unavailable > normal.
  MatchQueue get queue {
    final type = (matchType ?? '').trim().toLowerCase();
    final mode = gameMode.trim().toLowerCase();
    bool aiOrBot(String value) {
      const tokens = {'ai', 'aimatch', 'airoyale', 'bot', 'botmatch'};
      final compact = value.replaceAll(RegExp(r'[^a-z0-9]'), '');
      return tokens.contains(compact) ||
          value.split(RegExp(r'[^a-z0-9]+')).any(tokens.contains);
    }

    if (aiOrBot(type) ||
        aiOrBot(mode) ||
        type == 'seasonal' ||
        type.startsWith('seasonal-') ||
        mode.split(RegExp(r'[^a-z0-9]+')).contains('seasonal')) {
      return MatchQueue.casual;
    }
    // 웹 lib/pubg/arcadeMatchMode.ts ARCADE_MATCH_RULES와 같은 순서·경계.
    final map = mapName.trim().toLowerCase();
    if (mode.contains('tdm') ||
        map == 'pillarcompound_main' ||
        map == 'italy_tdm_main' ||
        map.contains('tdm')) {
      return MatchQueue.tdm;
    }
    if (mode == 'mordor-fpp' ||
        map == 'paradise_m_main' ||
        map == 'hacienda_m_main') {
      return MatchQueue.demolition;
    }
    if (mode == 'ibr') return MatchQueue.ibr;
    if (type == 'event' || type == 'arcade') return MatchQueue.arcade;
    if ('$mode $type'.contains('competitive') ||
        '$mode $type'.contains('ranked')) {
      return MatchQueue.ranked;
    }
    if (type.isEmpty || type == 'unknown') return MatchQueue.unknown;
    if (type == 'unavailable') return MatchQueue.unavailable;
    return MatchQueue.normal;
  }

  /// 상세 분석 없이 목록에서 얻은 경기에 다른 출처의 사망 판정을 덧붙인다.
  MatchSummary withDeath(MatchDeath? value) => value == null || death != null
      ? this
      : MatchSummary(
          matchId: matchId,
          mapName: mapName,
          mapId: mapId,
          gameMode: gameMode,
          kills: kills,
          damage: damage,
          rank: rank,
          isFallback: isFallback,
          tier: tier,
          createdAt: createdAt,
          matchType: matchType,
          headshotKills: headshotKills,
          timeSurvived: timeSurvived,
          deathPhase: deathPhase,
          teammateNames: teammateNames,
          death: value,
        );

  String get tierName {
    if (tier == null) return '';
    final t = tier!['tier']?.toString() ?? '';
    final sub = tier!['subTier']?.toString() ?? '';
    return sub.isEmpty ? t : '$t $sub';
  }

  static MatchSummary fallback({
    required String matchId,
    required String gameMode,
  }) {
    return MatchSummary(
      matchId: matchId,
      mapName: '경기 정보 없음',
      mapId: null,
      gameMode: gameMode.isEmpty ? '모드 정보 없음' : gameMode,
      kills: null,
      damage: null,
      rank: null,
      isFallback: true,
      tier: null,
      createdAt: null,
      matchType: null,
      headshotKills: 0,
      timeSurvived: 0.0,
    );
  }

  static MatchSummary fromJson(String matchId, Map<String, dynamic> json) {
    // 서버의 unavailable 응답은 0킬·0딜·99등 같은 placeholder를 포함할 수 있다.
    // 이를 실제 경기 기록으로 렌더링하지 않는다.
    if (json['matchType']?.toString().trim().toLowerCase() == 'unavailable') {
      return fallback(matchId: matchId, gameMode: '');
    }

    final matchInfo = json['matchInfo'] is Map
        ? json['matchInfo'] as Map
        : null;
    final player = json['player'] is Map ? json['player'] as Map : null;
    final stats = json['stats'] is Map ? json['stats'] as Map : null;

    final dateStr = _nullableText([json['createdAt'], matchInfo?['date']]);

    return MatchSummary(
      matchId: matchId,
      mapName: _firstText([
        json['mapName'],
        json['map'],
        matchInfo?['mapName'],
        matchInfo?['map'],
      ], fallback: '맵 정보 없음'),
      mapId: _nullableText([json['mapId'], matchInfo?['mapId']]),
      gameMode: _firstText([
        json['gameMode'],
        matchInfo?['mode'],
        matchInfo?['gameMode'],
      ], fallback: '모드 정보 없음'),
      kills: _nullableInt([json['kills'], player?['kills'], stats?['kills']]),
      damage: _nullableDouble([
        json['damage'],
        json['damageDealt'],
        player?['damage'],
        player?['damageDealt'],
        stats?['damage'],
        stats?['damageDealt'],
      ]),
      rank: _nullableInt([
        json['rank'],
        json['winPlace'],
        player?['rank'],
        player?['winPlace'],
        stats?['rank'],
        stats?['winPlace'],
      ]),
      isFallback: false,
      tier: json['tier'] is Map
          ? Map<String, dynamic>.from(json['tier'])
          : (json['currentTier'] is Map
                ? Map<String, dynamic>.from(json['currentTier'])
                : null),
      createdAt: dateStr == null ? null : DateTime.tryParse(dateStr),
      matchType: json['matchType']?.toString(),
      headshotKills: _firstNum([
        json['headshotKills'],
        player?['headshotKills'],
        stats?['headshotKills'],
      ]).round(),
      timeSurvived: _firstNum([
        json['timeSurvived'],
        player?['timeSurvived'],
        stats?['timeSurvived'],
      ]),
      deathPhase: _nullableInt([json['deathPhase']]),
      teammateNames: parseTeammateNames(json['teammateNames']),
      death: MatchDeath.tryParse(json['death']),
    );
  }

  static List<String> parseTeammateNames(Object? value) => value is List
      ? value
            .map((name) => name?.toString().trim() ?? '')
            .where((name) => name.isNotEmpty)
            .toList()
      : const [];

  static String _firstText(List<Object?> values, {required String fallback}) {
    for (final value in values) {
      final text = value?.toString().trim() ?? '';
      if (text.isNotEmpty) return text;
    }
    return fallback;
  }

  static String? _nullableText(List<Object?> values) {
    for (final value in values) {
      final text = value?.toString().trim() ?? '';
      if (text.isNotEmpty) return text;
    }
    return null;
  }

  static double _firstNum(List<Object?> values) {
    return _firstOptionalNum(values) ?? 0;
  }

  static double? _firstOptionalNum(List<Object?> values) {
    for (final value in values) {
      if (value is num) return value.toDouble();
      final parsed = double.tryParse(value?.toString() ?? '');
      if (parsed != null) return parsed;
    }
    return null;
  }

  static int? _nullableInt(List<Object?> values) {
    return _firstOptionalNum(values)?.round();
  }

  static double? _nullableDouble(List<Object?> values) {
    return _firstOptionalNum(values);
  }
}

class PlayerStatsBundle {
  const PlayerStatsBundle({
    required this.profile,
    required this.matches,
    required this.summaryFallback,
    this.summaryError,
    this.requestedRefresh = false,
    this.refreshError,
    this.collectionMessage,
    this.historyRevision = 0,
    this.collecting = false,
  });

  final PlayerStatsProfile profile;
  final List<MatchSummary> matches;
  final bool summaryFallback;
  final String? summaryError;
  final bool requestedRefresh;
  final String? refreshError;
  final String? collectionMessage;
  final int historyRevision;
  final bool collecting;
}

/// 전체 매치 화면의 모드 필터 유틸.
///
/// 서버가 주는 `squad-fpp`, `duo-fpp` 같은 값을 같은 그룹으로 묶는다.
class MatchModeFilters {
  const MatchModeFilters._();

  /// 필터 칩 노출 순서.
  static const order = ['solo', 'duo', 'squad'];

  /// 모드 문자열을 solo/duo/squad로 정규화한다. 알 수 없으면 null이다.
  static String? normalize(String gameMode) {
    final lower = gameMode.toLowerCase();
    if (lower.contains('squad')) return 'squad';
    if (lower.contains('duo')) return 'duo';
    if (lower.contains('solo')) return 'solo';
    return null;
  }

  static String label(String mode) => switch (mode) {
    'solo' => '솔로',
    'duo' => '듀오',
    'squad' => '스쿼드',
    _ => mode,
  };

  /// 목록에 실제로 존재하는 모드만 [order] 순서로 돌려준다.
  static List<String> availableModes(List<MatchSummary> matches) {
    final modes = <String>{};
    for (final match in matches) {
      final mode = normalize(match.gameMode);
      if (mode != null) modes.add(mode);
    }
    return order.where(modes.contains).toList();
  }

  /// 선택된 모드로 매치를 좁힌다. `all`이면 전체를 그대로 준다.
  static List<MatchSummary> apply(List<MatchSummary> matches, String mode) {
    if (mode == 'all') return matches;
    return matches.where((match) => normalize(match.gameMode) == mode).toList();
  }
}

/// 웹 lib/pubg-analysis/matchReport.ts MatchDeath 중 목록에 쓰는 값.
class MatchDeath {
  const MatchDeath({
    required this.timeMs,
    required this.type,
    this.killer,
    this.killerIsBot = false,
    this.weapon,
  });

  final int timeMs;
  final String type;
  final String? killer;
  final bool killerIsBot;
  final String? weapon;

  /// 웹 matchReportView.ts DEATH_TYPE_LABELS와 같은 표기.
  static const typeLabels = {
    'zone': '자기장',
    'bledOut': '기절 후 사망',
    'thirdParty': '다른 팀 개입',
    'rotating': '이동 중 잡힘',
    'ambushed': '기습 당함',
    'isolated': '고립',
    'outfought': '정면 교전 패배',
    'other': '기타',
  };

  String get typeLabel => typeLabels[type] ?? '기타';

  /// 경기 시각 m:ss
  String get clock {
    final total = timeMs < 0 ? 0 : timeMs ~/ 1000;
    return '${total ~/ 60}:${(total % 60).toString().padLeft(2, '0')}';
  }

  static MatchDeath? tryParse(Object? value) {
    if (value is! Map) return null;
    final time = value['timeMs'];
    if (time is! num || !time.isFinite) return null;
    final killer = value['killer']?.toString().trim();
    final weapon = value['weapon']?.toString().trim();
    return MatchDeath(
      timeMs: time.round(),
      type: value['type']?.toString() ?? 'other',
      killer: killer == null || killer.isEmpty ? null : killer,
      killerIsBot: value['killerIsBot'] == true,
      weapon: weapon == null || weapon.isEmpty ? null : weapon,
    );
  }
}

/// 웹 CompactMatchRow MODE_LABELS와 같은 표기.
enum MatchQueue {
  ranked('경쟁전'),
  normal('일반전'),
  casual('캐주얼'),
  tdm('팀 데스매치'),
  demolition('폭파모드'),
  ibr('인텐스 배틀로얄'),
  arcade('아케이드'),
  unknown('확인 중'),
  unavailable('확인 불가');

  const MatchQueue(this.label);
  final String label;
}
