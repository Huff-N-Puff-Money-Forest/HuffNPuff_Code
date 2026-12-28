import 'dart:ui';
import '../../data/game_constants.dart';

/// Live battle entity models for the 60fps Canvas combat simulation.

class BattleFoe {
  final String kind;
  final String stripKey;
  double x;
  double y;
  double vx = 0;
  double vy = 0;
  double kbVx = 0;
  double kbVy = 0;
  double hp;
  final double hpMax;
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

  bool dormant;
  bool wasDormant = false;
  double wakeT;
  double fireT;
  double touchCd = 0;
  double slowT = 0;
  double slowFactor = 0.55;
  double burnT = 0;
  double burnDps = 0;
  double poisonT = 0;
  double poisonDps = 0;
  double hitFlashT = 0;
  double hitSquashT = 0;
  double atkPunchT = 0;
  double atkDirX = 0;
  double atkDirY = 0;
  double wakeRingT = 0;
  double popT = 0;
  double animT = 0;
  double walkPhase;
  final double gaitMul;
  double moveBlend = 0;
  int frame = 0;
  bool flip = false;
  double flipScale = 1.0;
  double leanDeg = 0;
  bool dead = false;
  double dieT = 0; // 0..0.38 death arc & tumble fade
  double dieVx = 0;
  double dieVy = 0;

  BattleFoe({
    required this.kind,
    required this.stripKey,
    required this.x,
    required this.y,
    required this.hp,
    required this.hpMax,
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
    this.dormant = false,
    this.wakeT = 30,
    this.fireT = 1.2,
    this.walkPhase = 0,
    this.gaitMul = 1.0,
    this.popT = 0,
  });
}

class BossSkillState {
  final BossSkillDef cfg;
  String phase; // 'wind' or 'fire'
  double t;
  final double ang;
  bool hit = false;

  BossSkillState({
    required this.cfg,
    required this.phase,
    required this.t,
    required this.ang,
  });
}

class BattleBoss {
  double x;
  double y;
  double vx = 0;
  double vy = 0;
  double hp;
  final double hpMax;
  final double spd;
  final double dmg;
  final double r = 66;
  final double size = 150;

  double touchCd = 0;
  double slowT = 0;
  double slowFactor = 0.72;
  double burnT = 0;
  double burnDps = 0;
  double poisonT = 0;
  double poisonDps = 0;
  double hitFlashT = 0;
  double hitSquashT = 0;
  double castFlashT = 0;
  double popT = 0.42;
  double animT = 0;
  double walkPhase = 0;
  double moveBlend = 0;
  int frame = 0;
  bool flip = false;
  double flipScale = 1.0;
  double leanDeg = 0;
  double stepDustCd = 0;
  double ghostCd = 0;

  BossSkillState? skill;
  double skillCd = 4.5;
  int skillIdx = 0;

  BattleBoss({
    required this.x,
    required this.y,
    required this.hp,
    required this.hpMax,
    required this.spd,
    required this.dmg,
  });
}

class AfterimageGhost {
  final String stripKey;
  final int frame;
  final double x;
  final double y;
  final double liftZ;
  final double displaySize;
  final double flipScale;
  final double leanDeg;
  final double scaleX;
  final double scaleY;
  final Color tint;
  final double dur;
  double t = 0;

  AfterimageGhost({
    required this.stripKey,
    required this.frame,
    required this.x,
    required this.y,
    this.liftZ = 0,
    required this.displaySize,
    required this.flipScale,
    required this.leanDeg,
    this.scaleX = 1.0,
    this.scaleY = 1.0,
    required this.tint,
    this.dur = 0.24,
  });
}

class BattleShot {
  double x;
  double y;
  final double vx;
  final double vy;
  double life;
  final double dmg;
  final bool crit;
  final bool fromAlly;
  int pierce;
  final Set<Object> hitSet = {};
  final double emberDps;
  final double frostPct;
  final double poisonDps;

  BattleShot({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.life,
    required this.dmg,
    required this.crit,
    this.fromAlly = false,
    this.pierce = 0,
    this.emberDps = 0,
    this.frostPct = 0,
    this.poisonDps = 0,
  });
}

