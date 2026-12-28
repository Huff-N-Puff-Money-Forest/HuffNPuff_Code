import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/audio_service.dart';
import 'game_constants.dart';
import 'i18n.dart';

class GemLogEntry {
  final int timestampMs;
  final int amount;
  final String reason;

  const GemLogEntry({
    required this.timestampMs,
    required this.amount,
    required this.reason,
  });

  Map<String, dynamic> toJson() => {'t': timestampMs, 'n': amount, 'r': reason};

  factory GemLogEntry.fromJson(Map<String, dynamic> m) => GemLogEntry(
        timestampMs: (m['t'] as num?)?.toInt() ?? 0,
        amount: (m['n'] as num?)?.toInt() ?? 0,
        reason: (m['r'] as String?) ?? 'Reward',
      );
}

class GearBonus {
  final int hp;
  final int armor;
  final int atk;
  final int spd;
  final int crit;
  final int steal;
  final int rArmor;

  const GearBonus({
    this.hp = 0,
    this.armor = 0,
    this.atk = 0,
    this.spd = 0,
    this.crit = 0,
    this.steal = 0,
    this.rArmor = 0,
  });
}

/// Persistent offline single-player save state & reactive ChangeNotifier store.
class GameStore extends ChangeNotifier {
  static const String _saveKey = 'hnp_money_forest_flutter_v1';

  String name = 'Huff';
  int avatarIndex = 0;
  int gems = 60;
  int trial = 0; // 0..14
  Map<String, int> gust = {
    'split': 0,
    'pierce': 0,
    'ember': 0,
    'frost': 0,
    'poison': 0,
  };
  Map<String, int> chests = {'wood': 0, 'silver': 0, 'gold': 0};
  String taskDay = '';
  Map<String, int> taskProg = {};
  Map<String, bool> taskClaimed = {};
  List<bool> cleared = List<bool>.filled(kLevels.length, false);
  int bestWave = 0;
  int runs = 0;
  int kills = 0;
  int bosses = 0;
  int bestLevel = 0;
  int bestKills = 0;
  Map<String, int> gear = {
    'helm': 0,
    'chest': 0,
    'glove': 0,
    'boot': 0,
    'neck': 0,
    'ring': 0,
    'cloak': 0,
  };
  Map<String, int> achLv = {};
  int totalCoinsPicked = 0;
  int totalUltsCast = 0;
  int totalFieldChests = 0;
  List<GemLogEntry> gemLog = [];
  bool ally2Unlocked = false;
  bool tutorialDone = false;
  String dailyGiftDay = '';

  // Settings
  bool sfx = true;
  bool music = true;
  bool haptic = true;
  String lang = 'en';

  SharedPreferences? _prefs;
  final math.Random _rng = math.Random();

  String tr(String key) => GameI18n.tr(lang, key);

  String get todayKey {
    final d = DateTime.now();
    return '${d.year}-${d.month}-${d.day}';
  }

