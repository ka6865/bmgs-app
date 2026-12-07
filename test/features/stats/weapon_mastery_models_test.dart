import 'package:bgms_mobile_app/features/stats/weapon_mastery_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('공식과 경쟁전 무기 숙련도를 합산하고 킬 순으로 정렬한다', () {
    final weapons = WeaponMasteryItem.parseList([
      {
        'weaponId': 'Item_Weapon_AK47_C',
        'category': 'AR',
        'level': 7,
        'kills': 12,
        'rankKills': 3,
        'damagePlayer': 1420.5,
        'rankDamagePlayer': 300,
      },
      {
        'weaponId': 'Item_Weapon_M24_C',
        'category': 'SR',
        'level': 8,
        'kills': 9,
        'rankKills': 7,
        'damagePlayer': 800,
        'rankDamagePlayer': 500,
      },
    ]);

    expect(weapons.first.label, 'M24');
    expect(weapons.first.totalKills, 16);
    expect(weapons.first.totalDamage, 1300);
    expect(weapons.last.label, 'AKM');
    expect(weapons.last.totalKills, 15);
  });
  test('서버가 잘못 분류한 LMG를 바로잡고 킬이 같으면 레벨 순으로 둔다', () {
    final weapons = WeaponMasteryItem.parseList([
      {'weaponId': 'Item_Weapon_M249_C', 'category': 'SR', 'level': 1},
      {'weaponId': 'Item_Weapon_RPD_C', 'category': '기타', 'level': 5},
      {'weaponId': 'Item_Weapon_M24_C', 'category': 'SR', 'level': 3},
    ]);
    expect(weapons.map((w) => w.category), ['LMG', 'SR', 'LMG']);
    expect(weapons.first.label, 'RPD');
  });
}
