import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/bgms_theme.dart';
import 'hold_spot_models.dart';

// 웹 components/map/HoldSpotsLayer.tsx LEVELS와 같은 색. 색은 순위 구간만 뜻한다.
const _topColor = Color(0xFFF97316);
const _restColor = Color(0xFFFDBA74);
const _topCount = 5;

const holdSpotSizes = {1: '솔로', 2: '듀오', 4: '스쿼드'};
const holdSpotModes = {'auto': '자동', 'competitive': '경쟁', 'official': '일반'};

String _holders(int teamSize) => teamSize == 1 ? '혼자' : '팀원 2명 이상이';

/// 팀 규모·경기 종류 선택과 범례. 실패하면 서버 메시지를 그대로 보여준다.
class HoldSpotsControls extends StatelessWidget {
  const HoldSpotsControls({
    super.key,
    required this.size,
    required this.mode,
    required this.future,
    required this.onSize,
    required this.onMode,
    required this.onRetry,
  });

  final int size;
  final String mode;
  final Future<HoldSpotSelection?> future;
  final ValueChanged<int> onSize;
  final ValueChanged<String> onMode;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: BgmsColors.textSecondary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: BgmsSpacing.sm,
          runSpacing: BgmsSpacing.sm,
          children: [
            for (final entry in holdSpotSizes.entries)
              ChoiceChip(
                label: Text(entry.value),
                selected: size == entry.key,
                showCheckmark: false,
                onSelected: (selected) {
                  if (selected) onSize(entry.key);
                },
              ),
            for (final entry in holdSpotModes.entries)
              ChoiceChip(
                label: Text(entry.value),
                selected: mode == entry.key,
                showCheckmark: false,
                onSelected: (selected) {
                  if (selected) onMode(entry.key);
                },
              ),
          ],
        ),
        const SizedBox(height: BgmsSpacing.sm),
        FutureBuilder<HoldSpotSelection?>(
          future: future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return Text('꿀자리 데이터를 불러오는 중입니다.', style: small);
            }
            if (snapshot.hasError) {
              return Row(
                children: [
                  Expanded(
                    child: Text(
                      '꿀자리를 불러오지 못했습니다. ${ApiException.from(snapshot.error!).message}',
                      style: small?.copyWith(color: BgmsColors.danger),
                    ),
                  ),
                  TextButton(onPressed: onRetry, child: const Text('다시 시도')),
                ],
              );
            }
            final data = snapshot.data;
            if (data == null) {
              return Text('이 조건으로 수집된 경기가 아직 없습니다.', style: small);
            }
            final queue = data.mode == 'official' ? '일반전' : '경쟁전';
            final team = holdSpotSizes[data.teamSize] ?? '스쿼드';
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  data.spots.isEmpty
                      ? '$queue $team ${data.matches}경기 · 아직 표시할 만큼 기록이 쌓인 칸이 없습니다.'
                      : '$queue $team ${data.matches}경기 · 많이 버틴 ${data.spots.length}곳',
                  style: small?.copyWith(color: BgmsColors.textPrimary),
                ),
                if (data.spots.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: BgmsSpacing.xs),
                    child: Wrap(
                      spacing: BgmsSpacing.md,
                      children: [
                        _Swatch(color: _topColor, fill: 0.55, label: '1~5위'),
                        _Swatch(color: _restColor, fill: 0.22, label: '6위 이하'),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.color, required this.fill, required this.label});
  final Color color;
  final double fill;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: color.withValues(alpha: fill),
          border: Border.all(color: color),
        ),
      ),
      const SizedBox(width: BgmsSpacing.xs),
      Text(label, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}

