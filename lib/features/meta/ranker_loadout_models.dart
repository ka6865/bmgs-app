// 웹 lib/pubg-analysis/rankerWeaponLoadouts.ts와 components/meta/*의 표시 규칙을 옮긴 파서.
// 같은 종류 파츠 합산은 서버가 하므로 여기서는 표 행만 만든다.

/// 웹 WeaponLoadouts의 지원 무기. 그 밖의 무기는 서버가 보내도 숨긴다.
const supportedLoadoutWeapons = {
  'AUG', 'M416', '베릴 M762', '뮤턴트', 'Mk12', 'Mk14', 'ACE32', 'MP5K', //
  'Mini14', 'SLR', '드라구노프', '파마스',
};

/// 랭커 조합 표 열. 조준기 열은 Upper와 SideRail을 함께 담는다.
const loadoutSlots = [
  (label: '총구', prefixes: ['Muzzle']),
  (label: '손잡이', prefixes: ['Lower']),
  (label: '탄창', prefixes: ['Magazine']),
  (label: '개머리판', prefixes: ['Stock']),
  (label: '조준기', prefixes: ['Upper', 'SideRail']),
];

const partSlots = ['Muzzle', 'Lower', 'Magazine', 'Stock', 'Upper', 'SideRail'];
const slotLabels = {
  'Muzzle': '총구',
  'Lower': '손잡이',
  'Magazine': '탄창',
  'Stock': '개머리판',
  'Upper': '조준기',
  'SideRail': '보조 조준기',
};
const comboBases = [
  (value: 'Muzzle,Lower', label: '총구 + 손잡이'),
  (value: 'Muzzle,Lower,Stock', label: '총구 + 손잡이 + 개머리판'),
  (value: '', label: '전체 파츠'),
];

const partAccuracyMinShots = 300;
const partMinPlayerMatches = 5;
const partBurstMinEngagements = 300;
const partBurstNearMeters = 50;

const _attachmentNames = {
  'Lower_AngledForeGrip': '앵글 손잡이',
  'Lower_Foregrip': '수직 손잡이',
  'Lower_HalfGrip': '하프 그립',
  'Lower_LaserPointer': '레이저 사이트',
  'Lower_LightweightForeGrip': '라이트 그립',
  'Lower_ThumbGrip': '엄지 그립',
  'Lower_TiltedGrip': '틸티드 그립',
  'Lower_QuickDraw_Large_Crossbow': '석궁용 퀵드로우 화살통',
  'Magazine_ExtendedQuickDraw': '대용량 퀵드로우 탄창',
  'Magazine_Extended': '대용량 탄창',
  'Magazine_QuickDraw': '퀵드로우 탄창',
  'Muzzle_Choke': '초크',
  'Muzzle_Compensator': '보정기',
  'Muzzle_Duckbill': '덕빌',
  'Muzzle_FlashHider': '소염기',
  'Muzzle_Suppressor': '소음기',
  'Muzzle_AR_MuzzleBrake': '제동기',
  'SideRail_DotSight_RMR': '캔티드 사이트',
  'Stock_AR_Composite': '전술 개머리판',
  'Stock_AR_HeavyStock': '중량형 개머리판',
  'Stock_Shotgun_BulletLoops': '탄띠',
  'Stock_SniperRifle_BulletLoops': '탄띠',
  'Stock_SniperRifle_CheekPad': '칙패드',
  'Stock_UZI': 'UZI용 개머리판',
  'Upper_ACOG_01': '4배율 스코프',
  'Upper_Aimpoint': '2배율 스코프',
  'Upper_CQBSS': '8배율 스코프',
  'Upper_DotSight_01': '레드 도트 사이트',
  'Upper_Holosight': '홀로그램 조준기',
  'Upper_PM2_01': '15배율 스코프',
  'Upper_Scope3x': '3배율 스코프',
  'Upper_Scope6x': '6배율 스코프',
  'Upper_Thermal': '열화상 스코프',
  'Upper_DualOptic_4x1x': '1↔4배율 가변 스코프',
};

String attachmentLabel(String id) {
  final key = id.replaceAll(RegExp(r'^Item_Attach_Weapon_|_C$'), '');
  final family = key.replaceFirst(
    RegExp(r'_(?:Large|Medium|Small|SniperRifle)$'),
    '',
  );
  return _attachmentNames[key] ??
      _attachmentNames[family] ??
      key.replaceFirst(RegExp(r'^\w+?_'), '').replaceAll('_', ' ');
}

