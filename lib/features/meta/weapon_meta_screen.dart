import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/app_config.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/bgms_api_client.dart';
import '../../core/theme/bgms_theme.dart';
import 'weapon_meta_trend.dart';

class WeaponMetaScreen extends StatefulWidget {
  const WeaponMetaScreen({super.key, this.client});
  final BgmsApiClient? client;
  @override
  State<WeaponMetaScreen> createState() => _WeaponMetaScreenState();
}

class _WeaponMetaScreenState extends State<WeaponMetaScreen> {
  late final _client =
      widget.client ?? BgmsApiClient(baseUrl: AppConfig.local.apiBaseUrl);
  late Future<Map<String, dynamic>> _future;
  String _matchType = 'all';
  String? _patch;
  String _category = '전체';
  String? _trendWeapon;
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() =>
      _future = _client.fetchWeaponMeta(matchType: _matchType, patch: _patch);
  void _refresh() => setState(_load);

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('총기 메타')),
    body: FutureBuilder<Map<String, dynamic>>(
      future: _future,
      builder: (context, snapshot) {
        final data = snapshot.connectionState == ConnectionState.done
            ? snapshot.data
            : null;
        final weapons =
            (data?['weapons'] is List ? data!['weapons'] as List : const [])
                .whereType<Map>()
                .toList();
        final patches =
            (data?['patches'] is List ? data!['patches'] as List : const [])
                .whereType<Map>()
                .map((row) => row['version']?.toString())
                .whereType<String>()
                .toSet();
        final patch = _patch ?? data?['patchVersion']?.toString();
        final categories = {
          '전체',
          ...weapons.map((w) => w['weapon_category']?.toString() ?? '기타'),
        };
        final filtered = weapons.where(
          (w) => _category == '전체' || w['weapon_category'] == _category,
        );
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('BGMS에서 수집한 분석 경기의 패치 전후 기록입니다. 전체 PUBG 사용자 통계가 아닙니다.'),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final choice in const {
                  'all': '전체',
                  'official': '일반전',
                  'competitive': '경쟁전',
                }.entries)
                  ChoiceChip(
                    label: Text(choice.value),
                    selected: choice.key == _matchType,
                    onSelected: (value) {
                      if (value) {
                        setState(() {
                          _matchType = choice.key;
                          _category = '전체';
                          _trendWeapon = null;
                          _load();
                        });
                      }
                    },
                  ),
              ],
            ),
            if (patches.isNotEmpty)
              DropdownButtonFormField<String>(
                initialValue: patches.contains(patch) ? patch : null,
                key: ValueKey(patch),
                decoration: const InputDecoration(labelText: '패치'),
                items: [
                  for (final version in patches)
                    DropdownMenuItem(value: version, child: Text(version)),
                ],
                onChanged: (value) => setState(() {
                  _patch = value;
                  _load();
                }),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                // 고른 패치를 넘겨 파츠 조합 화면과 패치 선택을 맞춘다.
                onPressed: () => context.push(
                  Uri(
                    path: '/meta/loadouts',
                    queryParameters: {'patch': ?patch},
                  ).toString(),
                ),
                icon: const Icon(Icons.tune, size: 18),
                label: const Text('랭커 파츠 조합 보기'),
              ),
            ),
            if (snapshot.connectionState != ConnectionState.done)
              const LinearProgressIndicator()
            else if (snapshot.hasError || data?['success'] == false) ...[
              Text(
                snapshot.hasError
                    ? ApiException.from(snapshot.error!).message
                    : data?['message']?.toString() ?? '집계가 준비되지 않았습니다.',
              ),
              TextButton(onPressed: _refresh, child: const Text('다시 불러오기')),
            ] else ...[
              if (data?['message'] != null) Text(data!['message'].toString()),
              if (weapons.isEmpty) const Text('표시할 총기 표본이 없습니다.'),
              if (categories.length > 1)
                Wrap(
                  spacing: 8,
                  children: [
                    for (final category in categories)
                      FilterChip(
                        label: Text(category),
                        selected: category == _category,
                        onSelected: (_) => setState(() {
                          _category = category;
                          _trendWeapon = null;
                        }),
                      ),
                  ],
                ),
              const SizedBox(height: 16),
              Text(
                '일별 채용률 추세',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              Text(
                _category == '전체'
                    ? '총기 종류별로 피해가 기록된 경기 비율입니다. 점선은 패치 적용 시점입니다.'
                    : '선택한 종류나 총기의 피해가 기록된 경기 비율입니다. 점선은 패치 적용 시점입니다.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: BgmsColors.textSecondary,
                ),
              ),
              if (_category != '전체')
                DropdownButton<String?>(
                  value: _trendWeapon,
                  isExpanded: true,
                  items: [
                    DropdownMenuItem(value: null, child: Text('$_category 전체')),
                    for (final weapon in filtered)
                      if (weapon['weapon_name'] is String)
                        DropdownMenuItem(
                          value: weapon['weapon_name'] as String,
                          child: Text(weapon['weapon_name'] as String),
                        ),
                  ],
                  onChanged: (value) => setState(() => _trendWeapon = value),
                ),
              const SizedBox(height: 12),
              MetaTrendChart(
                lines: metaTrendLines(
                  data ?? const {},
                  category: _category == '전체' ? null : _category,
                  weapon: _trendWeapon,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                '패치 전후 총기별 지표',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              for (final weapon in filtered)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          weapon['weapon_name']?.toString() ?? '총기',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        for (final metric in _metaMetrics)
                          _MetricChangeRow(
                            label: metric.label,
                            before: metaMetric(weapon['pre_patch'], metric.key),
                            after: metaMetric(weapon['post_patch'], metric.key),
                            delta: metaDelta(
                              weapon['pre_patch'],
                              weapon['post_patch'],
                              metric.key,
                            ),
                          ),
                        const SizedBox(height: 8),
                        Text(
                          '선택 비율 표본: 전 ${_sample(weapon['pre_patch'])} · 후 ${_sample(weapon['post_patch'])} 경기',
                        ),
                        const Text('연속 명중은 해당 구간 표본 20개 이상일 때 표시합니다.'),
                      ],
                    ),
                  ),
                ),
            ],
          ],
        );
      },
    ),
  );
}

