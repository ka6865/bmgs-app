import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/player/player_search_flow.dart';
import '../../../core/theme/bgms_theme.dart';
import '../../../core/widgets/app_panels.dart';
import '../player_stats_models.dart';
import '../recent_overview.dart';

/// 요약 탭 아래 "최근 20경기" 묶음: 최근 세션 · 맵별 성적 · 함께한 팀원.
/// 웹 전적의 개요 카드 세 개와 같은 계산을 쓴다. 값이 없는 블록은 숨긴다.
class RecentOverviewSection extends StatelessWidget {
  const RecentOverviewSection({
    super.key,
    required this.matches,
    required this.platform,
  });

  final List<MatchSummary> matches;
  final String platform;

  @override
  Widget build(BuildContext context) {
    final session = buildRecentSession(matches);
    final maps = buildRecentMapOverview(matches);
    final teammates = buildRecentTeammateOverview(matches);
    if (session == null && maps.isEmpty && teammates.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: BgmsSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (session != null) _SessionBlock(session: session),
          if (maps.isNotEmpty) ...[
            const SizedBox(height: BgmsSpacing.xl),
            _MapBlock(rows: maps),
          ],
          if (teammates.isNotEmpty) ...[
            const SizedBox(height: BgmsSpacing.xl),
            _TeammateBlock(rows: teammates, platform: platform),
          ],
        ],
      ),
    );
  }
}

String _ago(DateTime at) {
  final diff = DateTime.now().difference(at.toLocal());
  if (diff.isNegative || diff.inMinutes < 1) return '방금 전';
  if (diff.inMinutes < 60) return '${diff.inMinutes}분 전';
  if (diff.inHours < 24) return '${diff.inHours}시간 전';
  return '${diff.inDays}일 전';
}

class _Figure extends StatelessWidget {
  const _Figure({required this.value, required this.label, this.color});

  final String value;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        value,
        style: BgmsText.number(22, color: color ?? BgmsColors.textPrimary),
      ),
      const SizedBox(height: 4),
      Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: BgmsColors.textSecondary,
          letterSpacing: 0,
        ),
      ),
    ],
  );
}

class _SessionBlock extends StatelessWidget {
  const _SessionBlock({required this.session});

  final RecentSession session;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: BgmsColors.textSecondary);
    return SectionBand(
      title: '최근 세션',
      icon: Icons.timelapse,
      action: Text('${_ago(session.startedAt)} 시작', style: muted),
      child: Container(
        padding: BgmsSpacing.card,
        decoration: BgmsShape.box(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: _Figure(value: '${session.games}', label: '경기'),
                ),
                Expanded(
                  child: _Figure(
                    value: '${session.wins}',
                    label: '치킨',
                    color: session.wins > 0 ? BgmsColors.accent : null,
                  ),
                ),
                Expanded(
                  child: _Figure(value: '${session.kills}', label: '킬'),
                ),
                Expanded(
                  child: _Figure(
                    value: BgmsText.count(session.averageDamage),
                    label: '평균 딜',
                  ),
                ),
                Expanded(
                  child: _Figure(
                    value: session.bestRank == null
                        ? '-'
                        : '${session.bestRank}위',
                    label: '최고 순위',
                  ),
                ),
              ],
            ),
            const SizedBox(height: BgmsSpacing.md),
            Text('경기별 킬  ${session.killsByMatch.join(' · ')}', style: muted),
            if (session.teammates.isNotEmpty)
              Text(
                '함께한 팀원  ${session.teammates.map((t) => '${t.name}(${t.games}판)').join(', ')}',
                style: muted,
              ),
          ],
        ),
      ),
    );
  }
}

class _MapBlock extends StatelessWidget {
  const _MapBlock({required this.rows});

  final List<RecentMapRow> rows;

  @override
  Widget build(BuildContext context) {
    final label = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: BgmsColors.textMuted,
      letterSpacing: 0,
    );
    Widget cell(String text, {TextStyle? style}) => Expanded(
      flex: 2,
      child: Text(text, textAlign: TextAlign.right, style: style),
    );
    return SectionBand(
      title: '맵별 성적',
      icon: Icons.map_outlined,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
        decoration: BgmsShape.box(),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(flex: 3, child: Text('맵', style: label)),
                cell('경기', style: label),
                cell('평균 순위', style: label),
                cell('TOP10', style: label),
                cell('평균 딜', style: label),
              ],
            ),
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text(
                        row.mapName,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    cell('${row.games}', style: BgmsText.number(17)),
                    cell(
                      row.averageRank.toStringAsFixed(1),
                      style: BgmsText.number(17),
                    ),
                    cell(
                      '${(row.top10Rate * 100).round()}%',
                      style: BgmsText.number(17),
                    ),
                    cell(
                      BgmsText.count(row.averageDamage),
                      style: BgmsText.number(17),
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

class _TeammateBlock extends StatelessWidget {
  const _TeammateBlock({required this.rows, required this.platform});

  final List<RecentTeammateRow> rows;
  final String platform;

  @override
  Widget build(BuildContext context) {
    return GroupedList(
      title: '함께한 팀원',
      children: [
        for (final row in rows)
          ListTile(
            minTileHeight: 52,
            title: Text(
              row.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              row.averageRank == null
                  ? '${row.games}판 함께'
                  : '${row.games}판 함께 · 평균 ${row.averageRank!.toStringAsFixed(1)}위',
            ),
            trailing: const Icon(
              Icons.chevron_right,
              color: BgmsColors.textMuted,
            ),
            onTap: () => context.go(
              PlayerSearchDestination(
                nickname: row.name,
                platform: platform,
              ).location,
            ),
          ),
      ],
    );
  }
}
