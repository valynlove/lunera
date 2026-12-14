import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'milestones.dart';
import 'models.dart';
import 'moments.dart';
import 'repo.dart';
import 'schedule.dart';
import 'sim.dart';
import 'voice_pitch.dart';
import 'workout_coach.dart';

/// On-demand, 100% locally assembled Lunera context categories that the user
/// can explicitly attach to a single Chatroom message.
enum CompanionContextKind {
  mood,
  routine,
  workout,
  voice,
  journey,
  regimen,
  labs,
  supplies,
  body;

  String get key => name;

  /// Whether this category belongs in the collapsible "Care & tracking" section.
  bool get isCareDetail => switch (this) {
        CompanionContextKind.regimen ||
        CompanionContextKind.labs ||
        CompanionContextKind.supplies ||
        CompanionContextKind.body =>
          true,
        _ => false,
      };

  static CompanionContextKind? fromKey(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    for (final k in values) {
      if (k.name == raw.trim()) return k;
    }
    return null;
  }

  String labelFor(String lang) {
    final isId = lang == 'id';
    return switch (this) {
      CompanionContextKind.mood => 'Mood & Check-in',
      CompanionContextKind.routine =>
        isId ? 'Rutinitas Hari Ini' : "Today's Routine",
      CompanionContextKind.workout =>
        isId ? 'Workout & Gerak' : 'Workout & Movement',
      CompanionContextKind.voice => isId ? 'Latihan Suara' : 'Voice Practice',
      CompanionContextKind.journey =>
        isId ? 'Perjalanan & Milestone' : 'Journey & Milestones',
      CompanionContextKind.regimen =>
        isId ? 'Terapi Aktif' : 'Active Regimen',
      CompanionContextKind.labs =>
        isId ? 'Ritme Hormon & Lab' : 'Hormone Rhythm & Labs',
      CompanionContextKind.supplies =>
        isId ? 'Stok & Persediaan' : 'Supplies & Stock',
      CompanionContextKind.body => isId ? 'Tubuh & Ukuran' : 'Body & Sizes',
    };
  }
}

/// A single locally-built summary candidate for the Attach sheet.
class CompanionContextItem {
  const CompanionContextItem({
    required this.kind,
    required this.title,
    required this.subtitle,
    this.summaryLine,
  });

  final CompanionContextKind kind;
  final String title;
  final String subtitle;

  /// Exact verbatim line sent when selected. `null` when no local data exists yet.
  final String? summaryLine;

  bool get hasData => summaryLine != null && summaryLine!.trim().isNotEmpty;
}

/// Offline snapshot of local Lunera data used purely on-device to construct
/// structured, privacy-respecting context lines. Free-text journal entries,
/// private notes, photos, audio, and account credentials are strictly excluded,
/// while medication details are shared only when the user opts into Active Regimen.
class LuneraContextSnapshot {
  const LuneraContextSnapshot({
    this.journal = const [],
    this.therapies = const [],
    this.logs = const [],
    this.workoutLogs = const [],
    this.voiceResults = const [],
    this.milestones = const [],
    this.moments = const [],
    this.supplies = const [],
    this.measurements = const [],
    this.labs = const [],
    this.targets = const {},
    this.prefs = const Prefs(),
    this.now,
  });

  final List<JournalEntry> journal;
  final List<Therapy> therapies;
  final List<DoseLog> logs;
  final List<WorkoutSessionLog> workoutLogs;
  final List<VoiceTestResult> voiceResults;
  final List<TransitionMilestone> milestones;
  final List<Moment> moments;
  final List<Supply> supplies;
  final List<BodyMeasurement> measurements;
  final List<Lab> labs;
  final Map<String, List<double>> targets;
  final Prefs prefs;
  final DateTime? now;

