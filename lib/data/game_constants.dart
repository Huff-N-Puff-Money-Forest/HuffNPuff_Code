import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

/// World & viewport logical constants (portrait 430x932 design space).
class GameConst {
  static const double designW = 430.0;
  static const double designH = 932.0;
  static const double hubMinX = 28.0;
  static const double hubMaxX = 402.0;
  static const double hubMinY = 178.0;
  static const double hubMaxY = 838.0;
  static const double worldW = 1290.0;
  static const double worldH = 2796.0;

  static const double heroBaseSpeed = 155.0;
  static const double heroAttackRange = 318.0;
  static const double coinTtl = 11.0;
  static const int xpBase = 36;
  static const int xpStep = 32;
  static const int reviveCost = 60;
  static const int dormantTarget = 90;
  static const int maxFoesOnMap = 135;

  static const String privacyRemoteUrl =
      'https://huff-n-puff-money-forest.github.io/HuffNPuff/privacy-policy.html';
  static const String supportRemoteUrl =
      'https://huff-n-puff-money-forest.github.io/HuffNPuff/support.html';
  static const String privacyLocalAsset = 'assets/legal/privacy.html';
  static const String supportLocalAsset = 'assets/legal/support.html';
  static const String supportEmail = 'support@HuffNPuff.com';
  static const String appVersion = '1.0.0';

  static int xpNeedFor(int lvl) => xpBase + (lvl - 1) * xpStep;
}

/// Trials progression (5 tiers x 3 roman ranks = 15 ranks, 0..14).
const List<String> kTrialTiers = [
  'Runt',
  'Puff',
  'Huff',
  'Big Huff',
  'Forest Legend',
];
const List<String> kRoman = ['I', 'II', 'III'];

class TrialStats {
  final int hp;
  final double armor;
  final double rArmor;
  final int atk;
  final double attackInterval;

  const TrialStats({
    required this.hp,
    required this.armor,
    required this.rArmor,
    required this.atk,
    required this.attackInterval,
  });
}

TrialStats trialStatsFor(int idx) {
  final i = idx.clamp(0, 14);
  return TrialStats(
    hp: (100 * (1 + i * 0.085)).round(),
    armor: (i * 1.6 * 10).round() / 10.0,
    rArmor: (i * 0.8 * 10).round() / 10.0,
    atk: (14 * (1 + i * 0.105)).round(),
    attackInterval: (0.86 * (1 - i * 0.019) * 100).round() / 100.0,
  );
}

int trialCostFor(int idx) => 18 + idx * 5;

String trialRankLabel(int idx, String Function(String) tr) {
  final i = idx.clamp(0, 14);
  return '${tr(kTrialTiers[i ~/ 3])} ${kRoman[i % 3]}';
}

/// Wind Workshop (5 permanent gust skills, Lv 0..5).
class GustDef {
  final String id;
  final String name;
  final String desc;
  final String unit;
  final List<int> vals;
  final IconData icon;
  final Color color;

  const GustDef({
    required this.id,
    required this.name,
    required this.desc,
    required this.unit,
    required this.vals,
    required this.icon,
    required this.color,
  });

  int costForLevel(int lv) => 36 + lv * 18;
  int valueAt(int lv) => lv <= 0 ? 0 : vals[(lv - 1).clamp(0, vals.length - 1)];
}

const List<GustDef> kGustDefs = [
  GustDef(
    id: 'split',
    name: 'Split Gust',
    desc: 'Attacks have a chance to split into 2 puffs',
    unit: '%',
    vals: [5, 10, 15, 20, 25],
    icon: Icons.call_split_rounded,
    color: Color(0xFF42B4FF),
  ),
  GustDef(
    id: 'pierce',
    name: 'Piercing Gust',
    desc: 'A puff pierces through extra wolves',
    unit: '',
    vals: [1, 1, 2, 2, 3],
    icon: Icons.double_arrow_rounded,
    color: Color(0xFFFFB830),
  ),
  GustDef(
    id: 'ember',
    name: 'Ember Gust',
    desc: 'Ignites wolves for burning damage over 3s',
    unit: '/s',
    vals: [3, 5, 7, 9, 12],
    icon: Icons.local_fire_department_rounded,
    color: Color(0xFFFF6B35),
  ),
  GustDef(
    id: 'frost',
    name: 'Frost Gust',
    desc: 'Chills and slows hit targets for 2.2s',
    unit: '%',
    vals: [6, 10, 15, 20, 25],
    icon: Icons.ac_unit_rounded,
    color: Color(0xFF5CE1FF),
  ),
  GustDef(
    id: 'poison',
    name: 'Poison Gust',
    desc: 'Poisons wolves for steady damage over 4s',
    unit: '/s',
    vals: [2, 3, 5, 7, 9],
    icon: Icons.science_rounded,
    color: Color(0xFF66D157),
  ),
];

GustDef gustDefById(String id) =>
    kGustDefs.firstWhere((g) => g.id == id, orElse: () => kGustDefs.first);

/// Enemy definitions & scaling formulas.
double foeHpMul(int wave, int level) =>
    0.62 + (wave - 1) * 0.14 + (level - 1) * 0.45;

double foeDmgMul(int wave, int level) {
  final early = wave <= 3 ? [0.45, 0.60, 0.78][wave - 1] : 1.0;
  final waveGrow = wave > 3 ? 1.0 + (wave - 3) * 0.06 : 1.0;
  final levelGrow = 1.0 + (level - 1) * 0.22;
  return early * waveGrow * levelGrow;
}

double foeSpdMul(int wave, int level) =>
    1.0 + (level - 1) * 0.05 + (wave - 1) * 0.008;

class FoeDef {
  final String id;
  final String name;
  final String img;
  final String stripKey;
  final double hp;
  final double spd;
  final double dmg;
  final double r;
  final double size;
  final bool ranged;
  final bool swift;
  final double shotRange;
  final double keepDist;
  final double fireCd;
  final double shotSpd;

