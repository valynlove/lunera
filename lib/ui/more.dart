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
import 'body.dart';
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

class _MoreFeature {
  const _MoreFeature({
    required this.icon,
    required this.title,
    required this.caption,
    required this.onTap,
    this.accentColor,
  });

  final IconData icon;
  final String title;
  final String caption;
  final VoidCallback onTap;
  final Color? accentColor;
}

/// Adaptive More hub for Lunera: streamlined grouped hairline list on phones
/// and a compact two-column 2x4 studio bento on tablets & desktops.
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

    void openJournal() => openPage(
          Scaffold(
            appBar: glassAppBar(
              context,
              title: Text(tr('Journal'), style: display(22)),
            ),
            body: const SafeArea(top: false, child: JournalView()),
          ),
        );

    void openHistory() => openPage(
          Scaffold(
            appBar: glassAppBar(
              context,
              title: Text(tr('History'), style: display(22)),
            ),
            body: const SafeArea(top: false, child: HistoryPage(embedded: true)),
          ),
        );

    void openProfile() {
      HapticFeedback.lightImpact();
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const ProfilePage(enableHero: false),
        ),
      );
    }

    final features = <_MoreFeature>[
      _MoreFeature(
        icon: LucideIcons.ruler,
        title: tr('Body & Sizes'),
        caption: tr('Sizing calculator, trends & milestones'),
        accentColor: tokens.brandLavender,
        onTap: () => openPage(const BodyPage()),
      ),
      _MoreFeature(
        icon: LucideIcons.wind,
        title: tr('Calm Space'),
        caption: tr('Breathing, safety & warm lantern'),
        accentColor: tokens.brandLavender,
        onTap: () => openPage(const SanctuaryPage()),
      ),
      _MoreFeature(
        icon: LucideIcons.messageCircleHeart,
        title: tr('Chatroom'),
        caption: tr('Vent freely & summarize to Journal'),
        accentColor: tokens.powderBlue,
        onTap: () => openPage(const CompanionChatPage()),
      ),
      _MoreFeature(
        icon: LucideIcons.heartPulse,
        title: tr('Movement Coach'),
        caption: tr('Adaptive personal trainer & pacing'),
        accentColor: tokens.brandLavender,
        onTap: () => openPage(const WorkoutCoachPage()),
      ),
      _MoreFeature(
        icon: LucideIcons.compass,
        title: tr('Journey Timeline'),
        caption: tr('Labs, regimens, milestones & moments'),
        onTap: () => openPage(const JourneyTimelinePage()),
      ),
      _MoreFeature(
        icon: LucideIcons.camera,
        title: tr('Lunera Moments'),
        caption: tr('Private visual scrapbook & notes'),
        onTap: () => openPage(const MomentsPage()),
      ),
      _MoreFeature(
        icon: LucideIcons.stethoscope,
        title: tr('Consultation Prep'),
        caption: tr('Symptom clusters & doctor report'),
        onTap: () => openPage(const ConsultationPrepPage()),
      ),
      _MoreFeature(
        icon: LucideIcons.bookOpen,
        title: tr('Care & HRT Guides'),
        caption: tr('Evidence-informed articles & math'),
        onTap: () => openPage(const GuidesPage()),
      ),
    ];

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

    Widget featureIconBox(IconData icon, Color? accentColor,
        {double size = 32, double iconSize = 16}) {
      final hasAccent = accentColor != null;
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: hasAccent
              ? accentColor.withValues(alpha: 0.14)
              : tokens.elevatedSurface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: hasAccent
                ? accentColor.withValues(alpha: 0.34)
                : tokens.border,
          ),
        ),
        child: Icon(
          icon,
          size: iconSize,
          color: hasAccent ? accentColor : tokens.textPrimary,
        ),
      );
    }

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
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: tokens.textPrimary,
                )),
              ),
              const SizedBox(height: 1),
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

    Widget buildHeroCard({required bool compact}) {
      return GlassHeroCard(
        padding: EdgeInsets.symmetric(
          horizontal: 16,
          vertical: compact ? 13 : 15,
        ),
        radius: R.modal,
        onTap: openProfile,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                UserAvatar(size: compact ? 44 : 48),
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
                          fontSize: compact ? 16 : 17,
                          fontWeight: FontWeight.w700,
                          color: tokens.textPrimary,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        username != null
                            ? '@$username'
                            : (user?.email != null
                                ? user!.email!
                                : tr('Local Account')),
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
                const SizedBox(width: 8),
                Flexible(
                  flex: 2,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      color: tokens.elevatedSurface,
                      border: Border.all(color: tokens.border),
                    ),
                    child: Text(
                      tr('Profile'),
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
            SizedBox(height: compact ? 11 : 13),
            Divider(color: tokens.border, height: 1),
            SizedBox(height: compact ? 10 : 12),
            Row(
              children: [
                profileStat(journeyLabel, tr('Journey')),
                Container(width: 1, height: 20, color: tokens.border),
                profileStat('${therapies.length}', tr('Therapies')),
                Container(width: 1, height: 20, color: tokens.border),
                profileStat('${takenLogs.length}', tr('Doses')),
                Container(width: 1, height: 20, color: tokens.border),
                profileStat(adherenceLabel, tr('Adherence')),
              ],
            ),
          ],
        ),
      );
    }

    final (String syncLabel, Color syncColor) = switch (syncState.status) {
      SyncStatus.syncing => (tr('Syncing'), tokens.powderBlue),
      SyncStatus.queuedOffline => (tr('Offline'), tokens.warning),
      SyncStatus.error => (tr('Retry'), tokens.error),
      SyncStatus.synced => (tr('Synced'), tokens.success),
      SyncStatus.idle => (
          user != null ? tr('Synced') : tr('Local'),
          user != null ? tokens.success : tokens.textSecondary,
        ),
    };

    Widget statusPill(String text, Color color) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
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
            fontSize: 10.5,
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
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: Row(
            children: [
              Container(
                width: 7.5,
                height: 7.5,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: dotColor,
                ),
              ),
              const SizedBox(width: 9),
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
        ),
      );
    }

    final tabletPrivacyCard = AppCard(
      solid: true,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      radius: R.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Privacy & Backup').toUpperCase(),
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 5),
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
              size: 15,
              color: tokens.textSecondary.withValues(alpha: 0.65),
            ),
            onTap: () => openPage(const DataPage()),
          ),
        ],
      ),
    );

    Widget phoneQuickPill({
      required IconData icon,
      required Color iconColor,
      required String label,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: Material(
          color: tokens.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: tokens.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 15, color: iconColor),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: tokens.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final phoneQuickStrip = Row(
      children: [
        phoneQuickPill(
          icon: LucideIcons.bookText,
          iconColor: tokens.brandLavender,
          label: tr('Journal'),
          onTap: openJournal,
        ),
        const SizedBox(width: 8),
        phoneQuickPill(
          icon: LucideIcons.history,
          iconColor: tokens.brandLavender,
          label: tr('History'),
          onTap: openHistory,
        ),
        const SizedBox(width: 8),
        phoneQuickPill(
          icon: LucideIcons.database,
          iconColor: tokens.powderBlue,
          label: tr('Backup'),
          onTap: () => openPage(const DataPage()),
        ),
      ],
    );

    final phoneGroupedList = AppCard(
      solid: true,
      padding: EdgeInsets.zero,
      radius: R.card,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(R.card),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < features.length; i++) ...[
              if (i > 0)
                Divider(
                  color: tokens.border.withValues(alpha: 0.65),
                  height: 1,
                ),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: features[i].onTap,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 54),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          featureIconBox(
                            features[i].icon,
                            features[i].accentColor,
                            size: 32,
                            iconSize: 16,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  features[i].title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: tokens.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  features[i].caption,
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
                            size: 15,
                            color: tokens.textSecondary.withValues(alpha: 0.55),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );

    final phoneStatusBar = AppCard(
      solid: true,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      radius: 18,
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => openPage(const DataPage()),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: syncColor,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          syncLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: tokens.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Container(width: 1, height: 18, color: tokens.border),
          Expanded(
            child: ValueListenableBuilder<AppLockState>(
              valueListenable: Lock.instance.state,
              builder: (context, lockState, _) {
                final lockActive = lockState.enabled;
                final lockColor =
                    lockActive ? tokens.brandLavender : tokens.textSecondary;
                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => openPage(const SecurityPage()),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 40),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: lockColor,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Flexible(
                            child: Text(
                              lockActive
                                  ? tr('Lock · Active')
                                  : tr('Lock · Off'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: tokens.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );

    Widget tabletQuickButton({
      required IconData icon,
      required Color iconColor,
      required String label,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: Material(
          color: tokens.elevatedSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
            side: BorderSide(color: tokens.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 16, color: iconColor),
                  const SizedBox(height: 4),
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

    final tabletQuickToolsCard = AppCard(
      solid: true,
      padding: const EdgeInsets.all(12),
      radius: R.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Quick Access').toUpperCase(),
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              tabletQuickButton(
                icon: LucideIcons.bookText,
                iconColor: tokens.brandLavender,
                label: tr('Journal'),
                onTap: openJournal,
              ),
              const SizedBox(width: 8),
              tabletQuickButton(
                icon: LucideIcons.history,
                iconColor: tokens.brandLavender,
                label: tr('History'),
                onTap: openHistory,
              ),
              const SizedBox(width: 8),
              tabletQuickButton(
                icon: LucideIcons.database,
                iconColor: tokens.powderBlue,
                label: tr('Backup'),
                onTap: () => openPage(const DataPage()),
              ),
            ],
          ),
        ],
      ),
    );

    Widget tabletBentoTile(_MoreFeature f) {
      return AppCard(
        solid: true,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        radius: 19,
        onTap: f.onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                featureIconBox(f.icon, f.accentColor, size: 32, iconSize: 16),
                Icon(
                  LucideIcons.arrowUpRight,
                  size: 14,
                  color: tokens.textSecondary.withValues(alpha: 0.6),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  f.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  f.caption,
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
          ],
        ),
      );
    }

    final tabletBentoGrid = Column(
      children: [
        for (var r = 0; r < features.length; r += 2) ...[
          if (r > 0) const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: tabletBentoTile(features[r])),
                const SizedBox(width: 10),
                Expanded(child: tabletBentoTile(features[r + 1])),
              ],
            ),
          ),
        ],
      ],
    );

    final isWide = context.isWide;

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
                          isWide ? 30 : 32,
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
                          width: 48,
                          height: 48,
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
              gap(12),
              LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth >= kSplitMinWidth) {
                    return AdaptiveSplitView(
                      primaryFlex: 5,
                      secondaryFlex: 7,
                      primary: CalmReveal(
                        delayMs: 0,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            buildHeroCard(compact: false),
                            const SizedBox(height: 10),
                            tabletPrivacyCard,
                            const SizedBox(height: 10),
                            tabletQuickToolsCard,
                          ],
                        ),
                      ),
                      secondary: CalmReveal(
                        delayMs: 30,
                        child: tabletBentoGrid,
                      ),
                    );
                  }
                  if (isWide) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        CalmReveal(
                          delayMs: 0,
                          child: buildHeroCard(compact: false),
                        ),
                        const SizedBox(height: 12),
                        CalmReveal(delayMs: 25, child: tabletBentoGrid),
                        const SizedBox(height: 12),
                        CalmReveal(
                          delayMs: 45,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 6, child: tabletPrivacyCard),
                              const SizedBox(width: 10),
                              Expanded(flex: 5, child: tabletQuickToolsCard),
                            ],
                          ),
                        ),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CalmReveal(
                        delayMs: 0,
                        child: buildHeroCard(compact: true),
                      ),
                      const SizedBox(height: 10),
                      CalmReveal(delayMs: 20, child: phoneQuickStrip),
                      const SizedBox(height: 10),
                      CalmReveal(delayMs: 35, child: phoneGroupedList),
                      const SizedBox(height: 10),
                      CalmReveal(delayMs: 50, child: phoneStatusBar),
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