  /// Safely reads live provider snapshots + offline stores without requiring
  /// network access or throwing in standalone widget trees/tests.
  static Future<LuneraContextSnapshot> loadFromContext(
    BuildContext context, {
    String? uid,
  }) async {
    List<JournalEntry> journal = const [];
    List<Therapy> therapies = const [];
    List<DoseLog> logs = const [];
    List<Supply> supplies = const [];
    List<BodyMeasurement> measurements = const [];
    List<Lab> labs = const [];
    Map<String, List<double>> targets = const {};
    List<VoiceTestResult> voiceResults = const [];
    List<Moment> moments = const [];
    List<WorkoutSessionLog> workoutLogs = const [];
    Prefs prefs = const Prefs();

    try {
      final container = ProviderScope.containerOf(context, listen: false);
      journal = container.read(journalProvider).value ?? const [];
      therapies = container.read(therapiesProvider).value ?? const [];
      logs = container.read(logsProvider).value ?? const [];
      supplies = container.read(suppliesProvider).value ?? const [];
      measurements = container.read(measurementsProvider).value ?? const [];
      labs = container.read(labsProvider).value ?? const [];
      targets = container.read(targetsProvider).value ?? const {};
      voiceResults = container.read(voiceResultsProvider).value ?? const [];
      moments = container.read(momentsProvider);
      workoutLogs = container.read(workoutProvider).logs;
      prefs = container.read(prefsProvider).value ?? const Prefs();
    } catch (_) {
      // Standalone widget tree (e.g. tests without ProviderScope) falls back to local stores.
    }

    final milestones = await MilestoneStore.loadMilestones(uid);
    if (voiceResults.isEmpty) {
      voiceResults = await VoiceStore.loadResults(uid);
    }
    if (moments.isEmpty) {
      moments = await MomentsController.loadDirect(uid);
    }
    if (workoutLogs.isEmpty) {
      final ws = await WorkoutController.loadDirect(uid);
      workoutLogs = ws.logs;
    }

    return LuneraContextSnapshot(
      journal: journal,
      therapies: therapies,
      logs: logs,
      workoutLogs: workoutLogs,
      voiceResults: voiceResults,
      milestones: milestones,
      moments: moments,
      supplies: supplies,
      measurements: measurements,
      labs: labs,
      targets: targets,
      prefs: prefs,
    );
  }

  /// Builds all 9 context items in display order for the given [lang] (`'id'` or `'en'`).
  List<CompanionContextItem> buildItems({required String lang}) {
    final isId = lang == 'id';
    final clock = now ?? DateTime.now();
    return [
      _buildMood(isId, clock),
      _buildRoutine(isId, clock),
      _buildWorkout(isId, clock),
      _buildVoice(isId),
      _buildJourney(isId, clock),
      _buildRegimen(isId),
      _buildLabs(isId, clock),
      _buildSupplies(isId, clock),
      _buildBody(isId, clock),
    ];
  }

  /// Builds the exact verbatim multi-line summary block for [selected] kinds.
  String buildAttachedBlock(
    Set<CompanionContextKind> selected, {
    required String lang,
  }) {
    if (selected.isEmpty) return '';
    final items = buildItems(lang: lang);
    final lines = <String>[
      for (final item in items)
        if (selected.contains(item.kind) && item.hasData) item.summaryLine!,
    ];
    return lines.join('\n');
  }

  // ── 1. Mood & Check-in (mood, symptom & body-change tags ONLY; never includes free-text journal body)
  CompanionContextItem _buildMood(bool isId, DateTime clock) {
    final title = CompanionContextKind.mood.labelFor(isId ? 'id' : 'en');
    final withSignals = journal
        .where((e) => e.hasMood || e.hasSymptoms || e.hasBody)
        .toList()
      ..sort((a, b) => b.at.compareTo(a.at));

    if (withSignals.isEmpty) {
      return CompanionContextItem(
        kind: CompanionContextKind.mood,
        title: title,
        subtitle: isId ? 'Belum ada check-in mood' : 'No mood check-ins yet',
      );
    }

    final cutoff = clock.subtract(const Duration(days: 7));
    final recent = withSignals.where((e) => !e.at.isBefore(cutoff)).toList();
    final sample = recent.isNotEmpty ? recent : withSignals.take(3).toList();
    final moods = [
      for (final e in sample.reversed)
        if (e.hasMood) _moodWord(e.mood!, isId),
    ];

    final tags = <String>{};
    for (final e in sample) {
      for (final s in e.symptoms) {
        if (tags.length >= 4) break;
        tags.add(_humanizeTag(s));
      }
    }

    final bodySignals = <String>[];
    final seenBodyKeys = <String>{};
    for (final e in sample) {
      for (final entry in e.body.entries) {
        if (bodySignals.length >= 3) break;
        final k = entry.key.trim();
        final v = entry.value.trim();
        if (k.isEmpty || v.isEmpty || !seenBodyKeys.add(k)) continue;
        bodySignals.add('$k: $v');
      }
    }

    final trendStr = moods.isEmpty
        ? (isId ? '${sample.length} catatan gejala' : '${sample.length} check-ins')
        : (moods.length >= 2 && moods.first != moods.last
            ? '${moods.first} → ${moods.last}'
            : moods.last);

    final windowLabel = recent.isNotEmpty
        ? (isId ? '7 hari' : '7d')
        : (isId ? 'terakhir' : 'recent');

    final subtitle = isId
        ? '$trendStr ($windowLabel) · tanpa teks jurnal'
        : '$trendStr ($windowLabel) · no journal text';

    final extraParts = <String>[
      if (tags.isNotEmpty)
        isId ? 'gejala: ${tags.join(', ')}' : 'symptoms: ${tags.join(', ')}',
      if (bodySignals.isNotEmpty)
        isId
            ? 'perubahan tubuh: ${bodySignals.join(', ')}'
            : 'body notes: ${bodySignals.join(', ')}',
    ];
    final suffix = extraParts.isNotEmpty ? '; ${extraParts.join('; ')}' : '';

    final line = isId
        ? '• Mood ($windowLabel): $trendStr (${sample.length} check-in)$suffix.'
        : '• Mood ($windowLabel): $trendStr (${sample.length} check-ins)$suffix.';

    return CompanionContextItem(
      kind: CompanionContextKind.mood,
      title: title,
      subtitle: subtitle,
      summaryLine: line,
    );
  }