  const FoeDef({
    required this.id,
    required this.name,
    required this.img,
    required this.stripKey,
    required this.hp,
    required this.spd,
    required this.dmg,
    required this.r,
    required this.size,
    this.ranged = false,
    this.swift = false,
    this.shotRange = 0,
    this.keepDist = 0,
    this.fireCd = 2.1,
    this.shotSpd = 250,
  });
}

const Map<String, FoeDef> kFoeDefs = {
  'crow': FoeDef(
    id: 'crow',
    name: 'Crow',
    img: 'foe_crow.png',
    stripKey: 'crow',
    hp: 12,
    spd: 54,
    dmg: 6,
    r: 19,
    size: 38,
  ),
  'mask': FoeDef(
    id: 'mask',
    name: 'Mask Imp',
    img: 'foe_mask.png',
    stripKey: 'mask',
    hp: 18,
    spd: 60,
    dmg: 7,
    r: 19,
    size: 38,
  ),
  'scout': FoeDef(
    id: 'scout',
    name: 'Wolf Scout',
    img: 'foe_scout.png',
    stripKey: 'scout',
    hp: 24,
    spd: 66,
    dmg: 9,
    r: 21,
    size: 42,
  ),
  'axe': FoeDef(
    id: 'axe',
    name: 'Wolf Brute',
    img: 'foe_axe.png',
    stripKey: 'axe',
    hp: 58,
    spd: 40,
    dmg: 14,
    r: 24,
    size: 50,
  ),
  'shaman': FoeDef(
    id: 'shaman',
    name: 'Wolf Shaman',
    img: 'foe_shaman.png',
    stripKey: 'shaman',
    hp: 36,
    spd: 34,
    dmg: 10,
    r: 21,
    size: 46,
  ),
  'caster': FoeDef(
    id: 'caster',
    name: 'Wolf Caster',
    img: 'foe_shaman.png',
    stripKey: 'shaman',
    hp: 13,
    spd: 46,
    dmg: 7,
    r: 20,
    size: 46,
    ranged: true,
    shotRange: 290,
    keepDist: 200,
    fireCd: 2.1,
    shotSpd: 250,
  ),
  'swift': FoeDef(
    id: 'swift',
    name: 'Swift Crow',
    img: 'foe_crow.png',
    stripKey: 'crow',
    hp: 7,
    spd: 172,
    dmg: 5,
    r: 15,
    size: 34,
    swift: true,
  ),
};

/// 10 Levels.
class LevelDef {
  final int n;
  final String name;
  final String sub;
  final String bgKey; // 'bg_battle_day' or 'bg_battle_boss'
  final bool night;
  final List<String> pool;
  final double bossHp;
  final double bossDmg;
  final int rewardGems;
  final int rewardGold;

  const LevelDef({
    required this.n,
    required this.name,
    required this.sub,
    required this.bgKey,
    required this.night,
    required this.pool,
    required this.bossHp,
    required this.bossDmg,
    required this.rewardGems,
    required this.rewardGold,
  });
}

const List<LevelDef> kLevels = [
  LevelDef(
    n: 1,
    name: 'Sunny Clearing',
    sub: 'Where it all began',
    bgKey: 'bg_battle_day',
    night: false,
    pool: ['crow', 'scout', 'crow', 'mask'],
    bossHp: 1500,
    bossDmg: 20,
    rewardGems: 20,
    rewardGold: 250,
  ),
  LevelDef(
    n: 2,
    name: 'Moonlit Glade',
    sub: 'The wolves came back',
    bgKey: 'bg_battle_day',
    night: true,
    pool: ['scout', 'mask', 'axe', 'scout'],
    bossHp: 2300,
    bossDmg: 24,
    rewardGems: 35,
    rewardGold: 420,
  ),
  LevelDef(
    n: 3,
    name: 'The Thorn Ring',
    sub: 'The Big Bad Wolf waits',
    bgKey: 'bg_battle_boss',
    night: false,
    pool: ['axe', 'shaman', 'mask', 'axe'],
    bossHp: 3400,
    bossDmg: 28,
    rewardGems: 55,
    rewardGold: 700,
  ),
  LevelDef(
    n: 4,
    name: 'Ashen Hollow',
    sub: 'Smoke on the wind',
    bgKey: 'bg_battle_day',
    night: true,
    pool: ['axe', 'shaman', 'scout', 'axe'],
    bossHp: 4600,
    bossDmg: 32,
    rewardGems: 75,
    rewardGold: 950,
  ),
  LevelDef(
    n: 5,
    name: 'Bramble Deep',
    sub: 'Thorns on every path',
    bgKey: 'bg_battle_boss',
    night: false,
    pool: ['shaman', 'axe', 'mask', 'shaman'],
    bossHp: 6000,
    bossDmg: 36,
    rewardGems: 95,
    rewardGold: 1200,
  ),
  LevelDef(
    n: 6,
    name: 'Old Mill Ruins',
    sub: 'The wheel stopped long ago',
    bgKey: 'bg_battle_day',
    night: true,
    pool: ['axe', 'shaman', 'axe', 'mask'],
    bossHp: 7600,
    bossDmg: 40,
    rewardGems: 120,
    rewardGold: 1500,
  ),
  LevelDef(
    n: 7,
    name: 'Hollow Marsh',
    sub: 'Every step sinks deeper',
    bgKey: 'bg_battle_boss',
    night: false,
    pool: ['shaman', 'axe', 'shaman', 'scout'],
    bossHp: 9400,
    bossDmg: 44,
    rewardGems: 145,
    rewardGold: 1800,
  ),
  LevelDef(
    n: 8,
    name: 'Storm Ridge',
    sub: 'Lightning marks the way',
    bgKey: 'bg_battle_day',
    night: true,
    pool: ['axe', 'shaman', 'axe', 'shaman'],
    bossHp: 11400,
    bossDmg: 48,
    rewardGems: 175,
    rewardGold: 2150,
  ),
  LevelDef(
    n: 9,
    name: 'Cinder Grove',
    sub: 'The forest is burning',
    bgKey: 'bg_battle_boss',
    night: false,
    pool: ['shaman', 'axe', 'shaman', 'axe'],
    bossHp: 13600,
    bossDmg: 52,
    rewardGems: 205,
    rewardGold: 2500,
  ),
  LevelDef(
    n: 10,
    name: 'The Money Forest',
    sub: 'Where the Big Bad Wolf rules',
    bgKey: 'bg_battle_boss',
    night: true,
    pool: ['axe', 'shaman', 'axe', 'shaman'],
    bossHp: 16000,
    bossDmg: 56,
    rewardGems: 240,
    rewardGold: 2900,
  ),
];

