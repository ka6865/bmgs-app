import 'package:flutter/material.dart';

import '../../core/config/app_config.dart';
import '../../core/network/bgms_api_client.dart';
import '../../core/theme/bgms_theme.dart';
import '../../core/widgets/app_panels.dart';
import 'ranker_loadout_models.dart';

/// 웹 WeaponLoadouts: 랭커 파츠 조합과 그 안의 파츠별 명중률·첫 1초 피해.
/// 랭커 표본은 경쟁전에만 있으므로 matchType=competitive로 받는다.
class WeaponLoadoutsScreen extends StatefulWidget {
  const WeaponLoadoutsScreen({super.key, this.client, this.initialPatch});
  final BgmsApiClient? client;

  /// 총기 메타 화면에서 고른 패치를 이어받는다.
  final String? initialPatch;

  @override
  State<WeaponLoadoutsScreen> createState() => _WeaponLoadoutsScreenState();
}

class _WeaponLoadoutsScreenState extends State<WeaponLoadoutsScreen> {
  late final _client =
      widget.client ?? BgmsApiClient(baseUrl: AppConfig.local.apiBaseUrl);
  late String? _patch = widget.initialPatch;
  late Future<Map<String, dynamic>> _future;
  String? _weapon;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() => _future = _client.fetchWeaponMeta(
    matchType: 'competitive',
    patch: _patch,
  );
  void _refresh() => setState(_load);

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('랭커 파츠 조합')),
    body: FutureBuilder<Map<String, dynamic>>(
      future: _future,
      builder: (context, snapshot) {
        final done = snapshot.connectionState == ConnectionState.done;
        final data = done ? snapshot.data : null;
        final patches =
            (data?['patches'] is List ? data!['patches'] as List : const [])
                .whereType<Map>()
                .map((row) => row['version']?.toString())
                .whereType<String>()
                .toSet();
        final patch = _patch ?? data?['patchVersion']?.toString();
        final report = RankerLoadout.listFromJson(data?['rankerLoadouts']);
        final active = report == null || report.isEmpty
            ? null
            : report.firstWhere(
                (w) => w.weaponName == _weapon,
                orElse: () => report.first,
              );
        final retry = TextButton(
          onPressed: _refresh,
          child: const Text('다시 불러오기'),
        );
        return ListView(
          padding: const EdgeInsets.all(BgmsSpacing.lg),
          children: [
            Text(
              '스팀 아시아 랭킹 상위 500명 · 솔로 20위·듀오 10위·스쿼드 5위 이내 · 4페이즈 이후 사격',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: BgmsColors.textSecondary),
            ),
            const SizedBox(height: BgmsSpacing.md),
            if (patches.isNotEmpty)
              DropdownButtonFormField<String>(
                key: ValueKey(patch),
                initialValue: patches.contains(patch) ? patch : null,
                decoration: const InputDecoration(labelText: '패치'),
                items: [
                  for (final version in patches)
                    DropdownMenuItem(
                      value: version,
                      child: Text('$version 패치'),
                    ),
                ],
                onChanged: (value) => setState(() {
                  _patch = value;
                  _load();
                }),
              ),
            if (active != null) ...[
              const SizedBox(height: BgmsSpacing.md),
              DropdownButtonFormField<String>(
                key: ValueKey('weapon-${active.weaponName}'),
                initialValue: active.weaponName,
                decoration: const InputDecoration(labelText: '무기 선택'),
                items: [
                  for (final weapon in report!)
                    DropdownMenuItem(
                      value: weapon.weaponName,
                      child: Text(weapon.weaponName),
                    ),
                ],
                onChanged: (value) => setState(() => _weapon = value),
              ),
              const SizedBox(height: BgmsSpacing.sm),
              Text('표본 ${_n(active.sampleCount)}건'),
            ],
            const SizedBox(height: BgmsSpacing.md),
            if (!done)
              const LinearProgressIndicator()
            else if (snapshot.hasError)
              ErrorPanel(
                error: snapshot.error!,
                onRetry: _refresh,
                title: '파츠 조합을 불러오지 못했습니다',
              )
            else if (data?['success'] == false || report == null) ...[
              // 일반전이거나 서버 집계가 없으면 키가 비어 온다. 가짜 표 대신 서버 문구를 보인다.
              Text(data?['message']?.toString() ?? '파츠 조합을 불러오지 못했습니다.'),
              retry,
            ] else if (active == null)
              const Text('이 패치에서 집계된 파츠 조합이 아직 없습니다.')
            else ...[
              _Collapsible(
                title: '파츠별 명중률',
                child: () {
                  final reports = PartAccuracyReport.listFromJson(
                    data!['rankerPartAccuracy'],
                  );
                  if (reports == null) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [const Text('파츠별 명중률을 불러오지 못했습니다.'), retry],
                    );
                  }
                  return _PartAccuracy(
                    key: ValueKey('acc-${active.weaponName}'),
                    report: reports
                        .where((r) => r.raw['weapon_name'] == active.weaponName)
                        .firstOrNull,
                    weaponName: active.weaponName,
                    patchVersion: patch ?? '버전 미확인',
                  );
                },
              ),
              _Collapsible(
                title: '첫 1초 피해',
                child: () {
                  final reports = PartBurstReport.listFromJson(
                    data!['rankerPartBurst'],
                  );
                  if (reports == null) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [const Text('첫 1초 피해를 불러오지 못했습니다.'), retry],
                    );
                  }
                  return _PartBurst(
                    key: ValueKey('burst-${active.weaponName}'),
                    reports: reports,
                    weaponName: active.weaponName,
                    patchVersion: patch ?? '버전 미확인',
                  );
                },
              ),
              const SizedBox(height: BgmsSpacing.md),
              for (final (index, combo) in active.combinations.indexed)
                _LoadoutCard(
                  rank: index + 1,
                  parts: combo.parts,
                  votes: combo.votes,
                  sampleCount: active.sampleCount,
                ),
            ],
          ],
        );
      },
    ),
  );
}

