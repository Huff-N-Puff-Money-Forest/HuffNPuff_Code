import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../../data/game_constants.dart';
import '../../data/save_state.dart';
import '../../services/audio_service.dart';
import 'battle_models.dart';

/// Pure 60fps Survivor-like combat simulation engine.
/// Decoupled from Flutter Widgets so Canvas paints at full 60fps while
/// HUD / Card overlays subscribe to throttled UI state updates.
class BattleEngine extends ChangeNotifier {
  final GameStore store;
  final math.Random _rng = math.Random();

  // Level & run state
  int level = 1;
  int wave = 1;
  bool paused = false;
  bool over = false;
  bool won = false;
  String phase = 'fight'; // 'fight', 'wave_float_wait', 'done', 'boss_dying'
  double phaseTimer = 0;

  // Modal & overlays
  BattleModalState modal = BattleModalState.none;
  List<CardDef> offeredCards = [];
  bool cardsThenResumeWave = false;
  bool cardsWithCompanion = false;
  bool rerollUsedThisRun = false;

  // Floating banners (non-pausing)
  String? waveFloatTitle;
  String? waveFloatSub;
  double waveFloatT = 0;

  String? skillBannerTitle;
  String? skillBannerSub;
  Color skillBannerColor = const Color(0xFFFFD873);
  double skillBannerT = 0;

  String? lootBannerTitle;
  String? lootBannerSub;
  int lootBannerRarity = 1;
  double lootBannerT = 0;

  // Screen juice
  double clock = 0;
  double elapsedRunSec = 0;
  double shakeT = 0;
  double shakeAmp = 0;
  double meleeFlashT = 0;
  double rangedVignetteT = 0;

  // Hero
  double px = GameConst.worldW / 2;
  double py = GameConst.worldH / 2;
  double heroVx = 0;
  double heroVy = 0;
  double mvx = 0;
  double mvy = 0;
  double hp = 100;
  double hpMax = 100;
  double displayHp = 100; // smooth trailing white bar
  double armor = 0;
  double rArmor = 0;
  double atk = 14;
  double attackInterval = 0.86;
  double atkCd = 0;
  double gearSpdPct = 0;
  double gearCritPct = 0;
  double gearStealPct = 0;
  double iframe = 2.5;
  double dashCd = 0;
  double dashT = 0;
  double heroDashGhostCd = 0;
  double heroAnimT = 0;
  double heroWalkPhase = 0;
  double heroMoveBlend = 0;
  int heroFrame = 0;
  double heroAtkUntil = 0;
  static const double heroAtkDur = 0.30;
  double heroAtkDirX = -1;
  double heroAtkDirY = 0;
  double heroHitFlashT = 0;
  double heroHitSquashT = 0;
  double heroAtkPunchT = 0;
  bool heroFlip = false;
  double heroFlipScale = 1.0;
  double heroLeanDeg = 0;
  double dustT = 0;
  double dustSide = 1;

  // Camera (430x932 viewport inside 1290x2796 world)
  double camX = 0;
  double camY = 0;

  // Economy & progression inside run
  int gold = 0;
  int kills = 0;
  int xp = 0;
  int lvl = 1;
  int xpNeed = GameConst.xpNeedFor(1);
  final Map<String, int> cards = {};
  final Map<String, int> waveCards = {};

  // Allies
  String? ally1Type;
  final List<double> allyCd = [0, 0];
  final List<BattleAlly> allies = [];

  // Buff timers
  final Map<String, double> buffs = {
    'tornado': 0,
    'honey': 0,
    'clover': 0,
    'chili': 0,
  };
  double tornadoTick = 0;

  // Entities
  final List<BattleFoe> foes = [];
  final List<BattleFoe> dyingFoes = [];
  BattleBoss? boss;
  final List<BattleShot> shots = [];
  final List<EnemyShot> enemyShots = [];
  final List<CoinDrop> coins = [];
  final List<GemDrop> gemDrops = [];
  final List<MapChest> chests = [];
  final List<PowerupDrop> powerups = [];
  final List<TimedBomb> bombs = [];
  final List<ActiveUlt> activeUlts = [];
  final List<FallingMeteor> meteors = [];
  final List<ShockwaveFx> shockwaves = [];
  final List<FanWaveFx> fanWaves = [];
  final List<SparkParticle> sparks = [];
  final List<AfterimageGhost> afterimages = [];
  final List<FloatingText> floats = [];
  final List<RespawnTask> respawns = [];
  final List<Offset> chestHistory = [];
  final List<RunGearDropRecord> gearDrops = [];

  // Spawning & wave quota
  int quota = 10;
  int waveKills = 0;
  int spawnLeft = 6;
  double spawnT = 0;
  double topUpT = 0;
  double chestSpawnT = 16;

  // Revive & Result stats
  bool reviveUsed = false;
  int lastResultGems = 0;
  int lastResultChests = 0;
  int lastResultStars = 1;

  // Tutorial (first run only)
  int tutStep = -1; // -1 inactive, 0..2 active
  double tutAutoT = 0;
  bool tutPendingNext = false;
  double tutPendingT = 0;

  // Ambient world particles (fireflies / embers)
  late final List<({double x, double y, double phase, double spd})>
      ambientMotes;

  void Function(String msg)? onToast;

  BattleEngine({required this.store, this.onToast}) {
    final r = math.Random(2026);
    ambientMotes = List.generate(
      36,
      (_) => (
        x: r.nextDouble() * GameConst.worldW,
        y: r.nextDouble() * GameConst.worldH,
        phase: r.nextDouble() * math.pi * 2,
        spd: 0.5 + r.nextDouble() * 0.9,
      ),
    );
  }

  LevelDef get levelDef => kLevels[(level - 1).clamp(0, kLevels.length - 1)];

  bool get isTutorialActive => !store.tutorialDone && tutStep >= 0;

  void startRun(int levelNumber) {
    level = levelNumber.clamp(1, kLevels.length);
    wave = 1;
    paused = false;
    over = false;
    won = false;
    phase = 'fight';
    phaseTimer = 0;
    modal = BattleModalState.none;
    offeredCards = [];
    rerollUsedThisRun = false;
    reviveUsed = false;

    final st = trialStatsFor(store.trial);
    final gb = store.gearBonus;
    hpMax = (st.hp * (1 + gb.hp / 100.0)).round().toDouble();
    hp = hpMax;
    displayHp = hpMax;
    armor = st.armor + gb.armor;
    rArmor = st.rArmor + gb.rArmor;
    atk = (st.atk * (1 + gb.atk / 100.0)).round().toDouble();
    attackInterval = st.attackInterval;
    gearSpdPct = gb.spd.toDouble();
    gearCritPct = gb.crit.toDouble();
    gearStealPct = gb.steal.toDouble();

    px = GameConst.worldW / 2;
    py = GameConst.worldH / 2;
    heroVx = 0;
    heroVy = 0;
    mvx = 0;
    mvy = 0;
    atkCd = 0;
    iframe = 2.5;
    dashCd = 0;
    dashT = 0;
    heroDashGhostCd = 0;
    heroAnimT = 0;
    heroWalkPhase = 0;
    heroMoveBlend = 0;
    heroFrame = 0;
    heroAtkUntil = 0;
    heroAtkDirX = -1;
    heroAtkDirY = 0;
    heroHitFlashT = 0;
    heroHitSquashT = 0;
    heroAtkPunchT = 0;
    heroFlip = false;
    heroFlipScale = 1.0;
    heroLeanDeg = 0;

    gold = 0;
    kills = 0;
    xp = 0;
    lvl = 1;
    xpNeed = GameConst.xpNeedFor(1);
    cards.clear();
    waveCards.clear();

    ally1Type = null;
    allyCd[0] = 0;
    allyCd[1] = 0;
    allies.clear();

    buffs.updateAll((_, _) => 0);
    tornadoTick = 0;

    foes.clear();
    dyingFoes.clear();
    boss = null;
    shots.clear();
    enemyShots.clear();
    coins.clear();
    gemDrops.clear();
    chests.clear();
    powerups.clear();
    bombs.clear();
    activeUlts.clear();
    meteors.clear();
    shockwaves.clear();
    fanWaves.clear();
    sparks.clear();
    afterimages.clear();
    floats.clear();
    respawns.clear();
    chestHistory.clear();
    gearDrops.clear();

    waveFloatTitle = null;
    skillBannerTitle = null;
    lootBannerTitle = null;
    elapsedRunSec = 0;
    shakeT = 0;
    meleeFlashT = 0;
    rangedVignetteT = 0;
    chestSpawnT = _rnd(14, 20);
    topUpT = 0;

    _updateCamera();
    _startWave();

    if (!store.tutorialDone) {
      tutStep = 0;
      tutAutoT = 0;
      tutPendingNext = false;
    } else {
      tutStep = -1;
    }
    notifyListeners();
  }

  void setMoveInput(double vx, double vy) {
    mvx = vx;
    mvy = vy;
    if (isTutorialActive && tutStep == 0 && !tutPendingNext) {
      if (math.sqrt(vx * vx + vy * vy) > 0.25) {
        tutPendingNext = true;
        tutPendingT = 0.65;
      }
    }
  }

  void triggerDash() {
    if (paused || over || dashCd > 0) return;
    dashT = 0.18;
    dashCd = 6.0;
    AudioService.instance.dash();
    for (int i = 0; i < 8; i++) {
      final a = _rng.nextDouble() * math.pi * 2;
      sparks.add(
        SparkParticle(
          x: px,
          y: py + 10,
          vx: math.cos(a) * _rnd(30, 90),
          vy: math.sin(a) * _rnd(30, 90),
          color: const Color(0xFFFFE7A0),
          size: _rnd(3, 5.5),
          dur: 0.35,
        ),
      );
    }
  }

  void summonAlly(int slot) {
    if (paused || over) return;
    if (slot == 0 && ally1Type == null) {
      onToast?.call(store.tr('No ally recruited yet'));
      return;
    }
    if (slot == 1 && !store.ally2Unlocked) {
      onToast?.call(store.tr('Clear Level 1 to unlock'));
      return;
    }
    if (allyCd[slot] > 0) return;

    final type = slot == 0 ? ally1Type! : 'wood';
    final def = kAllies[type]!;
    final baseCd = slot == 0 ? 45.0 : 60.0;
    final baseLife = slot == 0 ? 22.0 : 26.0;
    final cdCut = cardValue('ccd', waveCards['ccd']);
    final cd = math.max(18.0, (baseCd * (1 - cdCut / 100.0)).roundToDouble());
    final life = baseLife + cardValue('ctime', waveCards['ctime']);

    allyCd[slot] = cd;
    final dmgMul = 1.0 + cardValue('cdmg', waveCards['cdmg']) / 100.0;
    final range = def.range + cardValue('crange', waveCards['crange']) * 30.0;

    allies.add(
      BattleAlly(
        type: type,
        x: px + _rnd(-38, 38),
        y: py + 36,
        life: life,
        dmg: def.dmg * dmgMul,
        spd: def.spd,
        range: range,
        orbit: allies.length * math.pi + 0.6,
      ),
    );
    shockwaves.add(
      ShockwaveFx(
        x: px,
        y: py,
        maxRadius: 72,
        color: const Color(0xFFFFD873),
        dur: 0.36,
      ),
    );
    AudioService.instance.levelUp();
  }