/// Upgrade Cards (11 run cards + 4 companion wave cards).
class CardDef {
  final String id;
  final String title;
  final String desc;
  final List<int> vals;
  final String unit;
  final bool active;
  final bool isWaveCard;
  final IconData icon;
  final Color accent;

  const CardDef({
    required this.id,
    required this.title,
    required this.desc,
    required this.vals,
    required this.unit,
    this.active = false,
    this.isWaveCard = false,
    required this.icon,
    required this.accent,
  });

  int valueAt(int lv) => lv <= 0 ? 0 : vals[(lv - 1).clamp(0, vals.length - 1)];
}

const List<CardDef> kRunCards = [
  CardDef(
    id: 'atk',
    title: 'Attack Boost',
    desc: 'Every puff hits harder',
    vals: [10, 20, 30, 40, 50],
    unit: '%',
    icon: Icons.bolt_rounded,
    accent: Color(0xFFFF9824),
  ),
  CardDef(
    id: 'aspd',
    title: 'Attack Speed',
    desc: 'Blow faster',
    vals: [7, 14, 21, 28, 35],
    unit: '%',
    icon: Icons.speed_rounded,
    accent: Color(0xFF47C1FF),
  ),
  CardDef(
    id: 'hp',
    title: 'Max HP',
    desc: 'Thicker hide, fuller belly',
    vals: [12, 24, 36, 48, 60],
    unit: '%',
    icon: Icons.favorite_rounded,
    accent: Color(0xFFE84848),
  ),
  CardDef(
    id: 'armor',
    title: 'Armor',
    desc: 'Flat damage reduction',
    vals: [2, 4, 6, 8, 10],
    unit: '',
    icon: Icons.shield_rounded,
    accent: Color(0xFF5D9CFF),
  ),
  CardDef(
    id: 'steal',
    title: 'Lifesteal',
    desc: 'Heal on every hit',
    vals: [2, 4, 6, 8, 10],
    unit: '%',
    icon: Icons.healing_rounded,
    accent: Color(0xFF56C956),
  ),
  CardDef(
    id: 'crit',
    title: 'Crit Rate',
    desc: 'Double damage chance',
    vals: [6, 12, 18, 24, 30],
    unit: '%',
    icon: Icons.auto_awesome_rounded,
    accent: Color(0xFFFFCE3A),
  ),
  CardDef(
    id: 'spd',
    title: 'Move Speed',
    desc: 'Outrun the pack',
    vals: [6, 12, 18, 24, 30],
    unit: '%',
    icon: Icons.directions_run_rounded,
    accent: Color(0xFF39D2B4),
  ),
  CardDef(
    id: 'magnet',
    title: 'Pickup Range',
    desc: 'Coins fly to you',
    vals: [20, 40, 60, 80, 100],
    unit: '%',
    icon: Icons.track_changes_rounded,
    accent: Color(0xFFFFB03A),
  ),
  CardDef(
    id: 'twin',
    title: 'Twin Puff',
    desc: 'Hits may fire an extra puff',
    vals: [4, 8, 12, 16, 20],
    unit: '%',
    active: true,
    icon: Icons.air_rounded,
    accent: Color(0xFFFF7A2F),
  ),
  CardDef(
    id: 'bomb',
    title: 'Timed Bomb',
    desc: 'Hits may drop a bomb that blows up',
    vals: [1, 2, 3, 4, 5],
    unit: '%',
    active: true,
    icon: Icons.local_fire_department_rounded,
    accent: Color(0xFFFF5236),
  ),
  CardDef(
    id: 'quake',
    title: 'Quake Blast',
    desc: 'Hits may loose a 45° cone shockwave',
    vals: [2, 3, 4, 5, 6],
    unit: '%',
    active: true,
    icon: Icons.waves_rounded,
    accent: Color(0xFFFFA822),
  ),
];

const List<CardDef> kWaveCards = [
  CardDef(
    id: 'cdmg',
    title: 'Companion Damage',
    desc: 'Your ally hits harder',
    vals: [18, 36, 54, 72, 90],
    unit: '%',
    isWaveCard: true,
    icon: Icons.gavel_rounded,
    accent: Color(0xFFFF8F24),
  ),
  CardDef(
    id: 'ctime',
    title: 'Companion Follow Time',
    desc: 'Ally stays longer',
    vals: [6, 10, 14, 18, 22],
    unit: 's',
    isWaveCard: true,
    icon: Icons.hourglass_bottom_rounded,
    accent: Color(0xFF47C1FF),
  ),
  CardDef(
    id: 'crange',
    title: 'Companion Range',
    desc: 'Ally attacks from further',
    vals: [1, 2, 3, 4, 5],
    unit: ' tile',
    isWaveCard: true,
    icon: Icons.radar_rounded,
    accent: Color(0xFF56C956),
  ),
  CardDef(
    id: 'ccd',
    title: 'Companion Cooldown',
    desc: 'Summon again sooner',
    vals: [12, 20, 28, 36, 44],
    unit: '%',
    isWaveCard: true,
    icon: Icons.refresh_rounded,
    accent: Color(0xFFB57CFF),
  ),
];

CardDef? findCardDef(String id) {
  for (final c in kRunCards) {
    if (c.id == id) return c;
  }
  for (final c in kWaveCards) {
    if (c.id == id) return c;
  }
  return null;
}

int cardValue(String id, int? lv) {
  if (lv == null || lv <= 0) return 0;
  return findCardDef(id)?.valueAt(lv) ?? 0;
}

