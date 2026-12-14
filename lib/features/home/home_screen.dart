import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/app_config.dart';
import '../../core/network/api_exception.dart';
import '../../core/observability/app_logger.dart';
import '../../core/player/player_search_flow.dart';
import '../../core/player/player_suggestion_controller.dart';
import '../../core/storage/local_player_store.dart';
import '../../core/theme/bgms_theme.dart';
import '../../core/widgets/bgms_brand_header.dart';
import '../../core/widgets/app_panels.dart';
import '../../core/widgets/player_search_bar.dart';
import '../../navigation/shell_scaffold.dart';
import '../notifications/notification_bell.dart';
import '../stats/player_stats_repository.dart';
import 'widgets/home_dashboard_sections.dart';
import 'widgets/home_feed_sections.dart';
import 'widgets/home_player_panel.dart';
import '../../core/widgets/player_suggestion_list.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.preferencesLoader,
    this.suggestionFetcher,
    this.statsRepository,
  });

  final Future<SharedPreferences> Function()? preferencesLoader;

  /// 홈 플레이어 패널의 전적 조회. 지정하지 않으면 기본 API 클라이언트를 쓴다.
  final PlayerStatsRepository? statsRepository;

  /// 닉네임 자동완성 조회. 지정하지 않으면 자동완성을 비활성한다.
  ///
  /// 위젯 테스트가 네트워크를 타지 않도록 주입 지점을 남긴다.
  final PlayerSuggestionFetcher? suggestionFetcher;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _nicknameController = TextEditingController();
  String _platform = 'steam';
  late final Future<void> _storeReady;
  LocalPlayerStore? _store;
  List<StoredPlayer> _recentPlayers = const [];
  List<StoredPlayer> _favoritePlayers = const [];
  StoredPlayer? _myPlayer;
  bool _loadingStore = true;
  bool _searching = false;
  String? _nicknameError;
  bool? _wasActive;
  int _panelRevision = 0;
  PlayerSuggestionController? _suggestionController;

  @override
  void initState() {
    super.initState();
    _storeReady = _loadStore();

    final fetcher = widget.suggestionFetcher;
    if (fetcher != null) {
      _suggestionController =
          PlayerSuggestionController(
              fetch: (query) => _fetchMergedSuggestions(fetcher, query),
              onError: (error, stackTrace) {
                AppObservability.logger.warning(
                  '닉네임 자동완성 조회에 실패했습니다.',
                  error: error,
                  stackTrace: stackTrace,
                  context: {
                    'feature': 'home',
                    'operation': 'fetch_suggestions',
                  },
                );
              },
            )
            ..onChanged = () {
              if (mounted) setState(() {});
            };
    }
  }

  @override
  void dispose() {
    _suggestionController?.dispose();
    _nicknameController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isActive = ShellTabScope.maybeOf(context)?.currentIndex == 0;
    if (isActive && _wasActive == false) {
      _refreshPlayers(reloadPanel: true);
    }
    _wasActive = isActive;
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
        '최근 검색 기록을 불러오지 못했습니다.',
        error: error,
        stackTrace: stackTrace,
        context: {'feature': 'home', 'operation': 'load_player_store'},
      );
    } finally {
      if (mounted) {
        setState(() => _loadingStore = false);
      }
    }
  }

  Future<void> _refreshPlayers({bool reloadPanel = false}) async {
    final store = _store;
    if (store == null) return;
    final recent = await store.getRecentPlayers();
    final favorites = await store.getFavoritePlayers();
    final myPlayer = await _loadMyPlayer();
    if (!mounted) return;
    setState(() {
      _recentPlayers = recent;
      _favoritePlayers = favorites;
      _myPlayer = myPlayer;
      if (reloadPanel) _panelRevision++;
    });
  }

  /// 로그인했고 프로필에 배그 닉네임을 연결했으면 그 플레이어를 홈 주인공으로 쓴다.
  Future<StoredPlayer?> _loadMyPlayer() async {
    if (!AppConfig.local.canInitializeSupabase) return null;
    try {
      final client = Supabase.instance.client;
      if (client.auth.currentSession == null) return null;
      final row = await client.rpc('get_my_profile').maybeSingle();
      final nickname = row?['pubg_nickname']?.toString().trim() ?? '';
      if (nickname.isEmpty) return null;
      return StoredPlayer(
        nickname: nickname,
        platform: row?['pubg_platform']?.toString() ?? 'steam',
      );
    } catch (error, stackTrace) {
      // Supabase 미초기화(테스트·dart-define 없음)나 조회 실패면 최근 검색으로 대신한다.
      AppObservability.logger.warning(
        '홈 내 플레이어를 불러오지 못했습니다.',
        error: error,
        stackTrace: stackTrace,
        context: {'feature': 'home', 'operation': 'load_my_player'},
      );
      return null;
    }
  }

  /// 서버 후보와 로컬 기록을 합친다.
  ///
  /// 서버 `/api/pubg/suggest`는 색인된 닉네임만 돌려주므로 결과가 비는 경우가
  /// 잦다. 최근 검색과 즐겨찾기에서 일치하는 항목을 앞에 붙여 목록이
  /// 아예 뜨지 않는 상황을 줄인다.
  Future<List<PlayerSuggestion>> _fetchMergedSuggestions(
    PlayerSuggestionFetcher fetcher,
    String query,
  ) async {
    final local = _localSuggestions(query);
    try {
      final remote = await fetcher(query);
      final seen = <String>{};
      final merged = <PlayerSuggestion>[];
      for (final suggestion in [...local, ...remote]) {
        final key =
            '${suggestion.platform}:${suggestion.nickname.toLowerCase()}';
        if (seen.add(key)) merged.add(suggestion);
      }
      return merged;
    } catch (error) {
      // 서버 조회가 실패해도 로컬 기록만으로 후보를 제공한다.
      if (local.isEmpty) rethrow;
      return local;
    }
  }

  /// 최근 검색과 즐겨찾기에서 질의로 시작하거나 포함하는 항목을 찾는다.
  List<PlayerSuggestion> _localSuggestions(String query) {
    final lower = query.trim().toLowerCase();
    if (lower.isEmpty) return const [];

    final seen = <String>{};
    final matched = <PlayerSuggestion>[];
    for (final player in [..._favoritePlayers, ..._recentPlayers]) {
      if (!player.nickname.toLowerCase().contains(lower)) continue;
      if (!seen.add(player.id)) continue;
      matched.add(
        PlayerSuggestion(nickname: player.nickname, platform: player.platform),
      );
    }
    return matched;
  }

  /// 입력 변화를 받아 검증 문구를 지우고 자동완성을 갱신한다.
  void _onNicknameChanged() {
    _suggestionController?.onQueryChanged(_nicknameController.text);
    if (_nicknameError == null) return;
    setState(() => _nicknameError = null);
  }

  Future<void> _search({String? nickname, String? platform}) async {
    if (_searching) return;

    // 검색을 실행하면 후보 목록을 닫는다.
    _suggestionController?.clear();

    final cleanNickname = (nickname ?? _nicknameController.text).trim();
    final selectedPlatform = normalizePlayerPlatform(platform ?? _platform);
    if (cleanNickname.isEmpty) {
      if (!mounted) return;
      setState(() {
        _nicknameError = '닉네임을 입력해 주세요.';
      });
      return;
    }
    final requestUri = GoRouter.of(context).routeInformationProvider.value.uri;

    setState(() {
      _searching = true;
      _nicknameError = null;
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

      // 홈 복귀 시 목록을 다시 읽으므로 검색 경로에서는 프로필 RPC를 기다리지 않는다.
      if (!isPlayerSearchNavigationCurrent(
        requestUri: requestUri,
        currentUri: GoRouter.of(context).routeInformationProvider.value.uri,
      )) {
        return;
      }

      context.go(destination.location);
    } catch (error, stackTrace) {
      AppObservability.logger.error(
        '홈 플레이어 검색 중 오류가 발생했습니다.',
        error: error,
        stackTrace: stackTrace,
        context: {'feature': 'home', 'operation': 'search_player'},
      );
      if (!mounted) return;
      setState(() => _nicknameError = '검색 중 오류가 발생했습니다.');
    } finally {
      if (mounted) {
        setState(() => _searching = false);
      }
    }
  }

  Future<void> _toggleFavorite(StoredPlayer player) async {
    try {
      await _storeReady;
      final store = _store;
      if (store == null) return;

      await store.toggleFavorite(player.nickname, platform: player.platform);
      HapticFeedback.selectionClick();
      await _refreshPlayers();
    } catch (error, stackTrace) {
      AppObservability.logger.warning(
        '홈 즐겨찾기를 변경하지 못했습니다.',
        error: error,
        stackTrace: stackTrace,
        context: {'feature': 'home', 'operation': 'toggle_favorite'},
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final latestPlayer =
        _myPlayer ?? (_recentPlayers.isEmpty ? null : _recentPlayers.first);
    final remainingRecent = _recentPlayers
        .where((player) => player.id != latestPlayer?.id)
        .toList();

    // 셸이 Scaffold를 제공하지만, 홈을 단독으로 띄우는 경우에도
    // TextField와 InkWell이 요구하는 Material 기반을 보장한다.
    return Material(
      color: BgmsColors.bgBase,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BgmsBrandHeader(
              title: 'BGMS',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const NotificationBell(),
                  IconButton(
                    onPressed: () async {
                      await context.push('/my');
                      // 내 정보에서 최근 검색·즐겨찾기를 지웠을 수 있다.
                      await _refreshPlayers();
                    },
                    icon: const Icon(Icons.account_circle_outlined),
                    tooltip: '내 정보',
                  ),
                ],
              ),
            ),
            const SizedBox(height: BgmsSpacing.lg),
            if (latestPlayer != null) ...[
              SectionBand(
                title: _myPlayer == null ? '최근 검색한 플레이어' : '내 전적',
                icon: Icons.person_outline,
                child: HomePlayerPanel(
                  key: ValueKey(_panelRevision),
                  player: latestPlayer,
                  repository: widget.statsRepository,
                  isFavorite: _favoritePlayers.any(
                    (player) => player.id == latestPlayer.id,
                  ),
                  onOpen: () => _search(
                    nickname: latestPlayer.nickname,
                    platform: latestPlayer.platform,
                  ),
                  onFavoriteTap: () => _toggleFavorite(latestPlayer),
                ),
              ),
              const SizedBox(height: BgmsSpacing.lg),
            ] else if (!_loadingStore) ...[
              Text(
                '내 전적과 최근 경기를 한눈에',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: BgmsSpacing.xs),
              Text(
                'Steam 또는 Kakao를 선택하고 게임 닉네임을 입력하세요. 다음부터는 최근 검색한 전적이 여기에 표시돼요.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: BgmsColors.textSecondary,
                ),
              ),
              const SizedBox(height: BgmsSpacing.md),
            ],
            PlayerSearchBar(
              controller: _nicknameController,
              platform: _platform,
              searching: _searching,
              errorText: _nicknameError,
              onPlatformChanged: (platform) {
                setState(() => _platform = platform);
              },
              onSearch: _search,
              onTextChanged: _onNicknameChanged,
            ),
            if (_suggestionController != null)
              PlayerSuggestionList(
                suggestions: _suggestionController!.suggestions,
                onSelected: (suggestion) => _search(
                  nickname: suggestion.nickname,
                  platform: suggestion.platform,
                ),
              ),
            const SizedBox(height: 16),
            FavoritePlayersSection(
              players: _favoritePlayers,
              loading: _loadingStore,
              onTap: (player) =>
                  _search(nickname: player.nickname, platform: player.platform),
            ),
            if (_loadingStore || remainingRecent.isNotEmpty) ...[
              const SizedBox(height: 24),
              RecentActivitySection(
                players: remainingRecent,
                loading: _loadingStore,
                onTap: (player) => _search(
                  nickname: player.nickname,
                  platform: player.platform,
                ),
              ),
            ],
            const SizedBox(height: 24),
            HomeRankingSection(
              onOpenAll: () => context.push('/rankings'),
              onPlayerTap: (entry) =>
                  _search(nickname: entry.nickname, platform: entry.platform),
            ),
            const SizedBox(height: 24),
            HomeCommunitySection(
              onOpenAll: () => context.go('/board'),
              onPostTap: (postId) => context.go('/board/$postId'),
            ),
          ],
        ),
      ),
    );
  }
}