  // ── 2. Today's Routine (status, adherence & timing ONLY; never includes medication names or doses)
  CompanionContextItem _buildRoutine(bool isId, DateTime clock) {
    final title = CompanionContextKind.routine.labelFor(isId ? 'id' : 'en');
    final activeTherapies = therapies.where((t) => !t.asNeeded).toList();
    if (activeTherapies.isEmpty) {
      return CompanionContextItem(
        kind: CompanionContextKind.routine,
        title: title,
        subtitle:
            isId ? 'Belum ada jadwal rutin' : 'No scheduled routine yet',
      );
    }

    final today = DateTime(clock.year, clock.month, clock.day);
    final slots = buildSlots(activeTherapies, logs, prefs, back: 7, ahead: 2);
    final todaySlots = slots.where((s) => sameDay(s.at, today)).toList()
      ..sort((a, b) => a.at.compareTo(b.at));

    final recentWindow = slots
        .where((s) => !s.at.isAfter(clock) && daysBetween(s.at, today) <= 7)
        .toList();
    final recentTaken = recentWindow.where((s) => s.taken).length;
    final recentTotal = recentWindow.length;
    final overdueCount = slots
        .where((s) => s.status == 'overdue' && daysBetween(s.at, today) <= 3)
        .length;
    final adherencePart = recentTotal >= 2
        ? (isId
            ? '; kepatuhan 7 hari: ${(recentTaken * 100 / recentTotal).round()}%'
            : '; 7d adherence: ${(recentTaken * 100 / recentTotal).round()}%')
        : '';
    final overduePart = overdueCount > 0
        ? (isId ? '; $overdueCount terlambat' : '; $overdueCount overdue')
        : '';

    if (todaySlots.isEmpty) {
      final upcoming = slots
          .where((s) => s.pending && s.at.isAfter(clock))
          .toList()
        ..sort((a, b) => a.at.compareTo(b.at));
      if (upcoming.isEmpty) {
        final sub = isId
            ? 'Tidak ada jadwal hari ini · tanpa nama obat'
            : 'Rest day today · no med names';
        final line = isId
            ? '• Rutinitas hari ini: tidak ada jadwal wajib hari ini$overduePart$adherencePart.'
            : "• Today's routine: no scheduled items due today$overduePart$adherencePart.";
        return CompanionContextItem(
          kind: CompanionContextKind.routine,
          title: title,
          subtitle: sub,
          summaryLine: line,
        );
      }
      final nextAt = upcoming.first.at;
      final daysAhead =
          daysBetween(today, DateTime(nextAt.year, nextAt.month, nextAt.day));
      final sub = isId
          ? 'Hari jeda · berikutnya $daysAhead hari lagi'
          : 'Rest day · next in $daysAhead d';
      final line = isId
          ? '• Rutinitas hari ini: hari jeda (jadwal berikutnya dalam $daysAhead hari pukul ${DateFormat('HH:mm').format(nextAt)})$overduePart$adherencePart.'
          : "• Today's routine: rest day (next scheduled item in $daysAhead days at ${DateFormat('HH:mm').format(nextAt)})$overduePart$adherencePart.";
      return CompanionContextItem(
        kind: CompanionContextKind.routine,
        title: title,
        subtitle: sub,
        summaryLine: line,
      );
    }

    final doneCount = todaySlots.where((s) => s.taken).length;
    final total = todaySlots.length;
    final nextPending = todaySlots.where((s) => s.pending).toList();
    final nextTime = nextPending.isNotEmpty
        ? DateFormat('HH:mm').format(nextPending.first.at)
        : null;

    final subtitle = isId
        ? '$doneCount dari $total selesai · tanpa nama obat'
        : '$doneCount of $total completed · no med names';
    final nextSuffix = nextTime != null
        ? (isId ? '; jadwal berikutnya pukul $nextTime' : '; next at $nextTime')
        : (isId ? '; semua jadwal hari ini selesai' : '; all done for today');
    final line = isId
        ? '• Rutinitas hari ini: $doneCount dari $total jadwal selesai$nextSuffix$overduePart$adherencePart.'
        : "• Today's routine: $doneCount of $total scheduled items completed$nextSuffix$overduePart$adherencePart.";

    return CompanionContextItem(
      kind: CompanionContextKind.routine,
      title: title,
      subtitle: subtitle,
      summaryLine: line,
    );
  }