/// Powerups & Ultimates.
class PowerupDef {
  final String id;
  final String name;
  final Color color;
  final double dur;
  final bool isUlt;
  final String tip;
  final IconData icon;

  const PowerupDef({
    required this.id,
    required this.name,
    required this.color,
    required this.dur,
    this.isUlt = false,
    required this.tip,
    required this.icon,
  });
}

const Map<String, PowerupDef> kPowerups = {
  'tornado': PowerupDef(
    id: 'tornado',
    name: 'Tornado',
    color: Color(0xFF5FD0FF),
    dur: 5,
    tip: 'TORNADO · coins fly in, wolves take damage',
    icon: Icons.cyclone_rounded,
  ),
  'honey': PowerupDef(
    id: 'honey',
    name: 'Honey',
    color: Color(0xFFFFC63D),
    dur: 8,
    tip: 'HONEY · every wolf is slowed',
    icon: Icons.hive_rounded,
  ),
  'clover': PowerupDef(
    id: 'clover',
    name: 'Clover',
    color: Color(0xFF6FDC6F),
    dur: 8,
    tip: 'CLOVER · double attack speed',
    icon: Icons.eco_rounded,
  ),
  'chili': PowerupDef(
    id: 'chili',
    name: 'Chili',
    color: Color(0xFFFF6B4A),
    dur: 8,
    tip: 'CHILI · double damage',
    icon: Icons.whatshot_rounded,
  ),
  'bell': PowerupDef(
    id: 'bell',
    name: 'War Bell',
    color: Color(0xFFC79BFF),
    dur: 0,
    tip: 'WAR BELL · the whole pack takes a hit',
    icon: Icons.notifications_active_rounded,
  ),
  'void': PowerupDef(
    id: 'void',
    name: 'Void Vortex',
    color: Color(0xFFB18CFF),
    dur: 0,
    isUlt: true,
    tip: 'VOID VORTEX · sucks the pack in and shreds it',
    icon: Icons.blur_circular_rounded,
  ),
  'meteor': PowerupDef(
    id: 'meteor',
    name: 'Meteor Rain',
    color: Color(0xFFFF8A3A),
    dur: 0,
    isUlt: true,
    tip: 'METEOR RAIN · meteors smash the whole field',
    icon: Icons.flare_rounded,
  ),
  'nova': PowerupDef(
    id: 'nova',
    name: 'Frost Nova',
    color: Color(0xFF8FE4FF),
    dur: 0,
    isUlt: true,
    tip: 'FROST NOVA · freezes everything nearby',
    icon: Icons.ac_unit_rounded,
  ),
  'blades': PowerupDef(
    id: 'blades',
    name: 'Blade Storm',
    color: Color(0xFFDFF6FF),
    dur: 0,
    isUlt: true,
    tip: 'BLADE STORM · spinning blades shred everything',
    icon: Icons.catching_pokemon_rounded,
  ),
};

const List<String> kNonUltPowerups = [
  'tornado',
  'honey',
  'clover',
  'chili',
  'bell',
];
const List<String> kUltPowerups = ['void', 'meteor', 'nova', 'blades'];

/// Three Pig Allies.
class AllyDef {
  final String id;
  final String name;
  final String img;
  final double dmg;
  final double spd;
  final double range;
  final double fireCd;
  final String desc;

  const AllyDef({
    required this.id,
    required this.name,
    required this.img,
    required this.dmg,
    required this.spd,
    required this.range,
    required this.fireCd,
    required this.desc,
  });
}

const Map<String, AllyDef> kAllies = {
  'straw': AllyDef(
    id: 'straw',
    name: 'Straw Pig',
    img: 'ally_straw.png',
    dmg: 11,
    spd: 74,
    range: 215,
    fireCd: 0.85,
    desc: 'Knocks back enemies',
  ),
  'wood': AllyDef(
    id: 'wood',
    name: 'Wood Pig',
    img: 'ally_wood.png',
    dmg: 14,
    spd: 70,
    range: 195,
    fireCd: 0.85,
    desc: 'Blocks incoming hits',
  ),
  'brick': AllyDef(
    id: 'brick',
    name: 'Brick Pig',
    img: 'ally_brick.png',
    dmg: 24,
    spd: 62,
    range: 175,
    fireCd: 1.15,
    desc: 'Heavy blows, slow swings',
  ),
};

/// Gear slots (7 slots including Cloak for Ranged Armor).
class GearSlotDef {
  final String id;
  final String name;
  final String stat;
  final List<int> vals;
  final String unit;
  final String desc;
  final int gridCol; // 1..3
  final int gridRow; // 1..3
  final IconData icon;

  const GearSlotDef({
    required this.id,
    required this.name,
    required this.stat,
    required this.vals,
    required this.unit,
    required this.desc,
    required this.gridCol,
    required this.gridRow,
    required this.icon,
  });
}

const List<GearSlotDef> kGearSlots = [
  GearSlotDef(
    id: 'helm',
    name: 'Helmet',
    stat: 'hp',
    vals: [6, 11, 17],
    unit: '%',
    desc: 'Max HP',
    gridCol: 2,
    gridRow: 1,
    icon: Icons.sports_motorsports_rounded,
  ),
  GearSlotDef(
    id: 'glove',
    name: 'Gloves',
    stat: 'atk',
    vals: [6, 11, 17],
    unit: '%',
    desc: 'Attack',
    gridCol: 1,
    gridRow: 2,
    icon: Icons.back_hand_rounded,
  ),
  GearSlotDef(
    id: 'chest',
    name: 'Chestplate',
    stat: 'armor',
    vals: [1, 3, 5],
    unit: '',
    desc: 'Armor',
    gridCol: 2,
    gridRow: 2,
    icon: Icons.shield_rounded,
  ),
  GearSlotDef(
    id: 'ring',
    name: 'Ring',
    stat: 'steal',
    vals: [1, 3, 5],
    unit: '%',
    desc: 'Lifesteal',
    gridCol: 3,
    gridRow: 2,
    icon: Icons.radio_button_unchecked_rounded,
  ),
  GearSlotDef(
    id: 'cloak',
    name: 'Cloak',
    stat: 'rArmor',
    vals: [2, 4, 7],
    unit: '',
    desc: 'Ranged Armor',
    gridCol: 1,
    gridRow: 3,
    icon: Icons.checkroom_rounded,
  ),
  GearSlotDef(
    id: 'neck',
    name: 'Necklace',
    stat: 'crit',
    vals: [3, 6, 9],
    unit: '%',
    desc: 'Crit Rate',
    gridCol: 2,
    gridRow: 3,
    icon: Icons.diamond_rounded,
  ),
  GearSlotDef(
    id: 'boot',
    name: 'Boots',
    stat: 'spd',
    vals: [4, 7, 10],
    unit: '%',
    desc: 'Move Speed',
    gridCol: 3,
    gridRow: 3,
    icon: Icons.hiking_rounded,
  ),
];