  Future<void> load() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      final raw = _prefs!.getString(_saveKey);
      if (raw != null && raw.isNotEmpty) {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        _applyFromMap(map);
      }
    } catch (_) {
      _resetFields();
    }
    ensureTaskDay();
    AudioService.instance.updateSettings(
      sfx: sfx,
      music: music,
      haptic: haptic,
    );
    notifyListeners();
  }

  void _resetFields() {
    name = 'Huff';
    avatarIndex = 0;
    gems = 60;
    trial = 0;
    gust = {'split': 0, 'pierce': 0, 'ember': 0, 'frost': 0, 'poison': 0};
    chests = {'wood': 0, 'silver': 0, 'gold': 0};
    taskDay = todayKey;
    taskProg = {};
    taskClaimed = {};
    cleared = List<bool>.filled(kLevels.length, false);
    bestWave = 0;
    runs = 0;
    kills = 0;
    bosses = 0;
    bestLevel = 0;
    bestKills = 0;
    gear = {
      'helm': 0,
      'chest': 0,
      'glove': 0,
      'boot': 0,
      'neck': 0,
      'ring': 0,
      'cloak': 0,
    };
    achLv = {};
    totalCoinsPicked = 0;
    totalUltsCast = 0;
    totalFieldChests = 0;
    gemLog = [];
    ally2Unlocked = false;
    tutorialDone = false;
    dailyGiftDay = '';
    sfx = true;
    music = true;
    haptic = true;
    lang = 'en';
  }

  void _applyFromMap(Map<String, dynamic> m) {
    _resetFields();
    name = (m['name'] as String?)?.trim().isNotEmpty == true
        ? (m['name'] as String).trim()
        : 'Huff';
    avatarIndex = ((m['av'] as num?)?.toInt() ?? 0).clamp(0, kAvatarAssets.length - 1);
    gems = math.max(0, (m['gems'] as num?)?.toInt() ?? 60);
    trial = ((m['trial'] as num?)?.toInt() ?? 0).clamp(0, 14);
    if (m['gust'] is Map) {
      for (final entry in (m['gust'] as Map).entries) {
        if (gust.containsKey(entry.key)) {
          gust[entry.key.toString()] =
              ((entry.value as num?)?.toInt() ?? 0).clamp(0, 5);
        }
      }
    }
    if (m['chests'] is Map) {
      for (final entry in (m['chests'] as Map).entries) {
        if (chests.containsKey(entry.key)) {
          chests[entry.key.toString()] =
              math.max(0, (entry.value as num?)?.toInt() ?? 0);
        }
      }
    }
    if (m['tasks'] is Map) {
      final t = m['tasks'] as Map;
      taskDay = (t['day'] as String?) ?? '';
      if (t['prog'] is Map) {
        for (final e in (t['prog'] as Map).entries) {
          taskProg[e.key.toString()] = (e.value as num?)?.toInt() ?? 0;
        }
      }
      if (t['claimed'] is Map) {
        for (final e in (t['claimed'] as Map).entries) {
          taskClaimed[e.key.toString()] = e.value == true;
        }
      }
    }
    if (m['cleared'] is List) {
      final list = m['cleared'] as List;
      for (int i = 0; i < cleared.length && i < list.length; i++) {
        cleared[i] = list[i] == true;
      }
    }
    bestWave = (m['bestWave'] as num?)?.toInt() ?? 0;
    runs = (m['runs'] as num?)?.toInt() ?? 0;
    kills = (m['kills'] as num?)?.toInt() ?? 0;
    bosses = (m['bosses'] as num?)?.toInt() ?? 0;
    bestLevel = (m['bestLevel'] as num?)?.toInt() ?? 0;
    bestKills = (m['bestKills'] as num?)?.toInt() ?? 0;
    if (m['gear'] is Map) {
      for (final e in (m['gear'] as Map).entries) {
        if (gear.containsKey(e.key)) {
          gear[e.key.toString()] = ((e.value as num?)?.toInt() ?? 0).clamp(0, 3);
        }
      }
    }
    if (m['achLv'] is Map) {
      for (final e in (m['achLv'] as Map).entries) {
        achLv[e.key.toString()] = math.max(0, (e.value as num?)?.toInt() ?? 0);
      }
    }
    if (m['stats'] is Map) {
      final st = m['stats'] as Map;
      totalCoinsPicked = (st['coins'] as num?)?.toInt() ?? 0;
      totalUltsCast = (st['ults'] as num?)?.toInt() ?? 0;
      totalFieldChests = (st['chests'] as num?)?.toInt() ?? 0;
    }
    if (m['gemLog'] is List) {
      gemLog = (m['gemLog'] as List)
          .whereType<Map>()
          .map((e) => GemLogEntry.fromJson(Map<String, dynamic>.from(e)))
          .take(60)
          .toList();
    }
    ally2Unlocked = m['ally2'] == true;
    tutorialDone = m['tut'] == true;
    dailyGiftDay = (m['dailyGiftDay'] as String?) ?? '';
    if (m['settings'] is Map) {
      final s = m['settings'] as Map;
      sfx = s['sfx'] != false;
      music = s['music'] != false;
      haptic = s['haptic'] != false;
      final savedLang = (s['lang'] as String?) ?? 'en';
      lang = GameI18n.supportedLangs.any((e) => e.$1 == savedLang)
          ? savedLang
          : 'en';
    }
  }

  Future<void> save() async {
    try {
      _prefs ??= await SharedPreferences.getInstance();
      final map = {
        'name': name,
        'av': avatarIndex,
        'gems': gems,
        'trial': trial,
        'gust': gust,
        'chests': chests,
        'tasks': {'day': taskDay, 'prog': taskProg, 'claimed': taskClaimed},
        'cleared': cleared,
        'bestWave': bestWave,
        'runs': runs,
        'kills': kills,
        'bosses': bosses,
        'bestLevel': bestLevel,
        'bestKills': bestKills,
        'gear': gear,
        'achLv': achLv,
        'stats': {
          'coins': totalCoinsPicked,
          'ults': totalUltsCast,
          'chests': totalFieldChests,
        },
        'gemLog': gemLog.map((e) => e.toJson()).toList(),
        'ally2': ally2Unlocked,
        'tut': tutorialDone,
        'dailyGiftDay': dailyGiftDay,
        'settings': {'sfx': sfx, 'music': music, 'haptic': haptic, 'lang': lang},
      };
      await _prefs!.setString(_saveKey, jsonEncode(map));
    } catch (_) {}
  }

  Future<void> resetAll() async {
    final keepLang = lang;
    _resetFields();
    lang = keepLang;
    await save();
    AudioService.instance.updateSettings(sfx: sfx, music: music, haptic: haptic);
    notifyListeners();
  }

  // ---------- Currency ----------

  void addGems(int amount, String reason, {bool notify = true}) {
    if (amount <= 0) return;
    gems += amount;
    gemLog.insert(
      0,
      GemLogEntry(
        timestampMs: DateTime.now().millisecondsSinceEpoch,
        amount: amount,
        reason: reason,
      ),
    );
    if (gemLog.length > 60) gemLog.removeRange(60, gemLog.length);
    save();
    if (notify) notifyListeners();
  }

  bool spendGems(int amount, String reason) {
    if (gems < amount) return false;
    gems -= amount;
    gemLog.insert(
      0,
      GemLogEntry(
        timestampMs: DateTime.now().millisecondsSinceEpoch,
        amount: -amount,
        reason: reason,
      ),
    );
    if (gemLog.length > 60) gemLog.removeRange(60, gemLog.length);
    save();
    notifyListeners();
    return true;
  }

  bool get canClaimDailyGift => dailyGiftDay != todayKey;

  bool claimDailyGift() {
    if (!canClaimDailyGift) return false;
    dailyGiftDay = todayKey;
    addGems(10, 'Daily Forest Gift');
    return true;
  }

  // ---------- Profile & Settings ----------

  void setAvatar(int idx) {
    avatarIndex = idx.clamp(0, kAvatarAssets.length - 1);
    save();
    notifyListeners();
  }

  void setName(String newName) {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    name = trimmed.length > 16 ? trimmed.substring(0, 16) : trimmed;
    save();
    notifyListeners();
  }

  void toggleSetting(String key) {
    if (key == 'sfx') sfx = !sfx;
    if (key == 'music') music = !music;
    if (key == 'haptic') haptic = !haptic;
    AudioService.instance.updateSettings(sfx: sfx, music: music, haptic: haptic);
    save();
    notifyListeners();
  }

  void setLanguage(String code) {
    lang = GameI18n.supportedLangs.any((e) => e.$1 == code) ? code : 'en';
    save();
    notifyListeners();
  }

  // ---------- Trials & Workshop & Chests ----------

  bool upgradeTrial() {
    if (trial >= 14) return false;
    final cost = trialCostFor(trial);
    if (!spendGems(cost, '${tr('Trials')} ${trialRankLabel(trial + 1, tr)}')) {
      return false;
    }
    trial++;
    save();
    notifyListeners();
    return true;
  }

  bool upgradeGust(String id) {
    final lv = gust[id] ?? 0;
    if (lv >= 5) return false;
    final def = gustDefById(id);
    final cost = def.costForLevel(lv);
    if (!spendGems(cost, '${tr('Wind Workshop')} · ${tr(def.name)}')) {
      return false;
    }
    gust[id] = lv + 1;
    save();
    notifyListeners();
    return true;
  }

  List<String> grantRandomWindLevels(int count) {
    final granted = <String>[];
    for (int i = 0; i < count; i++) {
      final pool = kGustDefs.where((g) => (gust[g.id] ?? 0) < 5).toList();
      if (pool.isEmpty) {
        granted.add('MAX');
        break;
      }
      final picked = pool[_rng.nextInt(pool.length)];
      gust[picked.id] = (gust[picked.id] ?? 0) + 1;
      granted.add('${tr(picked.name)} Lv.${gust[picked.id]}');
    }
    save();
    notifyListeners();
    return granted;
  }

  ({List<String> runes, int bonusGems})? buyChest(ChestDef def) {
    if (!spendGems(def.cost, '${tr('Chests')} · ${tr(def.name)}')) {
      return null;
    }
    final runeCount = def.minRunes +
        (def.maxRunes > def.minRunes
            ? _rng.nextInt(def.maxRunes - def.minRunes + 1)
            : 0);
    final runes = grantRandomWindLevels(runeCount);
    final bonusGem = def.minGem +
        (def.maxGem > def.minGem ? _rng.nextInt(def.maxGem - def.minGem + 1) : 0);
    if (bonusGem > 0) {
      addGems(bonusGem, 'Chest Opened');
    }
    return (runes: runes, bonusGems: bonusGem);
  }

  List<String>? openBagChest(String key) {
    final have = chests[key] ?? 0;
    if (have <= 0) return null;
    chests[key] = have - 1;
    final n = key == 'wood' ? 1 : (key == 'silver' ? 2 : 3);
    return grantRandomWindLevels(n);
  }

  int get totalBagChests =>
      (chests['wood'] ?? 0) + (chests['silver'] ?? 0) + (chests['gold'] ?? 0);

  // ---------- Gear ----------

  GearBonus get gearBonus {
    int hp = 0, armor = 0, atk = 0, spd = 0, crit = 0, steal = 0, rArmor = 0;
    for (final slot in kGearSlots) {
      final rar = gear[slot.id] ?? 0;
      if (rar <= 0) continue;
      final v = slot.vals[(rar - 1).clamp(0, 2)];
      switch (slot.stat) {
        case 'hp':
          hp += v;
          break;
        case 'armor':
          armor += v;
          break;
        case 'atk':
          atk += v;
          break;
        case 'spd':
          spd += v;
          break;
        case 'crit':
          crit += v;
          break;
        case 'steal':
          steal += v;
          break;
        case 'rArmor':
          rArmor += v;
          break;
      }
    }
    return GearBonus(
      hp: hp,
      armor: armor,
      atk: atk,
      spd: spd,
      crit: crit,
      steal: steal,
      rArmor: rArmor,
    );
  }

  ({String slotId, int rarity, int duplicateGems}) rollGearDrop() {
    final slot = kGearSlots[_rng.nextInt(kGearSlots.length)];
    final roll = _rng.nextDouble();
    final rar = roll < 0.55 ? 1 : (roll < 0.88 ? 2 : 3);
    final cur = gear[slot.id] ?? 0;
    if (rar > cur) {
      gear[slot.id] = rar;
      save();
      notifyListeners();
      return (slotId: slot.id, rarity: rar, duplicateGems: 0);
    } else {
      final gem = 6 + rar * 4;
      addGems(gem, 'Duplicate gear');
      return (slotId: slot.id, rarity: rar, duplicateGems: gem);
    }
  }

  // ---------- Daily Tasks ----------

  void ensureTaskDay() {
    if (taskDay != todayKey) {
      taskDay = todayKey;
      taskProg = {};
      taskClaimed = {};
    }
  }

  void addTaskProgress(String id, int delta, {bool persist = false}) {
    ensureTaskDay();
    taskProg[id] = (taskProg[id] ?? 0) + delta;
    if (persist) {
      save();
      notifyListeners();
    }
  }

  void setTaskMax(String id, int value) {
    ensureTaskDay();
    if ((taskProg[id] ?? 0) < value) {
      taskProg[id] = value;
    }
  }

  int taskProgress(String id) {
    ensureTaskDay();
    return taskProg[id] ?? 0;
  }

  bool isTaskClaimed(String id) {
    ensureTaskDay();
    return taskClaimed[id] == true;
  }

  bool isTaskReady(TaskDef d) =>
      taskProgress(d.id) >= d.max && !isTaskClaimed(d.id);

  int claimTask(TaskDef d) {
    ensureTaskDay();
    if (!isTaskReady(d)) return 0;
    taskClaimed[d.id] = true;
    addGems(d.gem, 'Daily Tasks');
    return d.gem;
  }

  int get readyTaskCount => kTaskDefs.where(isTaskReady).length;

  // ---------- Achievements ----------

  int achValue(AchDef a) {
    switch (a.stat) {
      case 'cleared':
        return cleared.where((c) => c).length;
      case 'bestLevel':
        return bestLevel;
      case 'bestKills':
        return bestKills;
      case 'coins':
        return totalCoinsPicked;
      case 'ults':
        return totalUltsCast;
      case 'gearCount':
        return kGearSlots.where((g) => (gear[g.id] ?? 0) > 0).length;
      case 'epicGear':
        return kGearSlots.where((g) => (gear[g.id] ?? 0) >= 3).length;
      case 'kills':
        return kills;
      case 'bosses':
        return bosses;
      case 'runs':
        return runs;
      default:
        return 0;
    }
  }

  int achReached(AchDef a) {
    final v = achValue(a);
    int n = 0;
    for (final t in a.tiers) {
      if (v >= t) n++;
    }
    return n;
  }

  int achClaimed(AchDef a) => achLv[a.id] ?? 0;
  int achReadyLevels(AchDef a) => math.max(0, achReached(a) - achClaimed(a));

  int get readyAchCount => kAchDefs.where((a) => achReadyLevels(a) > 0).length;

  int get totalAchTiers => kAchDefs.fold(0, (s, a) => s + a.tiers.length);
  int get claimedAchTiers => kAchDefs.fold(0, (s, a) => s + achClaimed(a));

  int claimAchievement(AchDef a) {
    final ready = achReadyLevels(a);
    if (ready <= 0) return 0;
    final start = achClaimed(a);
    int sum = 0;
    for (int i = 0; i < ready; i++) {
      sum += a.gems[start + i];
    }
    achLv[a.id] = start + ready;
    addGems(sum, a.name);
    return sum;
  }
}