  void openPause() {
    if (over || modal != BattleModalState.none) return;
    paused = true;
    modal = BattleModalState.pause;
    notifyListeners();
  }

  void resumeFromPause() {
    if (modal != BattleModalState.pause) return;
    modal = BattleModalState.none;
    paused = false;
    notifyListeners();
  }

  void quitRun() {
    modal = BattleModalState.none;
    _endRun(false);
  }

  void dismissWaveBanner() {
    if (modal != BattleModalState.waveBanner) return;
    modal = BattleModalState.none;
    _afterWave();
  }

  void chooseWaveReward(String kind) {
    if (modal != BattleModalState.waveChoice) return;
    modal = BattleModalState.none;
    if (kind == 'power') {
      _openUpgradeCards(thenResumeWave: true, withCompanion: true);
    } else {
      _spawnGemChest();
      onToast?.call(store.tr('Gem chest dropped nearby'));
      _resumeNextWave();
    }
  }

  void pickUpgradeCard(CardDef card) {
    if (modal != BattleModalState.upgradeCards) return;
    _applyCard(card);
    final resume = cardsThenResumeWave;
    modal = BattleModalState.none;
    paused = false;
    if (resume) {
      _resumeNextWave();
    } else {
      notifyListeners();
    }
  }

  void rerollUpgradeCards() {
    if (modal != BattleModalState.upgradeCards || rerollUsedThisRun) return;
    rerollUsedThisRun = true;
    AudioService.instance.tap();
    _populateOfferedCards(withCompanion: cardsWithCompanion);
    notifyListeners();
  }

  void pickAlly(String allyId) {
    if (modal != BattleModalState.allyRecruit) return;
    ally1Type = allyId;
    modal = BattleModalState.none;
    paused = false;
    final name = kAllies[allyId]?.name ?? allyId;
    onToast?.call('${store.tr(name)} ${store.tr('joined · tap the portrait to summon')}');
    _resumeNextWave();
  }

  void advanceTutorialManual() {
    if (!isTutorialActive) return;
    if (tutStep == 0 || tutStep == 2) {
      onToast?.call(store.tr('Try it on the field first'));
      return;
    }
    _nextTutorialStep();
  }

  void skipTutorial() {
    tutStep = -1;
    store.tutorialDone = true;
    store.save();
    notifyListeners();
  }

  bool reviveWithDiamonds() {
    if (!over || won || reviveUsed) {
      onToast?.call(store.tr('Already used this run'));
      return false;
    }
    if (store.gems < GameConst.reviveCost) {
      onToast?.call(store.tr('Not enough diamonds'));
      return false;
    }
    if (!store.spendGems(GameConst.reviveCost, store.tr('Revive'))) {
      return false;
    }
    reviveUsed = true;
    over = false;
    paused = false;
    modal = BattleModalState.none;
    hp = hpMax;
    displayHp = hpMax;
    iframe = 2.6;
    foes.clear();
    dyingFoes.clear();
    enemyShots.clear();
    coins.clear();
    if (boss != null) {
      // Push boss back safely instead of deleting Wave 10 objective
      boss!.skill = null;
      boss!.skillCd = 3.5;
      boss!.x = (px + 220).clamp(160.0, GameConst.worldW - 160.0);
      boss!.y = (py - 220).clamp(200.0, GameConst.worldH - 200.0);
    }
    shockwaves.add(
      ShockwaveFx(
        x: px,
        y: py,
        maxRadius: 240,
        color: const Color(0xFF94EB75),
        dur: 0.65,
      ),
    );
    AudioService.instance.levelUp();
    onToast?.call(store.tr('REVIVED!'));
    notifyListeners();
    return true;
  }

  // ==================== MAIN 60FPS TICK ====================

  void step(double dt) {
    clock += dt;

    // Non-pausing banner decay
    if (waveFloatT > 0) {
      waveFloatT = math.max(0, waveFloatT - dt);
      if (waveFloatT == 0) waveFloatTitle = null;
    }
    if (skillBannerT > 0) {
      skillBannerT = math.max(0, skillBannerT - dt);
      if (skillBannerT == 0) skillBannerTitle = null;
    }
    if (lootBannerT > 0) {
      lootBannerT = math.max(0, lootBannerT - dt);
      if (lootBannerT == 0) lootBannerTitle = null;
    }

    // Smooth white trailing HP bar
    if (displayHp > hp) {
      displayHp = math.max(hp, displayHp - hpMax * 0.55 * dt);
    } else {
      displayHp = hp;
    }

    if (shakeT > 0) shakeT = math.max(0, shakeT - dt);
    if (meleeFlashT > 0) meleeFlashT = math.max(0, meleeFlashT - dt);
    if (rangedVignetteT > 0) rangedVignetteT = math.max(0, rangedVignetteT - dt);

    if (paused || over || modal != BattleModalState.none) return;

    elapsedRunSec += dt;

    // Tutorial auto-step / pending transition
    if (isTutorialActive) {
      if (tutPendingNext) {
        tutPendingT -= dt;
        if (tutPendingT <= 0) {
          tutPendingNext = false;
          _nextTutorialStep();
        }
      } else if (tutStep == 1) {
        tutAutoT += dt;
        if (tutAutoT >= 3.2) {
          _nextTutorialStep();
        }
      }
    }

    // Delayed phase transitions (wave float wait / boss death)
    if (phase == 'wave_float_wait') {
      phaseTimer -= dt;
      if (phaseTimer <= 0) {
        _afterWave();
      }
    } else if (phase == 'boss_dying') {
      phaseTimer -= dt;
      _stepVisualEffects(dt);
      if (phaseTimer <= 0) {
        _endRun(true);
      }
      return;
    }

    // Hero timers & movement (smooth responsive velocity damping + procedural gait)
    dashT = math.max(0, dashT - dt);
    dashCd = math.max(0, dashCd - dt);
    allyCd[0] = math.max(0, allyCd[0] - dt);
    allyCd[1] = math.max(0, allyCd[1] - dt);
    iframe = math.max(0, iframe - dt);
    heroHitFlashT = math.max(0, heroHitFlashT - dt);
    heroHitSquashT = math.max(0, heroHitSquashT - dt);
    heroAtkPunchT = math.max(0, heroAtkPunchT - dt);

    final speed = GameConst.heroBaseSpeed *
        (1 + gearSpdPct / 100.0) *
        (1 + cardValue('spd', cards['spd']) / 100.0) *
        (dashT > 0 ? 3.1 : 1.0);
    double mx = mvx, my = mvy;
    final ml = math.sqrt(mx * mx + my * my);
    if (ml > 1.0) {
      mx /= ml;
      my /= ml;
    }
    final targetVx = mx * speed;
    final targetVy = my * speed;
    // Snappy start, smooth eased stop so turning and stopping feel weighty, not robotic
    final accel = ml > 0.08 ? (dashT > 0 ? 32.0 : 20.0) : 14.0;
    final blend = 1.0 - math.exp(-accel * dt);
    heroVx += (targetVx - heroVx) * blend;
    heroVy += (targetVy - heroVy) * blend;
    if (heroVx.abs() < 0.8 && ml <= 0.08) heroVx = 0;
    if (heroVy.abs() < 0.8 && ml <= 0.08) heroVy = 0;

    px = (px + heroVx * dt).clamp(46.0, GameConst.worldW - 46.0);
    py = (py + heroVy * dt).clamp(150.0, GameConst.worldH - 60.0);
    _updateCamera();

    final curSpd = math.sqrt(heroVx * heroVx + heroVy * heroVy);
    final spdRatio = (curSpd / math.max(1.0, GameConst.heroBaseSpeed)).clamp(0.0, 1.8);
    final moving = spdRatio > 0.08;
    heroMoveBlend += ((moving ? math.min(1.0, spdRatio) : 0.0) - heroMoveBlend) *
        (1.0 - math.exp(-14.0 * dt));

    // Smoothly spring-damped run lean (±8.5°)
    final targetLean = (heroVx / math.max(1.0, GameConst.heroBaseSpeed)).clamp(-1.4, 1.4) *
        (dashT > 0 ? 11.0 : 7.5);
    heroLeanDeg += (targetLean - heroLeanDeg) * (1.0 - math.exp(-15.0 * dt));

    final inAtkStrip = clock < heroAtkUntil;
    if (!inAtkStrip && heroVx.abs() > 14.0) {
      heroFlip = shouldFlipSprite('hero', heroVx, current: heroFlip);
    }
    final targetFlipScale = heroFlip ? -1.0 : 1.0;
    heroFlipScale += (targetFlipScale - heroFlipScale) * (1.0 - math.exp(-22.0 * dt));
    if (heroFlipScale.abs() < 0.18) {
      heroFlipScale = targetFlipScale * 0.18;
    }

    if (inAtkStrip) {
      // Deterministic progress through 4-frame puff-and-blow strip
      final atkCfg = kStrips['heroAtk']!;
      final p = (1.0 - (heroAtkUntil - clock) / heroAtkDur).clamp(0.0, 0.999);
      heroFrame = (p * atkCfg.frames).floor();
    } else if (moving) {
      final walkCfg = kStrips['hero']!;
      final cadence = (0.72 + spdRatio * 0.55).clamp(0.7, 1.65);
      heroAnimT += dt * walkCfg.fps * cadence;
      heroFrame = heroAnimT.floor() % walkCfg.frames;
      heroWalkPhase += dt * 11.5 * cadence;
    } else {
      heroFrame = 0;
      heroAnimT = 0;
    }

    // Dash motion afterimage trail
    if (dashT > 0) {
      heroDashGhostCd -= dt;
      if (heroDashGhostCd <= 0) {
        heroDashGhostCd = 0.042;
        afterimages.add(
          AfterimageGhost(
            stripKey: inAtkStrip ? 'heroAtk' : 'hero',
            frame: heroFrame,
            x: px,
            y: py,
            liftZ: 3.0,
            displaySize: 58,
            flipScale: heroFlipScale,
            leanDeg: heroLeanDeg,
            scaleX: 1.18,
            scaleY: 0.86,
            tint: const Color(0xAAFFE698),
            dur: 0.22,
          ),
        );
      }
    } else {
      heroDashGhostCd = 0;
    }

    // Footstep dust particles (biome-tinted earth puffs)
    dustT -= dt;
    if (moving && dustT <= 0) {
      dustT = dashT > 0 ? 0.05 : (0.20 / math.max(0.7, spdRatio)).clamp(0.11, 0.25);
      dustSide = -dustSide;
      final isBossBiome = levelDef.bgKey == 'bg_battle_boss';
      final dustCol = dashT > 0
          ? const Color(0xCCFFE49E)
          : (isBossBiome
              ? const Color(0x78C8A8DC)
              : (levelDef.night
                  ? const Color(0x689EC8E8)
                  : const Color(0x78E6D8AA)));
      sparks.add(
        SparkParticle(
          x: px + dustSide * 7 - heroVx * 0.03,
          y: py - 2,
          vx: dustSide * 14 - heroVx * 0.14,
          vy: -10 - _rng.nextDouble() * 8,
          color: dustCol,
          size: dashT > 0 ? 5.6 : 4.2,
          dur: 0.38,
        ),
      );
    }

    // Hero auto-attack
    atkCd -= dt;
    if (atkCd <= 0) {
      final target = _findHeroTarget();
      if (target != null) {
        final aspdPct = cardValue('aspd', cards['aspd']);
        atkCd = attackInterval *
            (1 - aspdPct / 100.0) *
            ((buffs['clover'] ?? 0) > 0 ? 0.5 : 1.0);
        _fireHeroAt(target.$1, target.$2);
      }
    }

    _stepShots(dt);
    _stepFoes(dt);
    _stepEnemyShots(dt);
    _stepBoss(dt);
    _stepAllies(dt);
    _stepCoinsAndGems(dt);
    _stepRespawns(dt);
    _stepChestsAndPowerups(dt);
    _stepBombs(dt);
    _stepUlts(dt);
    _stepVisualEffects(dt);

    // Active wave spawning (paused during tutorial so new players can read safely)
    if (phase == 'fight' && spawnLeft > 0 && !isTutorialActive) {
      spawnT -= dt;
      if (spawnT <= 0 && foes.length < GameConst.maxFoesOnMap) {
        final base = math.max(0.16, 0.62 - wave * 0.045);
        spawnT = wave == 1 ? base * 2.0 : base;
        _spawnActiveFoe();
        spawnLeft--;
      }
    }

    // Wave completion check
    if (phase == 'fight' && boss == null && wave < 10 && waveKills >= quota) {
      _onWaveCleared();
    }
  }