const List<String> kGearRarities = ['Common', 'Rare', 'Epic'];

GearSlotDef gearSlotById(String id) =>
    kGearSlots.firstWhere((g) => g.id == id, orElse: () => kGearSlots.first);

/// Chest shop definitions.
class ChestDef {
  final String id;
  final String img;
  final String name;
  final int cost;
  final int minRunes;
  final int maxRunes;
  final int minGem;
  final int maxGem;

  const ChestDef({
    required this.id,
    required this.img,
    required this.name,
    required this.cost,
    required this.minRunes,
    required this.maxRunes,
    required this.minGem,
    required this.maxGem,
  });
}

const List<ChestDef> kChestDefs = [
  ChestDef(
    id: 'wood',
    img: 'chest_wood.png',
    name: 'Wooden Chest',
    cost: 60,
    minRunes: 1,
    maxRunes: 1,
    minGem: 0,
    maxGem: 4,
  ),
  ChestDef(
    id: 'silver',
    img: 'chest_silver.png',
    name: 'Silver Chest',
    cost: 180,
    minRunes: 2,
    maxRunes: 2,
    minGem: 4,
    maxGem: 10,
  ),
  ChestDef(
    id: 'gold',
    img: 'chest_gold.png',
    name: 'Golden Chest',
    cost: 420,
    minRunes: 3,
    maxRunes: 3,
    minGem: 12,
    maxGem: 26,
  ),
];

/// Daily Tasks (9 tasks, max 56 diamonds/day).
class TaskDef {
  final String id;
  final String title;
  final int max;
  final int gem;
  final IconData icon;

  const TaskDef({
    required this.id,
    required this.title,
    required this.max,
    required this.gem,
    required this.icon,
  });
}

const List<TaskDef> kTaskDefs = [
  TaskDef(
    id: 'kills',
    title: 'Defeat 300 wolves',
    max: 300,
    gem: 5,
    icon: Icons.pets_rounded,
  ),
  TaskDef(
    id: 'waves',
    title: 'Clear 15 waves',
    max: 15,
    gem: 6,
    icon: Icons.waves_rounded,
  ),
  TaskDef(
    id: 'boss',
    title: 'Defeat a Big Bad Wolf',
    max: 1,
    gem: 9,
    icon: Icons.whatshot_rounded,
  ),
  TaskDef(
    id: 'coins',
    title: 'Pick up 600 coins',
    max: 600,
    gem: 6,
    icon: Icons.monetization_on_rounded,
  ),
  TaskDef(
    id: 'ults',
    title: 'Cast 8 ultimates',
    max: 8,
    gem: 5,
    icon: Icons.auto_awesome_rounded,
  ),
  TaskDef(
    id: 'chest',
    title: 'Open 4 field chests',
    max: 4,
    gem: 6,
    icon: Icons.card_giftcard_rounded,
  ),
  TaskDef(
    id: 'runs',
    title: 'Finish 3 runs',
    max: 3,
    gem: 7,
    icon: Icons.flag_rounded,
  ),
  TaskDef(
    id: 'level',
    title: 'Reach hero level 8 in one run',
    max: 8,
    gem: 5,
    icon: Icons.star_rounded,
  ),
  TaskDef(
    id: 'rush',
    title: 'Defeat 150 wolves in one run',
    max: 150,
    gem: 7,
    icon: Icons.local_fire_department_rounded,
  ),
];

/// Achievements (10 multi-tier tracks).
class AchDef {
  final String id;
  final String name;
  final String stat;
  final String desc;
  final List<int> tiers;
  final List<int> gems;
  final IconData icon;

  const AchDef({
    required this.id,
    required this.name,
    required this.stat,
    required this.desc,
    required this.tiers,
    required this.gems,
    required this.icon,
  });
}

