import '../../core/config/app_config.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/bgms_api_client.dart';
import 'player_stats_models.dart';

class PlayerStatsRepository {
  PlayerStatsRepository({BgmsApiClient? client})
    : _client = client ?? _sharedClient;

  static final _sharedClient = BgmsApiClient(
    baseUrl: AppConfig.local.apiBaseUrl,
  );

  final BgmsApiClient _client;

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
    // 시즌 전적 강제 갱신과 누락된 경기 수집은 별도 요청이다.
    try {
      final playerJson = await _client.fetchPlayer(
        nickname: nickname,
        platform: platform,
        season: season,
        refresh: refresh,
      );
      final profile = PlayerStatsProfile.fromJson(playerJson);
      final recent = profile.recentMatches.take(summaryLimit).toList();
      final discovered = playerJson['collectionMatchIds'];
      // 홈은 읽기 전용 5경기, 상세는 웹처럼 발견된 이력을 20개씩 저장한다.
      final ids = <String>{
        ...recent,
        if (collect && discovered is List)
          ...discovered
              .whereType<String>()
              .map((id) => id.split(':').last.trim())
              .where(RegExp(r'^[a-zA-Z0-9_-]{1,128}$').hasMatch),
      };
      final pending = includeSummaries ? ids.toList() : <String>[];
      final summaries = <String, MatchSummary>{};
      final missing = <String>{};
      String? errorMessage;
      int historyRevision = 0;

      PlayerStatsBundle snapshot({bool loading = false}) {
        final matches = [
          if (includeSummaries)
            for (final id in recent)
              if (summaries.containsKey(id))
                summaries[id]!
              else if (!loading)
                MatchSummary.fallback(
                  matchId: id,
                  gameMode: profile.matchModes[id] ?? '',
                ),
        ];
        return PlayerStatsBundle(
          profile: profile,
          matches: matches,
          requestedRefresh: refresh,
          summaryFallback: matches.any((m) => m.isFallback),
          summaryError: errorMessage,
          historyRevision: historyRevision,
          collecting: loading,
          collectionMessage: loading
              ? '최근 경기 확인 중 · ${ids.length - pending.length}/${ids.length}경기'
              : errorMessage ??
                    (missing.isEmpty
                        ? null
                        : '저장되지 않은 경기 ${missing.length}개 · 잠시 후 다시 확인하세요.'),
        );
      }

      while (pending.isNotEmpty) {
        if (onProgress != null && !onProgress(snapshot(loading: true))) break;
        final batch = pending.take(20).toList();
        pending.removeRange(0, batch.length);
        try {
          final response = await _client.fetchMatchesSummary(
            matchIds: batch,
            nickname: profile.nickname.isEmpty ? nickname : profile.nickname,
            platform: profile.platform,
            collect: collect,
          );
          final data = response['summaries'] as Map? ?? const {};
          for (final id in batch) {
            final raw = data[id];
            if (raw is Map && recent.contains(id)) {
              summaries[id] = MatchSummary.fromJson(
                id,
                Map<String, dynamic>.from(raw),
              );
            }
            if (raw is! Map && response['missingMatchIds'] is! List) {
              missing.add(id);
            }
          }
          final unstored = response['missingMatchIds'];
          if (unstored is List) missing.addAll(batch.where(unstored.contains));
          final saved = response['ingestedMatchIds'];
          if (saved is List && saved.isNotEmpty) {
            missing.removeAll(saved);
            historyRevision++;
          }
          if (response['collectionStopped'] == true) {
            errorMessage = '경기 수집이 중단됐습니다. 받은 기록을 표시합니다. 잠시 후 다시 시도하세요.';
            break;
          }
          final next = response['nextMatchIds'];
          if (collect && next is List) {
            final rest = batch.where(next.contains).toList();
            if (rest.length == batch.length) {
              errorMessage = '경기 수집이 지연되고 있습니다. 잠시 후 다시 시도하세요.';
              break;
            }
            missing.removeAll(rest);
            pending.insertAll(0, rest);
          }
        } catch (error) {
          final failure = ApiException.from(error);
          errorMessage = failure.kind == ApiErrorKind.rateLimited
              ? '경기 수집 요청이 제한됐습니다. 잠시 후 다시 시도해 주세요.'
              : failure.message;
          break;
        }
      }
      return snapshot();
    } catch (error) {
      throw PlayerStatsException.from(ApiException.from(error));
    }
  }
}

class PlayerStatsException implements Exception {
  const PlayerStatsException(
    this.message, {
    this.isRetryable = true,
    this.suggestions = const [],
    this.retryAfter,
  });

  /// 정규화된 API 에러를 전적 화면 문구로 옮긴다.
  factory PlayerStatsException.from(ApiException error) {
    final message = switch (error.kind) {
      ApiErrorKind.notFound => '닉네임을 찾을 수 없습니다. 대소문자와 플랫폼을 확인해 주세요.',
      ApiErrorKind.rateLimited => '전적 요청이 일시적으로 제한되었습니다. 잠시 후 다시 시도해 주세요.',
      _ => error.message,
    };
    return PlayerStatsException(
      message,
      isRetryable: error.isRetryable,
      suggestions: error.suggestions,
      retryAfter: error.retryAfter,
    );
  }

  final String message;
  final bool isRetryable;

  /// 닉네임을 찾지 못했을 때 서버가 제안하는 유사 플레이어 목록.
  final List<PlayerSuggestion> suggestions;
  final Duration? retryAfter;

  @override
  String toString() => message;
}
