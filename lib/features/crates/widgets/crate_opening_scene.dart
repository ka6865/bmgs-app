import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/config/app_config.dart';
import '../../../core/widgets/cached_image.dart';
import '../crate_models.dart';
import '../crate_rarity_style.dart';

/// 웹 app/crates/CargoDropScene.tsx와 같은 길이. 보급고 화물은 낙하·착지가 있어 더 길다.
const cargoDropDuration = Duration(milliseconds: 2200);
const crateShakeDuration = Duration(milliseconds: 1500);

/// 뽑기 직전 개봉 연출을 전체 화면으로 보여주고 끝나면 닫는다. 화면을 누르면 건너뛴다.
///
/// [best]는 이번 개봉의 최고 등급이다. 전설·궁극이면 조명이 그 등급 색으로 켜진다.
Future<void> showCrateOpening(
  BuildContext context, {
  required CrateTemplate crate,
  required CrateRarity best,
}) {
  // 움직임 줄이기 설정이면 연출 없이 바로 결과로 간다.
  if (MediaQuery.of(context).disableAnimations) return Future.value();
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black,
    transitionDuration: const Duration(milliseconds: 180),
    // Material이 없으면 글자에 노란 이중 밑줄(스타일 누락 표시)이 생긴다.
    pageBuilder: (context, _, _) => Material(
      type: MaterialType.transparency,
      child: CrateOpeningScene(crate: crate, best: best),
    ),
  );
}

class CrateOpeningScene extends StatefulWidget {
  const CrateOpeningScene({super.key, required this.crate, required this.best});

  final CrateTemplate crate;
  final CrateRarity best;

  @override
  State<CrateOpeningScene> createState() => _CrateOpeningSceneState();
}

