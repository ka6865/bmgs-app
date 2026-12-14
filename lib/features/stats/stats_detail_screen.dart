import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/widgets/tier_icon.dart';
import '../../core/network/api_exception.dart';
import '../../core/observability/app_logger.dart';
import '../../core/player/player_search_flow.dart';
import '../../core/player/player_suggestion_controller.dart';
import '../../core/storage/local_player_store.dart';
import '../../core/theme/bgms_theme.dart';
import '../../core/widgets/app_panels.dart';
import '../../core/widgets/bgms_card.dart';
import '../squad/squad_screen.dart';
import '../../core/widgets/bgms_brand_header.dart';
import '../../core/widgets/player_search_bar.dart';
import '../../core/widgets/player_suggestion_list.dart';
import '../../navigation/shell_scaffold.dart';
import 'ai_coaching_card.dart';
import 'battle_screen.dart';
import 'player_match_history_models.dart';
import 'player_match_history_repository.dart';
import 'player_stats_models.dart';
import 'player_stats_repository.dart';
import 'recent_overview.dart';
import 'widgets/recent_overview_section.dart';
import 'widgets/match_card.dart';
import 'widgets/radar_chart_widget.dart';
import 'weapon_mastery_screen.dart';
import '../../core/widgets/share_button.dart';

class StatsDetailScreen extends StatefulWidget {
  const StatsDetailScreen({
    super.key,
    required this.nickname,
    required this.platform,
    this.repository,
    this.preferencesLoader,
    this.suggestionFetcher,
    this.historyRepository,
  });

  /// 매치 탭의 DB 경기 목록 조회. 테스트에서 주입한다.
  final PlayerMatchHistoryRepository? historyRepository;

  final String? nickname;
  final String platform;
  final PlayerStatsRepository? repository;
  final Future<SharedPreferences> Function()? preferencesLoader;

  /// 닉네임 자동완성 조회. 없으면 후보를 띄우지 않는다.
  final PlayerSuggestionFetcher? suggestionFetcher;

  @override
  State<StatsDetailScreen> createState() => _StatsDetailScreenState();
}

class _StatsDetailScreenState extends State<StatsDetailScreen> {
  final TextEditingController _searchController = TextEditingController();
  late final PlayerStatsRepository _repository;
  late final Future<void> _storeReady;
  Future<PlayerStatsBundle>? _statsFuture;
  LocalPlayerStore? _store;
  List<StoredPlayer> _recentPlayers = const [];
  String? _selectedSeason;
  String _searchPlatform = 'steam';
  bool _loadingStore = true;
  bool _searching = false;
  String? _searchError;
  bool? _wasActive;
  bool _isFavorite = false;
  DateTime? _refreshAvailableAt;
  Timer? _refreshCooldownTimer;
  String? _preferredQueue;
  String? _preferredMode;
  _StatsSection _preferredSection = _StatsSection.matches;
  PlayerStatsBundle? _lastBundle;
  int _requestGeneration = 0;
  bool _isRequestInFlight = false;

