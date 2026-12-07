export 'home/alerts_card.dart';
export 'home/dose_card.dart';
export 'home/onboarding_step_tile.dart';
export 'home/slot_tile.dart';
export 'home/week_card.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../guides_data.dart';
import '../l10n.dart';
import '../models.dart';
import '../profile.dart';
import '../repo.dart';
import '../schedule.dart';
import '../theme.dart';
import '../workout_coach.dart';
import 'ambient_companion.dart';
import 'article_page.dart';
import 'care_alerts_sheet.dart';
import 'companion_avatar.dart';
import 'home/alerts_card.dart';
import 'home/dose_card.dart';
import 'home/onboarding_step_tile.dart';
import 'home/week_card.dart';
import 'journal.dart';
import 'profile_page.dart';
import 'responsive.dart';
import 'sanctuary/coach_avatar.dart';
import 'sanctuary/companion_chat_page.dart';
import 'sanctuary/workout_page.dart';
import 'security_page.dart';
import 'sheets.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ths = ref.watch(therapiesProvider).value ?? <Therapy>[];
    final supplies = ref.watch(suppliesProvider).value ?? <Supply>[];
    final prefs = ref.watch(prefsProvider).value ?? const Prefs();
    final logs = <DoseLog>[...(ref.watch(logsProvider).value ?? <DoseLog>[])]
      ..sort((a, b) => b.at.compareTo(a.at));
    final slots = buildSlots(ths, logs, prefs);
    final overdue = [
      for (final s in slots)
        if (s.status == 'overdue') s
    ];

    final displayName = ref.watch(displayNameProvider);
    final greet = greeting();

    final tokens = context.lunera;
    final hasWorkoutCard = prefs.showWorkoutHomeCard;
    final showCompactAdd = !context.isExpanded;

    final header = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                DateFormat('EEEE, d MMM', L10n.code).format(DateTime.now()),
                style: tabular(
                  TextStyle(
                    fontSize: 12,
                    color: tokens.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  Flexible(
                    child: Semantics(
                      header: true,
                      child: Text(
                        displayName ?? greet,
                        style: display(
                          context.isCompact ? 24 : 28,
                          color: tokens.textPrimary,
                          weight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  if (kDebugMode) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: tokens.brandLavender.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                            color: tokens.brandLavender.withValues(alpha: 0.35),
                            width: 1),
                      ),
                      child: Text(
                        'DEV',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: tokens.brandLavender,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        const CareAlertsBell(),
        const SizedBox(width: 8),
        Semantics(
          button: true,
          label: tr('Profile'),
          child: UserAvatar(
            size: 42,
            heroTag: 'profile_photo_hero',
            onTap: () {
              HapticFeedback.selectionClick();
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const ProfilePage()),
              );
            },
          ),
        ),
      ],
    );

    final calendarBridge = Center(
      child: Semantics(
        button: true,
        label: tr('View full schedule in Calendar'),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            HapticFeedback.selectionClick();
            ref.read(tabProvider.notifier).state = 1;
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.calendarDays,
                      size: 16, color: Pastel.lilac),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      tr('View full schedule in Calendar'),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: Pastel.lilac,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(LucideIcons.chevronRight,
                      size: 16, color: Pastel.lilac),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    Widget buildEmptyState() {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.only(top: 28),
            child: Column(
              children: [
                Text(tr('No therapies yet'), style: display(32)),
                gap(8),
                Text(
                  tr('Add your first medication to start tracking your schedule.'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Pastel.mist.withValues(alpha: 0.85)),
                ),
                gap(18),
                pillButton(
                  tr('Add therapy'),
                  () {
                    HapticFeedback.lightImpact();
                    showSheet(context, TherapySheet(supplies: supplies));
                  },
                  icon: LucideIcons.plus,
                ),
                gap(24),
                AppCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CompanionAvatar(
                            mood: CompanionMood.wave,
                            size: 70,
                            glowColor: C.aurora,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              tr('Get started in 3 calm steps'),
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: C.mist,
                              ),
                            ),
                          ),
                        ],
                      ),
                      gap(14),
                      OnboardingStepTile(
                        stepNumber: '1',
                        icon: LucideIcons.plus,
                        color: C.aurora,
                        title: tr('Add your first therapy'),
                        subtitle:
                            tr('Set up your medication, route, and schedule'),
                        onTap: () {
                          HapticFeedback.lightImpact();
                          showSheet(context, TherapySheet(supplies: supplies));
                        },
                      ),
                      const Divider(height: 20),
                      OnboardingStepTile(
                        stepNumber: '2',
                        icon: LucideIcons.shieldCheck,
                        color: C.lavender,
                        title: tr('Protect your privacy'),
                        subtitle: tr(
                            'Optional PIN lock, Decoy Calculator & discreet reminders'),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                                builder: (_) => const SecurityPage()),
                          );
                        },
                      ),
                      if (guideById('start_safely') case final startGuide?) ...[
                        const Divider(height: 20),
                        OnboardingStepTile(
                          stepNumber: '3',
                          icon: LucideIcons.compass,
                          color: C.coral,
                          title: tr('Read the Start Here guide'),
                          subtitle: tr(
                              'Calm safety, dosing & harm-reduction essentials'),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                  builder: (_) =>
                                      ArticlePage(article: startGuide),
                              ),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget buildPopulatedContent() {
      final banners = <Widget>[
        if (overdue.isNotEmpty)
          OverdueAlertBanner(
            overdue: overdue,
            onReview: () =>
                showOverdueSheet(context, overdue, logs, supplies, prefs),
          ),
        AlertsCard(supplies: supplies),
      ];

      final doseCards = [
        for (final t in ths)
          DoseCard(
            t: t,
            slots: slots,
            logs: logs,
            supplies: supplies,
            prefs: prefs,
          ),
      ];

      final companion = AmbientCompanionCard(
        now: DateTime.now(),
        logs: logs,
        slots: slots,
        therapies: ths,
      );

      final rhythmHeader = Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                tr("Today's rhythm").toUpperCase(),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.7,
                  color: tokens.textSecondary,
                ),
              ),
            ),
            if (showCompactAdd)
              Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () {
                    HapticFeedback.lightImpact();
                    showSheet(context, TherapySheet(supplies: supplies));
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: tokens.brandLavender.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: tokens.brandLavender.withValues(alpha: 0.30),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.plus,
                            size: 13, color: tokens.brandLavender),
                        const SizedBox(width: 4),
                        Text(
                          tr('Add'),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: tokens.brandLavender,
                          ),
                        ),
                      ],
                    ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );

      final yourSpaceSection = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              tr('Your space').toUpperCase(),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.7,
                color: tokens.textSecondary,
              ),
            ),
          ),
          const _HomeQuickSpaceGrid(),
        ],
      );

      final week = WeekCard(ths: ths, logs: logs);

      return LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          if (w >= kSplitMinWidth) {
            return AdaptiveSplitView(
              primaryFlex: 7,
              secondaryFlex: 5,
              primary: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ...banners,
                  rhythmHeader,
                  ...doseCards,
                  week,
                ],
              ),
              secondary: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  companion,
                  const SizedBox(height: 14),
                  yourSpaceSection,
                  if (hasWorkoutCard) ...[
                    const SizedBox(height: 12),
                    _HomeMovementCoachCard(
                      therapies: ths,
                      doseLogs: logs,
                      prefs: prefs,
                    ),
                  ],
                  const SizedBox(height: 10),
                  calendarBridge,
                ],
              ),
            );
          }

          if (w >= kCompactMaxWidth) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...banners,
                companion,
                const SizedBox(height: 14),
                rhythmHeader,
                AdaptiveGrid(
                  compactColumns: 1,
                  mediumColumns: doseCards.length >= 2 ? 2 : 1,
                  expandedColumns: doseCards.length >= 2 ? 2 : 1,
                  minColumnWidth: 280,
                  children: doseCards,
                ),
                const SizedBox(height: 14),
                week,
                const SizedBox(height: 14),
                yourSpaceSection,
                if (hasWorkoutCard) ...[
                  const SizedBox(height: 12),
                  _HomeMovementCoachCard(
                    therapies: ths,
                    doseLogs: logs,
                    prefs: prefs,
                  ),
                ],
                const SizedBox(height: 10),
                calendarBridge,
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...banners,
              CalmReveal(
                delayMs: 0,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    rhythmHeader,
                    ...doseCards,
                  ],
                ),
              ),
              CalmReveal(
                delayMs: 45,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    week,
                    companion,
                  ],
                ),
              ),
              const SizedBox(height: 14),
              CalmReveal(
                delayMs: 85,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    yourSpaceSection,
                    if (hasWorkoutCard) ...[
                      const SizedBox(height: 12),
                      _HomeMovementCoachCard(
                        therapies: ths,
                        doseLogs: logs,
                        prefs: prefs,
                      ),
                    ],
                    const SizedBox(height: 6),
                    calendarBridge,
                  ],
                ),
              ),
            ],
          );
        },
      );
    }

    return Stack(
      children: [
        ListView(
          padding: context.pagePadding(top: 12, bottom: 84),
          children: [
            AdaptivePageFrame(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  const SizedBox(height: 18),
                  if (ths.isEmpty) ...[
                    if (overdue.isNotEmpty)
                      OverdueAlertBanner(
                        overdue: overdue,
                        onReview: () => showOverdueSheet(
                            context, overdue, logs, supplies, prefs),
                      ),
                    AlertsCard(supplies: supplies),
                    buildEmptyState(),
                  ] else
                    buildPopulatedContent(),
                ],
              ),
            ),
          ],
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton.extended(
            heroTag: 'home_workout_fab',
            onPressed: () {
              HapticFeedback.lightImpact();
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const WorkoutCoachPage(),
                ),
              );
            },
            backgroundColor: tokens.elevatedSurface,
            foregroundColor: tokens.textPrimary,
            elevation: 4,
            highlightElevation: 6,
            shape: StadiumBorder(
              side: BorderSide(color: tokens.border),
            ),
            icon: Icon(
              LucideIcons.dumbbell,
              size: 18,
              color: tokens.brandLavender,
            ),
            label: Text(
              tr('Workout'),
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HomeQuickSpaceGrid extends ConsumerWidget {
  const _HomeQuickSpaceGrid();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.lunera;
    final entries = ref.watch(journalProvider).value ?? <JournalEntry>[];
    final now = DateTime.now();
    final today = entries.where((e) => e.hasMood && sameDay(e.at, now)).toList()
      ..sort((a, b) => b.at.compareTo(a.at));
    final todayEntry = today.isNotEmpty ? today.first : null;
    final todayMood = todayEntry != null ? moods[todayEntry.mood] : null;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: AppCard(
              padding: const EdgeInsets.all(14),
              onTap: () {
                HapticFeedback.selectionClick();
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const CompanionChatPage(),
                  ),
                );
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: tokens.brandLavender.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: tokens.brandLavender.withValues(alpha: 0.36),
                      ),
                    ),
                    child: Icon(
                      LucideIcons.messageCircleHeart,
                      size: 18,
                      color: tokens.brandLavender,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    tr('Chatroom'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: tokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    tr('Vent or talk anytime'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.35,
                      color: tokens.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: AppCard(
              padding: const EdgeInsets.all(14),
              onTap: () {
                HapticFeedback.selectionClick();
                showSheet(
                  context,
                  todayEntry != null
                      ? JournalSheet(initial: todayEntry)
                      : const JournalSheet(),
                );
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: (todayMood != null ? C.peony : tokens.powderBlue)
                          .withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: (todayMood != null ? C.peony : tokens.powderBlue)
                            .withValues(alpha: 0.32),
                      ),
                    ),
                    child: Icon(
                      todayMood?.$2 ?? LucideIcons.sunMedium,
                      size: 18,
                      color: todayMood != null ? C.peony : tokens.powderBlue,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    todayMood != null
                        ? tr(todayMood.$1)
                        : tr('Mood Check-in'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: tokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    todayMood != null
                        ? tr('Logged today • Tap to edit')
                        : tr('Log how today feels'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.35,
                      color: tokens.textSecondary,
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

class _HomeMovementCoachCard extends ConsumerWidget {
  const _HomeMovementCoachCard({
    required this.therapies,
    required this.doseLogs,
    required this.prefs,
  });

  final List<Therapy> therapies;
  final List<DoseLog> doseLogs;
  final Prefs prefs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ws = ref.watch(workoutProvider);
    final rec = evaluateCoachContext(
      now: DateTime.now(),
      profile: ws.profile,
      workoutLogs: ws.logs,
      therapies: therapies,
      doseLogs: doseLogs,
      prefs: prefs,
      customRoutines: ws.customRoutines,
    );
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: () {
        HapticFeedback.selectionClick();
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const WorkoutCoachPage()),
        );
      },
      child: Row(
        children: [
          CoachAvatar(
            mood: rec.coachMood,
            size: 68,
            glowColor: Pastel.mint,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Movement Coach'),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: C.mist,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${rec.headline} · ${rec.recommendedRoutine.title}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: Pastel.mist.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(LucideIcons.chevronRight,
              size: 18, color: C.iconDefault),
        ],
      ),
    );
  }
}