  // ── 3. Workout & Movement (session count, duration, mode & effort; no private notes)
  CompanionContextItem _buildWorkout(bool isId, DateTime clock) {
    final title = CompanionContextKind.workout.labelFor(isId ? 'id' : 'en');
    if (workoutLogs.isEmpty) {
      return CompanionContextItem(
        kind: CompanionContextKind.workout,
        title: title,
        subtitle: isId ? 'Belum ada sesi latihan' : 'No workout sessions yet',
      );
    }

    final sorted = [...workoutLogs]..sort((a, b) => b.at.compareTo(a.at));
    final cutoff = clock.subtract(const Duration(days: 7));
    final recent = sorted.where((w) => !w.at.isBefore(cutoff)).toList();
    final latest = sorted.first;

    String effortLabel(WorkoutSessionLog w) {
      final eff = switch (w.effort) {
        'easy' => isId ? 'ringan' : 'easy',
        'tough' => isId ? 'menantang' : 'tough',
        _ => isId ? 'pas' : 'just right',
      };
      if (w.wasLightMode) {
        return isId ? 'mode ringan, terasa $eff' : 'light mode, felt $eff';
      }
      return isId ? 'terasa $eff' : 'felt $eff';
    }

    if (recent.isEmpty) {
      final daysAgo = daysBetween(latest.at, clock).clamp(0, 999);
      final subtitle = isId
          ? 'Terakhir $daysAgo hari lalu · ${latest.routineTitle}'
          : 'Last $daysAgo d ago · ${latest.routineTitle}';
      final line = isId
          ? '• Workout: sesi terakhir $daysAgo hari lalu (${latest.routineTitle}, ${(latest.durationSec / 60).round()} menit, ${effortLabel(latest)}).'
          : '• Workout: last session was $daysAgo days ago (${latest.routineTitle}, ${(latest.durationSec / 60).round()} min, ${effortLabel(latest)}).';
      return CompanionContextItem(
        kind: CompanionContextKind.workout,
        title: title,
        subtitle: subtitle,
        summaryLine: line,
      );
    }

    final avgMin = (recent.fold<int>(0, (s, w) => s + w.durationSec) /
            recent.length /
            60)
        .round()
        .clamp(1, 300);
    final subtitle = isId
        ? '${recent.length} sesi minggu ini · rata-rata $avgMin mnt'
        : '${recent.length} sessions this week · avg $avgMin min';
    final line = isId
        ? '• Workout (7 hari): ${recent.length} sesi selesai (rata-rata $avgMin mnt, terakhir: ${latest.routineTitle}, ${effortLabel(latest)}).'
        : '• Workout (7d): ${recent.length} sessions done (avg $avgMin min, latest: ${latest.routineTitle}, ${effortLabel(latest)}).';

    return CompanionContextItem(
      kind: CompanionContextKind.workout,
      title: title,
      subtitle: subtitle,
      summaryLine: line,
    );
  }

  // ── 4. Voice Practice (numeric pitch & range label summary only; zero audio)
  CompanionContextItem _buildVoice(bool isId) {
    final title = CompanionContextKind.voice.labelFor(isId ? 'id' : 'en');
    if (voiceResults.isEmpty) {
      return CompanionContextItem(
        kind: CompanionContextKind.voice,
        title: title,
        subtitle: isId ? 'Belum ada sesi suara' : 'No voice sessions yet',
      );
    }

    final sorted = [...voiceResults]..sort((a, b) => b.at.compareTo(a.at));
    final sample = sorted.take(5).toList();
    final avgHz =
        (sample.fold<double>(0, (s, v) => s + v.avgHz) / sample.length).round();
    final latest = sorted.first;

    String trend = isId ? 'stabil' : 'steady';
    if (sample.length >= 3) {
      final delta = sample.first.avgHz - sample.last.avgHz;
      if (delta >= 6) {
        trend = isId ? 'tren naik' : 'upward trend';
      } else if (delta <= -6) {
        trend = isId ? 'tren lebih rendah' : 'lower trend';
      }
    }

    final catName = _voiceCategoryName(latest.category, isId);
    final ctxTag = (latest.contextTag ?? '').trim();
    final ctxPart = ctxTag.isNotEmpty
        ? (isId ? ', konteks: $ctxTag' : ', context: $ctxTag')
        : '';

    final subtitle = isId
        ? 'Rata-rata $avgHz Hz · $catName'
        : '$avgHz Hz average · $catName';
    final line = isId
        ? '• Latihan Suara (${sample.length} sesi terakhir): rata-rata $avgHz Hz, kategori $catName (terbaru ${latest.minHz.round()}–${latest.maxHz.round()} Hz, $trend$ctxPart).'
        : '• Voice Practice (last ${sample.length}): $avgHz Hz avg, $catName (latest ${latest.minHz.round()}–${latest.maxHz.round()} Hz, $trend$ctxPart).';

    return CompanionContextItem(
      kind: CompanionContextKind.voice,
      title: title,
      subtitle: subtitle,
      summaryLine: line,
    );
  }

