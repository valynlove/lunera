import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../l10n.dart';
import '../lock.dart';
import '../models.dart';
import '../profile.dart';
import '../repo.dart';
import '../schedule.dart';
import '../theme.dart';
import 'consultation_prep_page.dart';
import 'data_page.dart';
import 'guides_page.dart';
import 'history.dart';
import 'journal.dart';
import 'journey_timeline_page.dart';
import 'moments_page.dart';
import 'profile_page.dart';
import 'responsive.dart';
import 'sanctuary/companion_chat_page.dart';
import 'sanctuary/sanctuary_page.dart';
import 'sanctuary/workout_page.dart';
import 'security_page.dart';
import 'settings_page.dart';

/// Adaptive Obsidian Studio Hub for Lunera: balanced two-column tablet layout
/// with profile metrics, privacy/backup status, quick tools, 3x2 feature bento,
/// and Care & HRT Guides.
class MorePage extends ConsumerWidget {
  const MorePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.lunera;
    User? user;
    try {
      user = ref.watch(userProvider).valueOrNull ??
          FirebaseAuth.instance.currentUser;
    } catch (_) {
      user = null;
    }
    final username =
        (user?.displayName?.isNotEmpty ?? false) ? user!.displayName! : null;
    final displayName = ref.watch(displayNameProvider);

    final therapies = ref.watch(therapiesProvider).valueOrNull ?? <Therapy>[];
    final prefs = ref.watch(prefsProvider).valueOrNull ?? const Prefs();
    final logs = ref.watch(logsProvider).valueOrNull ?? <DoseLog>[];
    final syncState = ref.watch(syncStateProvider);

    void openPage(Widget page) {
      HapticFeedback.selectionClick();
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    }