  String get _normalizedPlatform => normalizePlayerPlatform(widget.platform);

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? PlayerStatsRepository();
    _searchPlatform = _normalizedPlatform;
    _storeReady = _loadStore();
    _startFetch();
  }

  @override
  void dispose() {
    _refreshCooldownTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isActive = ShellTabScope.maybeOf(context)?.currentIndex == 1;
    if (isActive && _wasActive == false) {
      _refreshPlayers();
    }
    _wasActive = isActive;
  }

  @override
  void didUpdateWidget(covariant StatsDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.nickname != widget.nickname ||
        oldWidget.platform != widget.platform) {
      _selectedSeason = null; // 닉네임이나 플랫폼이 바뀌면 시즌 필터 초기화
      _preferredQueue = null;
      _preferredMode = null;
      _preferredSection = _StatsSection.matches;
      _lastBundle = null;
      _refreshCooldownTimer?.cancel();
      _refreshAvailableAt = null;
      _searchPlatform = _normalizedPlatform;
      _isFavorite = false;
      _startFetch();
      _refreshPlayers();
    }
  }

  Future<void> _loadStore() async {
    try {
      final prefs =
          await (widget.preferencesLoader?.call() ??
              SharedPreferences.getInstance());
      _store = LocalPlayerStore(prefs);
      await _refreshPlayers();
    } catch (error, stackTrace) {
      AppObservability.logger.warning(
        '전적 플레이어 저장소를 불러오지 못했습니다.',
        error: error,
        stackTrace: stackTrace,
        context: {'feature': 'stats', 'operation': 'load_player_store'},
      );
    } finally {
      if (mounted) {
        setState(() => _loadingStore = false);
      }
    }
  }

  Future<void> _refreshPlayers() async {
    final store = _store;
    if (store == null) return;
    final nickname = widget.nickname?.trim() ?? '';
    final platform = _normalizedPlatform;
    final recent = await store.getRecentPlayers();
    final favorite = nickname.isEmpty
        ? false
        : await store.isFavorite(nickname, platform: platform);
    if (!mounted ||
        nickname != (widget.nickname?.trim() ?? '') ||
        platform != _normalizedPlatform) {
      return;
    }
    setState(() {
      _recentPlayers = recent;
      _isFavorite = favorite;
    });
  }

  /// 지금 보고 있는 플레이어의 즐겨찾기를 토글한다.
  ///
  /// 홈으로 돌아가지 않고 전적 화면에서 바로 등록할 수 있게 한다.
  Future<void> _toggleFavorite() async {
    final nickname = widget.nickname?.trim() ?? '';
    final platform = _normalizedPlatform;
    if (nickname.isEmpty) return;
    try {
      await _storeReady;
      final store = _store;
      if (store == null) return;

      await store.toggleFavorite(nickname, platform: platform);
      HapticFeedback.selectionClick();
      await _refreshPlayers();
      if (!mounted ||
          nickname != (widget.nickname?.trim() ?? '') ||
          platform != _normalizedPlatform) {
        return;
      }
      // _refreshPlayers 이후 _isFavorite은 이미 새 상태다.
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isFavorite ? '즐겨찾기에 추가했습니다.' : '즐겨찾기에서 해제했습니다.'),
        ),
      );
    } catch (error, stackTrace) {
      AppObservability.logger.warning(
        '전적 즐겨찾기를 변경하지 못했습니다.',
        error: error,
        stackTrace: stackTrace,
        context: {'feature': 'stats', 'operation': 'toggle_favorite'},
      );
    }
  }

  void _startFetch({bool refresh = false}) {
    final generation = ++_requestGeneration;
    final nickname = widget.nickname?.trim() ?? '';
    if (nickname.isEmpty) {
      _statsFuture = null;
      _isRequestInFlight = false;
      return;
    }
    _statsFuture = _observeStatsRequest(
      refresh: refresh,
      nickname: nickname,
      platform: _normalizedPlatform,
      generation: generation,
      season: _selectedSeason,
    );
  }

  Future<PlayerStatsBundle> _observeStatsRequest({
    required bool refresh,
    required String nickname,
    required String platform,
    required int generation,
    required String? season,
  }) async {
    _isRequestInFlight = true;
    try {
      final bundle = await _repository.fetchPlayerStats(
        nickname: nickname,
        platform: platform,
        season: season,
        refresh: refresh,
        collect: true,
        onProgress: (progress) {
          if (!mounted || generation != _requestGeneration) return false;
          setState(() => _lastBundle = progress);
          return true;
        },
      );
      if (!mounted || generation != _requestGeneration) return bundle;
      _lastBundle = bundle;
      if (!refresh && season == null) unawaited(LocalMetric.search.increment());
      final initial = bundle.profile.firstPlayedMode;
      _preferredQueue ??= initial.queue;
      _preferredMode ??= initial.mode;
      if (bundle.refreshError == null &&
          (bundle.requestedRefresh ||
              refresh ||
              bundle.profile.retryAfterSeconds != null)) {
        _setRefreshCooldownSeconds(bundle.profile.retryAfterSeconds);
      }
      return bundle;
    } on PlayerStatsException catch (error) {
      if (!mounted || generation != _requestGeneration) rethrow;
      _setRefreshCooldown(error.retryAfter);
      final previous = _lastBundle;
      if (refresh && previous != null) {
        return PlayerStatsBundle(
          profile: previous.profile,
          matches: previous.matches,
          summaryFallback: previous.summaryFallback,
          summaryError: previous.summaryError,
          requestedRefresh: true,
          refreshError: error.message,
          collectionMessage: previous.collectionMessage,
          historyRevision: previous.historyRevision,
        );
      }
      rethrow;
    } finally {
      if (mounted && generation == _requestGeneration) {
        setState(() => _isRequestInFlight = false);
      }
    }
  }

  bool get _isRefreshCoolingDown {
    final availableAt = _refreshAvailableAt;
    return availableAt != null && availableAt.isAfter(DateTime.now());
  }

  int? get _refreshRemainingSeconds {
    final availableAt = _refreshAvailableAt;
    if (availableAt == null) return null;
    final remaining = availableAt.difference(DateTime.now()).inMilliseconds;
    return remaining > 0 ? (remaining / 1000).ceil() : null;
  }

  void _setRefreshCooldownSeconds(int? seconds) {
    _setRefreshCooldown(seconds == null ? null : Duration(seconds: seconds));
  }

  void _setRefreshCooldown(Duration? duration) {
    final nextAvailableAt = duration == null || duration <= Duration.zero
        ? null
        : DateTime.now().add(duration);
    if (_refreshAvailableAt == nextAvailableAt) return;
    _refreshAvailableAt = nextAvailableAt;
    _refreshCooldownTimer?.cancel();
    if (nextAvailableAt != null) {
      _refreshCooldownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        if (!_isRefreshCoolingDown) {
          _refreshCooldownTimer?.cancel();
          setState(() => _refreshAvailableAt = null);
          return;
        }
        setState(() {});
      });
    }
    if (mounted) setState(() {});
  }

  Future<void> _retry() async {
    if (_isRequestInFlight) {
      try {
        await _statsFuture;
      } catch (_) {}
      return;
    }
    if (_isRefreshCoolingDown) return;
    setState(() => _startFetch(refresh: true));
    try {
      await _statsFuture;
    } catch (_) {
      // FutureBuilder가 오류 상태와 재시도 안내를 렌더링한다.
    }
  }

  void _onSeasonChanged(String? newSeason) {
    if (newSeason == _selectedSeason) return;
    setState(() {
      _selectedSeason = newSeason;
      _lastBundle = null;
      _startFetch();
    });
  }

  Future<void> _searchPlayer({String? nickname, String? platform}) async {
    if (_searching) return;

    final cleanNickname = (nickname ?? _searchController.text).trim();
    final selectedPlatform = normalizePlayerPlatform(
      platform ?? _searchPlatform,
    );
    if (cleanNickname.isEmpty) {
      if (!mounted) return;
      setState(() => _searchError = '닉네임을 입력해 주세요.');
      return;
    }
    final requestUri = GoRouter.of(context).routeInformationProvider.value.uri;

    setState(() {
      _searching = true;
      _searchError = null;
    });

    try {
      await _storeReady;
      final destination = await preparePlayerSearch(
        store: _store,
        nickname: cleanNickname,
        platform: selectedPlatform,
      );
      if (!mounted) return;
      if (destination == null) return;

      try {
        await _refreshPlayers();
      } catch (error, stackTrace) {
        AppObservability.logger.warning(
          '전적 최근 분석 목록을 새로고침하지 못했습니다.',
          error: error,
          stackTrace: stackTrace,
          context: {'feature': 'stats', 'operation': 'refresh_player_list'},
        );
      }
      if (!mounted) return;
      if (!isPlayerSearchNavigationCurrent(
        requestUri: requestUri,
        currentUri: GoRouter.of(context).routeInformationProvider.value.uri,
      )) {
        return;
      }

      context.go(destination.location);
    } catch (error, stackTrace) {
      AppObservability.logger.error(
        '전적 플레이어 검색 중 오류가 발생했습니다.',
        error: error,
        stackTrace: stackTrace,
        context: {'feature': 'stats', 'operation': 'search_player'},
      );
      if (!mounted) return;
      setState(() => _searchError = '검색 중 오류가 발생했습니다.');
    } finally {
      if (mounted) {
        setState(() => _searching = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final nickname = widget.nickname?.trim() ?? '';
    final refreshing = _isRequestInFlight && _lastBundle != null;

    // 셸이 Scaffold를 제공하지만, 전적 화면을 단독으로 띄우는 경우에도
    // TextField와 InkWell이 요구하는 Material 기반을 보장한다.
    final list = ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        ScreenHeader(
          title: nickname.isEmpty ? '전적 분석' : '전적',
          subtitle: nickname.isEmpty || _lastBundle != null ? null : nickname,
          trailing: nickname.isEmpty
              ? null
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      onPressed: _toggleFavorite,
                      icon: Icon(
                        _isFavorite ? Icons.star : Icons.star_border,
                        color: _isFavorite
                            ? BgmsColors.accent
                            : BgmsColors.textSecondary,
                      ),
                      tooltip: _isFavorite ? '즐겨찾기 해제' : '즐겨찾기에 추가',
                    ),
                    IconButton(
                      onPressed: _isRefreshCoolingDown || _isRequestInFlight
                          ? null
                          : _retry,
                      icon: refreshing
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(
                                color: BgmsColors.accent,
                                strokeWidth: 2,
                              ),
                            )
                          : const Icon(Icons.refresh, color: BgmsColors.accent),
                      tooltip: refreshing
                          ? '전적 갱신 중'
                          : _isRefreshCoolingDown
                          ? '${_refreshRemainingSeconds ?? 1}초 후 새로고침 가능'
                          : '새로고침',
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => BattleScreen(
                            initialNickname: nickname,
                            initialPlatform: _normalizedPlatform,
                            suggestionFetcher: widget.suggestionFetcher,
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.compare_arrows),
                      tooltip: '전적 비교',
                    ),
                    ShareButton(
                      title: '$nickname 배그 전적 - BGMS',
                      path:
                          '/stats/$_normalizedPlatform/${Uri.encodeComponent(nickname)}',
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 16),
        if (nickname.isEmpty)
          _StatsSearchHub(
            controller: _searchController,
            platform: _searchPlatform,
            recentPlayers: _recentPlayers,
            loadingStore: _loadingStore,
            searching: _searching,
            errorText: _searchError,
            onPlatformChanged: (platform) {
              setState(() => _searchPlatform = platform);
            },
            onSearch: _searchPlayer,
            onTextChanged: () {
              if (_searchError == null) return;
              setState(() => _searchError = null);
            },
            suggestionFetcher: widget.suggestionFetcher,
          )
        else
          FutureBuilder<PlayerStatsBundle>(
            future: _statsFuture,
            builder: (context, snapshot) {
              final waiting =
                  snapshot.connectionState == ConnectionState.waiting;
              final bundle = waiting ? _lastBundle : snapshot.data;
              if (waiting && bundle == null) {
                return _LoadingPanel(
                  nickname: nickname,
                  platform: _normalizedPlatform,
                );
              }
              if (!waiting && snapshot.hasError) {
                final error = snapshot.error;
                final canRetry =
                    (error is! PlayerStatsException || error.isRetryable) &&
                    !_isRefreshCoolingDown;
                // 레포지토리가 모든 예외를 PlayerStatsException으로 감싸지만,
                // 예기치 못한 예외가 올라와도 원시 문자열을 노출하지 않는다.
                final message = error is PlayerStatsException
                    ? error.message
                    : ApiException.from(error ?? '').message;
                return _ErrorPanel(
                  message: message,
                  onRetry: canRetry ? _retry : null,
                  retryAfterSeconds: _refreshRemainingSeconds,
                  suggestions: error is PlayerStatsException
                      ? error.suggestions
                      : const [],
                  onSuggestionTap: (PlayerSuggestion suggestion) => context.go(
                    PlayerSearchDestination(
                      nickname: suggestion.nickname,
                      platform: suggestion.platform,
                    ).location,
                  ),
                );
              }
              if (bundle == null) {
                return const _StatePanel(
                  icon: Icons.inbox_outlined,
                  title: '전적 데이터가 없습니다',
                  body: '검색 결과를 불러오지 못했습니다. 잠시 후 다시 시도해 주세요.',
                );
              }
              final profile = bundle.profile;
              final currentSeasonId = _selectedSeason ?? profile.seasonId ?? '';
              return _StatsContent(
                key: ValueKey(
                  '${profile.platform}:${profile.nickname}:$currentSeasonId',
                ),
                bundle: bundle,
                selectedSeason: _selectedSeason,
                onSeasonChanged: _onSeasonChanged,
                refreshRemainingSeconds: _refreshRemainingSeconds,
                preferredQueue: _preferredQueue,
                preferredMode: _preferredMode,
                section: _preferredSection,
                onSectionChanged: (section) => _preferredSection = section,
                historyRepository: widget.historyRepository,
                onModeChanged: (queue, mode) {
                  _preferredQueue = queue;
                  _preferredMode = mode;
                },
              );
            },
          ),
      ],
    );

    final content = Material(color: BgmsColors.bgBase, child: list);

    // 검색 전에는 새로고침할 대상이 없으므로 결과 화면에서만 당겨서 새로고침을 붙인다.
    if (nickname.isEmpty) return content;
    return RefreshIndicator(onRefresh: _retry, child: content);
  }
}