  // ── 5. Journey & Milestones (duration, milestone count, recent titles; no notes/photos)
  CompanionContextItem _buildJourney(bool isId, DateTime clock) {
    final title = CompanionContextKind.journey.labelFor(isId ? 'id' : 'en');
    final hrtStart = effectiveHrtStart(prefs, therapies, logs);
    final allDates = <DateTime>[
      if (hrtStart != null) hrtStart,
      for (final m in milestones) m.at,
      for (final l in logs) l.at,
      for (final t in therapies) t.start,
    ]..sort();

    if (allDates.isEmpty && moments.isEmpty) {
      return CompanionContextItem(
        kind: CompanionContextKind.journey,
        title: title,
        subtitle: isId ? 'Belum ada catatan perjalanan' : 'No journey logs yet',
      );
    }

    String spanText = '';
    final origin = hrtStart ?? (allDates.isNotEmpty ? allDates.first : null);
    if (origin != null) {
      final days = daysBetween(origin, clock).clamp(0, 99999);
      if (days >= 30) {
        final months = (days / 30).floor();
        spanText = isId ? '$months bulan' : '$months mo';
      } else {
        spanText = isId ? '$days hari' : '$days d';
      }
    }

    final parts = <String>[
      if (spanText.isNotEmpty) spanText,
      if (milestones.isNotEmpty)
        isId ? '${milestones.length} milestone' : '${milestones.length} milestones',
      if (moments.isNotEmpty)
        isId ? '${moments.length} momen' : '${moments.length} moments',
    ];

    final sortedMilestones = [...milestones]..sort((a, b) => b.at.compareTo(a.at));
    final recentTitles = [
      for (final m in sortedMilestones.take(3))
        if (m.title.trim().isNotEmpty) '"${m.title.trim()}"',
    ];

    final subtitle = parts.join(' · ');
    final latestSuffix = recentTitles.isNotEmpty
        ? (isId
            ? ' (terbaru: ${recentTitles.join(', ')})'
            : ' (recent: ${recentTitles.join(', ')})')
        : '';
    final line = isId
        ? '• Perjalanan: ${parts.join(', ')}$latestSuffix.'
        : '• Journey: ${parts.join(', ')}$latestSuffix.';

    return CompanionContextItem(
      kind: CompanionContextKind.journey,
      title: title,
      subtitle: subtitle,
      summaryLine: line,
    );
  }

  // ── 6. Active Regimen (Care & Tracking — strictly opt-in; medications, doses, routes & schedules)
  CompanionContextItem _buildRegimen(bool isId) {
    final title = CompanionContextKind.regimen.labelFor(isId ? 'id' : 'en');
    if (therapies.isEmpty) {
      return CompanionContextItem(
        kind: CompanionContextKind.regimen,
        title: title,
        subtitle: isId ? 'Belum ada terapi aktif' : 'No active therapies yet',
      );
    }

    String routeLabel(Therapy t) {
      final base = switch (t.route) {
        'inj' => isId ? 'injeksi' : 'injection',
        'oral' => 'oral',
        'sublingual' => 'sublingual',
        'patch' => isId ? 'koyo/patch' : 'patch',
        'gel' => 'gel',
        'implant' => isId ? 'implan' : 'implant',
        'supp' => isId ? 'supositoria' : 'suppository',
        'spray' => 'spray',
        'drops' => isId ? 'tetes' : 'drops',
        _ => isId ? 'lainnya' : 'other',
      };
      if (t.route == 'inj' && (t.injType ?? '').trim().isNotEmpty) {
        return '$base ${t.injType!.toUpperCase()}';
      }
      return base;
    }

    String cadenceLabel(Therapy t) {
      if (t.asNeeded) return isId ? 'sesuai kebutuhan' : 'as needed';
      switch (t.kind) {
        case 'weekly':
          const enDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
          const idDays = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
          final names = isId ? idDays : enDays;
          final ds = [...t.weekdays]..sort();
          final dStr = ds.map((d) => names[(d - 1).clamp(0, 6)]).join(', ');
          return isId ? 'tiap $dStr' : 'every $dStr';
        case 'monthly':
          return isId ? 'tiap bulan tgl ${t.monthDay}' : 'monthly day ${t.monthDay}';
        default:
          if (t.everyDays <= 1) {
            return t.times.length > 1
                ? (isId ? 'tiap hari ${t.times.length}x' : 'daily ${t.times.length}x')
                : (isId ? 'tiap hari' : 'daily');
          }
          return isId ? 'tiap ${t.everyDays} hari' : 'every ${t.everyDays}d';
      }
    }

    final entries = <String>[];
    for (final t in therapies.take(6)) {
      final primaryComp = compoundOf(t.compound)?.en;
      final doseStr = '${fmt(t.dose)} ${t.doseUnit}';
      final primaryPart = (primaryComp != null &&
              primaryComp.toLowerCase() != t.name.trim().toLowerCase())
          ? '$primaryComp $doseStr'
          : doseStr;

      String detail = primaryPart;
      if (t.secondaryHormoneId != null && t.secondaryDose != null) {
        final secComp = compoundOf(t.secondaryCompound)?.en ??
            presetOf(t.secondaryHormoneId!).en;
        final secUnit = t.secondaryDoseUnit ?? 'mg';
        detail = '$primaryPart + $secComp ${fmt(t.secondaryDose!)} $secUnit';
      }
      entries.add('${t.name} ($detail, ${routeLabel(t)}, ${cadenceLabel(t)})');
    }

    final subtitle = isId
        ? '${therapies.length} terapi aktif · hanya untuk pesan ini'
        : '${therapies.length} active · for this message only';
    final line = isId
        ? '• Terapi aktif: ${entries.join('; ')}.'
        : '• Active regimen: ${entries.join('; ')}.';

    return CompanionContextItem(
      kind: CompanionContextKind.regimen,
      title: title,
      subtitle: subtitle,
      summaryLine: line,
    );
  }