    Widget bentoTile({
      required IconData icon,
      required String title,
      required String caption,
      required VoidCallback onTap,
      Color? accentColor,
    }) {
      final hasAccent = accentColor != null;
      return AppCard(
        padding: const EdgeInsets.all(16),
        radius: R.card,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: hasAccent
                        ? accentColor.withValues(alpha: 0.14)
                        : tokens.elevatedSurface,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: hasAccent
                          ? accentColor.withValues(alpha: 0.34)
                          : tokens.border,
                    ),
                  ),
                  child: Icon(
                    icon,
                    size: 18,
                    color: hasAccent ? accentColor : tokens.textPrimary,
                  ),
                ),
                Icon(
                  LucideIcons.arrowUpRight,
                  size: 15,
                  color: tokens.textSecondary.withValues(alpha: 0.65),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  caption,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.3,
                    color: tokens.textSecondary,
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    void openProfile() {
      HapticFeedback.lightImpact();
      Navigator.of(context).push(
        PageRouteBuilder<void>(
          pageBuilder: (context, _, __) => const ProfilePage(enableHero: false),
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
        ),
      );
    }

    final takenLogs = logs.where((l) => !l.skipped).toList();
    final starts = [
      ...takenLogs.map((l) => l.at),
      ...therapies.map((t) => t.start),
    ]..sort();
    final journeyLabel = starts.isEmpty
        ? '-'
        : '${daysBetween(starts.first, DateTime.now()).clamp(0, 99999)}d';
    final since30 = DateTime.now().subtract(const Duration(days: 30));
    final scheduledIds = {
      for (final t in therapies)
        if (!t.asNeeded) t.id,
    };
    final taken30 = takenLogs
        .where(
            (l) => l.at.isAfter(since30) && scheduledIds.contains(l.therapyId))
        .length;
    final skipped30 =
        logs.where((l) => l.skipped && l.at.isAfter(since30)).length;
    final missed30 = buildSlots(therapies, logs, prefs, back: 30, ahead: 0)
        .where((s) => s.status == 'overdue')
        .length;
    final total30 = taken30 + skipped30 + missed30;
    final adherenceLabel =
        total30 == 0 ? '-' : '${(taken30 * 100 / total30).round()}%';

    Widget profileStat(String value, String label) {
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tabular(TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: tokens.textPrimary,
                )),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w500,
                  color: tokens.textSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final heroCard = Padding(
      padding: const EdgeInsets.only(top: 4),
      child: GlassHeroCard(
        padding: const EdgeInsets.all(18),
        radius: R.modal,
        onTap: openProfile,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const UserAvatar(size: 52),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        displayName ?? appName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 17.5,
                          fontWeight: FontWeight.w700,
                          color: tokens.textPrimary,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        username != null
                            ? '@$username'
                            : (user?.email != null
                                ? user!.email!
                                : tr('Local Account')),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: tokens.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  flex: 2,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      color: tokens.elevatedSurface,
                      border: Border.all(color: tokens.border),
                    ),
                    child: Text(
                      tr('Edit Profile'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: tokens.textPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Divider(color: tokens.border, height: 1),
            const SizedBox(height: 14),
            Row(
              children: [
                profileStat(journeyLabel, tr('Journey')),
                Container(width: 1, height: 22, color: tokens.border),
                profileStat('${therapies.length}', tr('Therapies')),
                Container(width: 1, height: 22, color: tokens.border),
                profileStat('${takenLogs.length}', tr('Doses')),
                Container(width: 1, height: 22, color: tokens.border),
                profileStat(adherenceLabel, tr('Adherence')),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              tr(tagline),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                color: tokens.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );

    final (String syncLabel, Color syncColor) = switch (syncState.status) {
      SyncStatus.syncing => (tr('Syncing'), tokens.powderBlue),
      SyncStatus.queuedOffline => (tr('Offline'), tokens.warning),
      SyncStatus.error => (tr('Retry'), tokens.error),
      SyncStatus.synced => (tr('Synced'), tokens.success),
      SyncStatus.idle => (
          user != null ? tr('Cloud Synced') : tr('Local'),
          user != null ? tokens.success : tokens.textSecondary,
        ),
    };

    Widget statusPill(String text, Color color) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(R.pill),
          border: Border.all(color: color.withValues(alpha: 0.34)),
        ),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      );
    }

    Widget statusRow({
      required Color dotColor,
      required String label,
      required Widget trailing,
      required VoidCallback onTap,
    }) {
      return InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: dotColor,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: tokens.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              trailing,
            ],
          ),
        ),
      );
    }

    final privacyBackupCard = AppCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      radius: R.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Privacy & Backup').toUpperCase(),
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          statusRow(
            dotColor: syncColor,
            label: tr('Cloud Sync'),
            trailing: statusPill(syncLabel, syncColor),
            onTap: () => openPage(const DataPage()),
          ),
          Divider(color: tokens.border.withValues(alpha: 0.65), height: 1),
          ValueListenableBuilder<AppLockState>(
            valueListenable: Lock.instance.state,
            builder: (context, lockState, _) {
              final lockActive = lockState.enabled;
              final lockColor =
                  lockActive ? tokens.brandLavender : tokens.textSecondary;
              return statusRow(
                dotColor: lockColor,
                label: tr('PIN & Biometric Lock'),
                trailing: statusPill(
                  lockActive ? tr('Active') : tr('Off'),
                  lockColor,
                ),
                onTap: () => openPage(const SecurityPage()),
              );
            },
          ),
          Divider(color: tokens.border.withValues(alpha: 0.65), height: 1),
          statusRow(
            dotColor: tokens.powderBlue,
            label: tr('Backup & Export JSON'),
            trailing: Icon(
              LucideIcons.chevronRight,
              size: 16,
              color: tokens.textSecondary.withValues(alpha: 0.7),
            ),
            onTap: () => openPage(const DataPage()),
          ),
        ],
      ),
    );

    Widget quickToolButton({
      required IconData icon,
      required String label,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: Material(
          color: tokens.elevatedSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: tokens.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 17, color: tokens.brandLavender),
                  const SizedBox(height: 5),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: tokens.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final quickToolsCard = AppCard(
      padding: const EdgeInsets.all(14),
      radius: R.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Quick Access').toUpperCase(),
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              quickToolButton(
                icon: LucideIcons.bookText,
                label: tr('Journal'),
                onTap: () => openPage(
                  Scaffold(
                    appBar: glassAppBar(
                      context,
                      title: Text(tr('Journal'), style: display(22)),
                    ),
                    body: const JournalView(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              quickToolButton(
                icon: LucideIcons.history,
                label: tr('History'),
                onTap: () => openPage(
                  Scaffold(
                    appBar: glassAppBar(
                      context,
                      title: Text(tr('History'), style: display(22)),
                    ),
                    body: const HistoryPage(embedded: true),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              quickToolButton(
                icon: LucideIcons.settings,
                label: tr('Settings'),
                onTap: () => openPage(const SettingsPage()),
              ),
            ],
          ),
        ],
      ),
    );

    final exclusiveShortcuts = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final twoCol = constraints.maxWidth >= 300;
            final tiles = [
              bentoTile(
                icon: LucideIcons.wind,
                title: tr('Calm Space'),
                caption: tr('Gentle breathing, safety practice & warm lantern'),
                accentColor: tokens.brandLavender,
                onTap: () => openPage(const SanctuaryPage()),
              ),
              bentoTile(
                icon: LucideIcons.messageCircleHeart,
                title: tr('Moonlight Chat'),
                caption: tr('Vent freely, share photos & summarize to Journal'),
                accentColor: tokens.powderBlue,
                onTap: () => openPage(const CompanionChatPage()),
              ),
              bentoTile(
                icon: LucideIcons.heartPulse,
                title: tr('Movement Coach'),
                caption:
                    tr('HRT-aware personal trainer with 2-pose guides & guilt-free pacing'),
                accentColor: tokens.brandLavender,
                onTap: () => openPage(const WorkoutCoachPage()),
              ),
              bentoTile(
                icon: LucideIcons.compass,
                title: tr('Journey Timeline'),
                caption: tr(
                    'Unified history of labs, regimens, milestones & moments'),
                onTap: () => openPage(const JourneyTimelinePage()),
              ),
              bentoTile(
                icon: LucideIcons.camera,
                title: tr('Lunera Moments'),
                caption:
                    tr('Private visual scrapbook of milestones & reflections'),
                onTap: () => openPage(const MomentsPage()),
              ),
              bentoTile(
                icon: LucideIcons.stethoscope,
                title: tr('Smart Consultation Prep'),
                caption:
                    tr('Symptom clusters, visit checklist & doctor report'),
                onTap: () => openPage(const ConsultationPrepPage()),
              ),
            ];
            if (!twoCol) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final tile in tiles) ...[
                    tile,
                    const SizedBox(height: 10),
                  ],
                ],
              );
            }
            return Column(
              children: [
                for (var r = 0; r < tiles.length; r += 2) ...[
                  if (r > 0) const SizedBox(height: 10),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: tiles[r]),
                        const SizedBox(width: 10),
                        Expanded(child: tiles[r + 1]),
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: 10),
        AppCard(
          solid: true,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          radius: R.card,
          onTap: () => openPage(const GuidesPage()),
          child: Row(
            children: [
              SizedBox(
                width: 32,
                height: 32,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: tokens.elevatedSurface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: tokens.border),
                  ),
                  child: Icon(
                    LucideIcons.bookOpen,
                    size: 16,
                    color: tokens.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      tr('Care & HRT Guides'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                        color: tokens.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tr('Evidence-informed articles, dosing math & safety tips'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.25,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                LucideIcons.chevronRight,
                size: 16,
                color: tokens.textSecondary.withValues(alpha: 0.65),
              ),
            ],
          ),
        ),
      ],
    );

    final primaryTabletColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heroCard,
        const SizedBox(height: 12),
        privacyBackupCard,
        const SizedBox(height: 12),
        quickToolsCard,
      ],
    );

    return ListView(
      padding: context.pagePadding(top: 12, bottom: 32),
      children: [
        AdaptivePageFrame(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        tr('More'),
                        style: display(
                          context.isWide ? 32 : 34,
                          color: tokens.textPrimary,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  Tooltip(
                    message: tr('Settings'),
                    child: Material(
                      color: tokens.elevatedSurface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: tokens.border),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => openPage(const SettingsPage()),
                        child: SizedBox(
                          width: 40,
                          height: 40,
                          child: Icon(
                            LucideIcons.settings,
                            size: 19,
                            color: tokens.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              gap(14),
              LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth >= kSplitMinWidth) {
                    return AdaptiveSplitView(
                      primaryFlex: 5,
                      secondaryFlex: 7,
                      primary: CalmReveal(delayMs: 0, child: primaryTabletColumn),
                      secondary:
                          CalmReveal(delayMs: 30, child: exclusiveShortcuts),
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CalmReveal(delayMs: 0, child: heroCard),
                      const SizedBox(height: 14),
                      CalmReveal(delayMs: 30, child: exclusiveShortcuts),
                      const SizedBox(height: 14),
                      CalmReveal(delayMs: 50, child: privacyBackupCard),
                      const SizedBox(height: 12),
                      CalmReveal(delayMs: 65, child: quickToolsCard),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
