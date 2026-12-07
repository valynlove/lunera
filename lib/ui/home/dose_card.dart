import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../l10n.dart';
import '../../models.dart';
import '../../repo.dart';
import '../../schedule.dart';
import '../../theme.dart';
import '../guided_injection.dart';
import '../sheets.dart';

enum _DoseMenuAction { edit, calmInjection, skip }

class DoseCard extends ConsumerWidget {
  const DoseCard({
    super.key,
    required this.t,
    required this.slots,
    required this.logs,
    required this.supplies,
    required this.prefs,
  });

  final Therapy t;
  final List<Slot> slots;
  final List<DoseLog> logs; // newest first
  final List<Supply> supplies;
  final Prefs prefs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.lunera;
    final today = logicalToday(prefs);
    final now = DateTime.now();
    final mine = slots.where((s) => s.t.id == t.id).toList();
    final next = mine.where((s) => s.pending).firstOrNull;
    final last = logs.where((l) => l.therapyId == t.id).firstOrNull;
    final place = suggestPlace(prefs, logs, t.id);
    final hhmm = DateFormat('HH:mm');
    final accent = hormoneColor(t.hormoneId);

    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final isTestEnv =
        WidgetsBinding.instance.runtimeType.toString().contains('Test');
    final arcDuration = (reduceMotion || isTestEnv)
        ? Duration.zero
        : const Duration(milliseconds: 280);

    double progress = 0.0;
    Color statusColor = accent;
    String bigFigure = '-';
    String unitLabel = '';
    String? statusPill;

    if (t.asNeeded) {
      final since = last == null ? 0 : daysBetween(last.at, now);
      progress = (since.clamp(0, 14)) / 14.0;
      bigFigure = last == null ? '-' : '$since';
      unitLabel =
          last == null ? tr('no entries') : tr('{0?day|days} ago', [since]);
    } else if (t.daily) {
      final td = [
        for (final s in mine)
          if (sameDay(s.at, today)) s
      ];
      final done = td.where((s) => !s.pending).length;
      final nextToday = td.where((s) => s.pending).firstOrNull;
      progress = td.isEmpty ? 1.0 : (done / td.length).clamp(0.0, 1.0);
      if (td.isEmpty) {
        bigFigure = tr('Day off');
        statusColor = tokens.success;
      } else if (nextToday == null) {
        bigFigure = '$done/${td.length}';
        unitLabel = tr('Done');
        statusColor = tokens.success;
        statusPill = tr('Done');
      } else {
        bigFigure = hhmm.format(nextToday.at);
        unitLabel = tr('{0}/{1}', [done, td.length]);
        if (nextToday.status == 'late') {
          statusColor = tokens.error;
          statusPill = tr('Late');
        }
      }
    } else {
      final cycle = cycleOf(t);
      final n = cycle.clamp(4, 60);
      final left = next == null ? 0 : daysBetween(today, next.at);
      final isLate = left < 0;
      final elapsed = isLate ? n : (cycle - left).clamp(0, n);
      progress = (elapsed / n).clamp(0.0, 1.0);
      if (left == 0) {
        bigFigure = tr('Today');
        unitLabel = next != null ? hhmm.format(next.at) : '';
        statusColor = tokens.warning;
        statusPill = tr('Today');
      } else {
        bigFigure = '${left.abs()}';
        unitLabel = isLate
            ? tr('{0?day|days} late', [left.abs()])
            : tr('{0?day|days} left', [left.abs()]);
        if (isLate) {
          statusColor = tokens.error;
          statusPill = tr('Late');
        }
      }
    }

