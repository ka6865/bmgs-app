import 'package:flutter/material.dart';

import 'crate_models.dart';

/// 등급별 연출 색상.
///
/// 상위 등급은 채도를 높여 카드가 열릴 때 시선이 즉시 가도록 한다.
Color crateRarityColor(CrateRarity rarity) => switch (rarity) {
  CrateRarity.ultimate => const Color(0xFFFF4D6D),
  CrateRarity.legendary => const Color(0xFFFFC53D),
  CrateRarity.epic => const Color(0xFFB37FEB),
  CrateRarity.elite => const Color(0xFF4DA6FF),
  CrateRarity.rare => const Color(0xFF36CFC9),
  CrateRarity.special => const Color(0xFF95DE64),
  CrateRarity.common => const Color(0xFF8C8C8C),
};

/// 카드 배경 그라디언트. 등급 색을 어두운 배경에 얹는다.
LinearGradient crateRarityGradient(CrateRarity rarity) {
  final color = crateRarityColor(rarity);
  return LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      color.withValues(alpha: rarity.isHighlight ? 0.34 : 0.18),
      const Color(0xFF161616),
    ],
  );
}

/// 등급별 아이콘. 텍스트 없이도 등급이 읽히게 한다.
IconData crateRarityIcon(CrateRarity rarity) => switch (rarity) {
  CrateRarity.ultimate => Icons.local_fire_department,
  CrateRarity.legendary => Icons.auto_awesome,
  CrateRarity.epic => Icons.diamond,
  CrateRarity.elite => Icons.military_tech,
  CrateRarity.rare => Icons.star,
  CrateRarity.special => Icons.bolt,
  CrateRarity.common => Icons.inventory_2_outlined,
};

/// 웹 app/crates/CrateCards.tsx isSpecialFlipEffectItem 목록. 등급과 상관없이 금색 연출과 축하 화면을 띄운다.
const specialFlipItemNames = {
  '"플라잉 스퍼 뮬리너 (럭셔리)" 세단 도안',
  '"플라잉 스퍼 뮬리너" 세단 도안',
  '"컨티넨탈 GTC 뮬리너" 스포츠카 도안',
  '플라잉 스퍼 뮬리너 (럭셔리) 풀 세트 (파우더 핑크) 도안',
  '아이브 레이 세트 도안',
  '아이브 가을 세트 도안',
  '아이브 장원영 세트 도안',
  '아이브 안유진 세트 도안',
  '아이브 이서 세트 도안',
  '아이브 리즈 세트 도안',
  'THE SQUAD 안유진 세트 도안',
  'THE SQUAD 가을 세트 도안',
  'THE SQUAD 레이 세트 도안',
  'THE SQUAD 장원영 세트 도안',
  'THE SQUAD 리즈 세트 도안',
  'THE SQUAD 이서 세트 도안',
  '양면 스쿠나 - 베릴 M762',
  '고죠 사토루 - M24 도안',
  '후시구로 메구미 - VSS 도안',
  '이타도리 유지 세트 도안',
  '고죠 사토루 세트 도안',
  '후시구로 메구미 세트 도안',
  '쿠기사키 노바라 세트 도안',
  '양면 스쿠나 세트 도안',
  '핑크 플라밍고 플링 - M79',
  '블루 플라밍고 플링 - M79',
  '상상력 풀가동 - SLR (네이비 레드)',
  '상상력 풀가동 - SLR',
  '글라시아 도안',
  '징글 벨 - 미니14 (골드 블루)',
  '징글 벨 - 미니14',
  '네온 드림 - AUG (화이트 오렌지)',
  '네온 드림 - AUG (마젠타)',
  '네온 드림 - AUG',
  '레스트 인 핑크 - 드라구노프 (핑크 옐로우)',
  '레스트 인 핑크 - 드라구노프 (청록색)',
  '레스트 인 핑크 - 드라구노프',
  '악마의 손길 - ACE32 (퍼플 푸시아)',
  '악마의 손길 - ACE32 (청록색)',
  '악마의 손길 - ACE32',
  '라이드 오어 다이 - M249 (블랙 틸)',
  '라이드 오어 다이 - M249',
  '코스믹 칼리버 - Kar98k (화이트 옐로우)',
  '코스믹 칼리버 - Kar98k',
};

/// 카드가 열릴 때 금색(얼티밋은 붉은) 연출을 붙일 아이템.
bool hasFlipEffect(CrateItem item) =>
    item.rarity.isHighlight || specialFlipItemNames.contains(item.name);

/// 카드 연출 뒤 전체 화면 축하를 띄울 아이템: 얼티밋 전체와 지정 대표 구성품(웹 shouldShowcaseCard).
bool shouldShowcase(CrateItem item) =>
    item.rarity == CrateRarity.ultimate ||
    specialFlipItemNames.contains(item.name);

/// 연출 색: 얼티밋은 붉은색, 나머지는 금색.
Color crateEffectColor(CrateItem item) => item.rarity == CrateRarity.ultimate
    ? crateRarityColor(CrateRarity.ultimate)
    : crateRarityColor(CrateRarity.legendary);