/// `Item_Attach_Weapon_Muzzle_...`의 슬롯 이름(Muzzle). 없으면 null.
String? partSlot(String? id) {
  final pieces = id?.split('_');
  return pieces != null && pieces.length > 3 ? pieces[3] : null;
}

List<Map<String, dynamic>> _maps(Object? raw) => raw is List
    ? raw.whereType<Map>().map(Map<String, dynamic>.from).toList()
    : const [];
num _num(Object? raw) => raw is num && raw.isFinite ? raw : 0;
List<String?> _parts(Object? raw) =>
    raw is List ? raw.map((p) => p is String ? p : null).toList() : const [];

class RankerLoadout {
  const RankerLoadout(this.weaponName, this.sampleCount, this.combinations);

  final String weaponName;
  final int sampleCount;
  final List<({List<String> parts, int votes})> combinations;

  /// 지원 무기이고 표본이 있는 것만 남긴다. 키가 없거나 null이면(수집 전·일반전) null.
  static List<RankerLoadout>? listFromJson(Object? raw) {
    if (raw is! List) return null;
    return [
      for (final row in _maps(raw))
        if (supportedLoadoutWeapons.contains(row['weapon_name']) &&
            _num(row['sample_count']) > 0)
          RankerLoadout(
            row['weapon_name'] as String,
            _num(row['sample_count']).toInt(),
            [
              for (final combo in _maps(row['combinations']))
                (
                  parts: _parts(combo['parts']).whereType<String>().toList(),
                  votes: _num(combo['votes']).toInt(),
                ),
            ],
          ),
    ];
  }

  /// 조합 한 줄을 표 열(loadoutSlots 순서)과 기타 파츠로 나눈다.
  static ({List<List<String>> cells, List<String> other}) columns(
    List<String> parts,
  ) {
    final cells = [for (final _ in loadoutSlots) <String>[]];
    final other = <String>[];
    for (final part in parts) {
      final column = loadoutSlots.indexWhere(
        (slot) => slot.prefixes.contains(partSlot(part)),
      );
      (column < 0 ? other : cells[column]).add(attachmentLabel(part));
    }
    return (cells: cells, other: other);
  }
}

double _round1(num value) => (value * 10).round() / 10;
double _rate(num shots, num hits) => _round1(100 * hits / shots);

class AccuracyRow {
  const AccuracyRow({
    required this.parts,
    required this.shots,
    required this.hits,
    required this.players,
    required this.rate,
    required this.diff,
  });

  final List<String?> parts;
  final int shots;
  final int hits;
  final int players;

  /// 표본이 부족하면 null.
  final double? rate;

  /// 무기 전체 명중률 대비 %p. 비교할 수 없으면 null.
  final double? diff;
}

class PartAccuracyReport {
  const PartAccuracyReport(this.raw);
  final Map<String, dynamic> raw;

  int get matches => _num(raw['matches']).toInt();
  int get shots => _num(raw['shots']).toInt();

  static List<PartAccuracyReport>? listFromJson(Object? raw) =>
      raw is List ? _maps(raw).map(PartAccuracyReport.new).toList() : null;

  /// 사격 1발은 총구 슬롯에 한 번씩 기록되므로 그 합계가 무기 전체다.
  double? get average {
    final muzzle = _maps(raw['parts']).where((p) => p['slot'] == 'Muzzle');
    final shots = muzzle.fold<num>(0, (sum, p) => sum + _num(p['shots']));
    return shots > 0
        ? _rate(shots, muzzle.fold<num>(0, (sum, p) => sum + _num(p['hits'])))
        : null;
  }

  List<AccuracyRow> _finish(Iterable<Map<String, dynamic>> rows) {
    final average = this.average;
    return [
      for (final row in rows)
        if (_num(row['shots']) > 0)
          () {
            final shots = _num(row['shots']);
            final players = _num(row['players']);
            final rate =
                shots >= partAccuracyMinShots && players >= partMinPlayerMatches
                ? _rate(shots, _num(row['hits']))
                : null;
            return AccuracyRow(
              parts: row.containsKey('parts')
                  ? _parts(row['parts'])
                  : [row['part'] as String?],
              shots: shots.toInt(),
              hits: _num(row['hits']).toInt(),
              players: players.toInt(),
              rate: rate,
              diff: rate != null && average != null
                  ? _round1(rate - average)
                  : null,
            );
          }(),
    ];
  }

  List<AccuracyRow> partRows(String slot) =>
      _finish(_maps(raw['parts']).where((p) => p['slot'] == slot));