class _StatsSearchHub extends StatelessWidget {
  const _StatsSearchHub({
    required this.controller,
    required this.platform,
    required this.recentPlayers,
    required this.loadingStore,
    required this.searching,
    required this.onPlatformChanged,
    required this.onSearch,
    required this.onTextChanged,
    this.errorText,
    this.suggestionFetcher,
  });

  final PlayerSuggestionFetcher? suggestionFetcher;

  final TextEditingController controller;
  final String platform;
  final List<StoredPlayer> recentPlayers;
  final bool loadingStore;
  final bool searching;
  final String? errorText;
  final ValueChanged<String> onPlatformChanged;
  final Future<void> Function({String? nickname, String? platform}) onSearch;
  final VoidCallback onTextChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 홈과 같은 검색 바를 재사용해 검색 UI가 중복되지 않게 한다.
        PlayerSuggestionField(
          controller: controller,
          fetcher: suggestionFetcher,
          onSelected: (suggestion) => onSearch(
            nickname: suggestion.nickname,
            platform: suggestion.platform,
          ),
          child: PlayerSearchBar(
            controller: controller,
            platform: platform,
            searching: searching,
            errorText: errorText,
            onPlatformChanged: onPlatformChanged,
            onSearch: onSearch,
            onTextChanged: onTextChanged,
          ),
        ),
        if (!loadingStore && recentPlayers.isEmpty) ...[
          const SizedBox(height: BgmsSpacing.xl),
          BgmsCard(
            onTap: () => context.push('/rankings'),
            child: Row(
              children: [
                const Icon(
                  Icons.emoji_events_outlined,
                  color: BgmsColors.accent,
                ),
                const SizedBox(width: BgmsSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '랭킹에서 전적 둘러보기',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const Text(
                        '플레이어를 선택해 최근 경기를 확인하세요.',
                        style: TextStyle(color: BgmsColors.textSecondary),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: BgmsColors.textMuted),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        _PlayerShortcutPanel(
          title: '최근 분석',
          icon: Icons.history,
          players: recentPlayers,
          loading: loadingStore,
          emptyText: '닉네임을 검색하면 시즌 지표와 최근 매치를 확인할 수 있어요.',
          onTap: (player) =>
              onSearch(nickname: player.nickname, platform: player.platform),
        ),
      ],
    );
  }
}

class _PlayerShortcutPanel extends StatelessWidget {
  const _PlayerShortcutPanel({
    required this.title,
    required this.icon,
    required this.players,
    required this.loading,
    required this.emptyText,
    required this.onTap,
  });

  final String title;
  final IconData icon;
  final List<StoredPlayer> players;
  final bool loading;
  final String emptyText;
  final ValueChanged<StoredPlayer> onTap;

  @override
  Widget build(BuildContext context) {
    return SectionBand(
      title: title,
      icon: icon,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (loading)
            const LinearProgressIndicator()
          else if (players.isEmpty)
            Text(
              emptyText,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: BgmsColors.textSecondary),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: players
                  .map(
                    (player) => InputChip(
                      avatar: const Icon(Icons.history, size: 18),
                      label: Text('${player.nickname} · ${player.platform}'),
                      onPressed: () => onTap(player),
                    ),
                  )
                  .toList(),
            ),
        ],
      ),
    );
  }
}