Future<int?> chooseHoldSpot(BuildContext context, HoldSpotSelection data) {
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: BgmsColors.surface,
    builder: (context) => SafeArea(
      child: FractionallySizedBox(
        heightFactor: .76,
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          children: [
            Text('꿀자리 순위', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              '3페이즈 이후 ${_holders(data.teamSize)} ${data.cellMeters.round()}m 칸에서 70초 넘게 버틴 횟수입니다. 순위를 누르면 지도가 확대됩니다.',
            ),
            const SizedBox(height: 8),
            for (final (index, spot) in data.spots.indexed)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Text(
                  '${index + 1}위',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: index < _topCount ? _topColor : _restColor,
                  ),
                ),
                title: Text('${spot.holds}회 · ${spot.matches}경기'),
                trailing: const Icon(Icons.zoom_in),
                onTap: () => Navigator.pop(context, index),
              ),
          ],
        ),
      ),
    ),
  );
}

void showHoldSpotDetail(
  BuildContext context,
  HoldSpotSelection data,
  int index,
) {
  final spot = data.spots[index];
  final perTen = data.matches > 0
      ? (10 * spot.holds / data.matches).toStringAsFixed(1)
      : null;
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: BgmsColors.surface,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(BgmsSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '꿀자리 ${index + 1}위',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: BgmsSpacing.sm),
              Text(
                '${spot.matches}경기에서 총 ${spot.holds}회 기록'
                '${perTen == null ? '' : ' · 10경기당 $perTen회'}',
              ),
              const SizedBox(height: BgmsSpacing.sm),
              Text(
                '3페이즈 이후 ${_holders(data.teamSize)} ${data.cellMeters.round()}m 칸에서 70초 넘게 머문 기록입니다. 같은 경기에서 여러 팀이 지켰으면 각각 셉니다.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: BgmsColors.textSecondary,
                ),
              ),
              const SizedBox(height: BgmsSpacing.xs),
              Text(
                '${data.from} ~ ${data.to} · 칸별 최소 ${data.minMatches}경기',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: BgmsColors.textMuted),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// 칸의 실제 범위를 유지하고, 상위 순위는 화면 배율에 맞춰 표시한다.
class HoldSpotsOverlay extends StatelessWidget {
  const HoldSpotsOverlay({
    super.key,
    required this.data,
    required this.mapId,
    this.scale = 1,
    this.selected,
  });

  final HoldSpotSelection data;
  final String mapId;
  final double scale;
  final int? selected;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final side = constraints.maxWidth;
      final cells = <Widget>[];
      final badges = <Widget>[];
      final occupied = <Rect>[];
      for (final (index, spot) in data.spots.indexed) {
        final rect = data.normalizedRect(spot, mapId);
        final top = index < _topCount;
        final active = index == selected;
        final color = active
            ? Colors.white
            : top
            ? _topColor
            : _restColor;
        final bounds = Rect.fromLTWH(
          rect.left * side,
          rect.top * side,
          rect.width * side,
          rect.height * side,
        );
        void open() => showHoldSpotDetail(context, data, index);
        cells.add(
          Positioned.fromRect(
            rect: bounds,
            child: Semantics(
              button: true,
              label: '꿀자리 ${index + 1}위',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: open,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: (top ? _topColor : _restColor).withValues(
                      alpha: active
                          ? .18
                          : top
                          ? .55
                          : .32,
                    ),
                    border: Border.all(
                      color: color,
                      width: (active ? 3.0 : 1.5) / scale,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        if (!top && !active) continue;
        final badge = Rect.fromCenter(
          center: bounds.center,
          width: 24 / scale,
          height: 24 / scale,
        );
        if (!active && occupied.any(badge.overlaps)) continue;
        occupied.add(badge);
        badges.add(
          Positioned.fromRect(
            rect: badge,
            child: ExcludeSemantics(
              child: GestureDetector(
                onTap: open,
                child: FittedBox(
                  child: Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: color,
                      border: Border.all(color: Colors.black, width: 1.5),
                    ),
                    child: Text(
                      '${index + 1}',
                      textScaler: TextScaler.noScaling,
                      style: const TextStyle(
                        color: Colors.black,
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }
      return Stack(children: [...cells, ...badges]);
    },
  );
}