  List<AccuracyRow> comboRows(String basis) =>
      _finish(_maps(raw['combinations']).where((c) => c['basis'] == basis));
}

class BurstRow {
  const BurstRow({
    required this.key,
    required this.parts,
    required this.engagements,
    required this.players,
    required this.damage,
    required this.knockRate,
  });

  final String key;
  final List<String?> parts;
  final int engagements;
  final int players;

  /// 첫 1초 평균 피해. 표본이 부족하면 null.
  final double? damage;

  /// 10초 내 기절 비율(%). 표본이 부족하면 null.
  final double? knockRate;
}

/// 교전 거리 구간. null은 두 구간 합계.
typedef BurstBand = String?;

class PartBurstReport {
  const PartBurstReport(this.raw);
  final Map<String, dynamic> raw;

  String get weaponName => raw['weapon_name']?.toString() ?? '';

  static List<PartBurstReport>? listFromJson(Object? raw) =>
      raw is List ? _maps(raw).map(PartBurstReport.new).toList() : null;

  /// 같은 key끼리 거리 구간을 합친 뒤 표본 기준을 적용한다.
  static List<BurstRow> _sum(
    Iterable<Map<String, dynamic>> rows,
    BurstBand band,
    String Function(Map<String, dynamic>) keyOf,
  ) {
    final sums = <String, (List<String?>, num, num, num, num)>{};
    for (final row in rows) {
      if ((band != null && row['band'] != band) ||
          _num(row['engagements']) <= 0) {
        continue;
      }
      final key = keyOf(row);
      final (parts, e, d, k, p) =
          sums[key] ??
          (
            row.containsKey('parts')
                ? _parts(row['parts'])
                : [row['part'] as String?],
            0,
            0,
            0,
            0,
          );
      sums[key] = (
        parts,
        e + _num(row['engagements']),
        d + _num(row['damage']),
        k + _num(row['knocks']),
        p + _num(row['players']),
      );
    }
    return [
      for (final MapEntry(:key, value: (parts, e, d, k, p)) in sums.entries)
        () {
          final enough =
              e >= partBurstMinEngagements && p >= partMinPlayerMatches;
          return BurstRow(
            key: key,
            parts: parts,
            engagements: e.toInt(),
            players: p.toInt(),
            damage: enough ? _round1(d / e) : null,
            knockRate: enough ? _rate(e, k) : null,
          );
        }(),
    ]..sort(
      (a, b) => (b.damage ?? -1).compareTo(a.damage ?? -1) != 0
          ? (b.damage ?? -1).compareTo(a.damage ?? -1)
          : b.engagements.compareTo(a.engagements),
    );
  }

  /// 무기별 합계. 교전 1건은 총구 슬롯에 한 번씩 기록되므로 그 합계가 무기 전체다.
  static List<BurstRow> weaponRows(
    List<PartBurstReport> reports,
    BurstBand band,
  ) => _sum(
    [
      for (final report in reports)
        for (final part in _maps(report.raw['parts']))
          if (part['slot'] == 'Muzzle')
            {...part, 'parts': <String?>[], '_w': report.weaponName},
    ],
    band,
    (row) => row['_w'] as String,
  );

  List<BurstRow> partRows(String slot, BurstBand band) => _sum(
    _maps(raw['parts']).where((p) => p['slot'] == slot),
    band,
    (row) => row['part']?.toString() ?? 'none',
  );

  List<BurstRow> comboRows(String basis, BurstBand band) => _sum(
    _maps(
      raw['combinations'],
    ).where((c) => c['basis'] == basis && c['parts'] is List),
    band,
    (row) => _parts(row['parts']).join('|'),
  );
}

/// 조합 이름. 전체 조합은 인게임 슬롯 순서로 정렬하고, 기준 조합은 빈 슬롯을 "~ 없음"으로 쓴다.
String comboName(List<String?> parts, String basis) {
  final basisSlots = basis.isEmpty ? const <String>[] : basis.split(',');
  if (basisSlots.isEmpty) {
    if (parts.isEmpty) return '파츠 없음';
    final sorted = [...parts]
      ..sort(
        (a, b) => partSlots
            .indexOf(partSlot(a) ?? '')
            .compareTo(partSlots.indexOf(partSlot(b) ?? '')),
      );
    return sorted.map((p) => p == null ? '' : attachmentLabel(p)).join(' + ');
  }
  return [
    for (final (i, part) in parts.indexed)
      part != null
          ? attachmentLabel(part)
          : '${slotLabels[i < basisSlots.length ? basisSlots[i] : ''] ?? ''} 없음',
  ].join(' + ');
}