enum _StatsSection { summary, matches, ai }

class _StatsContent extends StatefulWidget {
  const _StatsContent({
    super.key,
    required this.bundle,
    required this.selectedSeason,
    required this.onSeasonChanged,
    this.refreshRemainingSeconds,
    this.preferredQueue,
    this.preferredMode,
    required this.onModeChanged,
    required this.section,
    required this.onSectionChanged,
    this.historyRepository,
  });

  final PlayerMatchHistoryRepository? historyRepository;
  final PlayerStatsBundle bundle;
  final String? selectedSeason;
  final ValueChanged<String?> onSeasonChanged;
  final int? refreshRemainingSeconds;
  final String? preferredQueue;
  final String? preferredMode;
  final void Function(String queue, String mode) onModeChanged;

  /// 새로고침으로 다시 그려져도 보던 구역(요약·매치·AI)을 유지한다.
  final _StatsSection section;
  final ValueChanged<_StatsSection> onSectionChanged;

  @override
  State<_StatsContent> createState() => _StatsContentState();
}

class _StatsContentState extends State<_StatsContent> {
  static const double _targetCombatKD = 2.0;
  static const double _targetTacticalADR = 300.0;
  static const double _targetSurvivalSeconds = 1200.0;
  static const double _targetAvgAssists = 1.5;

  late String _selectedQueue;
  late String _selectedMode;
  late _StatsSection _section = widget.section;

