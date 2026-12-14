import 'package:flutter/material.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/bgms_theme.dart';
import '../../core/widgets/bgms_brand_header.dart';
import 'hold_spot_models.dart';
import 'hold_spots_layer.dart';
import 'map_fullscreen_view.dart';
import 'map_models.dart';
import 'map_marker_overlay.dart';
import 'map_view_helpers.dart';
import 'maps_repository.dart';
import '../../core/widgets/cached_image.dart';

class MapsScreen extends StatefulWidget {
  const MapsScreen({super.key, this.initialMapId, this.repository});

  final String? initialMapId;
  final MapsRepository? repository;

  @override
  State<MapsScreen> createState() => _MapsScreenState();
}

class _MapsScreenState extends State<MapsScreen> {
  late final MapsRepository _repository;
  late BgmsMap _selectedMap;
  final Set<String> _layers = {};

  /// 맵을 처음 열면 모든 마커를 켜고, 이후 새로고침에서는 사용자가 고른 필터를 유지한다.
  bool _layersChosen = false;
  bool _showFilters = false;
  int _loadGeneration = 0;
  late Future<MapMarkerLayer> _markerFuture;
  Map<String, List<String>> _adminSettings = {};

  /// 꿀자리 레이어. 켤 때와 조건·맵이 바뀔 때만 요청한다.
  bool _holdSpotsOn = false;
  int _holdSize = 4;
  String _holdMode = 'auto';
  Future<HoldSpotSelection?>? _holdFuture;