String _n(int value) => value.toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (_) => ',',
);
String _f(double value) => value.toStringAsFixed(1);

/// 모바일 웹처럼 기본 접힘. 펼칠 때만 내용을 만든다.
class _Collapsible extends StatelessWidget {
  const _Collapsible({required this.title, required this.child});
  final String title;
  final Widget Function() child;

  @override
  Widget build(BuildContext context) => Card(
    child: ExpansionTile(
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      childrenPadding: const EdgeInsets.fromLTRB(
        BgmsSpacing.md,
        0,
        BgmsSpacing.md,
        BgmsSpacing.md,
      ),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [Builder(builder: (_) => child())],
    ),
  );
}

class _LoadoutCard extends StatelessWidget {
  const _LoadoutCard({
    required this.rank,
    required this.parts,
    required this.votes,
    required this.sampleCount,
  });
  final int rank;
  final List<String> parts;
  final int votes;
  final int sampleCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (:cells, :other) = RankerLoadout.columns(parts);
    final share = 100 * votes / sampleCount;
    return Card(
      child: Padding(
        padding: BgmsSpacing.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '$rank위',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                Text(
                  '${_n(votes)}건 · ',
                  style: const TextStyle(color: BgmsColors.textSecondary),
                ),
                Text(
                  '${_f(share)}%',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: BgmsColors.accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: BgmsSpacing.sm),
            for (final (i, slot) in loadoutSlots.indexed)
              _SlotLine(label: slot.label, parts: cells[i]),
            if (other.isNotEmpty) _SlotLine(label: '기타', parts: other),
          ],
        ),
      ),
    );
  }
}

class _SlotLine extends StatelessWidget {
  const _SlotLine({required this.label, required this.parts});
  final String label;
  final List<String> parts;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 68,
          child: Text(
            label,
            style: const TextStyle(color: BgmsColors.textSecondary),
          ),
        ),
        Expanded(
          child: parts.isEmpty
              ? const Text(
                  '—',
                  semanticsLabel: '미장착',
                  style: TextStyle(color: BgmsColors.textMuted),
                )
              : Text(parts.join(' · ')),
        ),
      ],
    ),
  );
}

