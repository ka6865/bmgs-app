import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/config/app_config.dart';
import '../../../core/theme/bgms_theme.dart';
import '../../../core/widgets/cached_image.dart';
import '../crate_models.dart';
import '../crate_rarity_style.dart';

/// 얼티밋·대표 구성품을 뽑았을 때 띄우는 전체 화면 축하(웹 CratesClient 쇼케이스 모달).
Future<void> showCrateShowcase(BuildContext context, CrateItem item) {
  HapticFeedback.heavyImpact();
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '축하 화면 닫기',
    barrierColor: const Color(0xF2070B13),
    transitionDuration: const Duration(milliseconds: 350),
    transitionBuilder: (context, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
    pageBuilder: (context, _, _) => CrateShowcase(item: item),
  );
}

/// 웹 도안/크로마/성장 구분 문구.
String showcaseKindLabel(CrateItem item) {
  if (item.name.endsWith(' 도안')) return '${item.rarity.label} 도안';
  return item.rarity == CrateRarity.ultimate ? '얼티밋 크로마' : '레전더리 성장';
}

class CrateShowcase extends StatefulWidget {
  const CrateShowcase({super.key, required this.item});

  final CrateItem item;

  @override
  State<CrateShowcase> createState() => _CrateShowcaseState();
}

class _CrateShowcaseState extends State<CrateShowcase>
    with TickerProviderStateMixin {
  // 웹 goldBounceZoom 1.3s
  late final AnimationController _zoom = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  )..forward();
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void initState() {
    super.initState();
    if (!WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations) {
      _pulse.repeat(reverse: true);
    } else {
      _zoom.value = 1;
    }
    // 카드가 크게 튀어 오르는 순간 한 번 더 울린다.
    Future<void>.delayed(const Duration(milliseconds: 260), () {
      if (mounted) HapticFeedback.mediumImpact();
    });
  }

  @override
  void dispose() {
    _zoom.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final ultimate = item.rarity == CrateRarity.ultimate;
    final tone = crateEffectColor(item);
    final theme = Theme.of(context);
    final width = math.min(MediaQuery.sizeOf(context).width - 64, 320.0);

    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        child: AnimatedBuilder(
          animation: Listenable.merge([_zoom, _pulse]),
          builder: (context, _) {
            final z = _zoom.value;
            // 작게 시작해 크게 튀었다가 제자리로(웹 goldBounceZoom).
            final scale = z < 0.35
                ? 0.6 + Curves.easeOut.transform(z / 0.35) * 0.55
                : 1.15 - Curves.elasticOut.transform((z - 0.35) / 0.65) * 0.15;
            final glow = 0.35 + _pulse.value * 0.3;
            return Stack(
              alignment: Alignment.center,
              children: [
                // 뒷배경 원형 광채. 얼티밋은 금빛 위에 붉은 광채를 더한다.
                Container(
                  width: width * 2,
                  height: width * 2,
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      colors: [
                        tone.withValues(alpha: glow * 0.55),
                        const Color(0x00000000),
                      ],
                    ),
                  ),
                ),
                if (ultimate)
                  Container(
                    width: width * 1.1,
                    height: width * 1.1,
                    decoration: const BoxDecoration(
                      gradient: RadialGradient(
                        colors: [Color(0x55DC2626), Color(0x00000000)],
                      ),
                    ),
                  ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Opacity(
                      opacity: (z * 3).clamp(0.0, 1.0),
                      child: Text(
                        '축하합니다!',
                        style: theme.textTheme.headlineMedium?.copyWith(
                          color: BgmsColors.textPrimary,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                    Transform.scale(
                      scale: scale,
                      child: Container(
                        width: width,
                        padding: const EdgeInsets.all(18),
                        decoration: ShapeDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: ultimate
                                ? const [Color(0xFF450A0A), Color(0xFF0F172A)]
                                : const [Color(0xFF1C1A12), Color(0xFF0F172A)],
                          ),
                          shape: BgmsShape.panel(
                            side: BorderSide(color: tone, width: 2.5),
                          ),
                          shadows: [
                            BoxShadow(
                              color: tone.withValues(alpha: 0.35 + glow * 0.3),
                              blurRadius: 40 + glow * 20,
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BgmsShape.box(
                                color: tone,
                                side: BorderSide.none,
                                size: BgmsShape.cutSmall,
                              ),
                              child: Text(
                                item.rarity.label,
                                style: const TextStyle(
                                  color: BgmsColors.onAccent,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            AspectRatio(
                              aspectRatio: 1,
                              child: Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BgmsShape.box(
                                  color: const Color(0x99020617),
                                ),
                                child: item.imageUrl == null
                                    ? Icon(
                                        crateRarityIcon(item.rarity),
                                        size: 72,
                                        color: tone,
                                      )
                                    : Image(
                                        image: cachedImageProvider(
                                          AppConfig.local.resolveUrl(
                                            item.imageUrl!,
                                          ),
                                        ),
                                        fit: BoxFit.contain,
                                        semanticLabel: item.name,
                                        errorBuilder: (_, _, _) => Icon(
                                          crateRarityIcon(item.rarity),
                                          size: 72,
                                          color: tone,
                                        ),
                                      ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              showcaseKindLabel(item),
                              style: TextStyle(
                                color: tone,
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              item.name,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 32),
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 28),
                        child: Text('확인'),
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
