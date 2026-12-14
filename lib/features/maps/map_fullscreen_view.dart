import 'package:flutter/material.dart';

import 'hold_spot_models.dart';
import 'hold_spots_layer.dart';
import 'map_models.dart';
import 'map_marker_overlay.dart';
import 'maps_screen.dart'; // 기존 타일모자이크 및 마커 사용을 위해
import 'map_view_helpers.dart'; // Matrix4ScaleExtension 사용을 위해

class MapFullscreenView extends StatefulWidget {
  const MapFullscreenView({
    super.key,
    required this.map,
    required this.markers,
    required this.activeLayers,
    required this.onMarkerTap,
    this.holdSpots,
    this.initialRank,
  });

  final Future<HoldSpotSelection?>? holdSpots;
  final int? initialRank;
  final BgmsMap map;
  final List<MapMarker> markers;
  final Set<String> activeLayers;
  final Function(MapMarker) onMarkerTap;

  @override
  State<MapFullscreenView> createState() => _MapFullscreenViewState();
}

class _MapFullscreenViewState extends State<MapFullscreenView> {
  final TransformationController _transformationController =
      TransformationController();
  final ValueNotifier<double> _zoomScaleNotifier = ValueNotifier<double>(1.0);

  @override
  void initState() {
    super.initState();
    _transformationController.addListener(_handleZoomChange);
  }

  void _handleZoomChange() {
    final zoomMatrix = _transformationController.value;
    final currentScale = zoomMatrix.getMaxScaleOnViewport();
    if (_zoomScaleNotifier.value != currentScale) {
      _zoomScaleNotifier.value = currentScale;
    }
  }

  @override
  void dispose() {
    _transformationController.removeListener(_handleZoomChange);
    _transformationController.dispose();
    _zoomScaleNotifier.dispose();
    super.dispose();
  }

  late int? _rank = widget.initialRank;
  double _side = 0;
  bool _showMarkers = false;

  void _focus(HoldSpotSelection data, int? rank) {
    if (rank == null || _side <= 0) {
      _transformationController.value = Matrix4.identity();
      return;
    }
    final rect = data.normalizedRect(data.spots[rank], widget.map.id);
    final scale = (64 / (_side * rect.width)).clamp(2.0, mapMaxScale);
    double offset(double position) =>
        (_side * (.5 - position * scale)).clamp(_side * (1 - scale), 0.0);
    _transformationController.value = Matrix4.identity()
      ..translateByDouble(offset(rect.center.dx), offset(rect.center.dy), 0, 1)
      ..scaleByDouble(scale, scale, 1, 1);
  }

  void _select(HoldSpotSelection data, int? index) {
    setState(() => _rank = index);
    _focus(data, index);
  }

  @override
  Widget build(BuildContext context) {
    final visibleMarkers = widget.markers
        .where((m) => widget.activeLayers.contains(m.layer))
        .toList();

    return FutureBuilder<HoldSpotSelection?>(
      future: widget.holdSpots,
      builder: (context, snapshot) {
        final data = snapshot.data?.spots.isNotEmpty == true
            ? snapshot.data
            : null;
        final rank = _rank;
        return Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            leading: IconButton(
              icon: const Icon(Icons.close),
              tooltip: '정밀 지도 닫기',
              onPressed: () => Navigator.pop(context),
            ),
            title: Text(
              '${widget.map.name} 정밀 지도',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              if (data != null && visibleMarkers.isNotEmpty)
                IconButton(
                  tooltip: _showMarkers ? '일반 마커 숨기기' : '일반 마커 함께 보기',
                  icon: Icon(
                    _showMarkers ? Icons.layers : Icons.layers_outlined,
                  ),
                  onPressed: () => setState(() => _showMarkers = !_showMarkers),
                ),
              if (data != null)
                IconButton(
                  tooltip: '지도 전체 보기',
                  icon: const Icon(Icons.zoom_out_map),
                  onPressed: () => _select(data, null),
                ),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          if (data != null && _side != constraints.maxWidth) {
                            _side = constraints.maxWidth;
                            if (rank != null) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted && _rank == rank) {
                                  _focus(data, rank);
                                }
                              });
                            }
                          }
                          return InteractiveViewer(
                            transformationController: _transformationController,
                            minScale: 1.0,
                            maxScale: mapMaxScale,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                MapTileMosaic(
                                  map: widget.map,
                                  controller: _transformationController,
                                ),
                                ValueListenableBuilder<double>(
                                  valueListenable: _zoomScaleNotifier,
                                  builder: (context, scale, _) => Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      if (data == null || _showMarkers)
                                        MapMarkerOverlay(
                                          markers: visibleMarkers,
                                          scale: scale,
                                          onMarkerTap: widget.onMarkerTap,
                                        ),
                                      if (data != null)
                                        HoldSpotsOverlay(
                                          data: data,
                                          mapId: widget.map.id,
                                          scale: scale,
                                          selected: rank,
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
                if (snapshot.connectionState == ConnectionState.waiting)
                  const LinearProgressIndicator(),
                if (data != null) ...[
                  if (rank != null)
                    Row(
                      children: [
                        IconButton(
                          tooltip: '이전 꿀자리',
                          onPressed: rank > 0
                              ? () => _select(data, rank - 1)
                              : null,
                          icon: const Icon(Icons.chevron_left),
                        ),
                        Expanded(
                          child: TextButton(
                            onPressed: () =>
                                showHoldSpotDetail(context, data, rank),
                            child: Text(
                              '${rank + 1}위 · ${data.spots[rank].holds}회  상세',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: '다음 꿀자리',
                          onPressed: rank + 1 < data.spots.length
                              ? () => _select(data, rank + 1)
                              : null,
                          icon: const Icon(Icons.chevron_right),
                        ),
                      ],
                    ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final index = await chooseHoldSpot(context, data);
                      if (mounted && index != null) _select(data, index);
                    },
                    icon: const Icon(Icons.format_list_numbered),
                    label: const Text('꿀자리 순위로 찾기'),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