  // ==================== COMBAT HELPERS ====================

  void _updateCamera() {
    camX = (px - GameConst.designW / 2)
        .clamp(0.0, GameConst.worldW - GameConst.designW);
    camY = (py - GameConst.designH / 2)
        .clamp(0.0, GameConst.worldH - GameConst.designH);
  }

  (double x, double y)? _findHeroTarget() {
    const range = GameConst.heroAttackRange;
    if (boss != null) {
      final db = _dist(boss!.x, boss!.y, px, py);
      if (db < range) return (boss!.x, boss!.y);
    }
    BattleFoe? rangedNear;
    double rangedD = 1e9;
    BattleFoe? anyNear;
    double anyD = 1e9;
    for (final f in foes) {
      if (f.dead) continue;
      final d = _dist(f.x, f.y, px, py);
      if (d >= range) continue;
      if (!f.dormant && f.ranged && d < rangedD) {
        rangedD = d;
        rangedNear = f;
      }
      if (d < anyD) {
        anyD = d;
        anyNear = f;
      }
    }
    if (rangedNear != null) return (rangedNear.x, rangedNear.y);
    if (anyNear != null) return (anyNear.x, anyNear.y);
    return null;
  }

  void _fireHeroAt(double tx, double ty) {
    final critRate = (cardValue('crit', cards['crit']) + gearCritPct) / 100.0;
    final isCrit = _rng.nextDouble() < critRate;
    double dmg = atk * (1 + cardValue('atk', cards['atk']) / 100.0);
    if (isCrit) dmg *= 2.0;
    if ((buffs['chili'] ?? 0) > 0) dmg *= 2.0;

    final ang = math.atan2(ty - py, tx - px);
    final twinLv = cards['twin'] ?? 0;
    final twinExtra =
        (twinLv > 0 && _rng.nextDouble() < cardValue('twin', twinLv) / 100.0)
            ? 1
            : 0;
    final splitLv = store.gust['split'] ?? 0;
    final splitExtra = (splitLv > 0 &&
            _rng.nextDouble() < gustDefById('split').valueAt(splitLv) / 100.0)
        ? 1
        : 0;

    final pierce = gustDefById('pierce').valueAt(store.gust['pierce'] ?? 0);
    final emberDps =
        gustDefById('ember').valueAt(store.gust['ember'] ?? 0).toDouble();
    final frostPct =
        gustDefById('frost').valueAt(store.gust['frost'] ?? 0).toDouble();
    final poisonDps =
        gustDefById('poison').valueAt(store.gust['poison'] ?? 0).toDouble();

    final count = 1 + twinExtra + splitExtra;
    for (int k = 0; k < count; k++) {
      final a2 = count == 1
          ? ang
          : ang + (k - (count - 1) / 2.0) * (count > 2 ? 0.11 : 0.14);
      shots.add(
        BattleShot(
          x: px + math.cos(ang) * 14,
          y: py - 4 + math.sin(ang) * 10,
          vx: math.cos(a2) * 435,
          vy: math.sin(a2) * 435,
          life: 1.1,
          dmg: dmg,
          crit: isCrit,
          pierce: pierce,
          emberDps: emberDps,
          frostPct: frostPct,
          poisonDps: poisonDps,
        ),
      );
    }

    // Active skill: Timed Bomb
    final bombLv = cards['bomb'] ?? 0;
    if (bombLv > 0 && _rng.nextDouble() < cardValue('bomb', bombLv) / 100.0) {
      bombs.add(
        TimedBomb(
          x: tx,
          y: ty,
          fuse: 1.5,
          dmg: atk * (0.85 + bombLv * 0.14),
          radius: 68 + bombLv * 7.0,
        ),
      );
      AudioService.instance.tap();
    }

    // Active skill: Quake Blast (45° golden cone shockwave)
    final quakeLv = cards['quake'] ?? 0;
    if (quakeLv > 0 &&
        _rng.nextDouble() < cardValue('quake', quakeLv) / 100.0) {
      _castQuakeBlast(quakeLv, ang);
    }

    heroAtkPunchT = heroAtkDur;
    heroAtkDirX = math.cos(ang);
    heroAtkDirY = math.sin(ang);
    if ((tx - px).abs() > 4) {
      heroFlip = shouldFlipSprite('hero', tx - px, current: heroFlip);
    }
    heroAtkUntil = clock + heroAtkDur;
    heroAnimT = 0;
    AudioService.instance.puff();

    // Small muzzle wind puff spark
    for (int i = 0; i < 3; i++) {
      sparks.add(
        SparkParticle(
          x: px + math.cos(ang) * 20,
          y: py - 4 + math.sin(ang) * 14,
          vx: math.cos(ang + _rnd(-0.4, 0.4)) * _rnd(40, 80),
          vy: math.sin(ang + _rnd(-0.4, 0.4)) * _rnd(40, 80),
          color: const Color(0xDDF0FAFF),
          size: _rnd(3.5, 6),
          dur: 0.22,
        ),
      );
    }
  }

  void _castQuakeBlast(int lv, double dir) {
    const arc = math.pi / 4; // 45°
    const half = arc / 2;
    final range = 132.0 + lv * 12.0;
    final dmg = atk * (0.30 + lv * 0.07);

    fanWaves.add(FanWaveFx(x: px, y: py, ang: dir, arc: arc, range: range));
    _triggerShake(0.22, 4.5);
    AudioService.instance.boom();

    bool inCone(double x, double y) {
      final dx = x - px;
      final dy = y - py;
      final d = math.sqrt(dx * dx + dy * dy);
      if (d > range || d < 1) return false;
      double da = math.atan2(dy, dx) - dir;
      while (da > math.pi) {
        da -= math.pi * 2;
      }
      while (da < -math.pi) {
        da += math.pi * 2;
      }
      return da.abs() <= half;
    }

    for (final f in List<BattleFoe>.from(foes)) {
      if (!f.dormant && !f.dead && inCone(f.x, f.y)) {
        _damageFoe(f, dmg, false);
      }
    }
    if (boss != null && inCone(boss!.x, boss!.y)) {
      _damageBoss(dmg, false);
    }
  }

  void _stepShots(double dt) {
    for (int i = shots.length - 1; i >= 0; i--) {
      final s = shots[i];
      s.x += s.vx * dt;
      s.y += s.vy * dt;
      s.life -= dt;

      bool consumed = false;
      if (boss != null &&
          !s.hitSet.contains(boss) &&
          _dist(boss!.x, boss!.y, s.x, s.y) < boss!.r + 12) {
        s.hitSet.add(boss!);
        _applyShotEffectsToBoss(s);
        _damageBoss(s.dmg, s.crit);
        _spawnPuffBurst(s.x, s.y);
        if (s.pierce > 0) {
          s.pierce--;
        } else {
          consumed = true;
        }
      }

      if (!consumed) {
        for (int j = foes.length - 1; j >= 0; j--) {
          final f = foes[j];
          if (f.dead || s.hitSet.contains(f)) continue;
          if (_dist(f.x, f.y, s.x, s.y) < f.r + 13) {
            s.hitSet.add(f);
            _applyShotEffectsToFoe(s, f);
            _damageFoe(f, s.dmg, s.crit);
            _spawnPuffBurst(s.x, s.y);
            if (s.pierce > 0) {
              s.pierce--;
            } else {
              consumed = true;
              break;
            }
          }
        }
      }

      if (consumed ||
          s.life <= 0 ||
          s.x < camX - 120 ||
          s.x > camX + GameConst.designW + 120 ||
          s.y < camY - 120 ||
          s.y > camY + GameConst.designH + 120) {
        shots.removeAt(i);
      }
    }
  }

  void _applyShotEffectsToFoe(BattleShot s, BattleFoe f) {
    if (s.emberDps > 0) {
      f.burnT = 3.0;
      f.burnDps = math.max(f.burnDps, s.emberDps);
    }
    if (s.frostPct > 0) {
      f.slowT = math.max(f.slowT, 2.2);
      f.slowFactor = math.min(f.slowFactor, 1.0 - s.frostPct / 100.0);
    }
    if (s.poisonDps > 0) {
      f.poisonT = 4.0;
      f.poisonDps = math.max(f.poisonDps, s.poisonDps);
    }
  }

  void _applyShotEffectsToBoss(BattleShot s) {
    final b = boss;
    if (b == null) return;
    if (s.emberDps > 0) {
      b.burnT = 3.0;
      b.burnDps = math.max(b.burnDps, s.emberDps);
    }
    if (s.frostPct > 0) {
      b.slowT = math.max(b.slowT, 2.0);
      b.slowFactor = math.min(b.slowFactor, 1.0 - (s.frostPct * 0.5) / 100.0);
    }
    if (s.poisonDps > 0) {
      b.poisonT = 4.0;
      b.poisonDps = math.max(b.poisonDps, s.poisonDps);
    }
  }

  void _damageFoe(BattleFoe f, double dmg, bool isCrit) {
    if (f.dead) return;
    if (f.dormant) _wakeFoe(f);
    _applyLifesteal(dmg);

    f.hp -= dmg;
    f.hitFlashT = 0.13;
    f.hitSquashT = 0.22;
    // Real knockback velocity away from hero (weight-aware per archetype)
    final ang = math.atan2(f.y - py, f.x - px);
    final kbStrength = f.kind == 'axe'
        ? 82.0
        : (f.swift || f.kind == 'crow' ? 175.0 : 138.0);
    final critMul = isCrit ? 1.35 : 1.0;
    f.kbVx += math.cos(ang) * kbStrength * critMul;
    f.kbVy += math.sin(ang) * kbStrength * critMul;

    floats.add(
      FloatingText(
        x: f.x + _rnd(-8, 8),
        y: f.y - f.size * 0.45,
        text: '${isCrit ? '✦' : ''}${dmg.round()}',
        color: isCrit ? const Color(0xFFFFE46B) : Colors.white,
        large: isCrit,
      ),
    );
    if (isCrit) {
      AudioService.instance.crit();
    } else {
      AudioService.instance.hit();
    }

    if (f.hp <= 0) {
      _killFoe(f);
    }
  }