String _sample(Object? raw) =>
    raw is Map ? raw['match_count']?.toString() ?? '-' : '-';

String metaMetric(Object? raw, String key) {
  if (raw is! Map ||
      raw['match_count'] is! num ||
      (raw['match_count'] as num) <= 0) {
    return '-';
  }
  if (key == 'sustained_hits' && raw['burst_available'] != true) return '표본 부족';
  if (key != 'pick_share' &&
      raw['active_pick_count'] is num &&
      (raw['active_pick_count'] as num) <= 0) {
    return '-';
  }
  final value = raw[key];
  if (value is! num || !value.isFinite) return '-';
  return key == 'pick_share'
      ? '${value.toStringAsFixed(1)}%'
      : value.toStringAsFixed(
          key == 'sustained_hits' || key == 'kill_efficiency' ? 2 : 0,
        );
}

const _metaMetrics = [
  (key: 'pick_share', label: '선택 비율'),
  (key: 'avg_damage', label: '평균 딜량'),
  (key: 'kill_efficiency', label: '처치 효율'),
  (key: 'sustained_hits', label: '연속 명중'),
];

/// 웹 WeaponMetaDashboard signedDelta와 같은 증감 문구. 비교할 수 없으면 null.
/// 선택 비율은 두 구간 모두 경기가 있을 때, 딜량·효율은 두 구간 모두 쓰였을 때,
/// 연속 명중은 두 구간 모두 표본이 충분할 때만 비교한다.
String? metaDelta(Object? pre, Object? post, String key) {
  if (pre is! Map || post is! Map) return null;
  bool played(Map period) =>
      period['match_count'] is num && (period['match_count'] as num) > 0;
  bool picked(Map period) {
    final count = period['active_pick_count'] ?? period['pick_share'];
    return played(period) && count is num && count > 0;
  }

  final ok = switch (key) {
    'pick_share' => played(pre) && played(post),
    'sustained_hits' =>
      pre['burst_available'] == true && post['burst_available'] == true,
    _ => picked(pre) && picked(post),
  };
  final a = pre[key];
  final b = post[key];
  if (!ok || a is! num || b is! num) return null;
  final (decimals, unit) = switch (key) {
    'pick_share' => (1, '%p'),
    'sustained_hits' => (2, '발'),
    'kill_efficiency' => (2, ''),
    _ => (0, ''),
  };
  final rounded = double.parse((b - a).toStringAsFixed(decimals));
  if (rounded == 0) return '변동 없음';
  return '${rounded > 0 ? '+' : ''}${rounded.toStringAsFixed(decimals)}$unit';
}

/// 지표 한 줄: 이름 · 패치 전 → 패치 후 · 증감 배지(상승 청록 ↗, 하락 장미 ↘).
class _MetricChangeRow extends StatelessWidget {
  const _MetricChangeRow({
    required this.label,
    required this.before,
    required this.after,
    required this.delta,
  });

  final String label;
  final String before;
  final String after;
  final String? delta;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final delta = this.delta;
    final up = delta?.startsWith('+') ?? false;
    final down = delta?.startsWith('-') ?? false;
    final (bg, fg, icon, direction) = up
        ? (
            const Color(0xFF134E4A),
            const Color(0xFFCCFBF1),
            Icons.north_east,
            '상승',
          )
        : down
        ? (
            const Color(0xFF881337),
            const Color(0xFFFFE4E6),
            Icons.south_east,
            '하락',
          )
        : (BgmsColors.elevated, BgmsColors.textSecondary, Icons.remove, '');
    return Semantics(
      label:
          '$label 패치 전 $before, 패치 후 $after'
          '${delta == null ? '' : ', $direction $delta'}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            SizedBox(
              width: 76,
              child: Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: BgmsColors.textSecondary,
                ),
              ),
            ),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: before,
                      style: const TextStyle(color: BgmsColors.textSecondary),
                    ),
                    const TextSpan(
                      text: '  →  ',
                      style: TextStyle(color: BgmsColors.textMuted),
                    ),
                    TextSpan(
                      text: after,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            if (delta != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BgmsShape.box(
                  color: bg,
                  side: BorderSide.none,
                  size: BgmsShape.cutSmall,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 13, color: fg),
                    const SizedBox(width: 3),
                    Text(
                      delta,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: fg,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
