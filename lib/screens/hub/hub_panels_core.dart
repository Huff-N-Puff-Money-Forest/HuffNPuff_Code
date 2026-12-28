import 'package:material_ui/material_ui.dart';
import '../../data/game_constants.dart';
import '../../data/save_state.dart';
import '../../services/audio_service.dart';
import '../../theme/game_theme.dart';
import '../../widgets/game_button.dart';
import '../../widgets/parchment_dialog.dart';
import '../../widgets/rank_up_overlay.dart';
import '../../widgets/toast_overlay.dart';

/// Core progression panels: Profile, Trials, Wind Workshop, Chests, Levels.
class HubCorePanels {
  // ---------------- PROFILE ----------------
  static void showProfile(BuildContext context, GameStore store) {
    showParchmentDialog(
      context: context,
      title: store.tr('Profile'),
      bodyBuilder: (ctx) => ListenableBuilder(
        listenable: store,
        builder: (_, _) {
          final tr = store.tr;
          final st = trialStatsFor(store.trial);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 66,
                    height: 66,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF2B1C12),
                      border: Border.all(color: GameTheme.goldMid, width: 3),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.25),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: Image.asset(
                        'assets/images/${kAvatarAssets[store.avatarIndex]}',
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                store.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                  color: GameTheme.inkDark,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            GestureDetector(
                              onTap: () => _editNickname(ctx, store),
                              child: Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: GameTheme.woodBorder.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(
                                  Icons.edit_rounded,
                                  size: 14,
                                  color: GameTheme.woodBorder,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          tr('Offline Adventurer'),
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: GameTheme.inkMuted,
                          ),
                        ),
                        Text(
                          tr('Progress saved locally on this device'),
                          style: TextStyle(
                            fontSize: 10.5,
                            color: GameTheme.inkMuted.withValues(alpha: 0.8),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              SectionHeader(tr('Adventurer')),
              _statTable([
                (tr('Trials rank'), trialRankLabel(store.trial, tr)),
                (tr('Max HP'), '${st.hp}'),
                (tr('Armor'), '${st.armor}'),
                (tr('Ranged Armor'), '${st.rArmor}'),
                (tr('Attack'), '${st.atk}'),
                (tr('Attack interval'), '${st.attackInterval.toStringAsFixed(2)}s'),
              ]),
              SectionHeader(tr('Record')),
              _statTable([
                (tr('Runs'), '${store.runs}'),
                (tr('Best wave'), '${store.bestWave}'),
                (tr('Wolves defeated'), '${store.kills}'),
                (tr('Bosses defeated'), '${store.bosses}'),
                (tr('Diamonds'), formatCompact(store.gems)),
              ]),
              SectionHeader(tr('Avatar')),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: List.generate(kAvatarAssets.length, (i) {
                  final selected = store.avatarIndex == i;
                  return GestureDetector(
                    onTap: () {
                      AudioService.instance.tap();
                      store.setAvatar(i);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      width: 64,
                      height: 64,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: selected
                            ? const Color(0xFFE7F9E2)
                            : GameTheme.parchmentTile,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: selected
                              ? GameTheme.greenMid
                              : const Color(0xFFC9A46E),
                          width: selected ? 3 : 1.6,
                        ),
                      ),
                      child: Image.asset(
                        'assets/images/${kAvatarAssets[i]}',
                        fit: BoxFit.contain,
                      ),
                    ),
                  );
                }),
              ),
            ],
          );
        },
      ),
      footerBuilder: (ctx) => GameButton(
        label: store.tr('Done'),
        onTap: () => Navigator.of(ctx).pop(),
      ),
    );
  }

  static void _editNickname(BuildContext context, GameStore store) {
    final ctrl = TextEditingController(text: store.name);
    showParchmentDialog(
      context: context,
      title: store.tr('Edit Name'),
      bodyBuilder: (_) => TextField(
        controller: ctrl,
        maxLength: 16,
        autofocus: true,
        style: const TextStyle(
          color: GameTheme.inkDark,
          fontWeight: FontWeight.w800,
        ),
        decoration: InputDecoration(
          labelText: store.tr('Nickname'),
          filled: true,
          fillColor: Colors.white.withValues(alpha: 0.72),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: GameTheme.woodBorder),
          ),
        ),
      ),
      footerBuilder: (ctx) => Row(
        children: [
          Expanded(
            child: GameButton(
              label: store.tr('Cancel'),
              style: GameButtonStyle.ghost,
              height: 44,
              fontSize: 13,
              onTap: () => Navigator.of(ctx).pop(),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: GameButton(
              label: store.tr('Save'),
              style: GameButtonStyle.green,
              height: 44,
              fontSize: 13,
              onTap: () {
                store.setName(ctrl.text);
                Navigator.of(ctx).pop();
              },
            ),
          ),
        ],
      ),
    );
  }

  // ---------------- HUFF TRIALS ----------------
  static void showTrials(
    BuildContext context,
    GameStore store, {
    Rect? gemHoleRect,
  }) {
    final flashNotifier = ValueNotifier<bool>(false);
    showParchmentDialog(
      context: context,
      title: store.tr('Huff Trials'),
      gemHoleRect: gemHoleRect,
      bodyBuilder: (ctx) => ListenableBuilder(
        listenable: Listenable.merge([store, flashNotifier]),
        builder: (_, _) {
          final tr = store.tr;
          final idx = store.trial;
          final st = trialStatsFor(idx);
          final nx = idx < 14 ? trialStatsFor(idx + 1) : null;
          final flash = flashNotifier.value;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        trialRankLabel(idx, tr),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: GameTheme.inkDark,
                        ),
                      ),
                      Text(
                        '${tr('Rank')} ${idx + 1} ${tr('of 15')}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: GameTheme.inkMuted,
                        ),
                      ),
                    ],
                  ),
                  FantasyPill.gold(tr(kTrialTiers[idx ~/ 3]).toUpperCase()),
                ],
              ),
              const SizedBox(height: 10),
              _compareTable(
                headers: [tr('Stat'), tr('Current'), tr('Next')],
                flashNext: flash,
                rows: [
                  [tr('Max HP'), '${st.hp}', nx != null ? '${nx.hp}' : '—'],
                  [tr('Armor'), '${st.armor}', nx != null ? '${nx.armor}' : '—'],
                  [
                    tr('Ranged Armor'),
                    '${st.rArmor}',
                    nx != null ? '${nx.rArmor}' : '—',
                  ],
                  [tr('Attack'), '${st.atk}', nx != null ? '${nx.atk}' : '—'],
                  [
                    tr('Attack interval'),
                    '${st.attackInterval.toStringAsFixed(2)}s',
                    nx != null ? '${nx.attackInterval.toStringAsFixed(2)}s' : '—',
                  ],
                ],
              ),
              SectionHeader(tr('Ladder')),
              ...List.generate(kTrialTiers.length, (i) {
                final start = i * 3;
                final state = idx >= start + 3
                    ? 'done'
                    : (idx >= start ? 'now' : 'lock');
                return ParchmentTile(
                  opacity: state == 'lock' ? 0.56 : 1.0,
                  backgroundColor: state == 'done'
                      ? const Color(0xFFE9F7E4)
                      : (state == 'now'
                          ? const Color(0xFFFFF5D2)
                          : GameTheme.parchmentTile),
                  borderColor: state == 'done'
                      ? GameTheme.greenMid
                      : (state == 'now' ? GameTheme.goldMid : null),
                  leading: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: state == 'done'
                          ? GameTheme.greenMid
                          : (state == 'now'
                              ? GameTheme.goldMid
                              : const Color(0xFFB59F82)),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      state == 'done'
                          ? Icons.check_rounded
                          : (state == 'now'
                              ? Icons.play_arrow_rounded
                              : Icons.lock_rounded),
                      color: state == 'now' ? GameTheme.woodDark : Colors.white,
                      size: 19,
                    ),
                  ),
                  trailing: state == 'now'
                      ? FantasyPill.gold(tr('NOW'))
                      : null,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr(kTrialTiers[i]),
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w900,
                          color: GameTheme.inkDark,
                        ),
                      ),
                      Text(
                        state == 'done'
                            ? tr('Complete')
                            : (state == 'now'
                                ? '${tr('In progress')} · ${kRoman[idx % 3]}/III'
                                : tr('Unlock previous tier')),
                        style: const TextStyle(
                          fontSize: 11,
                          color: GameTheme.inkMuted,
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          );
        },
      ),
      footerBuilder: (ctx) => ListenableBuilder(
        listenable: store,
        builder: (_, _) {
          final tr = store.tr;
          if (store.trial >= 14) {
            return GameButton(
              label: tr('Maxed'),
              onTap: () => Navigator.of(ctx).pop(),
            );
          }
          final cost = trialCostFor(store.trial);
          return GameButton(
            label: '${tr('Upgrade')} · $cost',
            style: GameButtonStyle.green,
            trailing: Image.asset(
              'assets/images/icon_diamond.png',
              width: 18,
              height: 18,
            ),
            onTap: () async {
              if (store.gems < cost) {
                GameToast.show(
                  ctx,
                  tr('Not enough diamonds'),
                  icon: Icons.diamond_rounded,
                );
                return;
              }
              if (store.upgradeTrial()) {
                await showRankUpCelebration(
                  context: ctx,
                  rankName: trialRankLabel(store.trial, tr),
                  subtitle: tr('RANK UP'),
                );
                flashNotifier.value = true;
                Future<void>.delayed(const Duration(milliseconds: 700), () {
                  flashNotifier.value = false;
                });
              }
            },
          );
        },
      ),
    );
  }

  // ---------------- WIND WORKSHOP ----------------
  static void showWorkshop(
    BuildContext context,
    GameStore store, {
    Rect? gemHoleRect,
  }) {
    showParchmentDialog(
      context: context,
      title: store.tr('Wind Workshop'),
      gemHoleRect: gemHoleRect,
      bodyBuilder: (ctx) => ListenableBuilder(
        listenable: store,
        builder: (_, _) {
          final tr = store.tr;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tr('Upgrade the puff itself. Each level is permanent.'),
                style: const TextStyle(fontSize: 12, color: GameTheme.inkMuted),
              ),
              const SizedBox(height: 10),
              ...kGustDefs.map((g) {
                final lv = store.gust[g.id] ?? 0;
                final cur = g.valueAt(lv);
                final cost = g.costForLevel(lv);
                return ParchmentTile(
                  leading: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: g.color.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: g.color.withValues(alpha: 0.7),
                        width: 1.5,
                      ),
                    ),
                    child: Icon(g.icon, color: g.color, size: 22),
                  ),
                  trailing: lv < 5
                      ? GameButton(
                          label: '$cost',
                          expand: false,
                          height: 36,
                          fontSize: 12,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          style: store.gems >= cost
                              ? GameButtonStyle.green
                              : GameButtonStyle.ghost,
                          trailing: Image.asset(
                            'assets/images/icon_diamond.png',
                            width: 14,
                            height: 14,
                          ),
                          onTap: () {
                            if (store.gems < cost) {
                              GameToast.show(ctx, tr('Not enough diamonds'));
                              return;
                            }
                            if (store.upgradeGust(g.id)) {
                              AudioService.instance.levelUp();
                            }
                          },
                        )
                      : FantasyPill.green('MAX'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              tr(g.name),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                                color: GameTheme.inkDark,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Lv.$lv/5',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFFC47A0E),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${tr(g.desc)}${lv > 0 ? ' · $cur${g.unit}' : ''}',
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: GameTheme.inkMuted,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: List.generate(
                          5,
                          (i) => Container(
                            width: 18,
                            height: 4.5,
                            margin: const EdgeInsets.only(right: 4),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(3),
                              color: i < lv
                                  ? g.color
                                  : GameTheme.woodBorder.withValues(alpha: 0.18),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          );
        },
      ),
      footerBuilder: (ctx) => GameButton(
        label: store.tr('Done'),
        onTap: () => Navigator.of(ctx).pop(),
      ),
    );
  }

  // ---------------- CHESTS ----------------
  static void showChests(
    BuildContext context,
    GameStore store, {
    Rect? gemHoleRect,
  }) {
    showParchmentDialog(
      context: context,
      title: store.tr('Chests'),
      gemHoleRect: gemHoleRect,
      bodyBuilder: (ctx) => ListenableBuilder(
        listenable: store,
        builder: (_, _) {
          final tr = store.tr;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tr('Diamonds open chests. Each chest grants free Wind Workshop levels.'),
                style: const TextStyle(fontSize: 12, color: GameTheme.inkMuted),
              ),
              const SizedBox(height: 10),
              ...kChestDefs.map((c) {
                return ParchmentTile(
                  leading: Image.asset(
                    'assets/images/${c.img}',
                    width: 48,
                    height: 48,
                  ),
                  trailing: GameButton(
                    label: '${c.cost}',
                    expand: false,
                    height: 36,
                    fontSize: 12,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    style: store.gems >= c.cost
                        ? GameButtonStyle.gold
                        : GameButtonStyle.ghost,
                    trailing: Image.asset(
                      'assets/images/icon_diamond.png',
                      width: 14,
                      height: 14,
                    ),
                    onTap: () {
                      if (store.gems < c.cost) {
                        GameToast.show(ctx, tr('Not enough diamonds'));
                        return;
                      }
                      final res = store.buyChest(c);
                      if (res != null) {
                        AudioService.instance.chest();
                        _showChestReward(ctx, store, c.img, res.runes, res.bonusGems);
                      }
                    },
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr(c.name),
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w900,
                          color: GameTheme.inkDark,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '+${c.minRunes} ${tr('wind level')} · ${c.minGem}–${c.maxGem} 💎',
                        style: const TextStyle(
                          fontSize: 11,
                          color: GameTheme.inkMuted,
                        ),
                      ),
                    ],
                  ),
                );
              }),
              if (store.totalBagChests > 0) ...[
                SectionHeader(tr('In your bag')),
                Row(
                  children: ['wood', 'silver', 'gold']
                      .where((k) => (store.chests[k] ?? 0) > 0)
                      .map((k) {
                    final n = store.chests[k] ?? 0;
                    return Expanded(
                      child: GestureDetector(
                        onTap: () {
                          final runes = store.openBagChest(k);
                          if (runes != null) {
                            AudioService.instance.chest();
                            _showChestReward(
                              ctx,
                              store,
                              'chest_$k.png',
                              runes,
                              0,
                            );
                          }
                        },
                        child: Container(
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.symmetric(
                            vertical: 10,
                            horizontal: 8,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF4D1),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: GameTheme.goldMid,
                              width: 2,
                            ),
                          ),
                          child: Column(
                            children: [
                              Image.asset(
                                'assets/images/chest_$k.png',
                                width: 46,
                                height: 46,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'OPEN ×$n',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                  color: GameTheme.woodDark,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ],
          );
        },
      ),
      footerBuilder: (ctx) => GameButton(
        label: store.tr('Done'),
        onTap: () => Navigator.of(ctx).pop(),
      ),
    );
  }

  static void _showChestReward(
    BuildContext context,
    GameStore store,
    String img,
    List<String> runes,
    int bonusGems,
  ) {
    showParchmentDialog(
      context: context,
      title: store.tr('Chest Opened'),
      bodyBuilder: (_) => Column(
        children: [
          Image.asset('assets/images/$img', width: 112, height: 112),
          const SizedBox(height: 10),
          ...runes.map(
            (r) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Text(
                r,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: GameTheme.inkDark,
                ),
              ),
            ),
          ),
          if (bonusGems > 0) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Image.asset(
                  'assets/images/icon_diamond.png',
                  width: 24,
                  height: 24,
                ),
                const SizedBox(width: 6),
                Text(
                  '+$bonusGems',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: GameTheme.blueBot,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
      footerBuilder: (ctx) => GameButton(
        label: store.tr('Collect'),
        style: GameButtonStyle.green,
        onTap: () => Navigator.of(ctx).pop(),
      ),
    );
  }

  // ---------------- LEVELS ----------------
  static void showLevels(
    BuildContext context,
    GameStore store, {
    required void Function(int levelNumber) onStartLevel,
  }) {
    showParchmentDialog(
      context: context,
      title: store.tr('Adventure'),
      bodyBuilder: (ctx) => ListenableBuilder(
        listenable: store,
        builder: (_, _) {
          final tr = store.tr;
          return Column(
            children: kLevels.map((lvl) {
              final cleared = store.cleared[lvl.n - 1];
              final locked = lvl.n > 1 && !store.cleared[lvl.n - 2];
              final uniqueMobs = lvl.pool.toSet().take(3).toList();
              return ParchmentTile(
                opacity: locked ? 0.52 : 1.0,
                borderColor: cleared
                    ? GameTheme.greenMid
                    : (!locked ? GameTheme.goldMid : null),
                leading: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: locked
                          ? const [Color(0xFF9C8A76), Color(0xFF756554)]
                          : (lvl.night
                              ? const [Color(0xFF3E5998), Color(0xFF1F2E5C)]
                              : const [GameTheme.goldTop, GameTheme.goldBot]),
                    ),
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: GameTheme.woodDark.withValues(alpha: 0.45),
                      width: 1.5,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '${lvl.n}',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: lvl.night || locked
                          ? Colors.white
                          : GameTheme.woodDark,
                    ),
                  ),
                ),
                trailing: locked
                    ? FantasyPill.red(tr('LOCKED'))
                    : GameButton(
                        label: tr(cleared ? 'REPLAY' : 'BATTLE!'),
                        expand: false,
                        height: 36,
                        fontSize: 11.5,
                        padding: const EdgeInsets.symmetric(horizontal: 11),
                        style: cleared
                            ? GameButtonStyle.blue
                            : GameButtonStyle.green,
                        onTap: () {
                          Navigator.of(ctx).pop();
                          onStartLevel(lvl.n);
                        },
                      ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            tr(lvl.name),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w900,
                              color: GameTheme.inkDark,
                            ),
                          ),
                        ),
                        if (cleared) ...[
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.verified_rounded,
                            size: 14,
                            color: GameTheme.greenMid,
                          ),
                        ],
                      ],
                    ),
                    Text(
                      '${tr(lvl.sub)} · ${tr('10 waves + boss')}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: GameTheme.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        ...uniqueMobs.map(
                          (k) => Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: Image.asset(
                              'assets/images/${kFoeDefs[k]!.img}',
                              width: 22,
                              height: 22,
                            ),
                          ),
                        ),
                        Image.asset(
                          'assets/images/boss_wolf.png',
                          width: 24,
                          height: 24,
                        ),
                        const Spacer(),
                        Image.asset(
                          'assets/images/icon_diamond.png',
                          width: 13,
                          height: 13,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '+${lvl.rewardGems}',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            color: GameTheme.blueBot,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }).toList(),
          );
        },
      ),
      footerBuilder: (ctx) => GameButton(
        label: store.tr('Back'),
        onTap: () => Navigator.of(ctx).pop(),
      ),
    );
  }

  // ---------- Helpers ----------
  static Widget _statTable(List<(String, String)> rows) {
    return Container(
      decoration: BoxDecoration(
        color: GameTheme.parchmentTile,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFD2AE76)),
      ),
      child: Column(
        children: List.generate(rows.length, (i) {
          final r = rows[i];
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              border: i == 0
                  ? null
                  : Border(
                      top: BorderSide(
                        color: GameTheme.woodBorder.withValues(alpha: 0.14),
                      ),
                    ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  r.$1,
                  style: const TextStyle(
                    fontSize: 12,
                    color: GameTheme.inkMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  r.$2,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: GameTheme.inkDark,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }

  static Widget _compareTable({
    required List<String> headers,
    required List<List<String>> rows,
    required bool flashNext,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: GameTheme.parchmentTile,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFD2AE76)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: GameTheme.woodBorder.withValues(alpha: 0.10),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(11),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 5,
                  child: Text(
                    headers[0],
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: GameTheme.inkMuted,
                    ),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    headers[1],
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: GameTheme.inkMuted,
                    ),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    headers[2],
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: GameTheme.greenBot,
                    ),
                  ),
                ),
              ],
            ),
          ),
          ...rows.map(
            (r) => AnimatedContainer(
              duration: const Duration(milliseconds: 280),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6.5),
              decoration: BoxDecoration(
                color: flashNext
                    ? GameTheme.greenTop.withValues(alpha: 0.35)
                    : Colors.transparent,
                border: Border(
                  top: BorderSide(
                    color: GameTheme.woodBorder.withValues(alpha: 0.12),
                  ),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: Text(
                      r[0],
                      style: const TextStyle(
                        fontSize: 12,
                        color: GameTheme.inkMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text(
                      r[1],
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: GameTheme.inkDark,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text(
                      r[2],
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: GameTheme.greenBot,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