  void _damageBoss(double dmg, bool isCrit) {
    final b = boss;
    if (b == null) return;
    _applyLifesteal(dmg);
    b.hp -= dmg;
    b.hitFlashT = 0.11;
    b.hitSquashT = isCrit ? 0.18 : 0.11;

    floats.add(
      FloatingText(
        x: b.x + _rnd(-24, 24),
        y: b.y - 54,
        text: '${isCrit ? '✦' : ''}${dmg.round()}',
        color: isCrit ? const Color(0xFFFFE46B) : Colors.white,
        large: isCrit,
      ),
    );
    if (isCrit) {
      AudioService.instance.crit();
    } else {
      AudioService.instance.hit();
    }

    if (b.hp <= 0) {
      _killBoss();
    }
  }

  void _applyLifesteal(double dmg) {
    final stealPct = gearStealPct + cardValue('steal', cards['steal']);
    if (stealPct > 0 && hp < hpMax) {
      hp = math.min(hpMax, hp + math.max(0.4, dmg * stealPct / 100.0));
    }
  }

  void _killFoe(BattleFoe f) {
    if (f.dead) return;
    f.dead = true;
    f.dieT = 0.38;
    final ang = math.atan2(f.y - py, f.x - px);
    f.dieVx = f.kbVx * 0.6 + math.cos(ang) * 115.0;
    f.dieVy = f.kbVy * 0.6 + math.sin(ang) * 115.0;
    foes.remove(f);
    dyingFoes.add(f);

    // Soft cartoon defeat dust puff
    for (int i = 0; i < 4; i++) {
      final a = _rng.nextDouble() * math.pi * 2;
      sparks.add(
        SparkParticle(
          x: f.x + _rnd(-6, 6),
          y: f.y - f.size * 0.22,
          vx: math.cos(a) * _rnd(24, 64),
          vy: math.sin(a) * _rnd(18, 48) - 16,
          color: const Color(0xB8F5EFE0),
          size: _rnd(4.2, 7.2),
          dur: 0.34,
        ),
      );
    }

    kills++;
    waveKills++;
    store.kills++;
    store.addTaskProgress('kills', 1);

    if (f.wasDormant) {
      respawns.add(RespawnTask(x: f.x, y: f.y, delay: _rnd(6.0, 13.0)));
    }

    final coinCount = f.kind == 'axe' ? _ri(2, 4) : _ri(1, 3);
    _dropCoins(f.x, f.y, coinCount);
  }

  void _killBoss() {
    final b = boss;
    if (b == null) return;
    final bx = b.x;
    final by = b.y;
    boss = null;
    kills++;
    store.kills++;
    store.bosses++;
    store.addTaskProgress('kills', 1);
    store.addTaskProgress('boss', 1);

    _dropCoins(bx, by, 14);

    // Roll permanent gear drop!
    final drop = store.rollGearDrop();
    gearDrops.add(
      RunGearDropRecord(
        slotId: drop.slotId,
        rarity: drop.rarity,
        duplicateGems: drop.duplicateGems,
      ),
    );
    final slot = gearSlotById(drop.slotId);
    if (drop.duplicateGems > 0) {
      lootBannerTitle = store.tr('Duplicate gear');
      lootBannerSub = '+${drop.duplicateGems} 💎';
      lootBannerRarity = 1;
    } else {
      lootBannerTitle = store.tr(slot.name);
      lootBannerSub =
          '${store.tr(kGearRarities[drop.rarity - 1])} · ${store.tr(slot.desc)} +${slot.vals[drop.rarity - 1]}${slot.unit}';
      lootBannerRarity = drop.rarity;
    }
    lootBannerT = 2.6;

    // Dramatic triple shockwave + sparks + shake
    for (int i = 0; i < 3; i++) {
      shockwaves.add(
        ShockwaveFx(
          x: bx,
          y: by,
          maxRadius: 150 + i * 65.0,
          color: const Color(0xFFFFD873),
          dur: 0.75 + i * 0.15,
        ),
      );
    }
    for (int i = 0; i < 24; i++) {
      final a = _rng.nextDouble() * math.pi * 2;
      sparks.add(
        SparkParticle(
          x: bx,
          y: by,
          vx: math.cos(a) * _rnd(80, 220),
          vy: math.sin(a) * _rnd(80, 220),
          color: const Color(0xFFFFE7A0),
          size: _rnd(4, 8),
          dur: 0.85,
        ),
      );
    }
    _triggerShake(0.55, 8);
    meleeFlashT = 0.25;
    AudioService.instance.rankUp();

    phase = 'boss_dying';
    phaseTimer = 1.5;
  }

  void _stepFoes(double dt) {
    // Fast spatial-hash grid for organic pack separation so foes fan out instead of stacking
    const cellSize = 48.0;
    final grid = <int, List<BattleFoe>>{};
    int cellKey(int cx, int cy) => (cx + 1000) * 10000 + (cy + 1000);
    for (final f in foes) {
      if (f.dead || f.dormant) continue;
      final cx = (f.x / cellSize).floor();
      final cy = (f.y / cellSize).floor();
      (grid[cellKey(cx, cy)] ??= <BattleFoe>[]).add(f);
    }

    for (int i = foes.length - 1; i >= 0; i--) {
      final f = foes[i];
      if (f.dead) continue;
      f.hitFlashT = math.max(0, f.hitFlashT - dt);
      f.hitSquashT = math.max(0, f.hitSquashT - dt);
      f.atkPunchT = math.max(0, f.atkPunchT - dt);
      f.popT = math.max(0, f.popT - dt);
      if (f.wakeRingT > 0) f.wakeRingT = math.max(0, f.wakeRingT - dt);

      if (f.dormant) {
        f.wakeT -= dt;
        final dd = _dist(f.x, f.y, px, py);
        if (dd < 262) {
          _wakeFoe(f);
        }
        continue;
      }

      final ang = math.atan2(py - f.y, px - f.x);
      final slowMul = (f.slowT > 0 ? f.slowFactor : 1.0) *
          ((buffs['honey'] ?? 0) > 0 ? 0.45 : 1.0);
      if (f.slowT > 0) f.slowT = math.max(0, f.slowT - dt);

      double desiredVx = 0;
      double desiredVy = 0;
      if (f.ranged) {
        final dd = _dist(f.x, f.y, px, py);
        double mv = 0;
        if (dd > f.shotRange) {
          mv = 1;
        } else if (dd < f.keepDist) {
          mv = -1;
        }
        if (mv != 0) {
          desiredVx = math.cos(ang) * f.spd * mv * slowMul;
          desiredVy = math.sin(ang) * f.spd * mv * slowMul;
        }
        f.fireT -= dt;
        if (f.fireT <= 0 && dd < f.shotRange + 50) {
          f.fireT = f.fireCd;
          f.atkPunchT = 0.30;
          f.atkDirX = math.cos(ang);
          f.atkDirY = math.sin(ang);
          enemyShots.add(
            EnemyShot(
              x: f.x,
              y: f.y - 12,
              vx: math.cos(ang) * f.shotSpd,
              vy: math.sin(ang) * f.shotSpd,
              life: 2.6,
              dmg: math.max(1, (f.dmg * 0.5).round()).toDouble(),
            ),
          );
        }
      } else {
        desiredVx = math.cos(ang) * f.spd * slowMul;
        desiredVy = math.sin(ang) * f.spd * slowMul;
      }

      // Soft flocking separation from nearby foes
      double sepX = 0;
      double sepY = 0;
      final cx = (f.x / cellSize).floor();
      final cy = (f.y / cellSize).floor();
      for (int ox = -1; ox <= 1; ox++) {
        for (int oy = -1; oy <= 1; oy++) {
          final bucket = grid[cellKey(cx + ox, cy + oy)];
          if (bucket == null) continue;
          for (final other in bucket) {
            if (identical(other, f)) continue;
            final dx = f.x - other.x;
            final dy = f.y - other.y;
            final minD = (f.r + other.r) * 0.96;
            final d2 = dx * dx + dy * dy;
            if (d2 > 0.01 && d2 < minD * minD) {
              final d = math.sqrt(d2);
              final push = (minD - d) / minD;
              sepX += (dx / d) * push;
              sepY += (dy / d) * push;
            }
          }
        }
      }
      final sepWeight = f.spd * 1.15;
      desiredVx += sepX * sepWeight;
      desiredVy += sepY * sepWeight;

      // Smooth movement inertia (weighty brutes turn slower, swift crows dart faster)
      final turnRate = f.kind == 'axe' ? 6.5 : (f.swift ? 12.0 : 9.0);
      final vBlend = 1.0 - math.exp(-turnRate * dt);
      f.vx += (desiredVx - f.vx) * vBlend;
      f.vy += (desiredVy - f.vy) * vBlend;

      // Apply exponentially damped knockback velocity
      final kbDecay = math.exp(-11.0 * dt);
      f.kbVx *= kbDecay;
      f.kbVy *= kbDecay;
      if (f.kbVx.abs() < 1.5) f.kbVx = 0;
      if (f.kbVy.abs() < 1.5) f.kbVy = 0;

      f.x = (f.x + (f.vx + f.kbVx) * dt).clamp(24.0, GameConst.worldW - 24.0);
      f.y = (f.y + (f.vy + f.kbVy) * dt).clamp(120.0, GameConst.worldH - 24.0);

      // Elemental DoTs (Ember & Poison)
      if (f.burnT > 0) {
        f.burnT = math.max(0, f.burnT - dt);
        f.hp -= f.burnDps * dt;
        if (_rng.nextDouble() < dt * 5) {
          sparks.add(
            SparkParticle(
              x: f.x + _rnd(-10, 10),
              y: f.y - _rnd(6, 20),
              vx: _rnd(-12, 12),
              vy: -_rnd(25, 50),
              color: const Color(0xFFFF7A2F),
              size: 3.5,
              dur: 0.35,
            ),
          );
        }
      }
      if (f.poisonT > 0) {
        f.poisonT = math.max(0, f.poisonT - dt);
        f.hp -= f.poisonDps * dt;
        if (_rng.nextDouble() < dt * 4) {
          sparks.add(
            SparkParticle(
              x: f.x + _rnd(-10, 10),
              y: f.y - _rnd(6, 18),
              vx: _rnd(-10, 10),
              vy: -_rnd(18, 36),
              color: const Color(0xFF72E85B),
              size: 3.2,
              dur: 0.38,
            ),
          );
        }
      }
      if (f.hp <= 0) {
        _killFoe(f);
        continue;
      }

      // Smooth facing & directional banking lean
      final faceDirX = f.ranged ? math.cos(ang) : (f.vx.abs() > 6 ? f.vx : math.cos(ang));
      f.flip = shouldFlipSprite(f.kind, faceDirX, current: f.flip);
      final targetFlipScale = f.flip ? -1.0 : 1.0;
      f.flipScale += (targetFlipScale - f.flipScale) * (1.0 - math.exp(-16.0 * dt));
      if (f.flipScale.abs() < 0.2) f.flipScale = targetFlipScale * 0.2;

      final curSpd = math.sqrt(f.vx * f.vx + f.vy * f.vy);
      final spdFrac = (curSpd / math.max(1.0, f.spd)).clamp(0.0, 1.5);
      f.moveBlend += ((spdFrac > 0.12 ? math.min(1.0, spdFrac) : 0.0) - f.moveBlend) *
          (1.0 - math.exp(-10.0 * dt));

      final leanMax = f.swift
          ? 12.0
          : (f.kind == 'crow' ? 9.5 : (f.kind == 'scout' ? 8.0 : 5.5));
      final targetLean = (f.vx / math.max(1.0, f.spd)).clamp(-1.3, 1.3) * leanMax;
      f.leanDeg += (targetLean - f.leanDeg) * (1.0 - math.exp(-10.0 * dt));

      final st = kStrips[f.stripKey]!;
      final animRate = (f.kind == 'crow' || f.kind == 'mask' || f.swift)
          ? math.max(0.65, spdFrac) * f.gaitMul * slowMul
          : math.max(0.15, spdFrac) * f.gaitMul * slowMul;
      f.animT += dt * st.fps * animRate;
      f.walkPhase += dt * (f.kind == 'axe' ? 6.8 : (f.swift ? 13.0 : 9.4)) * animRate;
      f.frame = f.animT.floor() % st.frames;

      // Contact melee hit
      f.touchCd = math.max(0, f.touchCd - dt);
      if (!f.ranged && _dist(f.x, f.y, px, py) < f.r + 18 && f.touchCd <= 0) {
        f.touchCd = 1.15;
        f.atkPunchT = 0.30;
        f.atkDirX = math.cos(ang);
        f.atkDirY = math.sin(ang);
        _hurtHero(f.dmg, isRanged: false);
      }
    }

    // Dying knockback arc & tumble fade
    for (int i = dyingFoes.length - 1; i >= 0; i--) {
      final df = dyingFoes[i];
      df.dieT -= dt;
      df.x += df.dieVx * dt;
      df.y += df.dieVy * dt;
      final dec = math.exp(-6.5 * dt);
      df.dieVx *= dec;
      df.dieVy *= dec;
      if (df.dieT <= 0) dyingFoes.removeAt(i);
    }
  }