  void _loadHoldSpots() {
    // 응답이 첫 빌드보다 먼저 실패해도 미처리 오류가 되지 않게 한다. 화면은 FutureBuilder가 그린다.
    _holdFuture = _holdSpotsOn
        ? (_repository.fetchHoldSpots(
            mapId: _selectedMap.id,
            size: _holdSize,
            mode: _holdMode,
          )..ignore())
        : null;
  }

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? MapsRepository();
    _selectedMap = _repository.resolveMap(widget.initialMapId);
    _markerFuture = _loadMarkers();
  }

  @override
  void didUpdateWidget(covariant MapsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialMapId == oldWidget.initialMapId ||
        widget.initialMapId == null) {
      return;
    }
    final map = _repository.resolveMap(widget.initialMapId);
    if (map.id == _selectedMap.id) return;
    _selectedMap = map;
    _layers.clear();
    _layersChosen = false;
    _adminSettings = {};
    _showFilters = false;
    _markerFuture = _loadMarkers();
    _loadHoldSpots();
  }

  Future<MapMarkerLayer> _loadMarkers() async {
    final generation = ++_loadGeneration;
    final mapId = _selectedMap.id;
    Map<String, List<String>> settings;
    try {
      settings = await _repository.fetchMapCategorySettings();
    } catch (_) {
      settings = {};
    }
    final allowed = settings.entries
        .where((entry) => entry.key.toLowerCase() == mapId.toLowerCase())
        .expand((entry) => entry.value)
        .toList();
    final layer = allowed.isEmpty
        ? MapMarkerLayer.unavailable(
            mapId: mapId,
            message: '이 맵의 마커 정보를 불러오지 못했습니다.',
          )
        : await _repository.fetchMarkers(mapId: mapId, layers: allowed);
    if (mounted && generation == _loadGeneration) {
      setState(() {
        _adminSettings = settings;
        final allowedLayers = _repository.filterActiveLayers(
          mapId,
          layer.markers.map((marker) => marker.layer).toSet().toList(),
          settings,
        );
        if (_layersChosen) {
          _layers.retainAll(allowedLayers);
        } else if (layer.markers.isNotEmpty) {
          _layers.addAll(allowedLayers);
          _layersChosen = true;
        }
      });
    }
    return layer;
  }

  /// 당겨서 새로고침. 새 future를 직접 기다려 인디케이터 시점을 맞춘다.
  Future<void> _refresh() async {
    final future = _loadMarkers();
    setState(() {
      _markerFuture = future;
    });
    try {
      await future;
    } catch (_) {
      // 실패는 FutureBuilder가 fallback 레이어로 표시한다.
    }
  }

  void _toggleCategoryLabel(String labelName, List<String> availableLayers) {
    final relatedLayers = availableLayers
        .where((l) => getCategoryLabel(l) == labelName)
        .toList();
    final isAnyActive = relatedLayers.any((l) => _layers.contains(l));

    setState(() {
      if (isAnyActive) {
        _layers.removeAll(relatedLayers);
      } else {
        _layers.addAll(relatedLayers);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<MapMarkerLayer>(
      future: _markerFuture,
      builder: (context, snapshot) {
        final layer =
            (snapshot.data?.mapId == _selectedMap.id ? snapshot.data : null) ??
            MapMarkerLayer.unavailable(
              mapId: _selectedMap.id,
              message: '지도 마커를 준비하는 중입니다.',
            );
        final loading = snapshot.connectionState == ConnectionState.waiting;

        // 마커 목록에서 레이어 목록을 동적으로 구성 (중복제거 및 정렬)
        final availableLayers =
            layer.markers.map((m) => m.layer).toSet().toList()..sort();

        final allowedLayers = _repository.filterActiveLayers(
          _selectedMap.id,
          availableLayers,
          _adminSettings,
        );

        // 한글 라벨명 기준 중복 제거 및 정렬
        final uniqueKoreanLabels =
            allowedLayers.map((l) => getCategoryLabel(l)).toSet().toList()
              ..sort();

        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              const ScreenHeader(title: '전술 지도'),
              const SizedBox(height: BgmsSpacing.lg),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final map in _repository.availableMaps)
                      Padding(
                        padding: const EdgeInsets.only(right: BgmsSpacing.sm),
                        child: ChoiceChip(
                          label: Text(map.name),
                          selected: map.id == _selectedMap.id,
                          showCheckmark: false,
                          onSelected: (selected) {
                            if (!selected || map.id == _selectedMap.id) return;
                            setState(() {
                              _selectedMap = _repository.resolveMap(map.id);
                              _layers.clear();
                              _layersChosen = false;
                              _adminSettings = {};
                              _showFilters = false;
                              _markerFuture = _loadMarkers();
                              _loadHoldSpots();
                            });
                          },
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: BgmsSpacing.lg),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (uniqueKoreanLabels.isNotEmpty)
                    TextButton.icon(
                      onPressed: () =>
                          setState(() => _showFilters = !_showFilters),
                      icon: Icon(_showFilters ? Icons.expand_less : Icons.tune),
                      label: Text(_showFilters ? '필터 접기' : '마커 필터'),
                    ),
                  FilterChip(
                    avatar: const Icon(Icons.shield_outlined, size: 18),
                    label: const Text('꿀자리'),
                    selected: _holdSpotsOn,
                    showCheckmark: false,
                    onSelected: (on) => setState(() {
                      _holdSpotsOn = on;
                      _loadHoldSpots();
                    }),
                  ),
                ],
              ),
              if (_holdFuture case final holdFuture?)
                Padding(
                  padding: const EdgeInsets.only(top: BgmsSpacing.sm),
                  child: HoldSpotsControls(
                    size: _holdSize,
                    mode: _holdMode,
                    future: holdFuture,
                    onSize: (size) => setState(() {
                      _holdSize = size;
                      _loadHoldSpots();
                    }),
                    onMode: (mode) => setState(() {
                      _holdMode = mode;
                      _loadHoldSpots();
                    }),
                    onRetry: () => setState(_loadHoldSpots),
                  ),
                ),
              if (_showFilters)
                Wrap(
                  spacing: BgmsSpacing.sm,
                  runSpacing: BgmsSpacing.sm,
                  children: uniqueKoreanLabels.map((koreanLabel) {
                    final relatedLayers = allowedLayers
                        .where((l) => getCategoryLabel(l) == koreanLabel)
                        .toList();
                    final isSelected = relatedLayers.any(
                      (l) => _layers.contains(l),
                    );

                    return FilterChip(
                      label: Text(koreanLabel),
                      selected: isSelected,
                      showCheckmark: false,
                      onSelected: (_) =>
                          _toggleCategoryLabel(koreanLabel, allowedLayers),
                    );
                  }).toList(),
                ),
              const SizedBox(height: BgmsSpacing.lg),
              _MapPanel(
                key: ValueKey(_selectedMap.id),
                map: _selectedMap,
                layer: layer,
                activeLayers: _layers,
                loading: loading,
                onRetry: _refresh,
                holdSpots: _holdFuture,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MapPanel extends StatefulWidget {
  const _MapPanel({
    super.key,
    required this.map,
    required this.layer,
    required this.activeLayers,
    required this.loading,
    required this.onRetry,
    this.holdSpots,
  });

  final BgmsMap map;
  final MapMarkerLayer layer;
  final Set<String> activeLayers;
  final bool loading;
  final VoidCallback onRetry;
  final Future<HoldSpotSelection?>? holdSpots;

  @override
  State<_MapPanel> createState() => _MapPanelState();
}

class _MapPanelState extends State<_MapPanel> {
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

  void _showMarkerDetails(BuildContext context, MapMarker marker) {
    showModalBottomSheet(
      context: context,
      backgroundColor: BgmsColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      builder: (context) {
        final label = getCategoryLabel(marker.layer);
        final color = getMarkerColor(marker.layer);

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(BgmsSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: BgmsSpacing.sm,
                        vertical: BgmsSpacing.xs,
                      ),
                      decoration: BgmsShape.box(
                        color: color.withValues(alpha: 0.15),
                        side: BorderSide(color: color, width: 0.5),
                        size: BgmsShape.cutSmall,
                      ),
                      child: Text(
                        label,
                        style: TextStyle(
                          color: color,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: '닫기',
                      icon: const Icon(
                        Icons.close,
                        color: BgmsColors.textSecondary,
                        size: 20,
                      ),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: BgmsSpacing.md),
                Text(
                  marker.label,
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: BgmsSpacing.sm),
                Text(
                  '위치 좌표: (X: ${(marker.x * 100).toStringAsFixed(1)}%, Y: ${(marker.y * 100).toStringAsFixed(1)}%)',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: BgmsColors.textMuted),
                ),
                const SizedBox(height: BgmsSpacing.md),
                Text(
                  '${marker.label}은(는) ${getCategoryLabel(marker.layer)} 분류 지점입니다. 게임 플레이 전술 수립 시 참고하십시오.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: BgmsColors.textSecondary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<HoldSpotSelection?>(
      future: widget.holdSpots,
      builder: (context, snapshot) {
        final data =
            snapshot.connectionState == ConnectionState.done &&
                snapshot.data?.spots.isNotEmpty == true
            ? snapshot.data
            : null;
        return _buildPanel(data);
      },
    );
  }

  Widget _buildPanel(HoldSpotSelection? data) {
    final visibleMarkers = widget.layer.markers
        .where((marker) => widget.activeLayers.contains(marker.layer))
        .toList();

    void openMap([int? rank]) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => MapFullscreenView(
            map: widget.map,
            markers: widget.layer.markers,
            activeLayers: widget.activeLayers,
            onMarkerTap: (m) => _showMarkerDetails(context, m),
            holdSpots: widget.holdSpots,
            initialRank: rank,
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.layer.source != MapMarkerSource.api)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.layer.displayMessage,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: BgmsColors.textSecondary,
                        ),
                      ),
                    ),
                    if (!widget.loading)
                      TextButton(
                        onPressed: widget.onRetry,
                        child: const Text('다시 시도'),
                      ),
                  ],
                ),
              )
            else if (data == null && widget.activeLayers.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  '마커 필터에서 보고 싶은 항목을 켜 주세요.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: BgmsColors.textSecondary,
                  ),
                ),
              ),
            if (data != null)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.format_list_numbered),
                  label: const Text('꿀자리 순위로 찾기'),
                  onPressed: () async {
                    final future = widget.holdSpots;
                    final index = await chooseHoldSpot(context, data);
                    if (context.mounted &&
                        index != null &&
                        future == widget.holdSpots) {
                      openMap(index);
                    }
                  },
                ),
              ),
            if (widget.loading) const LinearProgressIndicator(),
            AspectRatio(
              aspectRatio: 1,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: InteractiveViewer(
                      transformationController: _transformationController,
                      minScale: 0.8,
                      // 서버 최대 타일(5단계, 원본 8192px)을 다 쓰고도 더 가까이 볼 수 있게 한다.
                      maxScale: mapMaxScale,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          return Stack(
                            children: [
                              Positioned.fill(
                                child: DecoratedBox(
                                  decoration: BgmsShape.box(
                                    color: BgmsColors.elevated,
                                  ),
                                  child: BgmsShape.clip(
                                    child: MapTileMosaic(
                                      map: widget.map,
                                      controller: _transformationController,
                                    ),
                                  ),
                                ),
                              ),
                              Positioned.fill(
                                child: ValueListenableBuilder<double>(
                                  valueListenable: _zoomScaleNotifier,
                                  builder: (context, scale, child) =>
                                      MapMarkerOverlay(
                                        markers: visibleMarkers,
                                        scale: scale,
                                        onMarkerTap: (marker) =>
                                            _showMarkerDetails(context, marker),
                                      ),
                                ),
                              ),
                              if (data != null)
                                Positioned.fill(
                                  child: ValueListenableBuilder<double>(
                                    valueListenable: _zoomScaleNotifier,
                                    builder: (context, scale, _) =>
                                        HoldSpotsOverlay(
                                          data: data,
                                          mapId: widget.map.id,
                                          scale: scale,
                                        ),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 8,
                    right: 8,
                    child: FloatingActionButton.small(
                      heroTag: 'map_fullscreen',
                      tooltip: '지도 전체 화면',
                      backgroundColor: Colors.black.withValues(alpha: 0.62),
                      foregroundColor: BgmsColors.accent,
                      onPressed: () => openMap(),
                      child: const Icon(Icons.fullscreen),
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

/// 지도 최대 확대 배율. 이전 10배에서 늘렸다.
const double mapMaxScale = 24;

class MapTileMosaic extends StatelessWidget {
  const MapTileMosaic({super.key, required this.map, this.controller});

  static const int _zoom = 2;
  static const int _tileCount = 4;

  /// 타일 디코딩 폭 상한.
  ///
  /// 4x4 격자를 화면 폭에 맞춰 그리므로 원본 해상도가 필요하지 않다.
  /// 폭을 제한하면 16장 합계 메모리와 디코딩 시간이 함께 줄어든다.
  static const int _tileCacheWidth = 512;

  final BgmsMap map;
  final TransformationController? controller;

  @override
  Widget build(BuildContext context) {
    final config = AppConfig.local;
    return Stack(
      fit: StackFit.expand,
      children: [
        GridView.builder(
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: _tileCount,
          ),
          itemCount: _tileCount * _tileCount,
          itemBuilder: (context, index) {
            final x = index % _tileCount;
            final row = index ~/ _tileCount;
            final url = config.mapTileUrl(
              mapId: map.tilePath,
              zoom: _zoom,
              column: x,
              row: row,
            );

            return Image(
              // 타일 원본이 화면 표시 크기보다 크므로 디코딩 폭을 제한해
              // 메모리와 디코딩 비용을 줄인다.
              image: cachedImageProvider(url, cacheWidth: _tileCacheWidth),
              fit: BoxFit.cover,
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                // 로딩 중 빈 화면 대신 배경을 채워 깜빡임을 줄인다.
                return const ColoredBox(color: BgmsColors.surface);
              },
              errorBuilder: (context, error, stackTrace) {
                return DecoratedBox(
                  decoration: BoxDecoration(
                    color: BgmsColors.bgBase,
                    border: Border.all(color: BgmsColors.border),
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.broken_image_outlined,
                      size: 18,
                      color: BgmsColors.textMuted,
                      semanticLabel: '지도 타일을 불러오지 못했습니다',
                    ),
                  ),
                );
              },
            );
          },
        ),
        if (controller != null)
          LayoutBuilder(
            builder: (context, constraints) => ValueListenableBuilder<Matrix4>(
              valueListenable: controller!,
              builder: (context, matrix, child) {
                final scale = matrix.getMaxScaleOnViewport();
                // 확대할수록 서버의 더 촘촘한 타일 단계(최대 5)를 받아 선명하게 그린다.
                final zoom = scale >= 6
                    ? 5
                    : scale >= 4
                    ? 4
                    : scale >= 2
                    ? 3
                    : 2;
                if (zoom == 2) return const SizedBox.shrink();
                final count = 1 << zoom;
                final size = constraints.biggest;
                final tileWidth = size.width / count;
                final tileHeight = size.height / count;
                final start = controller!.toScene(Offset.zero);
                final end = controller!.toScene(
                  Offset(size.width, size.height),
                );
                final firstX = (start.dx / tileWidth).floor().clamp(
                  0,
                  count - 1,
                );
                final lastX = (end.dx / tileWidth).floor().clamp(0, count - 1);
                final firstY = (start.dy / tileHeight).floor().clamp(
                  0,
                  count - 1,
                );
                final lastY = (end.dy / tileHeight).floor().clamp(0, count - 1);
                return Stack(
                  children: [
                    for (var y = firstY; y <= lastY; y++)
                      for (var x = firstX; x <= lastX; x++)
                        Positioned(
                          left: x * tileWidth,
                          top: y * tileHeight,
                          width: tileWidth,
                          height: tileHeight,
                          child: Image(
                            image: cachedImageProvider(
                              config.mapTileUrl(
                                mapId: map.tilePath,
                                zoom: zoom,
                                column: x,
                                row: y,
                              ),
                              cacheWidth: _tileCacheWidth,
                            ),
                            key: ValueKey('${map.id}/$zoom/$x/$y'),
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                            loadingBuilder: (_, child, progress) =>
                                progress == null
                                ? child
                                : const SizedBox.shrink(),
                          ),
                        ),
                  ],
                );
              },
            ),
          ),
      ],
    );
  }
}

class MapMarkerWidget extends StatelessWidget {
  const MapMarkerWidget({super.key, required this.marker, required this.onTap});

  final MapMarker marker;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final icon = getMarkerIcon(marker.layer);
    final color = getMarkerColor(marker.layer);

    return Semantics(
      button: true,
      label: '${marker.label}, ${getCategoryLabel(marker.layer)}',
      child: SizedBox(
        width: 48,
        height: 48,
        child: InkWell(
          onTap: onTap,
          child: Center(
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.2),
                shape: BoxShape.circle,
                border: Border.all(color: color, width: 1.5),
              ),
              child: Icon(icon, size: 18, color: color),
            ),
          ),
        ),
      ),
    );
  }
}