/// 표 한 줄: 이름, 주 값(표본 부족이면 문구) + 막대, 보조 수치.
class _StatRow extends StatelessWidget {
  const _StatRow({
    required this.name,
    required this.value,
    required this.fraction,
    required this.details,
    this.trailing,
    this.highlight = false,
  });
  final String name;
  final String? value;
  final double fraction;
  final String details;
  final Widget? trailing;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final value = this.value;
    return Container(
      color: highlight ? BgmsColors.accent.withValues(alpha: 0.1) : null,
      padding: const EdgeInsets.symmetric(vertical: BgmsSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                value ?? '표본 부족',
                style: value == null
                    ? const TextStyle(color: BgmsColors.textMuted)
                    : const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: BgmsSpacing.sm),
                trailing!,
              ],
            ],
          ),
          if (value != null) ...[
            const SizedBox(height: BgmsSpacing.xs),
            LinearProgressIndicator(
              value: fraction.clamp(0, 1),
              minHeight: 3,
              color: BgmsColors.top10,
              backgroundColor: BgmsColors.elevated,
            ),
          ],
          const SizedBox(height: BgmsSpacing.xs),
          Text(
            details,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: BgmsColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// 파츠별/조합별 토글과 슬롯·조합 기준 선택. 명중률과 첫 1초 피해가 함께 쓴다.
class _ScopePicker extends StatelessWidget {
  const _ScopePicker({
    required this.combos,
    required this.slot,
    required this.basis,
    required this.onChanged,
  });
  final bool combos;
  final String slot;
  final String basis;
  final void Function({bool? combos, String? slot, String? basis}) onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SegmentedButton<bool>(
        segments: const [
          ButtonSegment(value: false, label: Text('파츠별')),
          ButtonSegment(value: true, label: Text('조합별')),
        ],
        selected: {combos},
        onSelectionChanged: (value) => onChanged(combos: value.first),
      ),
      const SizedBox(height: BgmsSpacing.sm),
      if (combos)
        DropdownButtonFormField<String>(
          initialValue: basis,
          decoration: const InputDecoration(labelText: '조합 기준'),
          items: [
            for (final item in comboBases)
              DropdownMenuItem(value: item.value, child: Text(item.label)),
          ],
          onChanged: (value) => onChanged(basis: value),
        )
      else
        DropdownButtonFormField<String>(
          initialValue: slot,
          decoration: const InputDecoration(labelText: '슬롯'),
          items: [
            for (final value in partSlots)
              DropdownMenuItem(value: value, child: Text(slotLabels[value]!)),
          ],
          onChanged: (value) => onChanged(slot: value),
        ),
    ],
  );
}

Widget _notes(BuildContext context, List<(String, String)> notes) => Padding(
  padding: const EdgeInsets.only(top: BgmsSpacing.md),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (title, body) in notes)
        Padding(
          padding: const EdgeInsets.only(bottom: BgmsSpacing.xs),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$title  ',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: BgmsColors.textPrimary,
                  ),
                ),
                TextSpan(text: body),
              ],
            ),
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: BgmsColors.textSecondary),
          ),
        ),
    ],
  ),
);

class _PartAccuracy extends StatefulWidget {
  const _PartAccuracy({
    super.key,
    required this.report,
    required this.weaponName,
    required this.patchVersion,
  });
  final PartAccuracyReport? report;
  final String weaponName;
  final String patchVersion;

  @override
  State<_PartAccuracy> createState() => _PartAccuracyState();
}