  void _stepEnemyShots(double dt) {
    for (int i = enemyShots.length - 1; i >= 0; i--) {
      final s = enemyShots[i];
      s.x += s.vx * dt;
      s.y += s.vy * dt;
      s.life -= dt;
      if (_dist(s.x, s.y, px, py) < 25) {
        enemyShots.removeAt(i);
        shockwaves.add(
          ShockwaveFx(
            x: s.x,
            y: s.y,
            maxRadius: 100,
            color: const Color(0xFFF06ED7),
            dur: 0.42,
          ),
        );
        rangedVignetteT = 0.44;
        _triggerShake(0.15, 3);
        _hurtHero(s.dmg, isRanged: true);
        continue;
      }
      if (s.life <= 0) {
        enemyShots.removeAt(i);
      }
    }
  }

  void _stepBoss(double dt) {
    final b = boss;
    if (b == null) return;
    b.hitFlashT = math.max(0, b.hitFlashT - dt);
    b.hitSquashT = math.max(0, b.hitSquashT - dt);
    b.castFlashT = math.max(0, b.castFlashT - dt);
    b.popT = math.max(0, b.popT - dt);
    b.touchCd = math.max(0, b.touchCd - dt);
    b.stepDustCd = math.max(0, b.stepDustCd - dt);
    if (b.slowT > 0) b.slowT = math.max(0, b.slowT - dt);
    if (b.burnT > 0) {
      b.burnT = math.max(0, b.burnT - dt);
      b.hp -= b.burnDps * dt;
    }
    if (b.poisonT > 0) {
      b.poisonT = math.max(0, b.poisonT - dt);
      b.hp -= b.poisonDps * dt;
    }
    if (b.hp <= 0) {
      _killBoss();
      return;
    }

    final ang = math.atan2(py - b.y, px - b.x);
    final faceX = (b.skill != null && b.skill!.cfg.id == 'charge')
        ? math.cos(b.skill!.ang)
        : math.cos(ang);
    b.flip = shouldFlipSprite('boss', faceX, current: b.flip);
    final targetFlipScale = b.flip ? -1.0 : 1.0;
    b.flipScale += (targetFlipScale - b.flipScale) * (1.0 - math.exp(-12.0 * dt));
    if (b.flipScale.abs() < 0.2) b.flipScale = targetFlipScale * 0.2;

    if (b.skill != null) {
      _stepBossSkill(b, dt);
      return;
    }

    final slowMul = b.slowT > 0 ? b.slowFactor : 1.0;
    final st = kStrips['boss']!;
    b.animT += dt * st.fps * slowMul;
    b.frame = b.animT.floor() % st.frames;

    b.skillCd -= dt;
    if (b.skillCd <= 0) {
      final cfg = kBossSkills[b.skillIdx % kBossSkills.length];
      b.skillIdx++;
      b.skill = BossSkillState(
        cfg: cfg,
        phase: 'wind',
        t: cfg.windup,
        ang: ang,
      );
      b.vx *= 0.3;
      b.vy *= 0.3;
      AudioService.instance.bossWarn();
      onToast?.call(store.tr(cfg.title));
      return;
    }

    final bd = _dist(px, py, b.x, b.y);
    final desiredVx = bd > 58 ? math.cos(ang) * b.spd * slowMul : 0.0;
    final desiredVy = bd > 58 ? math.sin(ang) * b.spd * slowMul : 0.0;
    final vb = 1.0 - math.exp(-6.0 * dt);
    b.vx += (desiredVx - b.vx) * vb;
    b.vy += (desiredVy - b.vy) * vb;
    b.x = (b.x + b.vx * dt).clamp(80.0, GameConst.worldW - 80.0);
    b.y = (b.y + b.vy * dt).clamp(140.0, GameConst.worldH - 80.0);

    final curSpd = math.sqrt(b.vx * b.vx + b.vy * b.vy);
    final moving = curSpd > 8.0;
    b.moveBlend += ((moving ? 1.0 : 0.0) - b.moveBlend) * (1.0 - math.exp(-8.0 * dt));
    b.leanDeg += ((b.vx / math.max(1.0, b.spd)).clamp(-1.2, 1.2) * 5.5 - b.leanDeg) *
        (1.0 - math.exp(-8.0 * dt));
    if (moving) {
      final prevPhase = b.walkPhase;
      b.walkPhase += dt * 6.2 * slowMul;
      // Heavy paw-stomp dust puffs at stride impact moments
      if (b.stepDustCd <= 0 &&
          (math.sin(prevPhase) * math.sin(b.walkPhase) <= 0)) {
        b.stepDustCd = 0.34;
        for (int k = 0; k < 3; k++) {
          sparks.add(
            SparkParticle(
              x: b.x + _rnd(-26, 26),
              y: b.y - 2,
              vx: _rnd(-26, 26),
              vy: -_rnd(8, 22),
              color: const Color(0x88C8B4DC),
              size: _rnd(4.5, 7.5),
              dur: 0.42,
            ),
          );
        }
      }
    }

    if (bd < 64 && b.touchCd <= 0) {
      b.touchCd = 1.1;
      _hurtHero(b.dmg, isRanged: false);
    }
  }

  void _stepBossSkill(BattleBoss b, double dt) {
    final s = b.skill!;
    final cfg = s.cfg;
    s.t -= dt;
    b.moveBlend += (0.0 - b.moveBlend) * (1.0 - math.exp(-10.0 * dt));
    if (s.phase == 'wind') {
      final dirLean = cfg.id == 'charge' ? -math.cos(s.ang) * 10.0 : 0.0;
      b.leanDeg += (dirLean - b.leanDeg) * (1.0 - math.exp(-8.0 * dt));
      if (s.t <= 0) {
        b.castFlashT = 0.28;
        b.ghostCd = 0;
        if (cfg.id == 'slam') {
          shockwaves.add(
            ShockwaveFx(
              x: b.x,
              y: b.y,
              maxRadius: cfg.radius,
              color: const Color(0xFFFF8C42),
              dur: 0.55,
              filled: true,
            ),
          );
          for (int k = 0; k < 12; k++) {
            final a = k / 12.0 * math.pi * 2 + _rnd(-0.15, 0.15);
            sparks.add(
              SparkParticle(
                x: b.x + math.cos(a) * 28,
                y: b.y + math.sin(a) * 16,
                vx: math.cos(a) * _rnd(90, 175),
                vy: math.sin(a) * _rnd(65, 130) - 18,
                color: const Color(0xCCFFAE66),
                size: _rnd(5.0, 8.5),
                dur: 0.48,
              ),
            );
          }
          _triggerShake(0.32, 7);
          AudioService.instance.boom();
          if (_dist(px, py, b.x, b.y) < cfg.radius) {
            _hurtHero((b.dmg * 1.5).roundToDouble(), isRanged: false);
          }
        } else if (cfg.id == 'nova') {
          shockwaves.add(
            ShockwaveFx(
              x: b.x,
              y: b.y,
              maxRadius: cfg.radius,
              color: const Color(0xFF8BE2FF),
              dur: 0.6,
              filled: true,
            ),
          );
          _triggerShake(0.28, 5);
          AudioService.instance.wave();
          if (_dist(px, py, b.x, b.y) < cfg.radius) {
            _hurtHero((b.dmg * 1.3).roundToDouble(), isRanged: false);
            buffs['honey'] = math.max(buffs['honey'] ?? 0, 1.6);
          }
        } else if (cfg.id == 'charge') {
          AudioService.instance.dash();
          _triggerShake(0.18, 3.5);
        }
        s.phase = 'fire';
        s.t = cfg.id == 'charge' ? 0.42 : 0.24;
      }
      return;
    }

    if (cfg.id == 'charge') {
      const sp = 620.0;
      b.x = (b.x + math.cos(s.ang) * sp * dt).clamp(80.0, GameConst.worldW - 80.0);
      b.y = (b.y + math.sin(s.ang) * sp * dt).clamp(140.0, GameConst.worldH - 80.0);
      b.leanDeg = math.cos(s.ang) * 13.0;
      b.animT += dt * 14.0;
      b.frame = b.animT.floor() % kStrips['boss']!.frames;
      b.ghostCd -= dt;
      if (b.ghostCd <= 0) {
        b.ghostCd = 0.055;
        afterimages.add(
          AfterimageGhost(
            stripKey: 'boss',
            frame: b.frame,
            x: b.x,
            y: b.y,
            liftZ: 4,
            displaySize: b.size,
            flipScale: b.flipScale,
            leanDeg: b.leanDeg,
            scaleX: 1.14,
            scaleY: 0.88,
            tint: const Color(0x99FF5040),
            dur: 0.26,
          ),
        );
      }
      if (!s.hit && _dist(b.x, b.y, px, py) < 70) {
        s.hit = true;
        _hurtHero((b.dmg * 1.6).roundToDouble(), isRanged: false);
        _triggerShake(0.24, 6);
      }
    }

    if (s.t <= 0) {
      b.skill = null;
      b.skillCd = cfg.cd;
    }
  }

