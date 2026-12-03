import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/config/app_config.dart';
import '../../../core/theme/bgms_theme.dart';
import '../crate_draw.dart';
import '../crate_models.dart';
import '../crate_rarity_style.dart';
import '../../../core/widgets/cached_image.dart';

/// 뽑기 결과 카드. 탭하거나 자동으로 뒤집혀 내용을 공개한다.
///
/// 상위 등급은 뒤집힌 뒤 발광 테두리가 맥동해 즉시 눈에 들어온다.
class CrateRevealCard extends StatefulWidget {
  const CrateRevealCard({
    super.key,
    required this.result,
    required this.revealDelay,
  });

  final CrateDrawResult result;

  /// 연속 뽑기에서 카드가 차례로 열리도록 주는 지연.
  final Duration revealDelay;

  @override
  State<CrateRevealCard> createState() => _CrateRevealCardState();
}

class _CrateRevealCardState extends State<CrateRevealCard>
    with TickerProviderStateMixin {
  late final AnimationController _flip = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  late final AnimationController _glow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  /// 전설·궁극이 열린 순간의 금색 충격파·파티클·튀어오름(웹 goldShockwave/goldBounceZoom).
  late final AnimationController _burst = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  bool _revealed = false;

  @override
  void initState() {
    super.initState();
    _scheduleReveal();
  }

  void _scheduleReveal() {
    Future<void>.delayed(widget.revealDelay, () {
      if (!mounted) return;
      _reveal();
    });
  }

  void _reveal() {
    if (_revealed) return;
    setState(() => _revealed = true);
    final highlight = hasFlipEffect(widget.result.item);
    _flip.forward().whenComplete(() {
      if (!mounted) return;
      if (!highlight) {
        HapticFeedback.selectionClick();
        return;
      }
      HapticFeedback.heavyImpact();
      if (!MediaQuery.of(context).disableAnimations) _burst.forward();
      _glow.repeat(reverse: true);
    });
  }

  @override
  void dispose() {
    _flip.dispose();
    _glow.dispose();
    _burst.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.result.item;
    final color = crateRarityColor(item.rarity);

    return GestureDetector(
      // 기다리기 싫은 사용자는 눌러서 바로 열 수 있다.
      onTap: _reveal,
      child: AnimatedBuilder(
        animation: Listenable.merge([_flip, _glow, _burst]),
        builder: (context, child) {
          final value = _flip.value;
          final angle = value * math.pi;
          final showFront = value >= 0.5;
          final glow = hasFlipEffect(item) ? _glow.value : 0.0;
          final burst = _burst.value;
          // 앞부분에서 크게 튀어 올랐다가 제자리로.
          final bounce = burst <= 0 || burst >= 1
              ? 1.0
              : 1 + math.sin(math.min(burst / 0.45, 1) * math.pi) * 0.14;

          final card = Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0012)
              ..rotateY(angle),
            child: showFront
                // 뒤집힌 뒤에는 앞면이 거울상이 되므로 한 번 더 회전시킨다.
                ? Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()..rotateY(math.pi),
                    child: _CardFront(
                      item: item,
                      isDuplicate: widget.result.isDuplicate,
                      color: color,
                      glow: glow,
                    ),
                  )
                : const _CardBack(),
          );
          if (burst <= 0 || burst >= 1) return card;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _BurstPainter(
                    progress: burst,
                    color: crateEffectColor(item),
                  ),
                ),
              ),
              Transform.scale(scale: bounce, child: card),
            ],
          );
        },
      ),
    );
  }
}

class _CardBack extends StatelessWidget {
  const _CardBack();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BgmsShape.box(color: BgmsColors.elevated),
      child: const Center(
        child: Icon(
          Icons.inventory_2_outlined,
          size: 28,
          color: BgmsColors.textMuted,
        ),
      ),
    );
  }
}

class _CardFront extends StatelessWidget {
  const _CardFront({
    required this.item,
    required this.isDuplicate,
    required this.color,
    required this.glow,
  });

  final CrateItem item;
  final bool isDuplicate;
  final Color color;
  final double glow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // 지정 대표 구성품은 등급이 낮아도 금색 테두리·발광을 받는다.
    final effect = hasFlipEffect(item);
    final edge = effect ? crateEffectColor(item) : color;

    return DecoratedBox(
      decoration: ShapeDecoration(
        gradient: crateRarityGradient(item.rarity),
        shape: BgmsShape.panel(
          side: BorderSide(
            color: edge.withValues(alpha: effect ? 0.9 : 0.4),
            width: effect ? 1.6 : 1,
          ),
        ),
        shadows: effect
            ? [
                BoxShadow(
                  color: edge.withValues(alpha: 0.25 + glow * 0.35),
                  blurRadius: 12 + glow * 14,
                  spreadRadius: glow * 2,
                ),
              ]
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(crateRarityIcon(item.rarity), size: 14, color: color),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    item.rarity.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0,
                    ),
                  ),
                ),
                if (isDuplicate && item.tokenCount > 0)
                  Text(
                    '+${item.tokenCount}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: BgmsColors.textMuted,
                      letterSpacing: 0,
                    ),
                  ),
              ],
            ),
            Expanded(
              child: item.imageUrl == null
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Image(
                        image: cachedImageProvider(
                          AppConfig.local.resolveUrl(item.imageUrl!),
                        ),
                        fit: BoxFit.contain,
                        semanticLabel: item.name,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
            ),
            Text(
              item.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 카드 중심에서 퍼지는 금색 충격파 링 두 겹과 파티클.
class _BurstPainter extends CustomPainter {
  _BurstPainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final base = size.shortestSide;
    final eased = Curves.easeOutCubic.transform(progress);
    final fade = (1 - progress).clamp(0.0, 1.0);
    for (final (scale, width) in [(1.0, 5.0), (0.7, 3.0)]) {
      canvas.drawCircle(
        center,
        base * (0.3 + eased * 1.1 * scale),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width * fade + 0.5
          ..color = color.withValues(alpha: fade * 0.85)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
    }
    final spark = Paint()..color = color.withValues(alpha: fade);
    for (var i = 0; i < 14; i++) {
      final angle = i / 14 * math.pi * 2 + (i.isEven ? 0.2 : 0);
      final distance = base * (0.35 + eased * (0.8 + (i % 3) * 0.25));
      canvas.drawCircle(
        center + Offset(math.cos(angle), math.sin(angle)) * distance,
        2.5 * fade + 1,
        spark,
      );
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) => old.progress != progress;
}