class _PartAccuracyState extends State<_PartAccuracy> {
  static const _previewRows = 12;
  bool _combos = false;
  String _slot = 'Muzzle';
  String _basis = comboBases.first.value;
  bool _byRate = false;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final notes = _notes(context, [
      (
        '명중률',
        '적 플레이어에게 피해를 준 탄 ÷ 쏜 탄. 산탄은 한 발로 셉니다. 같은 팀·차량 피해와 이미 기절한 적 명중은 뺍니다.',
      ),
      (
        '표본·출처',
        '랭커 조합과 같은 표본 · ${widget.patchVersion} 패치. 명중률 집계를 시작한 뒤 수집된 경기만 포함합니다.',
      ),
      (
        '해석',
        '교전 거리, 상황, 실력이 함께 반영된 관찰값으로 파츠 추천이 아닙니다. 평균 대비는 이 무기 전체 명중률과의 차이입니다. 발사 ${_n(partAccuracyMinShots)}발 또는 선수·경기 $partMinPlayerMatches건 미만은 표본 부족으로 표시합니다.',
      ),
    ]);
    if (report == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [Text('${widget.weaponName}의 명중률 표본이 아직 없습니다.'), notes],
      );
    }
    int byShots(AccuracyRow a, AccuracyRow b) => b.shots.compareTo(a.shots);
    int byRate(AccuracyRow a, AccuracyRow b) =>
        (b.rate ?? -1).compareTo(a.rate ?? -1);
    final rows = (_combos ? report.comboRows(_basis) : report.partRows(_slot))
      ..sort(
        (a, b) => _byRate
            ? (byRate(a, b) != 0 ? byRate(a, b) : byShots(a, b))
            : (byShots(a, b) != 0 ? byShots(a, b) : byRate(a, b)),
      );
    final shown = _expanded ? rows : rows.take(_previewRows);
    final average = report.average;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ScopePicker(
          combos: _combos,
          slot: _slot,
          basis: _basis,
          onChanged: ({combos, slot, basis}) => setState(() {
            _combos = combos ?? _combos;
            _slot = slot ?? _slot;
            _basis = basis ?? _basis;
            _expanded = false;
          }),
        ),
        const SizedBox(height: BgmsSpacing.sm),
        DropdownButtonFormField<bool>(
          initialValue: _byRate,
          decoration: const InputDecoration(labelText: '정렬'),
          items: const [
            DropdownMenuItem(value: false, child: Text('발사 수 많은 순')),
            DropdownMenuItem(value: true, child: Text('명중률 높은 순')),
          ],
          onChanged: (value) => setState(() => _byRate = value ?? false),
        ),
        const SizedBox(height: BgmsSpacing.sm),
        Text(
          '경기 ${_n(report.matches)} · 발사 ${_n(report.shots)}발'
          '${average == null ? '' : ' · 전체 명중률 ${_f(average)}%'}',
        ),
        if (rows.isEmpty)
          Text(_combos ? '조합별 표본이 아직 없습니다.' : '이 슬롯의 사격 표본이 없습니다.')
        else ...[
          for (final row in shown)
            _StatRow(
              name: _combos
                  ? comboName(row.parts, _basis)
                  : row.parts.first == null
                  ? '미장착'
                  : attachmentLabel(row.parts.first!),
              value: row.rate == null ? null : '${_f(row.rate!)}%',
              fraction: (row.rate ?? 0) / 100,
              details:
                  '발사 ${_n(row.shots)} · 명중 ${_n(row.hits)} · 선수·경기 ${_n(row.players)}',
              trailing: _Diff(row.diff),
            ),
          if (rows.length > _previewRows)
            TextButton(
              onPressed: () => setState(() => _expanded = !_expanded),
              child: Text(_expanded ? '접기' : '전체 ${_n(rows.length)}개 보기'),
            ),
        ],
        notes,
      ],
    );
  }
}

/// 평균 대비 %p. 비교할 수 없으면 대시.
class _Diff extends StatelessWidget {
  const _Diff(this.diff);
  final double? diff;

  @override
  Widget build(BuildContext context) {
    final diff = this.diff;
    if (diff == null) {
      return const SizedBox(
        width: 56,
        child: Text(
          '—',
          textAlign: TextAlign.right,
          semanticsLabel: '비교 불가',
          style: TextStyle(color: BgmsColors.textMuted),
        ),
      );
    }
    final sign = diff > 0
        ? '+'
        : diff < 0
        ? '−'
        : '±';
    return SizedBox(
      width: 56,
      child: Text(
        '$sign${_f(diff.abs())}%p',
        textAlign: TextAlign.right,
        style: TextStyle(
          fontFeatures: const [FontFeature.tabularFigures()],
          color: diff > 0
              ? BgmsColors.success
              : diff < 0
              ? BgmsColors.danger
              : BgmsColors.textSecondary,
        ),
      ),
    );
  }
}

