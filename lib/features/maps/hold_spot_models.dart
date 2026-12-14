import 'dart:ui';

/// 웹 lib/hold-spots/snapshot.ts HoldSpot. x·y는 [HoldSpotSelection.cellMeters] 칸 번호다.
class HoldSpot {
  const HoldSpot({
    required this.x,
    required this.y,
    required this.holds,
    required this.matches,
  });

  final int x;
  final int y;
  final int holds;
  final int matches;
}

/// `/api/pubg/hold-spots` 응답. 서버가 지킨 횟수 내림차순으로 준다.
class HoldSpotSelection {
  const HoldSpotSelection({
    required this.mode,
    required this.teamSize,
    required this.matches,
    required this.from,
    required this.to,
    required this.cellMeters,
    required this.minMatches,
    required this.spots,
  });

  /// `competitive` 또는 `official`. 자동 조건이면 서버가 경기 수가 많은 쪽을 고른다.
  final String mode;
  final int teamSize;
  final int matches;
  final String from;
  final String to;
  final double cellMeters;
  final int minMatches;
  final List<HoldSpot> spots;

  /// 응답이 null(수집된 경기 없음)이면 null을 돌려준다.
  static HoldSpotSelection? fromJson(Map<String, dynamic> json) {
    final snapshot = json['snapshot'];
    if (snapshot is! Map) return null;
    final cellMeters = snapshot['cellMeters'];
    if (cellMeters is! num || cellMeters <= 0) return null;
    final rawSpots = snapshot['spots'];
    return HoldSpotSelection(
      mode: json['mode']?.toString() ?? '',
      teamSize: (json['teamSize'] as num?)?.toInt() ?? 4,
      matches: (snapshot['matches'] as num?)?.toInt() ?? 0,
      from: snapshot['from']?.toString() ?? '',
      to: snapshot['to']?.toString() ?? '',
      cellMeters: cellMeters.toDouble(),
      minMatches: (snapshot['minMatches'] as num?)?.toInt() ?? 0,
      spots: [
        if (rawSpots is List)
          for (final spot in rawSpots.whereType<Map>())
            if (spot['x'] is num &&
                spot['y'] is num &&
                spot['holds'] is num &&
                spot['matches'] is num)
              HoldSpot(
                x: (spot['x'] as num).toInt(),
                y: (spot['y'] as num).toInt(),
                holds: (spot['holds'] as num).toInt(),
                matches: (spot['matches'] as num).toInt(),
              ),
      ],
    );
  }

  /// 칸을 지도 이미지 기준 0~1 사각형으로 바꾼다. 위쪽이 0이다.
  ///
  /// 웹 toHoldSpotReplayUnits + toCalibratedCoords와 같은 계산: 지도 한 변 8192단위,
  /// 사녹(4km)은 미터당 2단위, 맵별 보정 오프셋을 더한다.
  Rect normalizedRect(HoldSpot spot, String mapId) {
    final id = mapId.toLowerCase();
    final unitsPerMeter = id == 'sanhok' ? 2.0 : 1.0;
    final (offsetX, offsetY) = switch (id) {
      'erangel' => (3.5, -2.0),
      'miramar' => (15.0, 15.0),
      _ => (0.0, 0.0),
    };
    final size = cellMeters * unitsPerMeter / 8192;
    return Rect.fromLTWH(
      (spot.x * cellMeters * unitsPerMeter + offsetX) / 8192,
      (spot.y * cellMeters * unitsPerMeter + offsetY) / 8192,
      size,
      size,
    );
  }
}
