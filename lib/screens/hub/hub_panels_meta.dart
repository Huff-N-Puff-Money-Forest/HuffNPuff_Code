import 'package:material_ui/material_ui.dart';
import '../../data/game_constants.dart';
import '../../data/i18n.dart';
import '../../data/save_state.dart';
import '../../services/audio_service.dart';
import '../../theme/game_theme.dart';
import '../../widgets/game_button.dart';
import '../../widgets/legal_webview_page.dart';
import '../../widgets/parchment_dialog.dart';
import '../../widgets/toast_overlay.dart';

/// Meta & system panels: Tasks, Gear, Achievements, Gem Vault, Help, Settings.
class HubMetaPanels {
  // ---------------- DAILY TASKS ----------------
  static void showTasks(
    BuildContext context,
    GameStore store, {
    Rect? gemHoleRect,
  }) {
    store.ensureTaskDay();
    showParchmentDialog(
      context: context,
      title: store.tr('Daily Tasks'),
      gemHoleRect: gemHoleRect,
      bodyBuilder: (ctx) => ListenableBuilder(
        listenable: store,
        builder: (_, _) {
          final tr = store.tr;
          final sorted = List<TaskDef>.from(kTaskDefs)
            ..sort((a, b) {
              int rank(TaskDef d) {
                if (store.isTaskClaimed(d.id)) return 2;
                return store.taskProgress(d.id) >= d.max ? 0 : 1;
              }

              final r = rank(a).compareTo(rank(b));
              return r != 0 ? r : kTaskDefs.indexOf(a).compareTo(kTaskDefs.indexOf(b));
            });
          final doneN = kTaskDefs.where((d) => store.isTaskClaimed(d.id)).length;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tr('Resets every day at midnight. Claim each task for diamonds.'),
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: GameTheme.inkMuted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FantasyPill.gold('$doneN / ${kTaskDefs.length}'),
                ],
              ),
              const SizedBox(height: 10),
              ...sorted.map((d) {
                final cur = store.taskProgress(d.id).clamp(0, d.max);
                final claimed = store.isTaskClaimed(d.id);
                final ok = cur >= d.max;
                final pct = (cur / d.max).clamp(0.0, 1.0);
                return ParchmentTile(
                  opacity: claimed ? 0.56 : 1.0,
                  borderColor: (ok && !claimed) ? GameTheme.greenMid : null,
                  backgroundColor: (ok && !claimed)
                      ? const Color(0xFFEAF9E6)
                      : GameTheme.parchmentTile,
                  leading: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: GameTheme.woodBorder.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(d.icon, color: GameTheme.woodBorder, size: 20),
                  ),
                  trailing: claimed
                      ? FantasyPill.green(tr('DONE'))
                      : (ok
                          ? GameButton(
                              label: '+${d.gem}',
                              expand: false,
                              height: 34,
                              fontSize: 11.5,
                              padding: const EdgeInsets.symmetric(horizontal: 9),
                              style: GameButtonStyle.green,
                              trailing: Image.asset(
                                'assets/images/icon_diamond.png',
                                width: 13,
                                height: 13,
                              ),
                              onTap: () {
                                final got = store.claimTask(d);
                                if (got > 0) {
                                  AudioService.instance.levelUp();
                                  GameToast.show(ctx, '+$got 💎');
                                }
                              },
                            )
                          : Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: GameTheme.woodBorder.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.lock_outline_rounded,
                                size: 17,
                                color: GameTheme.inkMuted,
                              ),
                            )),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr(d.title),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w900,
                          color: GameTheme.inkDark,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$cur / ${d.max}',
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: GameTheme.inkMuted,
                        ),
                      ),
                      const SizedBox(height: 5),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: pct,
                          minHeight: 6,
                          backgroundColor:
                              GameTheme.woodBorder.withValues(alpha: 0.18),
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            GameTheme.greenMid,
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