class _PartBurst extends StatefulWidget {
  const _PartBurst({
    super.key,
    required this.reports,
    required this.weaponName,
    required this.patchVersion,
  });
  final List<PartBurstReport> reports;
  final String weaponName;
  final String patchVersion;

  @override
  State<_PartBurst> createState() => _PartBurstState();
}

class _PartBurstState extends State<_PartBurst> {
  BurstBand _band;
  bool _combos = false;
  String _slot = 'Muzzle';
  String _basis = comboBases.first.value;

  Widget _row(BurstRow row, String name, {bool highlight = false}) => _StatRow(
    name: name,
    value: row.damage == null ? null : _f(row.damage!),
    fraction: (row.damage ?? 0) / 100,
    details:
        '10초 내 기절 ${row.knockRate == null ? '—' : '${_f(row.knockRate!)}%'}'
        ' · 교전 ${_n(row.engagements)} · 선수·경기 ${_n(row.players)}',
    highlight: highlight,
  );

  @override
  Widget build(BuildContext context) {
    final notes = _notes(context, [
      (
        '첫 1초 피해',
        '같은 무기로 3초 넘게 쉬지 않고 이어 쏜 사격을 교전 1건으로 보고, 첫 발부터 1초 동안 적 플레이어에게 준 총기 피해의 평균입니다.',
      ),
      (
        '교전 기준',
        '한 발 이상 적을 맞힌 교전 중 시작 전 5초 동안 맞지 않은 선제 사격만 셉니다. 거리는 첫 명중 거리이며 연사 무기(AR·SMG·LMG)만 집계합니다.',
      ),
      ('10초 내 기절', '첫 1초에 맞힌 적을 본인이 10초 안에 기절시킨 교전의 비율입니다.'),
      (
        '표본·해석',
        '랭커 조합과 같은 표본 · ${widget.patchVersion} 패치. 교전 ${_n(partBurstMinEngagements)}건 또는 선수·경기 $partMinPlayerMatches건 미만은 표본 부족으로 표시합니다.',
      ),
    ]);
    final weapons = PartBurstReport.weaponRows(widget.reports, _band);
    if (weapons.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [const Text('이 패치의 첫 1초 피해 표본이 아직 없습니다.'), notes],
      );
    }
    final report = widget.reports
        .where((r) => r.weaponName == widget.weaponName)
        .firstOrNull;
    final rows = report == null
        ? const <BurstRow>[]
        : _combos
        ? report.comboRows(_basis, _band)
        : report.partRows(_slot, _band);
    final title = Theme.of(
      context,
    ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<BurstBand>(
          segments: const [
            ButtonSegment(value: null, label: Text('전체 거리')),
            ButtonSegment(
              value: 'near',
              label: Text('${partBurstNearMeters}m 미만'),
            ),
            ButtonSegment(
              value: 'far',
              label: Text('${partBurstNearMeters}m 이상'),
            ),
          ],
          selected: {_band},
          onSelectionChanged: (value) => setState(() => _band = value.first),
        ),
        const SizedBox(height: BgmsSpacing.md),
        Text('무기별', style: title),
        for (final row in weapons)
          _row(row, row.key, highlight: row.key == widget.weaponName),
        const SizedBox(height: BgmsSpacing.md),
        Text('${widget.weaponName} 파츠·조합', style: title),
        const SizedBox(height: BgmsSpacing.sm),
        _ScopePicker(
          combos: _combos,
          slot: _slot,
          basis: _basis,
          onChanged: ({combos, slot, basis}) => setState(() {
            _combos = combos ?? _combos;
            _slot = slot ?? _slot;
            _basis = basis ?? _basis;
          }),
        ),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: BgmsSpacing.sm),
            child: Text(
              report == null
                  ? '${widget.weaponName}의 첫 1초 피해 표본이 없습니다. 연사 무기만 집계합니다.'
                  : _combos
                  ? '조합별 표본이 아직 없습니다.'
                  : '이 슬롯의 교전 표본이 없습니다.',
            ),
          )
        else
          for (final row in rows)
            _row(
              row,
              _combos
                  ? comboName(row.parts, _basis)
                  : row.parts.first == null
                  ? '미장착'
                  : attachmentLabel(row.parts.first!),
            ),
        notes,
      ],
    );
  }
}