const List<AchDef> kAchDefs = [
  AchDef(
    id: 'coins',
    name: 'Coin Picker',
    stat: 'coins',
    desc: 'Pick up {n} coins in total',
    tiers: [2000, 5000, 10000, 18000, 30000, 48000, 75000, 110000, 160000, 240000],
    gems: [9, 12, 15, 18, 24, 33, 42, 54, 69, 90],
    icon: Icons.monetization_on_rounded,
  ),
  AchDef(
    id: 'kills',
    name: 'Wolf Hunter',
    stat: 'kills',
    desc: 'Defeat {n} wolves',
    tiers: [300, 800, 1600, 3000, 5000, 8000, 12000, 18000, 26000, 40000],
    gems: [9, 12, 15, 18, 24, 30, 39, 48, 60, 84],
    icon: Icons.pets_rounded,
  ),
  AchDef(
    id: 'bosses',
    name: 'Big Bad Slayer',
    stat: 'bosses',
    desc: 'Defeat {n} Big Bad Wolves',
    tiers: [1, 3, 6, 10, 16, 24, 36, 50, 70, 100],
    gems: [12, 15, 18, 24, 30, 39, 48, 60, 78, 102],
    icon: Icons.workspace_premium_rounded,
  ),
  AchDef(
    id: 'bestLevel',
    name: 'Late Bloomer',
    stat: 'bestLevel',
    desc: 'Reach hero level {n} in one run',
    tiers: [3, 5, 7, 9, 11, 13, 15, 18, 21, 25],
    gems: [9, 12, 15, 18, 21, 24, 30, 36, 45, 60],
    icon: Icons.star_rounded,
  ),
  AchDef(
    id: 'bestKills',
    name: 'Bloodbath',
    stat: 'bestKills',
    desc: 'Defeat {n} wolves in one run',
    tiers: [80, 150, 250, 380, 520, 700, 900, 1100, 1400, 1800],
    gems: [9, 12, 15, 18, 24, 30, 36, 45, 57, 78],
    icon: Icons.local_fire_department_rounded,
  ),
  AchDef(
    id: 'runs',
    name: 'Regular',
    stat: 'runs',
    desc: 'Play {n} runs',
    tiers: [1, 3, 8, 15, 25, 40, 60, 90, 130, 180],
    gems: [6, 9, 12, 15, 18, 24, 30, 39, 48, 66],
    icon: Icons.explore_rounded,
  ),
  AchDef(
    id: 'cleared',
    name: 'Forest Walker',
    stat: 'cleared',
    desc: 'Clear {n} different levels',
    tiers: [1, 3, 5, 7, 10],
    gems: [24, 42, 72, 96, 130],
    icon: Icons.forest_rounded,
  ),
  AchDef(
    id: 'ults',
    name: 'Storm Caller',
    stat: 'ults',
    desc: 'Cast {n} ultimates',
    tiers: [5, 15, 40, 80, 150, 250, 400, 600, 900, 1300],
    gems: [9, 12, 15, 18, 24, 30, 36, 48, 60, 78],
    icon: Icons.cyclone_rounded,
  ),
  AchDef(
    id: 'gearCount',
    name: 'Fully Geared',
    stat: 'gearCount',
    desc: 'Equip {n} gear slots',
    tiers: [1, 2, 3, 4, 5, 6],
    gems: [12, 15, 18, 24, 33, 48],
    icon: Icons.shield_rounded,
  ),
  AchDef(
    id: 'epicGear',
    name: 'Epic Collector',
    stat: 'epicGear',
    desc: 'Own {n} epic gear pieces',
    tiers: [1, 2, 3, 4, 5, 6],
    gems: [21, 33, 48, 66, 90, 132],
    icon: Icons.auto_awesome_rounded,
  ),
];

/// Sprite strip metadata.
class StripConfig {
  final String file;
  final int cell;
  final int frames;
  final double fps;
  final double contentHeight;

  const StripConfig({
    required this.file,
    required this.cell,
    required this.frames,
    required this.fps,
    required this.contentHeight,
  });
}

const Map<String, StripConfig> kStrips = {
  'hero': StripConfig(
    file: 'strip_hero_walk.webp',
    cell: 220,
    frames: 6,
    fps: 12,
    contentHeight: 190,
  ),
  'heroAtk': StripConfig(
    file: 'strip_hero_atk.webp',
    cell: 200,
    frames: 4,
    fps: 14,
    contentHeight: 170,
  ),
  'scout': StripConfig(
    file: 'strip_scout.webp',
    cell: 200,
    frames: 4,
    fps: 9,
    contentHeight: 150,
  ),
  'axe': StripConfig(
    file: 'strip_axe.webp',
    cell: 220,
    frames: 4,
    fps: 7,
    contentHeight: 170,
  ),
  'shaman': StripConfig(
    file: 'strip_shaman.webp',
    cell: 200,
    frames: 4,
    fps: 6,
    contentHeight: 160,
  ),
  'crow': StripConfig(
    file: 'strip_crow.webp',
    cell: 180,
    frames: 4,
    fps: 11,
    contentHeight: 140,
  ),
  'mask': StripConfig(
    file: 'strip_mask.webp',
    cell: 180,
    frames: 4,
    fps: 8,
    contentHeight: 140,
  ),
  'straw': StripConfig(
    file: 'strip_straw.webp',
    cell: 200,
    frames: 4,
    fps: 9,
    contentHeight: 160,
  ),
  'wood': StripConfig(
    file: 'strip_wood.webp',
    cell: 200,
    frames: 4,
    fps: 7,
    contentHeight: 160,
  ),
  'brick': StripConfig(
    file: 'strip_brick.webp',
    cell: 210,
    frames: 4,
    fps: 6,
    contentHeight: 170,
  ),
  'boss': StripConfig(
    file: 'strip_boss.webp',
    cell: 300,
    frames: 4,
    fps: 5,
    contentHeight: 250,
  ),
};

/// Sprite default facing direction ('left' or 'right') matching the artwork in assets/images/strip_*.webp.
const Map<String, String> kSpriteFace = {
  'hero': 'left',
  'brick': 'left',
  'straw': 'right',
  'wood': 'right',
  'crow': 'right',
  'swift': 'right',
  'mask': 'right',
  'shaman': 'right',
  'caster': 'right',
  'boss': 'right',
  'scout': 'right',
  'axe': 'right',
};

bool shouldFlipSprite(String key, double dirX, {bool current = false}) {
  if (dirX.abs() <= 0.12) return current;
  final f = kSpriteFace[key] ?? 'left';
  return f == 'left' ? dirX > 0 : dirX < 0;
}

/// Boss skills.
class BossSkillDef {
  final String id;
  final String title;
  final double windup;
  final double cd;
  final double radius;

  const BossSkillDef({
    required this.id,
    required this.title,
    required this.windup,
    required this.cd,
    required this.radius,
  });
}

const List<BossSkillDef> kBossSkills = [
  BossSkillDef(
    id: 'slam',
    title: 'GROUND SLAM!',
    windup: 1.15,
    cd: 5.5,
    radius: 168,
  ),
  BossSkillDef(
    id: 'charge',
    title: 'SAVAGE CHARGE!',
    windup: 0.95,
    cd: 6.5,
    radius: 0,
  ),
  BossSkillDef(
    id: 'nova',
    title: 'FROST HOWL!',
    windup: 1.50,
    cd: 7.5,
    radius: 236,
  ),
];