    void openDoseSheet() {
      HapticFeedback.lightImpact();
      showSheet(
        context,
        DoseSheet(
          t: t,
          slot: next,
          supplies: supplies,
          prefs: prefs,
          suggested: place,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: GlassHeroCard(
        padding: const EdgeInsets.all(18),
        radius: R.card,
        accentColor: statusColor,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. Clean Top Header + Single Overflow Menu
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              t.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                                color: tokens.textPrimary,
                                letterSpacing: -0.2,
                              ),
                            ),
                          ),
                          if (statusPill != null) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: statusColor.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: statusColor.withValues(alpha: 0.36),
                                ),
                              ),
                              child: Text(
                                statusPill,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: statusColor,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${fmt(t.dose)} ${t.doseUnit} · ${scheduleText(t)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tabular(TextStyle(
                          fontSize: 12,
                          color: tokens.textSecondary,
                          fontWeight: FontWeight.w500,
                        )),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                PopupMenuButton<_DoseMenuAction>(
                  tooltip: tr('More'),
                  color: tokens.elevatedSurface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: tokens.border),
                  ),
                  icon: Icon(
                    LucideIcons.ellipsis,
                    size: 18,
                    color: tokens.textSecondary,
                  ),
                  onSelected: (action) {
                    HapticFeedback.selectionClick();
                    switch (action) {
                      case _DoseMenuAction.edit:
                        showSheet(
                          context,
                          TherapySheet(supplies: supplies, initial: t),
                        );
                      case _DoseMenuAction.calmInjection:
                        showModalBottomSheet<void>(
                          context: context,
                          isScrollControlled: true,
                          useSafeArea: true,
                          backgroundColor: Colors.transparent,
                          builder: (_) => CalmInjectionSheet(
                            t: t,
                            slot: next,
                            supplies: supplies,
                            prefs: prefs,
                            suggestedPlace: place,
                          ),
                        );
                      case _DoseMenuAction.skip:
                        if (next != null) skipSlot(context, ref, next);
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: _DoseMenuAction.edit,
                      child: Row(
                        children: [
                          Icon(LucideIcons.pencil,
                              size: 16, color: tokens.textSecondary),
                          const SizedBox(width: 10),
                          Text(tr('Edit therapy')),
                        ],
                      ),
                    ),
                    if (t.route == 'inj')
                      PopupMenuItem(
                        value: _DoseMenuAction.calmInjection,
                        child: Row(
                          children: [
                            Icon(LucideIcons.heartPulse,
                                size: 16, color: tokens.brandLavender),
                            const SizedBox(width: 10),
                            Text(tr('Guided Calm Injection')),
                          ],
                        ),
                      ),
                    if (next != null && !t.asNeeded)
                      PopupMenuItem(
                        value: _DoseMenuAction.skip,
                        child: Row(
                          children: [
                            Icon(LucideIcons.skipForward,
                                size: 16, color: tokens.textSecondary),
                            const SizedBox(width: 10),
                            Text(tr('Skip')),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),

            // 2. Sculptural Animated Cycle Arc + Clean Key Metadata
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Semantics(
                  button: true,
                  label: '${t.name}, ${tr('Log dose')}',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(48),
                    onTap: openDoseSheet,
                    child: SizedBox(
                      width: 92,
                      height: 92,
                      child: TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0, end: progress),
                        duration: arcDuration,
                        curve: Curves.easeOutCubic,
                        builder: (_, val, child) => CustomPaint(
                          painter: _CycleArcPainter(
                            progress: val,
                            accent: statusColor,
                            track: tokens.textPrimary.withValues(alpha: 0.10),
                          ),
                          child: child,
                        ),
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    bigFigure,
                                    style: tabular(display(
                                      bigFigure.length <= 2 ? 28 : 19,
                                      color: tokens.textPrimary,
                                      weight: FontWeight.w700,
                                    )),
                                  ),
                                  if (unitLabel.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      unitLabel,
                                      style: tabular(TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: tokens.textSecondary,
                                      )),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!t.asNeeded && next != null) ...[
                        _MetaRow(
                          icon: LucideIcons.calendarClock,
                          color: tokens.brandLavender,
                          text: tr('Next: {0}', [
                            DateFormat('EEE, d MMM · HH:mm', L10n.code)
                                .format(next.at),
                          ]),
                        ),
                      ],
                      if (t.adm.places && place.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _MetaRow(
                          icon: LucideIcons.locateFixed,
                          color: tokens.success,
                          text: tr('next: {0}', [tr(place)]),
                        ),
                      ],
                      if ((t.asNeeded || next == null) &&
                          (!t.adm.places || place.isEmpty))
                        Text(
                          scheduleText(t),
                          style: TextStyle(
                            fontSize: 12.5,
                            color: tokens.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // 3. Single Crisp Off-White Primary CTA
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: FilledButton.icon(
                onPressed: openDoseSheet,
                style: FilledButton.styleFrom(
                  backgroundColor: C.cloudWhite,
                  foregroundColor: C.obsidianInk,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  textStyle: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
                icon: const Icon(LucideIcons.check, size: 17),
                label: Text(
                  t.route == 'inj' ? tr('Log injection') : tr('Log dose'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    return Row(
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tabular(TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: tokens.textPrimary.withValues(alpha: 0.90),
            )),
          ),
        ),
      ],
    );
  }
}

class _CycleArcPainter extends CustomPainter {
  const _CycleArcPainter({
    required this.progress,
    required this.accent,
    required this.track,
  });

  final double progress;
  final Color accent;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (size.shortestSide / 2) - 5;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..color = track;
    canvas.drawCircle(center, radius, trackPaint);

    if (progress > 0.001) {
      final sweep = 2 * math.pi * progress.clamp(0.0, 1.0);
      final arcPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..color = accent;
      canvas.drawArc(rect, -math.pi / 2, sweep, false, arcPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _CycleArcPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.accent != accent ||
      oldDelegate.track != track;
}

/// Tandai satu jadwal sebagai sengaja dilewati.
Future<void> skipSlot(BuildContext context, WidgetRef ref, Slot s) async {
  if (!await confirm(
      context,
      tr('Skip this dose? It won\'t count as taken and its reminder will stop.'),
      ok: tr('Skip'))) {
    return;
  }
  ref.read(repoProvider)?.logDose(DoseLog(
      id: '', therapyId: s.t.id, at: s.at, skipped: true, slot: slotKey(s.at)));
}

/// Satu tick per hari dalam siklus (retained for backward compatibility).
class DialPainter extends CustomPainter {
  DialPainter(this.n, this.elapsed, this.idle);
  final int n, elapsed;
  final Color idle;
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero), r = s.width / 2;
    final cur = elapsed.clamp(0, n - 1);
    final scale = (r / 130.0).clamp(0.4, 1.0);
    final w = math.min(6.0 * scale, 2 * math.pi * r / n * .5);
    for (var i = 0; i < n; i++) {
      final a = -math.pi / 2 + 2 * math.pi * i / n;
      final len = (i == cur ? 30.0 : 18.0) * scale;
      final p = Paint()
        ..strokeWidth = math.max(2.0, w)
        ..strokeCap = StrokeCap.round
        ..color = i == cur ? C.lavender : (i < elapsed ? Pastel.mint : idle);
      canvas.drawLine(c + Offset(math.cos(a), math.sin(a)) * (r - len),
          c + Offset(math.cos(a), math.sin(a)) * (r - 2), p);
    }
  }

  @override
  bool shouldRepaint(DialPainter o) =>
      o.n != n || o.elapsed != elapsed || o.idle != idle;
}

/// 24 tick = 24 jam (retained for backward compatibility).
class HourDialPainter extends CustomPainter {
  HourDialPainter(this.marks, this.idle);
  final Map<int, String> marks;
  final Color idle;
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero), r = s.width / 2;
    final scale = (r / 130.0).clamp(0.4, 1.0);
    for (var i = 0; i < 24; i++) {
      final a = -math.pi / 2 + 2 * math.pi * i / 24;
      final st = marks[i];
      final color = st == null
          ? idle
          : st == 'taken'
              ? Pastel.mint
              : (st == 'late' || st == 'overdue')
                  ? C.error
                  : C.amber.withValues(alpha: .55);
      final p = Paint()
        ..strokeWidth = (5 * scale).clamp(2.5, 6.0)
        ..strokeCap = StrokeCap.round
        ..color = color;
      final len = (st == null ? 14.0 : 26.0) * scale;
      canvas.drawLine(c + Offset(math.cos(a), math.sin(a)) * (r - len),
          c + Offset(math.cos(a), math.sin(a)) * (r - 2), p);
    }
  }

  @override
  bool shouldRepaint(HourDialPainter o) => true;
}