class EnemyShot {
  double x;
  double y;
  final double vx;
  final double vy;
  double life;
  final double dmg;

  EnemyShot({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.life,
    required this.dmg,
  });
}

class BattleAlly {
  final String type;
  double x;
  double y;
  double vx = 0;
  double vy = 0;
  double life;
  final double maxLife;
  double fireCd = 0;
  final double dmg;
  final double spd;
  final double range;
  double orbit;
  double animT = 0;
  double walkPhase = 0;
  double moveBlend = 0;
  double popT = 0.34;
  int frame = 0;
  bool flip = false;
  double flipScale = 1.0;
  double leanDeg = 0;
  double atkPunchT = 0;
  double atkDirX = 0;
  double atkDirY = 0;

  BattleAlly({
    required this.type,
    required this.x,
    required this.y,
    required this.life,
    required this.dmg,
    required this.spd,
    required this.range,
    required this.orbit,
  }) : maxLife = life;
}

class CoinDrop {
  double x;
  double y;
  double vx;
  double vy;
  double t = 0;

  CoinDrop({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
  });
}

class GemDrop {
  double x;
  double y;
  double vx;
  double vy;
  double t = 0;
  final int value;

  GemDrop({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.value,
  });
}

class MapChest {
  final double x;
  final double y;
  final bool isGemChest;
  double t = 0;
  bool opening = false;
  double openT = 0;

  MapChest({
    required this.x,
    required this.y,
    this.isGemChest = false,
  });
}

class PowerupDrop {
  final String id;
  final double x;
  final double y;
  double t = 0;

  PowerupDrop({required this.id, required this.x, required this.y});
}

class TimedBomb {
  final double x;
  final double y;
  final double fuse;
  final double dmg;
  final double radius;
  double t = 0;

  TimedBomb({
    required this.x,
    required this.y,
    required this.fuse,
    required this.dmg,
    required this.radius,
  });
}

class ActiveUlt {
  final String kind; // 'void', 'blades', 'meteor_spawner'
  double x;
  double y;
  double t = 0;
  final double dur;
  double tick = 0;
  int spawned = 0;

  ActiveUlt({
    required this.kind,
    required this.x,
    required this.y,
    required this.dur,
  });
}

class FallingMeteor {
  final double targetX;
  final double targetY;
  double t = 0;
  final double dur = 0.42;

  FallingMeteor({required this.targetX, required this.targetY});
}

class ShockwaveFx {
  final double x;
  final double y;
  final double maxRadius;
  final Color color;
  final double dur;
  final bool filled;
  double t = 0;

  ShockwaveFx({
    required this.x,
    required this.y,
    required this.maxRadius,
    required this.color,
    this.dur = 0.55,
    this.filled = false,
  });
}

class FanWaveFx {
  final double x;
  final double y;
  final double ang;
  final double arc;
  final double range;
  final double dur = 0.56;
  double t = 0;

  FanWaveFx({
    required this.x,
    required this.y,
    required this.ang,
    required this.arc,
    required this.range,
  });
}

class SparkParticle {
  double x;
  double y;
  double vx;
  double vy;
  final Color color;
  final double size;
  final double dur;
  double t = 0;

  SparkParticle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.color,
    required this.size,
    required this.dur,
  });
}

class FloatingText {
  final double x;
  final double y;
  final String text;
  final Color color;
  final bool large;
  final double dur;
  double t = 0;

  FloatingText({
    required this.x,
    required this.y,
    required this.text,
    required this.color,
    this.large = false,
    this.dur = 0.65,
  });
}

class RespawnTask {
  final double x;
  final double y;
  double delay;

  RespawnTask({required this.x, required this.y, required this.delay});
}

class RunGearDropRecord {
  final String slotId;
  final int rarity;
  final int duplicateGems;

  const RunGearDropRecord({
    required this.slotId,
    required this.rarity,
    required this.duplicateGems,
  });
}

enum BattleModalState {
  none,
  pause,
  waveBanner,
  waveChoice,
  upgradeCards,
  allyRecruit,
  result,
}