  void _hurtHero(double dmg, {required bool isRanged}) {
    if (isTutorialActive) return;
    if (iframe > 0) return;
    iframe = 0.5;
    final flatArmor = armor + cardValue('armor', cards['armor']);
    final red = flatArmor + (isRanged ? rArmor : 0);
    final real = math.max(1.0, dmg - red);
    hp -= real;
    heroHitFlashT = 0.22;
    heroHitSquashT = 0.24;
    AudioService.instance.hurt();

    floats.add(
      FloatingText(
        x: px,
        y: py - 30,
        text: '-${real.round()}',
        color: isRanged ? const Color(0xFFFF8AE8) : const Color(0xFFFF6860),
      ),
    );

    if (!isRanged) {
      meleeFlashT = 0.20;
    }
    if (hp <= 0) {
      hp = 0;
      _endRun(false);
    }
  }

  void _stepAllies(double dt) {
    for (int i = allies.length - 1; i >= 0; i--) {
      final a = allies[i];
      a.life -= dt;
      a.fireCd -= dt;
      a.atkPunchT = math.max(0, a.atkPunchT - dt);
      a.popT = math.max(0, a.popT - dt);
      a.orbit += dt * 0.5;

      // Target selection centered on hero (360px), Boss priority
      (double x, double y)? tgt;
      double tdist = 1e9;
      if (boss != null && _dist(boss!.x, boss!.y, px, py) < 380) {
        tgt = (boss!.x, boss!.y);
      } else {
        for (final f in foes) {
          if (f.dead) continue;
          final d = _dist(f.x, f.y, px, py);
          if (f.dormant && d > 150) continue;
          if (d < 360 && d < tdist) {
            tdist = d;
            tgt = (f.x, f.y);
          }
        }
      }

      final homeX = px + math.cos(a.orbit) * 68;
      final homeY = py + math.sin(a.orbit) * 50 + 16;
      final distHome = _dist(homeX, homeY, a.x, a.y);
      final inRange = tgt != null && _dist(tgt.$1, tgt.$2, a.x, a.y) < a.range;

      double desiredVx = 0;
      double desiredVy = 0;
      if (tgt != null && !inRange) {
        final ang = math.atan2(tgt.$2 - a.y, tgt.$1 - a.x);
        final nx = a.x + math.cos(ang) * a.spd * dt;
        final ny = a.y + math.sin(ang) * a.spd * dt;
        if (_dist(nx, ny, px, py) < 250) {
          desiredVx = math.cos(ang) * a.spd;
          desiredVy = math.sin(ang) * a.spd;
        }
      } else if (distHome > 6) {
        final ang = math.atan2(homeY - a.y, homeX - a.x);
        final sp = math.min(150.0, 55.0 + distHome * 2.2);
        desiredVx = math.cos(ang) * sp;
        desiredVy = math.sin(ang) * sp;
      }

      final vb = 1.0 - math.exp(-11.0 * dt);
      a.vx += (desiredVx - a.vx) * vb;
      a.vy += (desiredVy - a.vy) * vb;
      a.x += a.vx * dt;
      a.y += a.vy * dt;

      // Soft repulsion from hero and sibling allies
      final dh = _dist(a.x, a.y, px, py);
      if (dh < 50) {
        final pa = dh > 0.1 ? math.atan2(a.y - py, a.x - px) : a.orbit;
        a.x = px + math.cos(pa) * 50;
        a.y = py + math.sin(pa) * 50;
      }
      for (final other in allies) {
        if (identical(other, a)) continue;
        final dd = _dist(other.x, other.y, a.x, a.y);
        if (dd < 40 && dd > 0.01) {
          final pa = math.atan2(a.y - other.y, a.x - other.x);
          a.x = other.x + math.cos(pa) * 40;
          a.y = other.y + math.sin(pa) * 40;
        }
      }

      if (inRange && a.fireCd <= 0) {
        a.fireCd = kAllies[a.type]!.fireCd;
        final a2 = math.atan2(tgt.$2 - a.y, tgt.$1 - a.x);
        a.atkDirX = math.cos(a2);
        a.atkDirY = math.sin(a2);
        if (math.cos(a2).abs() > 0.12) {
          a.flip = shouldFlipSprite(a.type, math.cos(a2), current: a.flip);
        }
        shots.add(
          BattleShot(
            x: a.x,
            y: a.y - 10,
            vx: math.cos(a2) * 320,
            vy: math.sin(a2) * 320,
            life: 1.0,
            dmg: a.dmg,
            crit: false,
            fromAlly: true,
          ),
        );
        a.atkPunchT = 0.28;
      } else if (a.vx.abs() > 8.0) {
        a.flip = shouldFlipSprite(a.type, a.vx, current: a.flip);
      }

      final targetFlipScale = a.flip ? -1.0 : 1.0;
      a.flipScale += (targetFlipScale - a.flipScale) * (1.0 - math.exp(-18.0 * dt));
      if (a.flipScale.abs() < 0.2) a.flipScale = targetFlipScale * 0.2;

      final curSpd = math.sqrt(a.vx * a.vx + a.vy * a.vy);
      final moving = curSpd > 10.0;
      a.moveBlend += ((moving ? 1.0 : 0.0) - a.moveBlend) * (1.0 - math.exp(-11.0 * dt));
      final targetLean = (a.vx / math.max(1.0, a.spd)).clamp(-1.2, 1.2) * 7.0;
      a.leanDeg += (targetLean - a.leanDeg) * (1.0 - math.exp(-11.0 * dt));

      final st = kStrips[a.type]!;
      if (moving) {
        final cadence = (curSpd / math.max(1.0, a.spd)).clamp(0.7, 1.5);
        a.animT += dt * st.fps * cadence;
        a.walkPhase += dt * (a.type == 'brick' ? 7.8 : 10.2) * cadence;
        a.frame = a.animT.floor() % st.frames;
      } else {
        a.frame = 0;
      }

      if (a.life <= 0) allies.removeAt(i);
    }
  }

  void _stepCoinsAndGems(double dt) {
    double magnet = 62.0 * (1 + cardValue('magnet', cards['magnet']) / 100.0);
    if ((buffs['tornado'] ?? 0) > 0) magnet *= 4.5;

    for (int i = coins.length - 1; i >= 0; i--) {
      final c = coins[i];
      c.t += dt;
      if (c.t > GameConst.coinTtl) {
        coins.removeAt(i);
        continue;
      }
      final d = _dist(c.x, c.y, px, py);
      if (d < magnet) {
        final ang = math.atan2(py - c.y, px - c.x);
        c.x += math.cos(ang) * 340 * dt;
        c.y += math.sin(ang) * 340 * dt;
        if (d < 20) {
          coins.removeAt(i);
          gold++;
          store.totalCoinsPicked++;
          store.addTaskProgress('coins', 1);
          if (gold % 4 == 0) AudioService.instance.coin();
          if (isTutorialActive && tutStep == 2 && !tutPendingNext) {
            tutPendingNext = true;
            tutPendingT = 0.65;
          }
          _gainXp(1);
          continue;
        }
      } else {
        c.x += c.vx * dt;
        c.y += c.vy * dt;
        c.vx *= 0.91;
        c.vy *= 0.91;
      }
    }

    for (int i = gemDrops.length - 1; i >= 0; i--) {
      final g = gemDrops[i];
      g.t += dt;
      final d = _dist(g.x, g.y, px, py);
      if (g.t > 0.55 && d < 84) {
        final ang = math.atan2(py - g.y, px - g.x);
        g.x += math.cos(ang) * 320 * dt;
        g.y += math.sin(ang) * 320 * dt;
        if (d < 22) {
          gemDrops.removeAt(i);
          store.addGems(g.value, 'Diamond Chest', notify: false);
          floats.add(
            FloatingText(
              x: g.x,
              y: g.y - 10,
              text: '+${g.value} 💎',
              color: const Color(0xFF7AD9FF),
              large: true,
            ),
          );
          AudioService.instance.coin();
          continue;
        }
      } else {
        g.x = (g.x + g.vx * dt).clamp(camX + 18, camX + GameConst.designW - 18);
        g.y = (g.y + g.vy * dt)
            .clamp(camY + 150, camY + GameConst.designH - 22);
        g.vx *= 0.94;
        g.vy *= 0.94;
      }
      if (g.t > 26) gemDrops.removeAt(i);
    }
  }

  void _gainXp(int n) {
    xp += n;
    if (xp >= xpNeed) {
      xp -= xpNeed;
      lvl++;
      if (lvl > store.bestLevel) store.bestLevel = lvl;
      xpNeed = GameConst.xpNeedFor(lvl);
      _openUpgradeCards(thenResumeWave: false, withCompanion: false);
    }
  }

  void _stepRespawns(double dt) {
    for (int i = respawns.length - 1; i >= 0; i--) {
      respawns[i].delay -= dt;
      if (respawns[i].delay <= 0) {
        final rp = respawns.removeAt(i);
        if (foes.length < GameConst.maxFoesOnMap) {
          _makeFoe(_pick(levelDef.pool), rp.x, rp.y, dormant: true);
        }
      }
    }
    topUpT -= dt;
    if (topUpT <= 0) {
      topUpT = 3.0;
      _topUpDormant();
    }
  }

  void _stepChestsAndPowerups(double dt) {
    chestSpawnT -= dt;
    if (chestSpawnT <= 0 &&
        phase == 'fight' &&
        powerups.length < 2 &&
        chests.isEmpty) {
      chestSpawnT = _rnd(50, 72);
      if (_rng.nextDouble() < 0.42) _spawnFieldChest();
    }

    for (int i = chests.length - 1; i >= 0; i--) {
      final c = chests[i];
      c.t += dt;
      if (!c.opening && c.t > 30) {
        chests.removeAt(i);
        continue;
      }
      if (c.opening) {
        c.openT -= dt;
        if (c.openT <= 0) {
          chests.removeAt(i);
          if (c.isGemChest) {
            _dropGems(c.x, c.y - 6, 8 + wave * 2);
          } else {
            final id = _rng.nextDouble() < 0.24
                ? _pick(kUltPowerups)
                : _pick(kNonUltPowerups);
            final a2 = _rng.nextDouble() * math.pi * 2;
            powerups.add(
              PowerupDrop(
                id: id,
                x: (c.x + math.cos(a2) * 44)
                    .clamp(60.0, GameConst.worldW - 60.0),
                y: (c.y + math.sin(a2) * 44)
                    .clamp(160.0, GameConst.worldH - 60.0),
              ),
            );
          }
        }
        continue;
      }
      if (_dist(c.x, c.y, px, py) < 98) {
        c.opening = true;
        c.openT = 0.30;
        if (!c.isGemChest) {
          store.totalFieldChests++;
          store.addTaskProgress('chest', 1);
        }
        shockwaves.add(
          ShockwaveFx(
            x: c.x,
            y: c.y,
            maxRadius: 84,
            color: c.isGemChest
                ? const Color(0xFF8FE4FF)
                : const Color(0xFFFFD873),
            dur: 0.42,
          ),
        );
        AudioService.instance.chest();
      }
    }

    for (int i = powerups.length - 1; i >= 0; i--) {
      final p = powerups[i];
      p.t += dt;
      if (p.t > 24) {
        powerups.removeAt(i);
        continue;
      }
      if (_dist(p.x, p.y, px, py) < 40) {
        powerups.removeAt(i);
        _pickPowerup(p);
      }
    }

    // Active buff countdowns
    for (final k in const ['tornado', 'honey', 'clover', 'chili']) {
      final cur = buffs[k] ?? 0;
      if (cur > 0) buffs[k] = math.max(0, cur - dt);
    }
    if ((buffs['tornado'] ?? 0) > 0) {
      tornadoTick -= dt;
      if (tornadoTick <= 0) {
        tornadoTick = 0.5;
        for (final f in List<BattleFoe>.from(foes)) {
          if (!f.dormant && !f.dead && _dist(f.x, f.y, px, py) < 210) {
            _damageFoe(f, 16, false);
          }
        }
      }
    }
  }