  // ---------------- GEAR ----------------
  static void showGear(BuildContext context, GameStore store) {
    showParchmentDialog(
      context: context,
      title: store.tr('Gear'),
      bodyBuilder: (ctx) => ListenableBuilder(
        listenable: store,
        builder: (_, _) {
          final tr = store.tr;
          final gb = store.gearBonus;
          Widget slotCell(String id) {
            final g = gearSlotById(id);
            final rar = store.gear[g.id] ?? 0;
            final valTxt = rar > 0 ? '+${g.vals[rar - 1]}${g.unit}' : '—';
            final col = GameTheme.rarityColor(rar);
            return Opacity(
              opacity: rar > 0 ? 1.0 : 0.62,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
                decoration: BoxDecoration(
                  color: GameTheme.rarityBg(rar),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: col,
                    width: rar > 0 ? 2.2 : 1.4,
                  ),
                  boxShadow: rar >= 2
                      ? [
                          BoxShadow(
                            color: col.withValues(alpha: 0.25),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Column(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: col.withValues(alpha: 0.18),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(g.icon, color: col, size: 19),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      tr(g.name),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        color: GameTheme.inkDark,
                      ),
                    ),
                    Text(
                      rar > 0 ? tr(kGearRarities[rar - 1]) : tr('Empty'),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: col,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${tr(g.desc)} $valTxt',
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 9.5,
                        color: GameTheme.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          final bonusPairs = [
            (tr('Max HP'), '+${gb.hp}%'),
            (tr('Armor'), '+${gb.armor}'),
            (tr('Attack'), '+${gb.atk}%'),
            (tr('Move Speed'), '+${gb.spd}%'),
            (tr('Crit Rate'), '+${gb.crit}%'),
            (tr('Lifesteal'), '+${gb.steal}%'),
            (tr('Ranged Armor'), '+${gb.rArmor}'),
          ];

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tr('Gear is earned from Big Bad Wolves and is permanent.'),
                style: const TextStyle(fontSize: 11.5, color: GameTheme.inkMuted),
              ),
              const SizedBox(height: 10),
              // Row 1: Helmet centered
              Row(
                children: [
                  const Expanded(child: SizedBox()),
                  const SizedBox(width: 8),
                  Expanded(child: slotCell('helm')),
                  const SizedBox(width: 8),
                  const Expanded(child: SizedBox()),
                ],
              ),
              const SizedBox(height: 8),
              // Row 2: Gloves / Chestplate / Ring
              Row(
                children: [
                  Expanded(child: slotCell('glove')),
                  const SizedBox(width: 8),
                  Expanded(child: slotCell('chest')),
                  const SizedBox(width: 8),
                  Expanded(child: slotCell('ring')),
                ],
              ),
              const SizedBox(height: 8),
              // Row 3: Cloak / Necklace / Boots
              Row(
                children: [
                  Expanded(child: slotCell('cloak')),
                  const SizedBox(width: 8),
                  Expanded(child: slotCell('neck')),
                  const SizedBox(width: 8),
                  Expanded(child: slotCell('boot')),
                ],
              ),
              SectionHeader(tr('Total bonus')),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: bonusPairs
                    .map(
                      (p) => Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: GameTheme.parchmentTile,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFD2AE76)),
                        ),
                        child: Text(
                          '${p.$1}: ${p.$2}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: GameTheme.inkDark,
                          ),
                        ),
                      ),
                    )
                    .toList(),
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

  // ---------------- ACHIEVEMENTS ----------------
  static void showAchievements(
    BuildContext context,
    GameStore store, {
    Rect? gemHoleRect,
  }) {
    showParchmentDialog(
      context: context,
      title: store.tr('Achievements'),
      gemHoleRect: gemHoleRect,
      bodyBuilder: (ctx) => ListenableBuilder(
        listenable: store,
        builder: (_, _) {
          final tr = store.tr;
          int rankOf(AchDef a) {
            final done = store.achClaimed(a);
            final reached = store.achReached(a);
            if (reached > done) return 0;
            if (done >= a.tiers.length) return 2;
            return 1;
          }

          final sections = [
            (0, 'Ready to claim'),
            (1, 'In progress'),
            (2, 'Completed'),
          ];

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tr('Every track has multiple levels. Claim each level for diamonds.'),
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: GameTheme.inkMuted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FantasyPill.gold(
                    '${store.claimedAchTiers} / ${store.totalAchTiers}',
                  ),
                ],
              ),
              ...sections.expand((sec) {
                final list = kAchDefs.where((a) => rankOf(a) == sec.$1).toList();
                if (list.isEmpty) return <Widget>[];
                return [
                  SectionHeader(tr(sec.$2)),
                  ...list.map((a) {
                    final v = store.achValue(a);
                    final done = store.achClaimed(a);
                    final reached = store.achReached(a);
                    final maxN = a.tiers.length;
                    final isMax = done >= maxN;
                    final nextIdx = done.clamp(0, maxN - 1);
                    final nextNeed = a.tiers[nextIdx];
                    final prevNeed = nextIdx > 0 ? a.tiers[nextIdx - 1] : 0;
                    final ready = reached > done;
                    final pct = isMax
                        ? 1.0
                        : ((v - prevNeed) /
                                (nextNeed - prevNeed).clamp(1, 999999))
                            .clamp(0.0, 1.0);
                    int readyGem = 0;
                    if (ready) {
                      for (int i = done; i < reached; i++) {
                        readyGem += a.gems[i];
                      }
                    }
                    final desc = tr(a.desc).replaceAll('{n}', '$nextNeed');
                    return ParchmentTile(
                      opacity: isMax ? 0.56 : 1.0,
                      borderColor: ready ? GameTheme.greenMid : null,
                      backgroundColor: ready
                          ? const Color(0xFFEAF9E6)
                          : GameTheme.parchmentTile,
                      leading: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: GameTheme.goldMid.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(a.icon, color: GameTheme.woodBorder, size: 20),
                      ),
                      trailing: isMax
                          ? FantasyPill.green('MAX')
                          : (ready
                              ? GameButton(
                                  label: '+$readyGem',
                                  expand: false,
                                  height: 34,
                                  fontSize: 11.5,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                  ),
                                  style: GameButtonStyle.green,
                                  trailing: Image.asset(
                                    'assets/images/icon_diamond.png',
                                    width: 13,
                                    height: 13,
                                  ),
                                  onTap: () {
                                    final sum = store.claimAchievement(a);
                                    if (sum > 0) {
                                      AudioService.instance.levelUp();
                                      GameToast.show(ctx, '+$sum 💎');
                                    }
                                  },
                                )
                              : Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: GameTheme.woodBorder
                                        .withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Icon(
                                    Icons.lock_outline_rounded,
                                    size: 17,
                                    color: GameTheme.inkMuted,
                                  ),
                                )),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  tr(a.name),
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w900,
                                    color: GameTheme.inkDark,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                '${tr('Lv')} $done/$maxN',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFFC47A0E),
                                ),
                              ),
                            ],
                          ),
                          Text(
                            isMax ? tr('All levels claimed') : desc,
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: GameTheme.inkMuted,
                            ),
                          ),
                          const SizedBox(height: 5),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: pct,
                              minHeight: 6,
                              backgroundColor:
                                  GameTheme.woodBorder.withValues(alpha: 0.18),
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                GameTheme.goldMid,
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isMax ? '$v' : '${v.clamp(0, nextNeed)} / $nextNeed',
                            style: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              color: GameTheme.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ];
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