  // ── 7. Supplies & Stock (Care & Tracking — low/expiring items & remaining coverage; opt-in)
  CompanionContextItem _buildSupplies(bool isId, DateTime clock) {
    final title = CompanionContextKind.supplies.labelFor(isId ? 'id' : 'en');
    if (supplies.isEmpty) {
      return CompanionContextItem(
        kind: CompanionContextKind.supplies,
        title: title,
        subtitle: isId ? 'Belum ada data stok' : 'No supplies tracked yet',
      );
    }

    final alertItems = <String>[];
    final healthyItems = <String>[];
    int? minDays;

    for (final s in supplies) {
      final f = estimateSupplyForecast(s, therapies, now: clock);
      final openDays = s.daysToOpenExpiry;
      final openWarning = openDays != null && openDays <= 7;
      final isDepleted = s.qty <= 0;
      final isLow = (f != null && f.needsReorder) || isDepleted || s.low || openWarning;

      final remUnit = s.generic
          ? '${fmt(s.qty)} ${s.unitLabel}'
          : (isId ? '~${s.doses} dosis' : '~${s.doses} doses');
      final daysPart = f != null
          ? (f.daysLeft <= 0
              ? (isId ? ', habis' : ', depleted')
              : (isId ? ', ~${f.daysLeft} hari' : ', ~${f.daysLeft}d left'))
          : '';
      final openPart = openWarning
          ? (openDays <= 0
              ? (isId ? ', melewati batas pakai vial' : ', past vial beyond-use')
              : (isId ? ', batas pakai vial ${openDays}h' : ', vial beyond-use ${openDays}d'))
          : '';

      if (isLow) {
        if (f != null && (minDays == null || f.daysLeft < minDays)) {
          minDays = f.daysLeft;
        } else if (isDepleted) {
          minDays = 0;
        }
        if (alertItems.length < 4) {
          alertItems.add('${s.name} ($remUnit$daysPart$openPart)');
        }
      } else if (healthyItems.length < 3) {
        healthyItems.add('${s.name} ($remUnit)');
      }
    }

    if (alertItems.isEmpty) {
      final subtitle = isId
          ? '${supplies.length} item tercatat · semua aman'
          : '${supplies.length} tracked · all stocked';
      final detail = healthyItems.isNotEmpty ? ': ${healthyItems.join(', ')}' : '';
      final line = isId
          ? '• Stok (${supplies.length} item aman)$detail.'
          : '• Supplies (${supplies.length} items stocked)$detail.';
      return CompanionContextItem(
        kind: CompanionContextKind.supplies,
        title: title,
        subtitle: subtitle,
        summaryLine: line,
      );
    }

    final daysStr = minDays != null
        ? (minDays <= 0
            ? (isId ? 'habis' : 'depleted')
            : (isId ? '~$minDays hari lagi' : '~$minDays days left'))
        : '';
    final subtitle = isId
        ? '${alertItems.length} item perlu perhatian${daysStr.isNotEmpty ? ' ($daysStr)' : ''}'
        : '${alertItems.length} need attention${daysStr.isNotEmpty ? ' ($daysStr)' : ''}';
    final line = isId
        ? '• Stok menipis/perhatian: ${alertItems.join('; ')}.'
        : '• Supplies needing attention: ${alertItems.join('; ')}.';

    return CompanionContextItem(
      kind: CompanionContextKind.supplies,
      title: title,
      subtitle: subtitle,
      summaryLine: line,
    );
  }