  void _pickPowerup(PowerupDrop p) {
    final def = kPowerups[p.id]!;
    final parts = store.tr(def.tip).split('·');
    skillBannerTitle = store.tr(def.name).toUpperCase();
    skillBannerSub = parts.length > 1 ? parts.sublist(1).join('·').trim() : '';
    skillBannerColor = def.color;
    skillBannerT = 2.0;

    shockwaves.add(
      ShockwaveFx(x: p.x, y: p.y, maxRadius: 80, color: def.color, dur: 0.4),
    );
    AudioService.instance.levelUp();

    if (def.isUlt) {
      _castUlt(p.id);
      return;
    }

    if (p.id == 'bell') {
      shockwaves.add(
        ShockwaveFx(
          x: px,
          y: py,
          maxRadius: 330,
          color: const Color(0xFFCDAFFF),
          dur: 0.65,
        ),
      );
      _triggerShake(0.32, 5.5);
      AudioService.instance.boom();
      for (final f in List<BattleFoe>.from(foes)) {
        if (!f.dormant && !f.dead) _damageFoe(f, 95, false);
      }
      if (boss != null) _damageBoss(320, false);
    } else {
      buffs[p.id] = def.dur;
    }
  }

  void _castUlt(String id) {
    store.totalUltsCast++;
    store.addTaskProgress('ults', 1);
    final def = kPowerups[id]!;
    floats.add(
      FloatingText(
        x: px,
        y: py - 48,
        text: store.tr(def.name).toUpperCase(),
        color: def.color,
        large: true,
        dur: 1.4,
      ),
    );

    if (id == 'void') {
      activeUlts.add(
        ActiveUlt(
          kind: 'void',
          x: (px + 36).clamp(120.0, GameConst.worldW - 120.0),
          y: (py - 28).clamp(220.0, GameConst.worldH - 120.0),
          dur: 2.8,
        ),
      );
      _triggerShake(0.30, 4);
    } else if (id == 'meteor') {
      activeUlts.add(
        ActiveUlt(kind: 'meteor_spawner', x: px, y: py, dur: 1.7),
      );
    } else if (id == 'nova') {
      shockwaves.add(
        ShockwaveFx(
          x: px,
          y: py,
          maxRadius: 330,
          color: const Color(0xFF8FE4FF),
          dur: 0.72,
          filled: true,
        ),
      );
      for (final f in List<BattleFoe>.from(foes)) {
        if (!f.dead && _dist(f.x, f.y, px, py) < 330) {
          f.slowT = math.max(f.slowT, 4.5);
          f.slowFactor = 0.45;
          _damageFoe(f, 60, false);
        }
      }
      if (boss != null && _dist(boss!.x, boss!.y, px, py) < 340) {
        _damageBoss(90, false);
      }
      _triggerShake(0.30, 3.5);
      AudioService.instance.wave();
    } else if (id == 'blades') {
      activeUlts.add(ActiveUlt(kind: 'blades', x: px, y: py, dur: 3.4));
    }
  }

  void _stepUlts(double dt) {
    for (int i = activeUlts.length - 1; i >= 0; i--) {
      final u = activeUlts[i];
      u.t += dt;
      if (u.kind == 'void') {
        const rr = 180.0;
        for (final f in List<BattleFoe>.from(foes)) {
          if (f.dead) continue;
          final dx = u.x - f.x;
          final dy = u.y - f.y;
          final d = math.sqrt(dx * dx + dy * dy);
          if (d < rr && d > 1) {
            final pull = math.min(280.0, 60.0 + d * 1.4);
            f.x += dx / d * pull * dt;
            f.y += dy / d * pull * dt;
          }
        }
        if (boss != null) {
          final dx = u.x - boss!.x;
          final dy = u.y - boss!.y;
          final d = math.sqrt(dx * dx + dy * dy);
          if (d < rr && d > 1) {
            boss!.x += dx / d * 90 * dt;
            boss!.y += dy / d * 90 * dt;
          }
        }
        u.tick -= dt;
        if (u.tick <= 0) {
          u.tick = 0.22;
          for (final f in List<BattleFoe>.from(foes)) {
            if (!f.dead && _dist(f.x, f.y, u.x, u.y) < rr) {
              _damageFoe(f, 22, false);
            }
          }
          if (boss != null && _dist(boss!.x, boss!.y, u.x, u.y) < rr) {
            _damageBoss(34, false);
          }
        }
        if (u.t >= u.dur) {
          shockwaves.add(
            ShockwaveFx(
              x: u.x,
              y: u.y,
              maxRadius: 210,
              color: const Color(0xFFB18CFF),
              dur: 0.6,
              filled: true,
            ),
          );
          for (final f in List<BattleFoe>.from(foes)) {
            if (!f.dead && _dist(f.x, f.y, u.x, u.y) < 210) {
              _damageFoe(f, 180, true);
            }
          }
          if (boss != null && _dist(boss!.x, boss!.y, u.x, u.y) < 220) {
            _damageBoss(260, true);
          }
          _triggerShake(0.42, 7.5);
          AudioService.instance.boom();
          activeUlts.removeAt(i);
        }
      } else if (u.kind == 'blades') {
        u.x = px;
        u.y = py;
        u.tick -= dt;
        if (u.tick <= 0) {
          u.tick = 0.25;
          for (final f in List<BattleFoe>.from(foes)) {
            if (!f.dead && _dist(f.x, f.y, px, py) < 130) {
              _damageFoe(f, 26, false);
            }
          }
          if (boss != null && _dist(boss!.x, boss!.y, px, py) < 140) {
            _damageBoss(40, false);
          }
        }
        if (u.t >= u.dur) activeUlts.removeAt(i);
      } else if (u.kind == 'meteor_spawner') {
        u.tick -= dt;
        if (u.tick <= 0 && u.spawned < 8) {
          u.tick = 0.19;
          u.spawned++;
          final a = _rng.nextDouble() * math.pi * 2;
          final r = _rnd(40, 310);
          meteors.add(
            FallingMeteor(
              targetX: (px + math.cos(a) * r)
                  .clamp(60.0, GameConst.worldW - 60.0),
              targetY: (py + math.sin(a) * r)
                  .clamp(180.0, GameConst.worldH - 60.0),
            ),
          );
        }
        if (u.spawned >= 8) activeUlts.removeAt(i);
      }
    }

    for (int i = meteors.length - 1; i >= 0; i--) {
      final m = meteors[i];
      m.t += dt;
      if (m.t >= m.dur) {
        meteors.removeAt(i);
        shockwaves.add(
          ShockwaveFx(
            x: m.targetX,
            y: m.targetY,
            maxRadius: 120,
            color: const Color(0xFFFF8A3A),
            dur: 0.5,
            filled: true,
          ),
        );
        for (int k = 0; k < 10; k++) {
          final a = _rng.nextDouble() * math.pi * 2;
          sparks.add(
            SparkParticle(
              x: m.targetX,
              y: m.targetY,
              vx: math.cos(a) * _rnd(60, 150),
              vy: math.sin(a) * _rnd(60, 150),
              color: const Color(0xFFFFB24A),
              size: _rnd(3.5, 6.5),
              dur: 0.5,
            ),
          );
        }
        for (final f in List<BattleFoe>.from(foes)) {
          if (!f.dead && _dist(f.x, f.y, m.targetX, m.targetY) < 118) {
            _damageFoe(f, 120, true);
          }
        }
        if (boss != null &&
            _dist(boss!.x, boss!.y, m.targetX, m.targetY) < 130) {
          _damageBoss(150, true);
        }
        _triggerShake(0.24, 5);
        AudioService.instance.boom();
      }
    }
  }

  void _stepBombs(double dt) {
    for (int i = bombs.length - 1; i >= 0; i--) {
      final b = bombs[i];
      b.t += dt;
      if (b.t < b.fuse) continue;
      bombs.removeAt(i);
      shockwaves.add(
        ShockwaveFx(
          x: b.x,
          y: b.y,
          maxRadius: b.radius,
          color: const Color(0xFFFFAA50),
          dur: 0.48,
          filled: true,
        ),
      );
      _triggerShake(0.20, 4);
      AudioService.instance.boom();
      for (final f in List<BattleFoe>.from(foes)) {
        if (!f.dormant && !f.dead && _dist(f.x, f.y, b.x, b.y) < b.radius) {
          _damageFoe(f, b.dmg, false);
        }
      }
      if (boss != null && _dist(boss!.x, boss!.y, b.x, b.y) < b.radius + 30) {
        _damageBoss(b.dmg, false);
      }
    }
  }

  void _stepVisualEffects(double dt) {
    for (int i = shockwaves.length - 1; i >= 0; i--) {
      shockwaves[i].t += dt;
      if (shockwaves[i].t >= shockwaves[i].dur) shockwaves.removeAt(i);
    }
    for (int i = fanWaves.length - 1; i >= 0; i--) {
      fanWaves[i].t += dt;
      if (fanWaves[i].t >= fanWaves[i].dur) fanWaves.removeAt(i);
    }
    for (int i = sparks.length - 1; i >= 0; i--) {
      final s = sparks[i];
      s.t += dt;
      s.x += s.vx * dt;
      s.y += s.vy * dt;
      s.vx *= 0.94;
      s.vy *= 0.94;
      if (s.t >= s.dur) sparks.removeAt(i);
    }
    for (int i = afterimages.length - 1; i >= 0; i--) {
      afterimages[i].t += dt;
      if (afterimages[i].t >= afterimages[i].dur) afterimages.removeAt(i);
    }
    for (int i = floats.length - 1; i >= 0; i--) {
      floats[i].t += dt;
      if (floats[i].t >= floats[i].dur) floats.removeAt(i);
    }
  }

  // ==================== WAVES, SPAWNING & CARDS ====================

  void _startWave() {
    phase = 'fight';
    spawnT = 0;
    if (wave == 10) {
      spawnLeft = 0;
      quota = 0;
      _spawnBoss();
    } else {
      quota = wave == 1 ? 10 : math.min(12 + wave * 4, 40);
      waveKills = 0;
      spawnLeft = wave == 1 ? 6 : 8 + wave;
      _topUpDormant();
    }
  }

  void _spawnBoss() {
    final L = levelDef;
    boss = BattleBoss(
      x: px.clamp(200.0, GameConst.worldW - 200.0),
      y: (py - 250).clamp(200.0, GameConst.worldH - 300.0),
      hp: L.bossHp,
      hpMax: L.bossHp,
      spd: 62.0 + (level - 1) * 2.0,
      dmg: L.bossDmg,
    );
    AudioService.instance.bossWarn();
    onToast?.call(store.tr('THE BIG BAD WOLF'));
    notifyListeners();
  }