  // ---------------- GEM VAULT (Offline Treasury, no ads/IAP) ----------------
  static void showTreasury(
    BuildContext context,
    GameStore store, {
    Rect? gemHoleRect,
  }) {
    showParchmentDialog(
      context: context,
      title: store.tr('Gem Vault'),
      gemHoleRect: gemHoleRect,
      bodyBuilder: (ctx) => ListenableBuilder(
        listenable: store,
        builder: (_, _) {
          final tr = store.tr;
          final log = store.gemLog.take(12).toList();
          final canGift = store.canClaimDailyGift;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Diamond balance hero card
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [GameTheme.blueMid, GameTheme.blueBot],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: GameTheme.blueLip, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: GameTheme.blueBot.withValues(alpha: 0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Image.asset(
                      'assets/images/icon_diamond.png',
                      width: 44,
                      height: 44,
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          formatCompact(store.gems),
                          style: GameTheme.outlinedTitle(
                            size: 26,
                            fill: Colors.white,
                            stroke: GameTheme.blueLip,
                          ),
                        ),
                        Text(
                          tr('Diamonds'),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white.withValues(alpha: 0.88),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              SectionHeader(tr('Earn Diamonds')),
              // Daily free forest gift (replaces ad reward cleanly!)
              ParchmentTile(
                borderColor: canGift ? GameTheme.greenMid : null,
                backgroundColor: canGift
                    ? const Color(0xFFEAF9E6)
                    : GameTheme.parchmentTile,
                leading: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: GameTheme.goldMid.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    Icons.card_giftcard_rounded,
                    color: GameTheme.woodBorder,
                    size: 22,
                  ),
                ),
                trailing: canGift
                    ? GameButton(
                        label: tr('CLAIM +10'),
                        expand: false,
                        height: 34,
                        fontSize: 11,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        style: GameButtonStyle.green,
                        onTap: () {
                          if (store.claimDailyGift()) {
                            AudioService.instance.chest();
                            GameToast.show(ctx, '+10 💎');
                          }
                        },
                      )
                    : FantasyPill.green(tr('CLAIMED')),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Daily Forest Gift'),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        color: GameTheme.inkDark,
                      ),
                    ),
                    Text(
                      canGift
                          ? tr('+10 diamonds · free once per day')
                          : tr('Next gift tomorrow'),
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: GameTheme.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              ParchmentTile(
                leading: const Icon(
                  Icons.emoji_events_rounded,
                  color: GameTheme.woodBorder,
                ),
                trailing: FantasyPill.gold('+💎'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Achievements'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                        color: GameTheme.inkDark,
                      ),
                    ),
                    Text(
                      tr('Every level of every track pays diamonds'),
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: GameTheme.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              ParchmentTile(
                leading: const Icon(
                  Icons.assignment_rounded,
                  color: GameTheme.woodBorder,
                ),
                trailing: FantasyPill.gold('+💎'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Daily Tasks'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                        color: GameTheme.inkDark,
                      ),
                    ),
                    Text(
                      tr('Fresh tasks every day'),
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: GameTheme.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              SectionHeader(tr('Diamond History')),
              if (log.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    tr('No diamond activity yet'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      color: GameTheme.inkMuted,
                    ),
                  ),
                )
              else
                ...log.map((e) {
                  final plus = e.amount > 0;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 5),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: GameTheme.parchmentTile,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: GameTheme.woodBorder.withValues(alpha: 0.16),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 24,
                          height: 24,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: (plus
                                    ? GameTheme.greenMid
                                    : GameTheme.redMid)
                                .withValues(alpha: 0.18),
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            plus ? '+' : '-',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color:
                                  plus ? GameTheme.greenBot : GameTheme.redBot,
                            ),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tr(e.reason),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: GameTheme.inkDark,
                                ),
                              ),
                              Text(
                                _agoText(e.timestampMs, tr),
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: GameTheme.inkMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${plus ? '+' : ''}${e.amount}',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                            color: plus ? GameTheme.greenBot : GameTheme.redBot,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              const SizedBox(height: 6),
              Text(
                tr('All diamonds are earned purely through play.'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 10.5,
                  color: GameTheme.inkMuted.withValues(alpha: 0.8),
                ),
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

  static String _agoText(int tsMs, String Function(String) tr) {
    final diff = DateTime.now().millisecondsSinceEpoch - tsMs;
    if (diff < 60000) return tr('Just now');
    if (diff < 3600000) return '${diff ~/ 60000}m';
    if (diff < 86400000) return '${diff ~/ 3600000}h';
    final d = DateTime.fromMillisecondsSinceEpoch(tsMs);
    return '${d.month}-${d.day}';
  }

  // ---------------- HELP ----------------
  static void showHelp(BuildContext context, GameStore store) {
    final tr = store.tr;
    final items = [
      (
        Icons.touch_app_rounded,
        tr('Move'),
        tr('Drag anywhere on the field. A floating stick appears under your thumb.'),
      ),
      (
        Icons.air_rounded,
        tr('Attack'),
        tr('Huff blows automatically at the nearest wolf. You never tap to shoot.'),
      ),
      (
        Icons.monetization_on_rounded,
        tr('Gold'),
        tr('Wolves drop coins. Walk close to pull them in. Gold fills your upgrade bar during the run.'),
      ),
      (
        Icons.style_rounded,
        tr('Level up'),
        tr('Pick one of three cards to power up this run. You also get 1 free reroll per run.'),
      ),
      (
        Icons.waves_rounded,
        tr('Waves'),
        tr('Ten waves per level. Wave 5 and Wave 10 offer a Wave Reward. Wave 10 is the Big Bad Wolf.'),
      ),
      (
        Icons.groups_rounded,
        tr('Companions'),
        tr('Tap the round portrait on the right to summon your ally. It fights for a while, then rests.'),
      ),
      (
        Icons.auto_awesome_rounded,
        tr('Chests & Ults'),
        tr('Chests spawn on the field. Walk close to open one and grab the drop: buffs like Tornado, or ults like Void Vortex, Meteor Rain, Frost Nova and Blade Storm.'),
      ),
    ];

    showParchmentDialog(
      context: context,
      title: tr('How to Play'),
      bodyBuilder: (_) => Column(
        children: items
            .map(
              (it) => ParchmentTile(
                leading: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: GameTheme.goldMid.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(it.$1, color: GameTheme.woodBorder, size: 19),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      it.$2,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        color: GameTheme.inkDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      it.$3,
                      style: const TextStyle(
                        fontSize: 11.5,
                        height: 1.45,
                        color: GameTheme.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
            )
            .toList(),
      ),
      footerBuilder: (ctx) => GameButton(
        label: tr('Got it'),
        style: GameButtonStyle.green,
        onTap: () => Navigator.of(ctx).pop(),
      ),
    );
  }

  // ---------------- SETTINGS ----------------
  static void showSettings(BuildContext context, GameStore store) {
    showParchmentDialog(
      context: context,
      title: store.tr('Settings'),
      bodyBuilder: (ctx) => ListenableBuilder(
        listenable: store,
        builder: (_, _) {
          final tr = store.tr;
          Widget toggleRow(String key, String label, bool value, IconData icon) {
            return ParchmentTile(
              leading: Icon(icon, color: GameTheme.woodBorder, size: 20),
              trailing: GameButton(
                label: value ? 'ON' : 'OFF',
                expand: false,
                height: 32,
                fontSize: 11,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                style: value ? GameButtonStyle.green : GameButtonStyle.ghost,
                onTap: () => store.toggleSetting(key),
              ),
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  color: GameTheme.inkDark,
                ),
              ),
            );
          }

          final curLangLabel = GameI18n.supportedLangs
              .firstWhere(
                (l) => l.$1 == store.lang,
                orElse: () => GameI18n.supportedLangs.first,
              )
              .$2;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              toggleRow('sfx', tr('Sound effects'), store.sfx, Icons.volume_up_rounded),
              toggleRow('music', tr('Music'), store.music, Icons.music_note_rounded),
              toggleRow('haptic', tr('Haptics'), store.haptic, Icons.vibration_rounded),
              ParchmentTile(
                leading: const Icon(
                  Icons.language_rounded,
                  color: GameTheme.woodBorder,
                  size: 20,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          tr('Language'),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            color: GameTheme.inkDark,
                          ),
                        ),
                        Text(
                          curLangLabel,
                          style: const TextStyle(
                            fontSize: 11,
                            color: GameTheme.inkMuted,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: GameI18n.supportedLangs.map((l) {
                        final active = store.lang == l.$1;
                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(right: 5),
                            child: GameButton(
                              label: l.$1.toUpperCase(),
                              height: 30,
                              fontSize: 10.5,
                              padding: EdgeInsets.zero,
                              style: active
                                  ? GameButtonStyle.gold
                                  : GameButtonStyle.ghost,
                              onTap: () => store.setLanguage(l.$1),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              ParchmentTile(
                leading: const Icon(
                  Icons.info_outline_rounded,
                  color: GameTheme.woodBorder,
                  size: 20,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      tr('Version'),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        color: GameTheme.inkDark,
                      ),
                    ),
                    const Text(
                      GameConst.appVersion,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: GameTheme.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              SectionHeader(tr('Legal')),
              ParchmentTile(
                leading: const Icon(
                  Icons.privacy_tip_rounded,
                  color: GameTheme.woodBorder,
                  size: 20,
                ),
                trailing: const Icon(
                  Icons.chevron_right_rounded,
                  color: GameTheme.woodBorder,
                ),
                onTap: () {
                  Navigator.of(ctx).push(
                    MaterialPageRoute(
                      builder: (_) => LegalWebViewPage(
                        title: tr('Privacy Policy'),
                        remoteUrl: GameConst.privacyRemoteUrl,
                        localAssetPath: GameConst.privacyLocalAsset,
                        loadingLabel: tr('Loading…'),
                        offlineBadgeLabel: tr('Offline Copy'),
                      ),
                    ),
                  );
                },
                child: Text(
                  tr('Privacy Policy'),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: GameTheme.inkDark,
                  ),
                ),
              ),
              ParchmentTile(
                leading: const Icon(
                  Icons.support_agent_rounded,
                  color: GameTheme.woodBorder,
                  size: 20,
                ),
                trailing: const Icon(
                  Icons.chevron_right_rounded,
                  color: GameTheme.woodBorder,
                ),
                onTap: () {
                  Navigator.of(ctx).push(
                    MaterialPageRoute(
                      builder: (_) => LegalWebViewPage(
                        title: tr('Support'),
                        remoteUrl: GameConst.supportRemoteUrl,
                        localAssetPath: GameConst.supportLocalAsset,
                        loadingLabel: tr('Loading…'),
                        offlineBadgeLabel: tr('Offline Copy'),
                      ),
                    ),
                  );
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Support'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                        color: GameTheme.inkDark,
                      ),
                    ),
                    const Text(
                      GameConst.supportEmail,
                      style: TextStyle(
                        fontSize: 11,
                        color: GameTheme.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              SectionHeader(tr('Reset')),
              ParchmentTile(
                borderColor: GameTheme.redMid.withValues(alpha: 0.45),
                leading: const Icon(
                  Icons.delete_forever_rounded,
                  color: GameTheme.redBot,
                  size: 22,
                ),
                trailing: GameButton(
                  label: tr('Reset'),
                  expand: false,
                  height: 32,
                  fontSize: 11,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  style: GameButtonStyle.red,
                  onTap: () => _confirmReset(ctx, store),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Reset Save Data'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                        color: GameTheme.redBot,
                      ),
                    ),
                    Text(
                      tr('Erases all local progress on this device'),
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: GameTheme.inkMuted,
                      ),
                    ),
                  ],
                ),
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

  static void _confirmReset(BuildContext context, GameStore store) {
    final tr = store.tr;
    showParchmentDialog(
      context: context,
      title: tr('Reset Save?'),
      bodyBuilder: (_) => Text(
        tr('This removes the local save, gold, diamonds and all upgrades. There is no undo.'),
        style: const TextStyle(
          fontSize: 13,
          height: 1.5,
          color: GameTheme.inkDark,
        ),
      ),
      footerBuilder: (ctx) => Row(
        children: [
          Expanded(
            child: GameButton(
              label: tr('Cancel'),
              style: GameButtonStyle.ghost,
              height: 44,
              fontSize: 13,
              onTap: () => Navigator.of(ctx).pop(),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: GameButton(
              label: tr('Reset'),
              style: GameButtonStyle.red,
              height: 44,
              fontSize: 13,
              onTap: () async {
                await store.resetAll();
                if (ctx.mounted) {
                  Navigator.of(ctx).pop();
                  GameToast.show(ctx, tr('Reset'));
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}