  // ── 8. Body & Sizes (Care & Tracking — latest numeric metrics & baseline deltas; excludes private notes)
  CompanionContextItem _buildBody(bool isId, DateTime clock) {
    final title = CompanionContextKind.body.labelFor(isId ? 'id' : 'en');
    if (measurements.isEmpty) {
      return CompanionContextItem(
        kind: CompanionContextKind.body,
        title: title,
        subtitle:
            isId ? 'Belum ada pengukuran tubuh' : 'No body measurements yet',
      );
    }

    final sorted = [...measurements]..sort((a, b) => b.at.compareTo(a.at));
    final latest = sorted.first;
    final baseline = sorted.length >= 2 ? sorted.last : null;
    final daysAgo = daysBetween(latest.at, clock).clamp(0, 9999);

    String fmtMetric(String label, double? cur, double? prev, String unit) {
      if (cur == null) return '';
      final val = cur.toStringAsFixed(1);
      if (prev != null && (cur - prev).abs() >= 0.2) {
        final d = cur - prev;
        final sign = d > 0 ? '+' : '';
        return '$label $val $unit ($sign${d.toStringAsFixed(1)})';
      }
      return '$label $val $unit';
    }

    final whr = latest.waistToHipRatio;
    final metrics = <String>[
      fmtMetric(isId ? 'dada' : 'bust', latest.bustCm, baseline?.bustCm, 'cm'),
      fmtMetric(isId ? 'underbust' : 'underbust', latest.underbustCm,
          baseline?.underbustCm, 'cm'),
      fmtMetric(isId ? 'pinggang' : 'waist', latest.waistCm, baseline?.waistCm, 'cm'),
      fmtMetric(isId ? 'pinggul' : 'hips', latest.hipsCm, baseline?.hipsCm, 'cm'),
      fmtMetric(isId ? 'bahu' : 'shoulder', latest.shoulderCm,
          baseline?.shoulderCm, 'cm'),
      fmtMetric(isId ? 'berat' : 'weight', latest.weight, baseline?.weight, 'kg'),
      fmtMetric(isId ? 'tinggi' : 'height', latest.height, baseline?.height, 'cm'),
      if (whr != null) 'WHR ${whr.toStringAsFixed(2)}',
    ].where((s) => s.isNotEmpty).toList();

    if (metrics.isEmpty) {
      return CompanionContextItem(
        kind: CompanionContextKind.body,
        title: title,
        subtitle:
            isId ? 'Pembaruan $daysAgo hari lalu' : 'Updated $daysAgo d ago',
        summaryLine: isId
            ? '• Tubuh & Ukuran: pembaruan terakhir $daysAgo hari lalu.'
            : '• Body & Sizes: latest measurement logged $daysAgo days ago.',
      );
    }

    final when = daysAgo == 0
        ? (isId ? 'hari ini' : 'today')
        : (isId ? '$daysAgo hari lalu' : '${daysAgo}d ago');
    final subtitle = '$when · ${metrics.take(2).join(', ')}';
    final line = isId
        ? '• Tubuh ($when): ${metrics.join(', ')}.'
        : '• Body ($when): ${metrics.join(', ')}.';

    return CompanionContextItem(
      kind: CompanionContextKind.body,
      title: title,
      subtitle: subtitle,
      summaryLine: line,
    );
  }