  void _spawnActiveFoe() {
    final roll = _rng.nextDouble();
    String kind;
    if (wave >= 9 && roll < 0.16) {
      kind = 'caster';
    } else if (wave >= 6 && roll >= 0.16 && roll < 0.30) {
      kind = 'swift';
    } else {
      kind = _pick(levelDef.pool);
    }

    const m = 86.0;
    final l0 = camX - m;
    final r0 = camX + GameConst.designW + m;
    final t0 = camY - m;
    final b0 = camY + GameConst.designH + m;
    final edge = _ri(0, 3);
    double x, y;
    if (edge == 0) {
      x = _rnd(l0, r0);
      y = t0;
    } else if (edge == 1) {
      x = r0;
      y = _rnd(t0, b0);
    } else if (edge == 2) {
      x = _rnd(l0, r0);
      y = b0;
    } else {
      x = l0;
      y = _rnd(t0, b0);
    }
    _makeFoe(
      kind,
      x.clamp(40.0, GameConst.worldW - 40.0),
      y.clamp(140.0, GameConst.worldH - 40.0),
      dormant: false,
    );
  }

  void _makeFoe(String kind, double x, double y, {required bool dormant}) {
    final t = kFoeDefs[kind]!;
    final hpVal = t.hp * foeHpMul(wave, level);
    final initFlip = shouldFlipSprite(kind, px - x);
    final foe = BattleFoe(
      kind: kind,
      stripKey: t.stripKey,
      x: x,
      y: y,
      hp: hpVal,
      hpMax: hpVal,
      spd: t.spd * foeSpdMul(wave, level),
      dmg: math.max(1, (t.dmg * foeDmgMul(wave, level)).round()).toDouble(),
      r: t.r,
      size: t.size,
      ranged: t.ranged,
      swift: t.swift,
      shotRange: t.shotRange,
      keepDist: t.keepDist,
      fireCd: t.fireCd,
      shotSpd: t.shotSpd,
      dormant: dormant,
      wakeT: _rnd(24, 40),
      fireT: _rnd(0.7, 1.9),
      walkPhase: _rng.nextDouble() * math.pi * 2,
      gaitMul: _rnd(0.92, 1.08),
      popT: dormant ? 0.0 : 0.28,
    )
      ..flip = initFlip
      ..flipScale = initFlip ? -1.0 : 1.0
      ..animT = _rng.nextDouble() * 4.0;
    foes.add(foe);
  }

  void _topUpDormant() {
    int have = foes.where((f) => f.dormant).length;
    int guard = 0;
    while (have < GameConst.dormantTarget &&
        foes.length < GameConst.maxFoesOnMap &&
        guard++ < 70) {
      final x = _rnd(70, GameConst.worldW - 70);
      final y = _rnd(190, GameConst.worldH - 70);
      if (_dist(x, y, px, py) < 175) continue;
      bool ok = true;
      for (final f in foes) {
        if (_dist(f.x, f.y, x, y) < 64) {
          ok = false;
          break;
        }
      }
      if (!ok) continue;
      _makeFoe(_pick(levelDef.pool), x, y, dormant: true);
      have++;
    }
  }

  void _wakeFoe(BattleFoe f) {
    if (!f.dormant) return;
    f.dormant = false;
    f.wasDormant = true;
    f.wakeRingT = 0.45;
    f.popT = 0.34;
    for (int i = 0; i < 4; i++) {
      final a = _rng.nextDouble() * math.pi * 2;
      sparks.add(
        SparkParticle(
          x: f.x,
          y: f.y - 6,
          vx: math.cos(a) * _rnd(25, 65),
          vy: math.sin(a) * _rnd(15, 40) - 18,
          color: const Color(0xCCC48CFF),
          size: _rnd(3.0, 5.0),
          dur: 0.34,
        ),
      );
    }
  }

  void _onWaveCleared() {
    store.addTaskProgress('waves', 1);
    hp = math.min(hpMax, hp + (hpMax * 0.12).round());
    final mustStop = wave >= 10 || wave == 4 || wave == 9;
    AudioService.instance.wave();

    if (!mustStop) {
      phase = 'wave_float_wait';
      phaseTimer = 0.9;
      waveFloatTitle = '${store.tr('WAVE')} $wave ${store.tr('COMPLETE')}';
      waveFloatSub =
          '$gold ${store.tr('gold collected ·')} $kills ${store.tr('wolves down')}';
      waveFloatT = 1.4;
      notifyListeners();
      return;
    }

    phase = 'done';
    paused = true;
    modal = BattleModalState.waveBanner;
    notifyListeners();
  }

  void _afterWave() {
    if (wave >= 10) {
      _endRun(true);
      return;
    }
    wave++;
    if (wave == 2 && ally1Type == null) {
      paused = true;
      modal = BattleModalState.allyRecruit;
      notifyListeners();
      return;
    }
    if (wave == 5 || wave == 10) {
      paused = true;
      modal = BattleModalState.waveChoice;
      notifyListeners();
      return;
    }
    _resumeNextWave();
  }

  void _resumeNextWave() {
    paused = false;
    modal = BattleModalState.none;
    _startWave();
    notifyListeners();
  }

  void _openUpgradeCards({
    required bool thenResumeWave,
    required bool withCompanion,
  }) {
    cardsThenResumeWave = thenResumeWave;
    cardsWithCompanion = withCompanion;
    _populateOfferedCards(withCompanion: withCompanion);
    if (offeredCards.isEmpty) {
      if (thenResumeWave) _resumeNextWave();
      return;
    }
    paused = true;
    modal = BattleModalState.upgradeCards;
    AudioService.instance.levelUp();
    notifyListeners();
  }

  void _populateOfferedCards({required bool withCompanion}) {
    final all = withCompanion ? [...kRunCards, ...kWaveCards] : [...kRunCards];
    final pool = all.where((c) {
      final st = c.isWaveCard ? waveCards : cards;
      return (st[c.id] ?? 0) < 5;
    }).toList();
    pool.shuffle(_rng);
    offeredCards = pool.take(3).toList();
  }

  void _applyCard(CardDef c) {
    final map = c.isWaveCard ? waveCards : cards;
    map[c.id] = (map[c.id] ?? 0) + 1;
    if (c.id == 'hp') {
      final oldMax = hpMax;
      hpMax = (oldMax * (1 + cardValue('hp', map['hp']) / 100.0))
          .round()
          .toDouble();
      hp = math.min(hpMax, hp + (hpMax - oldMax));
      displayHp = hp;
    }
  }

  void _spawnFieldChest() {
    Offset best = Offset(px + 160, py);
    double bestD = -1;
    for (int t = 0; t < 14; t++) {
      final a = _rng.nextDouble() * math.pi * 2;
      final r = _rnd(140, 230);
      final cx = (px + math.cos(a) * r)
          .clamp(camX + 52, camX + GameConst.designW - 52);
      final cy = (py + math.sin(a) * r)
          .clamp(camY + 170, camY + GameConst.designH - 72);
      double d = 9999;
      for (final h in chestHistory) {
        d = math.min(d, _dist(h.dx, h.dy, cx, cy));
      }
      if (d > bestD) {
        bestD = d;
        best = Offset(cx, cy);
      }
      if (d > 340) break;
    }
    chestHistory.add(best);
    if (chestHistory.length > 3) chestHistory.removeAt(0);
    chests.add(MapChest(x: best.dx, y: best.dy, isGemChest: false));
  }

  void _spawnGemChest() {
    final a = _rng.nextDouble() * math.pi * 2;
    final r = _rnd(120, 190);
    final x = (px + math.cos(a) * r)
        .clamp(camX + 56, camX + GameConst.designW - 56);
    final y = (py + math.sin(a) * r)
        .clamp(camY + 190, camY + GameConst.designH - 92);
    chests.add(MapChest(x: x, y: y, isGemChest: true));
  }

  void _dropCoins(double x, double y, int count) {
    for (int i = 0; i < count; i++) {
      coins.add(
        CoinDrop(
          x: x + _rnd(-12, 12),
          y: y + _rnd(-12, 12),
          vx: _rnd(-52, 52),
          vy: _rnd(-52, 52),
        ),
      );
    }
  }

  void _dropGems(double x, double y, int total) {
    final n = _ri(6, 9);
    final each = math.max(1, (total / n).round());
    final base = math.atan2(y - py, x - px);
    for (int i = 0; i < n; i++) {
      final a = base + _rnd(-1.1, 1.1);
      final sp = _rnd(95, 195);
      gemDrops.add(
        GemDrop(
          x: x,
          y: y,
          vx: math.cos(a) * sp,
          vy: math.sin(a) * sp,
          value: each,
        ),
      );
    }
  }

  void _spawnPuffBurst(double x, double y) {
    for (int i = 0; i < 4; i++) {
      final a = _rng.nextDouble() * math.pi * 2;
      sparks.add(
        SparkParticle(
          x: x,
          y: y,
          vx: math.cos(a) * _rnd(35, 85),
          vy: math.sin(a) * _rnd(35, 85),
          color: const Color(0xEEFFFFFF),
          size: _rnd(3, 5.5),
          dur: 0.24,
        ),
      );
    }
  }

  void _triggerShake(double dur, double amp) {
    shakeT = math.max(shakeT, dur);
    shakeAmp = math.max(shakeAmp, amp);
  }

  void _nextTutorialStep() {
    tutStep++;
    tutAutoT = 0;
    if (tutStep >= 3) {
      tutStep = -1;
      store.tutorialDone = true;
      store.save();
    }
    notifyListeners();
  }

  void _endRun(bool isWin) {
    if (over) return;
    over = true;
    won = isWin;
    paused = true;
    modal = BattleModalState.result;

    final L = levelDef;
    final gems = (kills * 0.25).round() + (isWin ? L.rewardGems : 0);
    int chestAward = 0;
    if (isWin) {
      store.cleared[level - 1] = true;
      if (level == 1) store.ally2Unlocked = true;
      chestAward = 1;
      store.chests['wood'] = (store.chests['wood'] ?? 0) + 1;
    }

    lastResultGems = gems;
    lastResultChests = chestAward;
    lastResultStars = isWin ? 3 : (wave >= 6 ? 2 : 1);

    store.addGems(gems, 'Run reward', notify: false);
    store.runs++;
    if (kills > store.bestKills) store.bestKills = kills;
    final clearedWave = isWin ? 10 : math.max(0, wave - 1);
    if (clearedWave > store.bestWave) store.bestWave = clearedWave;
    store.addTaskProgress('runs', 1);
    store.setTaskMax('level', lvl);
    store.setTaskMax('rush', kills);
    store.save();
    store.notifyListeners();

    AudioService.instance.wave();
    notifyListeners();
  }

  double _rnd(double a, double b) => a + _rng.nextDouble() * (b - a);
  int _ri(int a, int b) => a + _rng.nextInt(b - a + 1);
  T _pick<T>(List<T> list) => list[_rng.nextInt(list.length)];
  double _dist(double x1, double y1, double x2, double y2) =>
      math.sqrt((x1 - x2) * (x1 - x2) + (y1 - y2) * (y1 - y2));
}