class _CrateOpeningSceneState extends State<CrateOpeningScene>
    with SingleTickerProviderStateMixin {
  late final bool _cargo = widget.crate.isLootCrate;
  late final AnimationController _t = AnimationController(
    vsync: this,
    duration: _cargo ? cargoDropDuration : crateShakeDuration,
  );
  bool _impacted = false;
  bool _closed = false;

  /// 착지(화물) 또는 열림(밀수품) 순간. 진동과 흔들림이 시작된다.
  double get _impactAt => _cargo ? 0.40 : 0.82;

  @override
  void initState() {
    super.initState();
    HapticFeedback.lightImpact();
    _t
      ..addListener(_onTick)
      ..forward().whenComplete(_close);
  }

  void _onTick() {
    if (_impacted || _t.value < _impactAt) return;
    _impacted = true;
    widget.best.isHighlight
        ? HapticFeedback.heavyImpact()
        : HapticFeedback.mediumImpact();
  }

  void _close() {
    if (_closed || !mounted) return;
    _closed = true;
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  /// 0~1 구간을 [a, b]로 잘라 다시 0~1로 편다.
  double _span(double a, double b, [Curve curve = Curves.linear]) =>
      curve.transform(((_t.value - a) / (b - a)).clamp(0.0, 1.0));

  Color get _tone => widget.best.isHighlight
      ? crateRarityColor(widget.best)
      : const Color(0xFFF4F3EE);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${widget.crate.name} 개봉 중. 누르면 건너뜁니다.',
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _close,
        child: AnimatedBuilder(
          animation: _t,
          builder: (context, _) => _cargo ? _buildCargo() : _buildShake(),
        ),
      ),
    );
  }

  /// 착지 직후 화면이 짧게 흔들린다.
  Offset get _shake {
    final p = _span(_impactAt, _impactAt + 0.12);
    if (p <= 0 || p >= 1) return Offset.zero;
    final strength = (1 - p) * (widget.best.isHighlight ? 9 : 5);
    return Offset(
      math.sin(p * 40) * strength,
      math.cos(p * 33) * strength * 0.8,
    );
  }

  Widget _crateImage(double size) {
    final url = widget.crate.imageUrl;
    final fallback = Icon(
      Icons.inventory_2,
      size: size * 0.8,
      color: const Color(0xFF2A2D33),
    );
    return SizedBox.square(
      dimension: size,
      child: url == null || url.isEmpty
          ? fallback
          : Image(
              image: cachedImageProvider(AppConfig.local.resolveUrl(url)),
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => fallback,
            ),
    );
  }

  Widget _caption(double opacity) => Opacity(
    opacity: opacity,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.crate.name,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Color(0xFFF4F3EE),
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          widget.best.isHighlight ? '${widget.best.label} 신호 감지' : '개봉 중',
          style: TextStyle(
            color: _tone,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 18),
        const Text(
          '화면을 누르면 건너뜁니다',
          style: TextStyle(color: Color(0x80F4F3EE), fontSize: 12),
        ),
      ],
    ),
  );

  Widget _buildCargo() {
    return LayoutBuilder(
      builder: (context, box) {
        final size = math.min(box.maxWidth * 0.55, 240.0);
        final floorY = box.maxHeight * 0.56;
        // 0~40% 낙하(가속), 착지 뒤 찌그러졌다가 튀어 오른 다음 자리잡는다.
        final fall = _span(0.10, 0.40, Curves.easeIn);
        final squash = _span(0.40, 0.46);
        final rebound = _span(0.46, 0.60, Curves.easeOut);
        final dropY = -box.maxHeight * (1 - fall);
        final bounceY = math.sin(rebound * math.pi) * -size * 0.07;
        final scaleY = 1 - math.sin(squash * math.pi) * 0.1;
        final scaleX = 1 + math.sin(squash * math.pi) * 0.05;
        final flare = _span(0.42, 0.52, Curves.easeOut);
        final led = _t.value < 0.58
            ? 0.15
            : (_t.value < 0.66
                  ? ((_t.value * 40).floor().isEven ? 1.0 : 0.35)
                  : 1.0);
        final lights = _span(0.08, 0.15);

        return Transform.translate(
          offset: _shake,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // 어두운 창고 뒷벽
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment(0, -0.3),
                      radius: 1.1,
                      colors: [
                        Color(0xFF16181C),
                        Color(0xFF08090B),
                        Color(0xFF030304),
                      ],
                      stops: [0, 0.6, 1],
                    ),
                  ),
                ),
              ),
              // 천장 조명이 깜빡이며 켜진다.
              for (final (i, light) in _ceilingLights.indexed)
                Positioned(
                  left: box.maxWidth * light.$1,
                  top: box.maxHeight * light.$2,
                  width: box.maxWidth * light.$3,
                  height: 3,
                  child: Opacity(
                    opacity: lights * (i.isEven ? 0.85 : 0.6),
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        color: Color(0xFFF1F5F9),
                        boxShadow: [
                          BoxShadow(color: Color(0xB3FFFFFF), blurRadius: 12),
                        ],
                      ),
                    ),
                  ),
                ),
              // 착지 지점 바닥 조명(등급 색)
              Positioned(
                left: box.maxWidth / 2 - size,
                top: floorY + size * 0.35,
                width: size * 2,
                height: size * 0.7,
                child: Opacity(
                  opacity: (flare * 0.9).clamp(0.0, 1.0),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        colors: [
                          _tone.withValues(alpha: 0.55),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              // 그림자: 떨어질수록 커진다.
              Positioned(
                left: box.maxWidth / 2 - size * 0.45 * (0.3 + fall * 0.7),
                top: floorY + size * 0.48,
                width: size * 0.9 * (0.3 + fall * 0.7),
                height: size * 0.12,
                child: Opacity(
                  opacity: fall * 0.85,
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        colors: [Colors.black, Colors.transparent],
                      ),
                    ),
                  ),
                ),
              ),
              // 먼지
              CustomPaint(
                size: Size(box.maxWidth, box.maxHeight),
                painter: _DustPainter(
                  progress: _span(0.40, 0.75, Curves.easeOut),
                  origin: Offset(box.maxWidth / 2, floorY + size * 0.5),
                ),
              ),
              // 화물
              Positioned(
                left: box.maxWidth / 2 - size / 2,
                top: floorY - size / 2 + dropY + bounceY,
                child: Opacity(
                  opacity: _t.value < 0.10 ? 0 : 1,
                  child: Transform(
                    alignment: Alignment.bottomCenter,
                    transform: Matrix4.diagonal3Values(scaleX, scaleY, 1),
                    child: Column(
                      children: [
                        // 화물 표시등
                        Container(
                          width: size * 0.22,
                          height: 5,
                          decoration: BoxDecoration(
                            color: _tone.withValues(alpha: led),
                            boxShadow: [
                              BoxShadow(
                                color: _tone.withValues(alpha: led * 0.9),
                                blurRadius: 14,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        _crateImage(size),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 24,
                right: 24,
                bottom: box.maxHeight * 0.12,
                child: _caption(_span(0.55, 0.70)),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 밀수품 상자: 점점 세게 흔들리다가 등급 색 섬광과 함께 열린다.
  Widget _buildShake() {
    return LayoutBuilder(
      builder: (context, box) {
        final size = math.min(box.maxWidth * 0.5, 220.0);
        final build = _span(0, _impactAt);
        final angle = _t.value < _impactAt
            ? math.sin(_t.value * 70) * 0.06 * (0.3 + build)
            : 0.0;
        final pop = _span(_impactAt, 1, Curves.easeOut);
        final glow = widget.best.isHighlight
            ? 0.35 + 0.35 * math.sin(_t.value * 18).abs()
            : 0.12;

        return Transform.translate(
          offset: _shake,
          child: Stack(
            children: [
              const Positioned.fill(
                child: ColoredBox(color: Color(0xFF050608)),
              ),
              Center(
                child: Container(
                  width: size * 1.8,
                  height: size * 1.8,
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      colors: [
                        _tone.withValues(alpha: glow + pop * 0.4),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
              Center(
                child: Transform.scale(
                  scale: 1 + pop * 0.15,
                  child: Transform.rotate(
                    angle: angle,
                    child: _crateImage(size),
                  ),
                ),
              ),
              Positioned(
                left: 24,
                right: 24,
                bottom: box.maxHeight * 0.12,
                child: _caption(_span(0.1, 0.3)),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// (왼쪽, 위, 너비) 화면 비율. 웹 CEILING_LIGHTS와 같은 배치.
const _ceilingLights = [
  (0.12, 0.09, 0.09),
  (0.34, 0.14, 0.07),
  (0.52, 0.07, 0.10),
  (0.71, 0.12, 0.08),
  (0.86, 0.18, 0.06),
  (0.22, 0.22, 0.06),
];

class _DustPainter extends CustomPainter {
  _DustPainter({required this.progress, required this.origin});

  final double progress;
  final Offset origin;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final paint = Paint()
      ..color = const Color(0xFF8B8F96).withValues(alpha: (1 - progress) * 0.7)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    for (var i = 0; i < 12; i++) {
      final side = i.isEven ? -1 : 1;
      final dx = side * (40 + (i * 37) % 110) * progress;
      final dy = -(8 + (i * 23) % 34) * progress;
      canvas.drawCircle(origin + Offset(dx, dy), 4 + 10 * progress, paint);
    }
  }

  @override
  bool shouldRepaint(_DustPainter old) => old.progress != progress;
}