/// Hub interactive spots & collision geometry (in 430x932 design coordinates).
class HubSpotDef {
  final String id;
  final double xPct; // 0..100
  final double yPct; // 0..100
  final String label;
  final IconData icon;
  final String? badgeKey;

  const HubSpotDef({
    required this.id,
    required this.xPct,
    required this.yPct,
    required this.label,
    required this.icon,
    this.badgeKey,
  });

  Offset get designPos => Offset(xPct / 100.0 * GameConst.designW,
      yPct / 100.0 * GameConst.designH);
}

const List<HubSpotDef> kHubSpots = [
  HubSpotDef(
    id: 'adv',
    xPct: 50,
    yPct: 17,
    label: 'Adventure',
    icon: Icons.sports_martial_arts_rounded,
  ),
  HubSpotDef(
    id: 'shop',
    xPct: 23,
    yPct: 27,
    label: 'Gem Vault',
    icon: Icons.diamond_rounded,
    badgeKey: 'gift',
  ),
  HubSpotDef(
    id: 'prof',
    xPct: 74,
    yPct: 30,
    label: 'Profile',
    icon: Icons.person_rounded,
  ),
  HubSpotDef(
    id: 'tasks',
    xPct: 16,
    yPct: 50,
    label: 'Tasks',
    icon: Icons.assignment_rounded,
    badgeKey: 'tasks',
  ),
  HubSpotDef(
    id: 'trials',
    xPct: 80,
    yPct: 45,
    label: 'Trials',
    icon: Icons.gps_fixed_rounded,
  ),
  HubSpotDef(
    id: 'forge',
    xPct: 71,
    yPct: 63,
    label: 'Workshop',
    icon: Icons.build_rounded,
  ),
  HubSpotDef(
    id: 'chests',
    xPct: 47,
    yPct: 79,
    label: 'Chests',
    icon: Icons.card_giftcard_rounded,
    badgeKey: 'chests',
  ),
  HubSpotDef(
    id: 'gear',
    xPct: 34,
    yPct: 70,
    label: 'Gear',
    icon: Icons.shield_rounded,
  ),
  HubSpotDef(
    id: 'ach',
    xPct: 13,
    yPct: 86,
    label: 'Awards',
    icon: Icons.emoji_events_rounded,
    badgeKey: 'ach',
  ),
];

/// Solid ground-base collision rectangles for buildings and props in bg_hub.jpg
/// (430x932 design space). Upper roofs are intentionally excluded so the hero can
/// walk behind buildings and appear softly occluded (faded) behind them.
const List<Rect> kHubBlocks = [
  Rect.fromLTRB(152, 118, 284, 178), // Windmill tower & fence
  Rect.fromLTRB(0, 0, 128, 178), // Top-left forest canopy
  Rect.fromLTRB(295, 0, 430, 185), // Top-right forest canopy
  Rect.fromLTRB(26, 234, 148, 286), // Straw house base & porch
  Rect.fromLTRB(188, 240, 204, 255), // Top-center streetlamp post
  Rect.fromLTRB(258, 248, 384, 304), // Brick house base & porch
  Rect.fromLTRB(44, 336, 56, 352), // Mid-left streetlamp post
  Rect.fromLTRB(24, 442, 146, 504), // Wood cabin walls, logs & stairs
  Rect.fromLTRB(144, 456, 174, 490), // Wood cabin side barrel
  Rect.fromLTRB(314, 404, 364, 430), // Target dummy stone base
  Rect.fromLTRB(232, 562, 396, 626), // Workshop forge, anvil & crate base
  Rect.fromLTRB(106, 594, 190, 642), // Gear shed wooden base
  Rect.fromLTRB(82, 714, 98, 728), // Lower-left streetlamp post
  Rect.fromLTRB(308, 722, 326, 742), // Lower-right streetlamp post
  Rect.fromLTRB(148, 720, 266, 772), // Treasure chest stump & roots
  Rect.fromLTRB(26, 744, 82, 780), // Awards stand stone pedestal
];

/// Building & tall-prop visual silhouettes for 2.5D depth occlusion in the Hub.
/// When the hero's feet `hy < sortY` and the hero sprite overlaps `bounds`,
/// the building is composited in front of the hero with a soft translucent ghost.
class HubOccluderDef {
  final String id;
  final double sortY;
  final Rect bounds;
  final List<Offset> polygon;

  const HubOccluderDef({
    required this.id,
    required this.sortY,
    required this.bounds,
    required this.polygon,
  });
}

