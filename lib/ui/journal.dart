import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../models.dart';
import '../repo.dart';
import '../schedule.dart';
import '../theme.dart';
import 'body.dart';
import 'responsive.dart';
import '../l10n.dart';

Color moodColor(String? k) => switch (k) {
      'happy' => C.coral, // Eternal Dusk Coral
      'calm' => Pastel.mint, // Mint Harmony
      'low' => const Color(0xFF9B8EC4), // Muted Twilight Violet
      'anxious' => C.rose, // Twilight Rose
      _ => C.lavender, // Eternal Dusk Lavender
    };

/// Daftar jurnal dengan penyaring, dipakai di tab Kalender.
class JournalView extends ConsumerStatefulWidget {
  const JournalView({super.key});
  @override
  ConsumerState<JournalView> createState() => _JournalViewState();
}

class _JournalViewState extends ConsumerState<JournalView> {
  String filter = 'all';

  @override
  Widget build(BuildContext context) {
    final all = <JournalEntry>[
      ...(ref.watch(journalProvider).value ?? <JournalEntry>[])
    ]..sort((a, b) => b.at.compareTo(a.at));
    final shown = all
        .where((e) => switch (filter) {
              'mood' => e.hasMood,
              'body' => e.hasBody,
              'symptoms' => e.hasSymptoms,
              'text' => e.hasText,
              _ => true,
            })
        .toList();

    final rows = <Widget>[];
    DateTime? day;
    for (final e in shown) {
      if (day == null || !sameDay(day, e.at)) {
        day = e.at;
        rows.add(Padding(
          padding: const EdgeInsets.fromLTRB(4, 14, 0, 8),
          child: Text(DateFormat('EEEE, d MMMM y', L10n.code).format(e.at),
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700)),
        ));
      }
      rows.add(JournalTile(e: e));
    }

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: pillButton(
            tr('Write'),
            () => showSheet(context, const JournalSheet()),
            icon: LucideIcons.pencil,
          ),
        ),
        gap(12),
        AppCard(
          padding: EdgeInsets.zero,
          child: ListTile(
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(R.card)),
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const BodyPage())),
            leading: Icon(LucideIcons.accessibility, color: C.peony),
            title: Text(tr('Body & changes'),
                style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(tr('Timeline by body area')),
            trailing: Icon(LucideIcons.chevronRight,
                size: 18, color: C.iconDefault),
          ),
        ),
        gap(12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final item in [
                ('all', tr('All')),
                ('mood', tr('Mood')),
                ('body', tr('Body')),
                ('symptoms', tr('Symptoms')),
                ('text', tr('Notes')),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(item.$2),
                    selected: filter == item.$1,
                    selectedColor: C.cloudWhite,
                    backgroundColor: context.lunera.surface,
                    labelStyle: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: filter == item.$1
                          ? C.obsidianInk
                          : context.lunera.textSecondary,
                    ),
                    side: BorderSide(
                      color: filter == item.$1
                          ? C.cloudWhite
                          : context.lunera.border,
                    ),
                    showCheckmark: false,
                    onSelected: (_) => setState(() => filter = item.$1),
                  ),
                ),
            ],
          ),
        ),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: Text(tr(
                'No entries yet. Log your mood, body changes, or anything you want to remember.')),
          ),
      ],
    );

    return ListView.builder(
      padding: context.pagePadding(top: 8, bottom: 32),
      itemCount: 1 + rows.length,
      itemBuilder: (context, index) => AdaptivePageFrame(
        maxWidth: 860,
        child: index == 0 ? header : rows[index - 1],
      ),
    );
  }
}

class JournalTile extends StatelessWidget {
  const JournalTile({super.key, required this.e});
  final JournalEntry e;

  @override
  Widget build(BuildContext context) {
    final m = e.mood == null ? null : moods[e.mood];
    final title = (m == null ? null : tr(m.$1)) ??
        (e.hasSymptoms
            ? tr('Symptom check-in')
            : (e.hasBody ? tr('Body changes') : tr('Notes')));
    final symptomSummary = [
      for (final s in e.symptoms)
        if (symptomPresets[s] case final p?) tr(p.$1),
    ].join(', ');
    final lines = [
      DateFormat('HH:mm').format(e.at),
      if (symptomSummary.isNotEmpty) symptomSummary,
      if (e.hasText) e.text!,
      for (final b in e.body.entries) '${tr(b.key)}: ${b.value}',
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        padding: EdgeInsets.zero,
        radius: 22,
        child: ListTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          onTap: () => showSheet(context, JournalSheet(initial: e)),
          leading: CircleAvatar(
            backgroundColor: C.peony.withValues(alpha: .14),
            child: Icon(
              m?.$2 ??
                  (e.hasSymptoms
                      ? LucideIcons.heartPulse
                      : (e.hasBody
                          ? LucideIcons.accessibility
                          : LucideIcons.notebookPen)),
              color: C.peony,
            ),
          ),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(lines.join('\n'),
              maxLines: 6, overflow: TextOverflow.ellipsis),
          isThreeLine: lines.length > 1,
        ),
      ),
    );
  }
}

/// Entri baru, atau ubah [initial]. [presetMood] mengisi suasana hati dari kartu di beranda.
class JournalSheet extends ConsumerStatefulWidget {
  const JournalSheet({super.key, this.initial, this.presetMood});
  final JournalEntry? initial;
  final String? presetMood;
  @override
  ConsumerState<JournalSheet> createState() => _JournalSheetState();
}

