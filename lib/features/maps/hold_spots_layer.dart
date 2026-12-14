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
                onSelected: (_) => onSize(entry.key),
              ),
            for (final entry in holdSpotModes.entries)
              ChoiceChip(
                label: Text(entry.value),
                selected: mode == entry.key,
                showCheckmark: false,
                onSelected: (_) => onMode(entry.key),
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
                const SizedBox(height: BgmsSpacing.xs),
                Text(
                  '3페이즈 이후 ${_holders(data.teamSize)} ${data.cellMeters.round()}m 칸에서 70초 넘게 버틴 횟수 순위입니다. '
                  '많은 팀이 자리를 잡는 곳이라는 뜻이고, 들어가면 이긴다는 보장은 아닙니다. '
                  '${data.from} ~ ${data.to} · 칸별 최소 ${data.minMatches}경기',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: BgmsColors.textMuted),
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

/// 지도 위 칸 사각형. 부모 Stack이 지도 이미지와 같은 크기여야 한다.
class HoldSpotsOverlay extends StatelessWidget {
  const HoldSpotsOverlay({super.key, required this.data, required this.mapId});

  final HoldSpotSelection data;
  final String mapId;

  void _showDetail(BuildContext context, int index) {
    final spot = data.spots[index];
    final perTen = (10 * spot.holds / data.matches).toStringAsFixed(1);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: BgmsColors.surface,
      builder: (context) => SafeArea(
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
                '${spot.matches}경기에서 ${spot.holds}팀이 이 칸을 지켰습니다 · 10경기당 $perTen팀',
              ),
              const SizedBox(height: BgmsSpacing.sm),
              Text(
                '3페이즈 이후 ${_holders(data.teamSize)} 70초 넘게 머문 기록입니다. 같은 경기에서 여러 팀이 지켰으면 각각 셉니다.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: BgmsColors.textSecondary,
                ),
              ),
              const SizedBox(height: BgmsSpacing.xs),
              Text(
                '자주 버티는 자리일 뿐, 이긴다는 보장은 아닙니다.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: BgmsColors.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Stack(
      children: [
        for (var index = 0; index < data.spots.length; index++)
          Builder(
            builder: (context) {
              final rect = data.normalizedRect(data.spots[index], mapId);
              final top = index < _topCount;
              final color = top ? _topColor : _restColor;
              return Positioned(
                left: rect.left * constraints.maxWidth,
                top: rect.top * constraints.maxHeight,
                width: rect.width * constraints.maxWidth,
                height: rect.height * constraints.maxHeight,
                child: Semantics(
                  button: true,
                  label: '꿀자리 ${index + 1}위',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _showDetail(context, index),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: top ? 0.55 : 0.22),
                        border: Border.all(color: color, width: top ? 1.5 : 1),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    ),
  );
}