const List<HubOccluderDef> kHubOccluders = [
  HubOccluderDef(
    id: 'straw',
    sortY: 280,
    bounds: Rect.fromLTRB(20, 144, 158, 295),
    polygon: [
      Offset(90, 144),
      Offset(115, 152),
      Offset(154, 198),
      Offset(158, 236),
      Offset(150, 288),
      Offset(100, 295),
      Offset(46, 288),
      Offset(20, 264),
      Offset(24, 218),
      Offset(55, 168),
    ],
  ),
  HubOccluderDef(
    id: 'lamp1',
    sortY: 254,
    bounds: Rect.fromLTRB(185, 184, 217, 256),
    polygon: [
      Offset(185, 184),
      Offset(217, 184),
      Offset(217, 226),
      Offset(204, 228),
      Offset(204, 256),
      Offset(188, 256),
      Offset(188, 224),
    ],
  ),
  HubOccluderDef(
    id: 'brick',
    sortY: 298,
    bounds: Rect.fromLTRB(248, 162, 402, 308),
    polygon: [
      Offset(302, 168),
      Offset(342, 168),
      Offset(348, 162),
      Offset(378, 162),
      Offset(378, 186),
      Offset(402, 226),
      Offset(388, 288),
      Offset(356, 308),
      Offset(284, 308),
      Offset(252, 298),
      Offset(254, 236),
      Offset(248, 224),
    ],
  ),
  HubOccluderDef(
    id: 'lamp2',
    sortY: 350,
    bounds: Rect.fromLTRB(32, 282, 72, 352),
    polygon: [
      Offset(32, 282),
      Offset(72, 284),
      Offset(72, 324),
      Offset(56, 324),
      Offset(56, 352),
      Offset(42, 352),
      Offset(42, 312),
      Offset(32, 300),
    ],
  ),
  HubOccluderDef(
    id: 'cabin',
    sortY: 496,
    bounds: Rect.fromLTRB(6, 356, 176, 515),
    polygon: [
      Offset(54, 356),
      Offset(118, 366),
      Offset(164, 432),
      Offset(176, 456),
      Offset(176, 492),
      Offset(146, 506),
      Offset(104, 515),
      Offset(68, 512),
      Offset(22, 486),
      Offset(22, 434),
      Offset(6, 422),
    ],
  ),
  HubOccluderDef(
    id: 'dummy',
    sortY: 424,
    bounds: Rect.fromLTRB(308, 332, 376, 434),
    polygon: [
      Offset(334, 332),
      Offset(360, 334),
      Offset(362, 364),
      Offset(376, 368),
      Offset(374, 380),
      Offset(358, 382),
      Offset(354, 412),
      Offset(366, 422),
      Offset(356, 434),
      Offset(320, 434),
      Offset(310, 420),
      Offset(324, 410),
      Offset(320, 380),
      Offset(308, 376),
      Offset(310, 364),
      Offset(328, 362),
    ],
  ),
  HubOccluderDef(
    id: 'forge',
    sortY: 618,
    bounds: Rect.fromLTRB(214, 470, 408, 638),
    polygon: [
      Offset(338, 470),
      Offset(408, 512),
      Offset(396, 542),
      Offset(396, 586),
      Offset(404, 594),
      Offset(404, 624),
      Offset(368, 638),
      Offset(320, 636),
      Offset(258, 622),
      Offset(226, 604),
      Offset(226, 530),
      Offset(214, 516),
    ],
  ),
  HubOccluderDef(
    id: 'gear',
    sortY: 636,
    bounds: Rect.fromLTRB(92, 528, 204, 650),
    polygon: [
      Offset(164, 528),
      Offset(204, 564),
      Offset(195, 582),
      Offset(194, 638),
      Offset(158, 650),
      Offset(104, 638),
      Offset(104, 580),
      Offset(92, 564),
    ],
  ),
  HubOccluderDef(
    id: 'lamp3',
    sortY: 726,
    bounds: Rect.fromLTRB(76, 634, 122, 730),
    polygon: [
      Offset(76, 634),
      Offset(118, 644),
      Offset(122, 692),
      Offset(98, 694),
      Offset(98, 730),
      Offset(82, 730),
      Offset(82, 664),
    ],
  ),
  HubOccluderDef(
    id: 'lamp4',
    sortY: 738,
    bounds: Rect.fromLTRB(282, 650, 330, 744),
    polygon: [
      Offset(284, 650),
      Offset(330, 652),
      Offset(328, 744),
      Offset(308, 744),
      Offset(308, 698),
      Offset(282, 698),
    ],
  ),
  HubOccluderDef(
    id: 'chest',
    sortY: 764,
    bounds: Rect.fromLTRB(142, 670, 274, 782),
    polygon: [
      Offset(178, 678),
      Offset(200, 670),
      Offset(226, 670),
      Offset(242, 678),
      Offset(244, 710),
      Offset(264, 734),
      Offset(274, 772),
      Offset(234, 782),
      Offset(178, 780),
      Offset(142, 764),
      Offset(142, 738),
      Offset(166, 712),
    ],
  ),
  HubOccluderDef(
    id: 'awards',
    sortY: 774,
    bounds: Rect.fromLTRB(16, 658, 90, 784),
    polygon: [
      Offset(30, 658),
      Offset(84, 672),
      Offset(90, 750),
      Offset(84, 784),
      Offset(24, 782),
      Offset(22, 746),
      Offset(16, 718),
      Offset(26, 680),
    ],
  ),
];

List<HubOccluderDef> findHubOccluders(
  double hx,
  double hy, {
  double halfW = 30.0,
  double height = 72.0,
}) {
  final heroRect = Rect.fromLTRB(hx - halfW, hy - height, hx + halfW, hy + 4.0);
  return [
    for (final o in kHubOccluders)
      if (hy < o.sortY && heroRect.overlaps(o.bounds)) o,
  ];
}

bool isHubBlocked(double x, double y) {
  if (x < GameConst.hubMinX ||
      x > GameConst.hubMaxX ||
      y < GameConst.hubMinY ||
      y > GameConst.hubMaxY) {
    return true;
  }
  // Bottom pond & stone rim
  final dx = (x - 215.0) / 165.0;
  final dy = (y - 882.0) / 60.0;
  if (dx * dx + dy * dy < 1.0) return true;
  const r = 9.0;
  for (final b in kHubBlocks) {
    if (x > b.left - r && x < b.right + r && y > b.top - r && y < b.bottom + r) {
      return true;
    }
  }
  return false;
}

Offset findFreeHubSpot(double x0, double y0) {
  if (!isHubBlocked(x0, y0)) return Offset(x0, y0);
  for (double r = 14; r <= 320; r += 14) {
    for (int a = 0; a < 32; a++) {
      final t = a / 32.0 * math.pi * 2;
      final x = (x0 + math.cos(t) * r).clamp(GameConst.hubMinX + 2, GameConst.hubMaxX - 2);
      final y = (y0 + math.sin(t) * r).clamp(GameConst.hubMinY + 2, GameConst.hubMaxY - 2);
      if (!isHubBlocked(x, y)) return Offset(x, y);
    }
  }
  return const Offset(205, 520);
}

const List<String> kAvatarAssets = [
  'hero_portrait.png',
  'ally_straw.png',
  'ally_wood.png',
  'ally_brick.png',
];

String formatCompact(num n) {
  if (n >= 1000000) {
    return '${(n / 1000000).toStringAsFixed(1).replaceAll('.0', '')}M';
  }
  if (n >= 1000) {
    return '${(n / 1000).toStringAsFixed(1).replaceAll('.0', '')}k';
  }
  return n.round().toString();
}