  // ── 9. Hormone Rhythm & Labs (Care & Tracking — cycle phase, PK estimates & latest lab per hormone; no private notes)
  CompanionContextItem _buildLabs(bool isId, DateTime clock) {
    final title = CompanionContextKind.labs.labelFor(isId ? 'id' : 'en');
    final periodic = therapies
        .where((t) => !t.asNeeded && cycleOf(t) >= 2)
        .toList()
      ..sort((a, b) => cycleOf(b).compareTo(cycleOf(a)));
    final sortedLabs = [...labs]..sort((a, b) => b.at.compareTo(a.at));

    final simHormones = <String>{
      for (final t in therapies) ...[
        if (pkOf(t.pk) != null) t.hormoneId,
        if (pkOf(t.secondaryPk) != null && t.secondaryHormoneId != null)
          t.secondaryHormoneId!,
      ]
    };

    if (periodic.isEmpty && sortedLabs.isEmpty && simHormones.isEmpty) {
      return CompanionContextItem(
        kind: CompanionContextKind.labs,
        title: title,
        subtitle: isId
            ? 'Belum ada data siklus atau lab'
            : 'No cycle or lab records yet',
      );
    }

    final cycleParts = <String>[];
    for (final t in periodic.take(2)) {
      final cycle = cycleOf(t);
      final tLogs = logs
          .where((l) => l.therapyId == t.id && !l.skipped)
          .toList()
        ..sort((a, b) => b.at.compareTo(a.at));
      if (tLogs.isEmpty) continue;
      final dayInCycle = (daysBetween(tLogs.first.at, clock) + 1).clamp(1, cycle);
      final ratio = dayInCycle / cycle;
      final phase = ratio >= 0.72
          ? (isId ? 'mendekati akhir siklus' : 'near trough')
          : (ratio <= 0.35
              ? (isId ? 'awal siklus' : 'early cycle')
              : (isId ? 'pertengahan siklus' : 'mid-cycle'));
      final hName = presetOf(t.hormoneId).en;
      cycleParts.add(isId
          ? '$hName hari ke-$dayInCycle/$cycle ($phase)'
          : '$hName day $dayInCycle/$cycle ($phase)');
    }

    final estParts = <String>[];
    for (final h in simHormones) {
      final xs = intakesFor(h, therapies, logs);
      if (xs.isEmpty) continue;
      final p = presetOf(h);
      final u = prefs.unitOf(h);
      final f = p.units[u] ?? 1.0;
      final v = levelAt(xs, clock) / f;
      if (v > 0 && v.isFinite) {
        estParts.add(
          'est. ${p.en} ~${fmtHormone(v, h, u, estimate: true)} $u',
        );
      }
    }

    final latestByHormone = <String, Lab>{};
    for (final l in sortedLabs) {
      latestByHormone.putIfAbsent(l.hormoneId, () => l);
    }
    final labParts = <String>[];
    for (final latest in latestByHormone.values) {
      final daysAgo = daysBetween(latest.at, clock).clamp(0, 9999);
      final when = daysAgo >= 14
          ? (isId ? '${(daysAgo / 7).round()} mgg lalu' : '${(daysAgo / 7).round()}w ago')
          : (daysAgo == 0
              ? (isId ? 'hari ini' : 'today')
              : (isId ? '$daysAgo hari lalu' : '${daysAgo}d ago'));
      final cmpPrefix = latest.cmp ?? '';
      final valStr = fmtHormone(latest.value, latest.hormoneId, latest.unit);
      final hName = presetOf(latest.hormoneId).en;
      final band = targets[latest.hormoneId];
      String targetStatus = '';
      if (band != null && band.length >= 2 && latest.cmp == null) {
        if (latest.base >= band[0] && latest.base <= band[1]) {
          targetStatus = isId ? ' [dalam target]' : ' [in target]';
        } else if (latest.base < band[0]) {
          targetStatus = isId ? ' [di bawah target]' : ' [below target]';
        } else {
          targetStatus = isId ? ' [di atas target]' : ' [above target]';
        }
      }
      labParts.add('$hName $cmpPrefix$valStr ${latest.unit} ($when)$targetStatus');
    }

    final parts = <String>[
      if (cycleParts.isNotEmpty) cycleParts.join(', '),
      if (estParts.isNotEmpty) estParts.join(', '),
      if (labParts.isNotEmpty)
        isId ? 'lab terbaru: ${labParts.join(', ')}' : 'latest labs: ${labParts.join(', ')}',
    ];
    if (parts.isEmpty) {
      return CompanionContextItem(
        kind: CompanionContextKind.labs,
        title: title,
        subtitle: isId
            ? 'Belum ada log siklus/lab terbaru'
            : 'No recent cycle or lab logs',
      );
    }

    final lead = labParts.isNotEmpty
        ? (isId ? '${labParts.length} hormon lab' : '${labParts.length} lab markers')
        : (estParts.isNotEmpty ? estParts.first : cycleParts.first);
    final subtitle = isId
        ? '$lead · hanya untuk pesan ini'
        : '$lead · for this message only';
    final line = isId
        ? '• Ritme & Lab: ${parts.join('; ')}.'
        : '• Rhythm & Labs: ${parts.join('; ')}.';

    return CompanionContextItem(
      kind: CompanionContextKind.labs,
      title: title,
      subtitle: subtitle,
      summaryLine: line,
    );
  }

  static String _voiceCategoryName(VoicePitchCategory c, bool isId) => switch (c) {
        VoicePitchCategory.veryDeep => isId ? 'sangat dalam' : 'very deep',
        VoicePitchCategory.deep => isId ? 'dalam' : 'deep',
        VoicePitchCategory.low => isId ? 'rendah' : 'low conversational',
        VoicePitchCategory.midLow => isId ? 'menengah-rendah' : 'mid-low',
        VoicePitchCategory.neutral => isId ? 'netral' : 'neutral',
        VoicePitchCategory.softHigh => isId ? 'tinggi lembut' : 'soft high',
        VoicePitchCategory.bright => isId ? 'cerah' : 'bright',
        VoicePitchCategory.veryHigh => isId ? 'sangat tinggi' : 'very high',
      };

  static String _moodWord(String raw, bool isId) => switch (raw.toLowerCase()) {
        'happy' => isId ? 'senang' : 'happy',
        'calm' => isId ? 'tenang' : 'calm',
        'neutral' => isId ? 'biasa saja' : 'neutral',
        'low' => isId ? 'lelah/drop' : 'low',
        'anxious' => isId ? 'cemas' : 'anxious',
        _ => raw,
      };

  static String _humanizeTag(String raw) =>
      raw.replaceAll('_', ' ').replaceAll('-', ' ').trim();
}