  @override
  void initState() {
    super.initState();
    final initial = widget.bundle.profile.firstPlayedMode;
    _selectedQueue = widget.preferredQueue ?? initial.queue;
    _selectedMode = widget.preferredMode ?? initial.mode;
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.bundle.profile;

    // 현재 선택된 큐/모드의 스탯 추출
    final queueStats = profile.modeStats[_selectedQueue];
    final currentStats = queueStats?[_selectedMode];
    final bool hasStats = currentStats != null && currentStats.roundsPlayed > 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. 프로필 헤더 & 시즌 필터 드롭다운
        _ProfileHeader(
          profile: profile,
          selectedSeason: widget.selectedSeason,
          onSeasonChanged: widget.onSeasonChanged,
          refreshRemainingSeconds: widget.refreshRemainingSeconds,
        ),
        for (final notice in _statusNotices(profile))
          Padding(
            padding: const EdgeInsets.only(top: BgmsSpacing.sm),
            child: Text(
              notice,
              style: const TextStyle(color: BgmsColors.textSecondary),
            ),
          ),
        const SizedBox(height: BgmsSpacing.lg),
        DefaultTabController(
          length: _StatsSection.values.length,
          initialIndex: _section.index,
          child: TabBar(
            onTap: (index) {
              setState(() => _section = _StatsSection.values[index]);
              widget.onSectionChanged(_section);
            },
            tabs: const [
              Tab(text: '요약'),
              Tab(text: '매치'),
              Tab(text: 'AI 분석'),
            ],
          ),
        ),
        const SizedBox(height: BgmsSpacing.lg),
        if (_section == _StatsSection.matches)
          _MatchSummaryPanel(
            bundle: widget.bundle,
            historyRepository: widget.historyRepository,
          )
        else if (_section == _StatsSection.ai) ...[
          GroupedList(
            title: '팀 분석',
            children: [
              GroupedRow(
                icon: Icons.groups_outlined,
                title: '스쿼드 분석',
                subtitle: '같이 한 팀원별 협업 등급과 AI 코칭',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SquadScreen(
                      nickname: profile.nickname,
                      platform: profile.platform,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: BgmsSpacing.xl),
          AiCoachingCard(bundle: widget.bundle),
        ] else ...[
          // 큐 선택 세그먼트 탭
          _buildQueueSegmentedControl(),
          const SizedBox(height: 8),

          // 모드 선택 슬라이딩 칩
          _buildModeChips(),
          const SizedBox(height: 16),

          // 2. 스탯 렌더링 또는 Empty State
          if (hasStats) ...[
            if (_selectedQueue == 'ranked') ...[
              _TierInfoPanel(key: ValueKey(_selectedMode), stats: currentStats),
              const SizedBox(height: 12),
            ],
            SectionBand(
              title: '성향 분석',
              icon: Icons.radar_outlined,
              child: BgmsCard(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: SizedBox(
                  height: 220,
                  child: RadarChartWidget(
                    combat: _calculateCombatScore(currentStats),
                    tactical: _calculateTacticalScore(currentStats),
                    survival: _calculateSurvivalScore(currentStats),
                    teamwork: _calculateTeamworkScore(currentStats),
                    grit: currentStats.top10Rate,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),

            // 6개 주요 메트릭 그리드
            _MetricsGrid(
              stats: currentStats,
              recentMatches: widget.bundle.matches
                  .where(
                    (m) =>
                        MatchModeFilters.normalize(m.gameMode) == _selectedMode,
                  )
                  .take(20)
                  .toList(),
              isRanked: _selectedQueue == 'ranked',
            ),
          ] else if (profile.statsAvailability[_selectedQueue]?.status ==
              StatsAvailabilityStatus.unavailable) ...[
            const _StatePanel(
              icon: Icons.cloud_off_outlined,
              title: '시즌 지표 조회 불가',
              body: '이 큐의 전적을 지금 확인할 수 없습니다. 플레이 기록이 없다는 뜻은 아닙니다.',
            ),
          ] else ...[
            _EmptyStatsPanel(
              queueLabel: _selectedQueue == 'ranked' ? '경쟁전' : '일반전',
              modeLabel: _selectedMode == 'squad'
                  ? '스쿼드'
                  : _selectedMode == 'duo'
                  ? '듀오'
                  : '솔로',
            ),
          ],
          RecentOverviewSection(
            matches: widget.bundle.matches,
            platform: profile.platform,
          ),
        ],
      ],
    );
  }

  /// 정상 상태는 숨기고, 사용자가 알아야 할 갱신·수집 실패만 문장으로 돌려준다.
  List<String> _statusNotices(PlayerStatsProfile profile) {
    final bundle = widget.bundle;
    return [
      if (bundle.refreshError != null)
        '최신 갱신 실패 · 이전 기록을 유지합니다. ${bundle.refreshError}'
      else
        ?switch (profile.syncStatus) {
          PlayerSyncStatus.partial =>
            profile.updatedAt == null
                ? '일부 전적 갱신 실패 · 저장된 기록 기준 시각을 확인할 수 없습니다.'
                : '일부 전적 갱신 실패 · 이전 기록 기준 시간을 유지합니다.',
          PlayerSyncStatus.saveFailed =>
            profile.updatedAt == null
                ? 'DB 저장 실패 · 새 저장이 완료되지 않았습니다. 저장된 기록 기준 시각을 확인할 수 없습니다.'
                : 'DB 저장 실패 · 새 저장이 완료되지 않았습니다. 이전 기록 기준 시간을 유지합니다.',
          _ => null,
        },
      ?bundle.collectionMessage,
      if (profile.historyDiscoveryStatus == HistoryDiscoveryStatus.failed)
        '최신 경기를 가져오지 못했습니다. 저장된 경기는 경기 이력에서 볼 수 있습니다.',
    ];
  }

  Widget _buildQueueSegmentedControl() {
    return Container(
      decoration: BoxDecoration(
        color: BgmsColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: BgmsColors.border),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          Expanded(child: _buildQueueTabItem('ranked', '경쟁전')),
          Expanded(child: _buildQueueTabItem('normal', '일반전')),
        ],
      ),
    );
  }

  Widget _buildQueueTabItem(String queueKey, String label) {
    final isSelected = _selectedQueue == queueKey;
    return Semantics(
      button: true,
      selected: isSelected,
      child: InkWell(
        onTap: () {
          if (!isSelected) {
            setState(() {
              _selectedQueue = queueKey;
              widget.onModeChanged(_selectedQueue, _selectedMode);
            });
          }
        },
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? BgmsColors.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: isSelected ? Colors.black : BgmsColors.textSecondary,
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModeChips() {
    final modes = [
      {'key': 'solo', 'label': '솔로'},
      {'key': 'duo', 'label': '듀오'},
      {'key': 'squad', 'label': '스쿼드'},
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: modes.map((mode) {
          final isSelected = _selectedMode == mode['key'];
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              materialTapTargetSize: MaterialTapTargetSize.padded,
              label: Text(mode['label']!),
              selected: isSelected,
              onSelected: (selected) {
                if (selected) {
                  setState(() {
                    _selectedMode = mode['key']!;
                    widget.onModeChanged(_selectedQueue, _selectedMode);
                  });
                }
              },
              selectedColor: BgmsColors.accent,
              backgroundColor: BgmsColors.surface,
              labelStyle: TextStyle(
                color: isSelected ? Colors.black : BgmsColors.textSecondary,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(
                  color: isSelected ? BgmsColors.accent : BgmsColors.border,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  double _calculateCombatScore(GameModeStats stats) {
    return (stats.kd / _targetCombatKD * 100).clamp(0.0, 100.0);
  }

  double _calculateTacticalScore(GameModeStats stats) {
    return (stats.adr / _targetTacticalADR * 100).clamp(0.0, 100.0);
  }

  double _calculateSurvivalScore(GameModeStats stats) {
    if (stats.roundsPlayed == 0) return 0.0;
    final avgSurvival = stats.timeSurvived / stats.roundsPlayed;
    return (avgSurvival / _targetSurvivalSeconds * 100).clamp(0.0, 100.0);
  }

  double _calculateTeamworkScore(GameModeStats stats) {
    if (stats.roundsPlayed == 0) return 0.0;
    if (_selectedMode == 'solo') {
      // 솔로 모드에서는 어시스트가 불가능하므로, 탑10 비율(최소 20점 보장)로 보정하여 0점 수렴 방지
      return stats.top10Rate.clamp(20.0, 100.0);
    }
    final avgAssists = stats.assists / stats.roundsPlayed;
    return (avgAssists / _targetAvgAssists * 100).clamp(0.0, 100.0);
  }
}

/// 티어 색상은 웹 TIER_STYLE과 대응하는 공용 토큰을 쓴다.
///
/// 화면마다 색이 갈리지 않도록 [BgmsColors.tierColor]로 위임한다.
Color _getTierColor(String tierName) {
  if (tierName.isEmpty || tierName == '일반전') return BgmsColors.accent;
  final color = BgmsColors.tierColor(tierName);
  return color == BgmsColors.textMuted ? BgmsColors.accent : color;
}

class _TierInfoPanel extends StatelessWidget {
  const _TierInfoPanel({super.key, required this.stats});

  final GameModeStats stats;

  @override
  Widget build(BuildContext context) {
    final tierName = stats.currentTierName;
    final rp = stats.currentRankPoint;
    final bestRp = stats.bestRankPoint;

    // RP를 다음 백 단위 기준 진척도로 환산
    final double progress = (rp % 100) / 100.0;

    final Color tierColor = _getTierColor(tierName);

    return BgmsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // 웹과 같은 서버 티어 이미지를 쓴다.
              TierIcon(
                tier: stats.currentTier?['tier']?.toString(),
                subTier: stats.currentTier?['subTier']?.toString(),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedSwitcher(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 220),
                      child: Text(
                        tierName,
                        key: ValueKey(tierName),
                        style: const TextStyle(
                          color: BgmsColors.textPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    TweenAnimationBuilder<int>(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 360),
                      tween: IntTween(begin: rp, end: rp),
                      curve: Curves.easeOut,
                      builder: (context, value, _) => Text(
                        '현재 RP: $value  (최고 RP: $bestRp)',
                        semanticsLabel: '현재 RP $rp, 최고 RP $bestRp',
                        style: const TextStyle(
                          color: BgmsColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LinearProgressIndicator(
            value: progress,
            backgroundColor: BgmsColors.border,
            color: tierColor,
            minHeight: 6,
            borderRadius: BorderRadius.circular(3),
          ),
        ],
      ),
    );
  }
}

class _MetricsGrid extends StatelessWidget {
  const _MetricsGrid({
    required this.stats,
    required this.recentMatches,
    required this.isRanked,
  });

  final GameModeStats stats;
  final List<MatchSummary> recentMatches;
  final bool isRanked;

  @override
  Widget build(BuildContext context) {
    // 시즌 지표에 다른 큐의 최근 경기를 섞지 않는다.
    final avgSurvivalTime = stats.roundsPlayed > 0
        ? stats.timeSurvived / stats.roundsPlayed
        : 0.0;
    final top10Rate = stats.top10Rate;
    final rankedSamples = recentMatches
        .where(
          (match) =>
              !match.isFallback &&
              match.matchType?.trim().toLowerCase() == 'competitive' &&
              match.kills != null,
        )
        .toList();
    final sampledKills = rankedSamples.fold<int>(
      0,
      (total, match) => total + match.kills!,
    );
    final sampledHeadshots = rankedSamples.fold<int>(
      0,
      (total, match) => total + match.headshotKills,
    );
    // 경쟁전 API는 헤드샷 합계를 제공하지 않는다. 확인된 경쟁전 표본만 쓴다.
    final headshotRate = isRanked
        ? sampledKills > 0
              ? sampledHeadshots / sampledKills * 100.0
              : 0.0
        : stats.kills > 0
        ? stats.headshotKills / stats.kills * 100.0
        : 0.0;
    final survivalTotalSeconds = avgSurvivalTime.round();
    final survivalStr = stats.roundsPlayed > 0
        ? '${survivalTotalSeconds ~/ 60}분 ${survivalTotalSeconds % 60}초'
        : '-';
    final headshotStr = isRanked && rankedSamples.isEmpty
        ? '-'
        : '${headshotRate.toStringAsFixed(1)}%';

    final metrics = [
      _Metric('KDA', stats.kda.toStringAsFixed(2), Icons.adjust),
      _Metric('ADR', stats.adr.toStringAsFixed(1), Icons.bolt),
      _Metric('승률', '${stats.winRate.toStringAsFixed(1)}%', Icons.emoji_events),
      _Metric('평균 생존 시간', survivalStr, Icons.hourglass_empty),
      _Metric('Top 10', '${top10Rate.toStringAsFixed(1)}%', Icons.leaderboard),
      _Metric(isRanked ? '최근 경쟁전 헤드샷' : '헤드샷 비율', headshotStr, Icons.gps_fixed),
    ];

    return SectionBand(
      title: '주요 지표',
      icon: Icons.insights_outlined,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final columns = (constraints.maxWidth / (112 * scale)).floor().clamp(
            1,
            3,
          );
          const gap = BgmsSpacing.sm;
          final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final metric in metrics)
                SizedBox(
                  width: width,
                  child: BgmsCard(
                    padding: const EdgeInsets.symmetric(
                      vertical: BgmsSpacing.md,
                      horizontal: BgmsSpacing.sm,
                    ),
                    child: Column(
                      children: [
                        Icon(
                          metric.icon,
                          size: 18,
                          color: BgmsColors.textSecondary,
                        ),
                        const SizedBox(height: BgmsSpacing.xs),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            metric.value,
                            style: BgmsText.number(
                              26,
                              color: metric == metrics.first
                                  ? BgmsColors.accent
                                  : BgmsColors.textPrimary,
                            ),
                          ),
                        ),
                        Text(
                          metric.label,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(color: BgmsColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _EmptyStatsPanel extends StatelessWidget {
  const _EmptyStatsPanel({required this.queueLabel, required this.modeLabel});

  final String queueLabel;
  final String modeLabel;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: BgmsColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: BgmsColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              size: 48,
              color: BgmsColors.textMuted,
            ),
            const SizedBox(height: 16),
            const Text(
              '해당 모드 플레이 기록 없음',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: BgmsColors.textPrimary,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '현재 시즌의 $queueLabel ($modeLabel) 플레이 기록이 아직 없습니다.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: BgmsColors.textMuted, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

class _MatchSummaryPanel extends StatelessWidget {
  const _MatchSummaryPanel({required this.bundle, this.historyRepository});

  final PlayerStatsBundle bundle;
  final PlayerMatchHistoryRepository? historyRepository;

  @override
  Widget build(BuildContext context) {
    final profile = bundle.profile;

    void open(Widget screen) => Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => screen));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 새로고침으로 bundle이 바뀌면 DB 목록도 처음부터 다시 읽는다.
        _DbMatchList(
          key: ValueKey((profile.platform, profile.nickname)),
          bundle: bundle,
          repository: historyRepository,
        ),
        const SizedBox(height: BgmsSpacing.xl),
        GroupedList(
          title: '더 보기',
          children: [
            GroupedRow(
              icon: Icons.workspace_premium_outlined,
              title: '무기 숙련도',
              onTap: () => open(
                WeaponMasteryScreen(
                  nickname: profile.nickname,
                  platform: profile.platform,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 매치 탭 목록. 웹처럼 BGMS DB에 저장된 경기를 20경기씩 보여준다.
///
/// DB 목록을 못 읽으면 PUBG 최근 매치 요약(bundle.matches)으로 대신한다.
class _DbMatchList extends StatefulWidget {
  const _DbMatchList({super.key, required this.bundle, this.repository});

  final PlayerStatsBundle bundle;
  final PlayerMatchHistoryRepository? repository;

  @override
  State<_DbMatchList> createState() => _DbMatchListState();
}

class _DbMatchListState extends State<_DbMatchList> {
  late final _repository = widget.repository ?? PlayerMatchHistoryRepository();
  final List<MatchSummary> _matches = [];
  PlayerMatchHistoryPage? _lastPage;
  bool _loading = true;
  String? _error;
  String _filter = 'all';
  int _generation = 0;
  bool _newRecords = false;
  bool _retryFirst = false;

  @override
  void didUpdateWidget(covariant _DbMatchList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bundle.profile != widget.bundle.profile) {
      _load(first: true);
    } else if (oldWidget.bundle.historyRevision !=
        widget.bundle.historyRevision) {
      // 사용자가 더 보기로 이동한 위치는 새 경기 수집이 끝나도 유지한다.
      if ((_lastPage?.page ?? 0) > 1 || (_loading && _matches.isNotEmpty)) {
        _newRecords = true;
      } else {
        _load(first: true);
      }
    }
  }

  // 웹 components/stat/matches/MatchFeed.tsx FILTERS와 같은 서버 필터.
  static const _filters = {
    'all': '전체',
    'normal': '일반전',
    'ranked': '경쟁전',
    'casual': '캐주얼',
    'arcade': '아케이드',
    'tdm': 'TDM',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _selectFilter(String filter) {
    if (filter == _filter || _loading) return;
    _filter = filter;
    _matches.clear();
    _lastPage = null;
    _load(first: true);
  }

  Future<void> _load({bool first = false}) async {
    final generation = ++_generation;
    final profile = widget.bundle.profile;
    final page = first ? 1 : (_lastPage?.page ?? 0) + 1;
    final filter = _filter;
    setState(() {
      _loading = true;
      if (first) _newRecords = false;
      _error = null;
    });
    try {
      final result = await _repository.fetchPage(
        nickname: profile.nickname,
        platform: profile.platform,
        page: page,
        filter: filter,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _lastPage = result;
        if (first) _matches.clear();
        final seen = _matches.map((m) => m.matchId).toSet();
        _matches.addAll(result.matches.where((m) => seen.add(m.matchId)));
        _loading = false;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _retryFirst = first;
        _error = ApiException.from(error).message;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.bundle.profile;
    final muted = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: BgmsColors.textSecondary);
    // 저장 이력이 unavailable뿐이면 확인된 최근 요약을 먼저 표시한다.
    // 다음 페이지가 남아 있으면 더 보기와 필터를 그대로 둔다.
    final recent = widget.bundle.matches.where(
      (m) =>
          !m.isFallback &&
          (m.rank ?? 0) > 0 &&
          (m.kills ?? -1) >= 0 &&
          (m.damage ?? -1) >= 0,
    );
    final useRecent =
        _filter == 'all' &&
        _lastPage?.hasNextPage != true &&
        _matches.every((m) => m.isFallback) &&
        recent.isNotEmpty;
    final useFallback =
        useRecent || (_filter == 'all' && _lastPage == null && !_loading);
    // DB 목록에는 사망 판정이 없으므로 최근 20경기 요약에서 같은 경기의 판정을 붙인다.
    final deaths = {
      for (final match in widget.bundle.matches)
        if (match.death != null) match.matchId: match.death,
    };
    final matches = [
      for (final match
          in useRecent
              ? recent
              : useFallback
              ? widget.bundle.matches
              : _matches)
        match.withDeath(deaths[match.matchId]),
    ];
    final repeatOrdinals = buildRepeatKillerOrdinals(matches);
    final total = _lastPage?.totalCount;

    return SectionBand(
      title: useFallback ? '최근 매치' : '전체 매치',
      action: Text(
        total == null || useFallback ? '${matches.length}경기' : '총 $total경기',
        style: Theme.of(
          context,
        ).textTheme.labelMedium?.copyWith(color: BgmsColors.textSecondary),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!useFallback)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final entry in _filters.entries)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(entry.value),
                          selected: entry.key == _filter,
                          showCheckmark: false,
                          onSelected: (_) => _selectFilter(entry.key),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          if (useFallback && _error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                '저장된 경기 목록을 불러오지 못해 최근 매치만 보여줍니다. $_error',
                style: muted,
              ),
            ),
          if (useFallback &&
              widget.bundle.summaryError != null &&
              widget.bundle.collectionMessage != widget.bundle.summaryError)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                '최근 매치 요약을 불러오지 못했습니다. ${widget.bundle.summaryError}',
                style: muted,
              ),
            ),
          if (_newRecords)
            TextButton(
              onPressed: _loading ? null : () => _load(first: true),
              child: const Text('새 경기 확인하기'),
            ),
          if (_error != null && _matches.isEmpty && !useFallback)
            Text(_error!, style: muted),
          if (_error != null && _matches.isEmpty)
            TextButton(onPressed: _load, child: const Text('저장된 경기 다시 불러오기')),
          if (_loading && matches.isEmpty)
            const LoadingCard(lines: 4, label: '저장된 경기를 불러오고 있습니다')
          else if (matches.isEmpty && widget.bundle.collecting)
            Text('최근 경기를 확인하고 있습니다.', style: muted)
          else if (matches.isEmpty &&
              _error == null &&
              widget.bundle.summaryError == null)
            Text('저장된 경기가 없습니다. 오른쪽 위 새로고침으로 최신 경기를 가져오세요.', style: muted)
          else
            for (final match in matches)
              MatchCard(
                match: match,
                profile: profile,
                repeatKillerOrdinal: repeatOrdinals[match.matchId],
              ),
          if (!useFallback && _matches.isNotEmpty) ...[
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('경기를 불러오지 못했습니다. $_error', style: muted),
              ),
            if (_lastPage?.hasNextPage == true || _error != null)
              OutlinedButton(
                onPressed: _loading
                    ? null
                    : () => _load(first: _error != null && _retryFirst),
                child: Text(
                  _loading
                      ? '불러오는 중...'
                      : _error != null
                      ? '다시 시도'
                      : '20경기 더 보기 (${_matches.length}/$total)',
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _StatePanel extends StatelessWidget {
  const _StatePanel({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: BgmsColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: BgmsColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(icon, size: 48, color: BgmsColors.textMuted),
            const SizedBox(height: 16),
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: BgmsColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              body,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: BgmsColors.textSecondary,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadingPanel extends StatelessWidget {
  const _LoadingPanel({required this.nickname, required this.platform});

  final String nickname;
  final String platform;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: BgmsCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: BgmsColors.accent,
                  ),
                ),
                const SizedBox(width: BgmsSpacing.sm),
                Expanded(
                  child: Text(
                    '$nickname 님의 전적을 분석하고 있습니다',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  platform.toUpperCase(),
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: BgmsColors.textMuted),
                ),
              ],
            ),
            const SizedBox(height: BgmsSpacing.lg),
            const SkeletonBox(height: 72, borderRadius: BgmsRadius.md),
            const SizedBox(height: BgmsSpacing.sm),
            const Row(
              children: [
                Expanded(child: SkeletonBox(height: 52)),
                SizedBox(width: BgmsSpacing.sm),
                Expanded(child: SkeletonBox(height: 52)),
                SizedBox(width: BgmsSpacing.sm),
                Expanded(child: SkeletonBox(height: 52)),
              ],
            ),
            const SizedBox(height: BgmsSpacing.sm),
            const SkeletonBox(height: 44),
            const SizedBox(height: BgmsSpacing.sm),
            const SkeletonBox(height: 44),
          ],
        ),
      ),
    );
  }
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({
    required this.message,
    this.onRetry,
    this.suggestions = const [],
    this.onSuggestionTap,
    this.retryAfterSeconds,
  });

  final String message;
  final VoidCallback? onRetry;

  /// 닉네임을 찾지 못했을 때 서버가 제안한 유사 플레이어.
  final List<PlayerSuggestion> suggestions;
  final void Function(PlayerSuggestion suggestion)? onSuggestionTap;
  final int? retryAfterSeconds;

  @override
  Widget build(BuildContext context) {
    final onRetry = this.onRetry;
    final onSuggestionTap = this.onSuggestionTap;
    return Card(
      color: BgmsColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: BgmsColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(Icons.error_outline, size: 48, color: BgmsColors.danger),
            const SizedBox(height: 16),
            Text(
              '전적을 불러오지 못했습니다',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: BgmsColors.textSecondary),
            ),
            if (suggestions.isNotEmpty && onSuggestionTap != null) ...[
              const SizedBox(height: 16),
              Text(
                '혹시 이 플레이어를 찾으셨나요?',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: BgmsColors.textSecondary,
                  letterSpacing: 0,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final suggestion in suggestions.take(6))
                    ActionChip(
                      avatar: const Icon(Icons.person_search, size: 16),
                      label: Text(
                        '${suggestion.nickname} · ${suggestion.platform}',
                      ),
                      onPressed: () => onSuggestionTap(suggestion),
                    ),
                ],
              ),
            ],
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('다시 시도'),
              ),
            ],
            if (retryAfterSeconds != null) ...[
              const SizedBox(height: 12),
              Text(
                '${retryAfterSeconds!}초 후 다시 시도할 수 있습니다.',
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: BgmsColors.textMuted),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Metric {
  const _Metric(this.label, this.value, this.icon);

  final String label;
  final String value;
  final IconData icon;
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({
    required this.profile,
    required this.selectedSeason,
    required this.onSeasonChanged,
    this.refreshRemainingSeconds,
  });

  final PlayerStatsProfile profile;
  final String? selectedSeason;
  final ValueChanged<String?> onSeasonChanged;
  final int? refreshRemainingSeconds;

  @override
  Widget build(BuildContext context) {
    final updatedAt = profile.updatedAt;
    final seasons = profile.seasonsList;

    // 만약 API에서 주는 현재 활성 시즌이 있고 selectedSeason이 설정 안 되었을 때 대응
    final String currentSeasonId = selectedSeason ?? profile.seasonId ?? '';

    return BgmsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            profile.nickname,
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 2),
          Text(
            profile.platform.toUpperCase(),
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: BgmsColors.textSecondary),
          ),
          const SizedBox(height: 16),
          const Divider(color: BgmsColors.border, height: 1),
          const SizedBox(height: 12),

          // 시즌 필터 드롭다운 UI
          Wrap(
            spacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.calendar_month_outlined,
                    size: 18,
                    color: BgmsColors.textSecondary,
                  ),
                  SizedBox(width: 6),
                  Text(
                    '조회 시즌',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: BgmsColors.textSecondary,
                    ),
                  ),
                ],
              ),
              if (seasons.isEmpty)
                Text(
                  currentSeasonId.isEmpty
                      ? '기본 시즌'
                      : seasonLabel(currentSeasonId),
                  style: const TextStyle(
                    color: BgmsColors.accent,
                    fontWeight: FontWeight.bold,
                  ),
                )
              else
                DropdownButton<String>(
                  value: seasons.contains(currentSeasonId)
                      ? currentSeasonId
                      : seasons.first,
                  dropdownColor: BgmsColors.surface,
                  underline: const SizedBox(),
                  icon: const Icon(
                    Icons.arrow_drop_down,
                    color: BgmsColors.accent,
                  ),
                  style: const TextStyle(
                    color: BgmsColors.accent,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                  items: seasons.map((season) {
                    return DropdownMenuItem<String>(
                      value: season,
                      child: Text(seasonLabel(season)),
                    );
                  }).toList(),
                  onChanged: onSeasonChanged,
                ),
            ],
          ),
          if (updatedAt != null) ...[
            const SizedBox(height: 12),
            Text(
              '시즌 기록 기준: ${updatedAt.toLocal()}'.split('.').first,
              style: const TextStyle(color: BgmsColors.textMuted, fontSize: 11),
            ),
          ],
          _AvailabilityNotice(
            availability: profile.statsAvailability,
            retryAfterSeconds: refreshRemainingSeconds,
          ),
        ],
      ),
    );
  }
}

class _AvailabilityNotice extends StatelessWidget {
  const _AvailabilityNotice({
    required this.availability,
    this.retryAfterSeconds,
  });

  final Map<String, StatsAvailability> availability;
  final int? retryAfterSeconds;

  @override
  Widget build(BuildContext context) {
    final states = availability.entries
        .where((entry) => entry.value.status != StatsAvailabilityStatus.ready)
        .toList(growable: false);
    final retry = retryAfterSeconds;
    if (states.isEmpty && retry == null) return const SizedBox.shrink();

    String queueLabel(String queue) => queue == 'ranked' ? '경쟁전' : '일반전';
    String stateText(MapEntry<String, StatsAvailability> entry) {
      return switch (entry.value.status) {
        StatsAvailabilityStatus.stale =>
          '${queueLabel(entry.key)}은 이전 동기화 기록입니다.',
        StatsAvailabilityStatus.unavailable =>
          '${queueLabel(entry.key)} 데이터를 지금 불러올 수 없습니다.',
        StatsAvailabilityStatus.unknown => '',
        StatsAvailabilityStatus.ready => '',
      };
    }

    final messages = states
        .map(stateText)
        .where((message) => message.isNotEmpty)
        .toList();
    if (retry != null && retry > 0) {
      messages.add('$retry초 후 새로고침할 수 있습니다.');
    }
    if (messages.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, size: 15, color: BgmsColors.textMuted),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              messages.join(' '),
              style: const TextStyle(color: BgmsColors.textMuted, fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }
}