class _JournalSheetState extends ConsumerState<JournalSheet> {
  late String? mood = widget.initial?.mood ?? widget.presetMood;
  late DateTime at = widget.initial?.at ?? DateTime.now();
  late final text = TextEditingController(text: widget.initial?.text ?? '');
  late final Map<String, TextEditingController> ctrls = {
    for (final b in (widget.initial?.body ?? const <String, String>{}).entries)
      b.key: TextEditingController(text: b.value),
  };
  late final Set<String> symptoms = {
    ...(widget.initial?.symptoms ?? const <String>[])
  };

  Future<void> _pick() async {
    final d = await showDatePicker(
        context: context,
        initialDate: at,
        firstDate: DateTime(2000),
        lastDate: DateTime.now());
    if (d == null || !mounted) return;
    final t = await showTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(at));
    if (t == null) return;
    setState(() => at = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  void _save() {
    final body = {
      for (final c in ctrls.entries)
        if (c.value.text.trim().isNotEmpty) c.key: c.value.text.trim(),
    };
    final note = text.text.trim();
    if (mood == null && body.isEmpty && symptoms.isEmpty && note.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr(
              'Fill in at least one: mood, symptoms, body changes, or a note.'))));
      return;
    }
    final entry = JournalEntry(
      id: widget.initial?.id ?? '',
      at: at,
      mood: mood,
      body: body,
      symptoms: symptoms.toList(),
      text: note.isEmpty ? null : note,
    );
    final repo = ref.read(repoProvider);
    if (widget.initial == null) {
      repo?.addJournal(entry);
    } else {
      repo?.updateJournal(entry);
    }
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    if (!await confirm(context, tr('Delete this journal entry?')) || !mounted) {
      return;
    }
    ref.read(repoProvider)?.deleteJournal(widget.initial!.id);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.initial != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(editing ? tr('Edit journal entry') : tr('New journal entry'),
          style: display(28)),
      gap(16),
      Text(tr('Mood')),
      gap(4),
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final m in moods.entries)
          ChoiceChip(
            avatar: Icon(m.value.$2, size: 18),
            label: Text(tr(m.value.$1)),
            selected: mood == m.key,
            onSelected: (v) => setState(() => mood = v ? m.key : null),
          ),
      ]),
      gap(10),
      OutlinedButton.icon(
        onPressed: _pick,
        icon: const Icon(LucideIcons.clock, size: 18),
        label: Text(DateFormat('d MMM y, HH:mm', L10n.code).format(at)),
      ),
      gap(14),
      Text(tr('Symptoms & check-in')),
      gap(4),
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final s in symptomPresets.entries)
          FilterChip(
            avatar: Icon(s.value.$2, size: 15),
            label: Text(tr(s.value.$1)),
            selected: symptoms.contains(s.key),
            onSelected: (v) => setState(() {
              if (v) {
                symptoms.add(s.key);
              } else {
                symptoms.remove(s.key);
              }
            }),
          ),
      ]),
      gap(14),
      Text(tr('Body changes')),
      gap(4),
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final a in bodyAreas)
          FilterChip(
            label: Text(tr(a)),
            selected: ctrls.containsKey(a),
            onSelected: (v) => setState(() {
              if (v) {
                ctrls[a] = TextEditingController();
              } else {
                ctrls.remove(a)?.dispose();
              }
            }),
          ),
      ]),
      for (final c in ctrls.entries) ...[
        gap(10),
        TextField(
            controller: c.value,
            decoration: InputDecoration(
                labelText: tr(c.key),
                hintText: tr('What do you feel or notice?'))),
      ],
      gap(14),
      TextField(
          controller: text,
          maxLines: 4,
          minLines: 2,
          decoration: InputDecoration(labelText: tr('Notes'))),
      gap(18),
      Row(children: [
        if (editing)
          TextButton.icon(
              onPressed: _delete,
              icon: const Icon(LucideIcons.trash2),
              label: Text(tr('Delete'))),
        Expanded(
            child:
                pillButton(editing ? tr('Save changes') : tr('Save'), _save)),
      ]),
    ]);
  }
}

/// Di beranda: satu ketukan untuk mencatat suasana hati hari ini.
class MoodQuickCard extends ConsumerWidget {
  const MoodQuickCard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(journalProvider).value ?? <JournalEntry>[];
    final now = DateTime.now();
    final today = entries.where((e) => e.hasMood && sameDay(e.at, now)).toList()
      ..sort((a, b) => b.at.compareTo(a.at));

    Widget card(Widget child, {VoidCallback? onTap}) => Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: AppCard(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
            onTap: onTap,
            child: child,
          ),
        );

    if (today.isNotEmpty) {
      final e = today.first, m = moods[e.mood]!;
      return card(
        Row(children: [
          Icon(m.$2, color: C.peony, size: 30),
          const SizedBox(width: 14),
          Expanded(
              child: Text(tr('Today you feel {0}', [tr(m.$1).toLowerCase()]),
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, color: Colors.white))),
          Icon(LucideIcons.pencil,
              size: 18, color: Pastel.mist.withValues(alpha: .85)),
        ]),
        onTap: () {
          HapticFeedback.selectionClick();
          showSheet(context, JournalSheet(initial: e));
        },
      );
    }
    return card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(tr('How are you feeling today?'),
          style: Theme.of(context)
              .textTheme
              .titleSmall
              ?.copyWith(fontWeight: FontWeight.w700, color: C.mist)),
      gap(6),
      Row(children: [
        for (final m in moods.entries)
          Expanded(
            child: Center(
              child: IconButton(
                  tooltip: tr(m.value.$1),
                  iconSize: 26,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 44, minHeight: 48),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    showSheet(context, JournalSheet(presetMood: m.key));
                  },
                  icon: Icon(m.value.$2,
                      color: Pastel.mist.withValues(alpha: .88)),
                ),
              ),
            ),
      ]),
    ]));
  }
}
