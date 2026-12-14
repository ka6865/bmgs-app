import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/bgms_theme.dart';
import '../../maps/map_models.dart';
import '../match_detail_models.dart';

class MatchShareSheet extends StatefulWidget {
  const MatchShareSheet({super.key, required this.detail});

  final MatchDetail detail;

  @override
  State<MatchShareSheet> createState() => _MatchShareSheetState();
}

class _MatchShareSheetState extends State<MatchShareSheet> {
  final _preview = GlobalKey();
  bool _story = true;
  bool _showName = false;
  bool _busy = false;
  bool _failed = false;

  Future<void> _share() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final boundary =
          _preview.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final origin = MatrixUtils.transformRect(
        boundary.getTransformTo(null),
        Offset.zero & boundary.size,
      );
      final image = await boundary.toImage(pixelRatio: 3);
      final ByteData? data;
      try {
        data = await image.toByteData(format: ui.ImageByteFormat.png);
      } finally {
        image.dispose();
      }
      if (!mounted) return;
      final result = await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(data!.buffer.asUint8List(), mimeType: 'image/png'),
          ],
          fileNameOverrides: const ['BGMS.png'],
          sharePositionOrigin: origin,
        ),
      );
      if (!mounted) return;
      if (result.status == ShareResultStatus.success) Navigator.pop(context);
      if (result.status == ShareResultStatus.unavailable) {
        setState(() => _failed = true);
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = widget.detail;
    final win = detail.rank == 1;
    return SafeArea(
      child: SingleChildScrollView(
        padding: BgmsSpacing.card,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('경기 성적표', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            SizedBox(
              height: MediaQuery.sizeOf(context).height * .44,
              child: FittedBox(
                child: RepaintBoundary(
                  key: _preview,
                  child: MediaQuery.withNoTextScaling(
                    child: Container(
                      width: 360,
                      height: _story ? 640 : 450,
                      padding: const EdgeInsets.all(28),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color(0xFF333B32),
                            BgmsColors.bgBase,
                            Color(0xFF242315),
                          ],
                        ),
                        border: Border(
                          top: BorderSide(color: BgmsColors.accent, width: 6),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'BGMS',
                                style: BgmsText.number(
                                  29,
                                  color: BgmsColors.accent,
                                ),
                              ),
                              const Text(
                                'MATCH REPORT',
                                style: TextStyle(
                                  letterSpacing: 2,
                                  fontSize: 12,
                                  color: BgmsColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                          const Spacer(),
                          Text(
                            win ? '치킨 달성' : '최종 순위',
                            style: const TextStyle(
                              fontSize: 18,
                              color: BgmsColors.textSecondary,
                            ),
                          ),
                          Text(
                            '#${detail.rank ?? '–'}',
                            maxLines: 1,
                            style: BgmsText.number(
                              100,
                              color: win
                                  ? BgmsColors.accent
                                  : BgmsColors.textPrimary,
                            ).copyWith(height: 1.1),
                          ),
                          Text(
                            bgmsMapDisplayName(detail.mapName),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: BgmsColors.textPrimary,
                            ),
                          ),
                          const Spacer(),
                          const Divider(color: BgmsColors.border),
                          Row(
                            children: [
                              for (final stat in [
                                ('킬', detail.kills?.toString()),
                                ('피해량', detail.damage?.round().toString()),
                              ])
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        stat.$2 ?? '–',
                                        style: BgmsText.number(42),
                                      ),
                                      Text(
                                        stat.$1,
                                        style: const TextStyle(
                                          color: BgmsColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                          const Spacer(),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _showName ? detail.nickname : '',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: BgmsColors.textPrimary,
                                  ),
                                ),
                              ),
                              const Text(
                                'bgms.kr',
                                style: TextStyle(color: BgmsColors.accent),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('9:16')),
                ButtonSegment(value: false, label: Text('4:5')),
              ],
              selected: {_story},
              onSelectionChanged: _busy
                  ? null
                  : (v) => setState(() => _story = v.single),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('닉네임 표시'),
              value: _showName,
              onChanged: _busy ? null : (v) => setState(() => _showName = v),
            ),
            if (_failed) const Text('이미지를 공유하지 못했습니다. 다시 시도해 주세요.'),
            Row(
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('닫기'),
                ),
                const Spacer(),
                FilledButton.icon(
                  onPressed: _busy ? null : _share,
                  icon: const Icon(Icons.ios_share),
                  label: Text(_busy ? '준비 중' : '이미지 공유'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
