import 'dart:async';

import 'package:flutter/foundation.dart'
    show Uint8List, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../companion_chat.dart';
import '../journal_media.dart';
import '../lock.dart';
import '../models.dart';
import '../repo.dart';
import '../schedule.dart';
import '../theme.dart';
import 'body.dart';
import 'loaders.dart';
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
              'photos' => e.hasPhotos,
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
                ('photos', tr('Photos')),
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

class JournalTile extends ConsumerWidget {
  const JournalTile({super.key, required this.e});
  final JournalEntry e;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(repoProvider);
    final m = e.mood == null ? null : moods[e.mood];
    final title = (m == null ? null : tr(m.$1)) ??
        (e.hasSymptoms
            ? tr('Symptom check-in')
            : (e.hasBody
                ? tr('Body changes')
                : (e.hasText
                    ? tr('Notes')
                    : (e.hasPhotos ? tr('Photos') : tr('Notes')))));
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22)),
              onTap: () => showSheet(context, JournalSheet(initial: e)),
              leading: CircleAvatar(
                backgroundColor: C.peony.withValues(alpha: .14),
                child: Icon(
                  m?.$2 ??
                      (e.hasSymptoms
                          ? LucideIcons.heartPulse
                          : (e.hasBody
                              ? LucideIcons.accessibility
                              : (!e.hasText && e.hasPhotos
                                  ? LucideIcons.image
                                  : LucideIcons.notebookPen))),
                  color: C.peony,
                ),
              ),
              title: Text(title,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(lines.join('\n'),
                  maxLines: 6, overflow: TextOverflow.ellipsis),
              isThreeLine: lines.length > 1,
            ),
            if (e.hasPhotos)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: SizedBox(
                  height: 68,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: e.photoIds.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) => _JournalPhotoThumb(
                      imageId: e.photoIds[i],
                      uid: repo?.uid,
                      repo: repo,
                      size: 68,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Entri baru, atau ubah [initial]. [presetMood] mengisi suasana hati dari kartu di beranda.
class JournalSheet extends ConsumerStatefulWidget {
  const JournalSheet({
    super.key,
    this.initial,
    this.presetMood,
    this.photoPicker,
    this.onSaveEntry,
  });
  final JournalEntry? initial;
  final String? presetMood;
  final Future<Uint8List?> Function(ImageSource source)? photoPicker;
  final Future<void> Function(JournalEntry entry)? onSaveEntry;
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
  late final List<String> _keptPhotoIds =
      List<String>.from(widget.initial?.photoIds ?? const <String>[]);
  final List<String> _removedPhotoIds = <String>[];
  final List<ChatImageAttachment> _newPhotos = <ChatImageAttachment>[];
  bool _preparingPhoto = false;
  bool _saving = false;

  int get _totalPhotos => _keptPhotoIds.length + _newPhotos.length;

  bool get _supportsCamera =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void dispose() {
    text.dispose();
    for (final c in ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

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

  Future<void> _pickPhotos(ImageSource source) async {
    if (_preparingPhoto || _saving) return;
    final remaining = JournalEntry.maxPhotos - _totalPhotos;
    if (remaining <= 0) return;

    final rawFiles = <(Uint8List bytes, String? name)>[];
    try {
      if (widget.photoPicker != null) {
        final raw = await widget.photoPicker!(source);
        if (raw != null && raw.isNotEmpty) {
          rawFiles.add((raw, 'journal.jpg'));
        }
      } else if (source == ImageSource.gallery) {
        final pickedList = await Lock.instance.suppressLockDuring(() async {
          final picker = ImagePicker();
          return picker.pickMultiImage(
            maxWidth: 1600,
            maxHeight: 1600,
            imageQuality: 90,
            limit: remaining,
          );
        });
        for (final picked in pickedList.take(remaining)) {
          final bytes = await picked.readAsBytes();
          if (bytes.isNotEmpty) rawFiles.add((bytes, picked.name));
        }
      } else {
        final picked = await Lock.instance.suppressLockDuring(() async {
          final picker = ImagePicker();
          return picker.pickImage(
            source: ImageSource.camera,
            maxWidth: 1600,
            maxHeight: 1600,
            imageQuality: 90,
          );
        });
        if (picked != null) {
          final bytes = await picked.readAsBytes();
          if (bytes.isNotEmpty) rawFiles.add((bytes, picked.name));
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('Could not open photo picker.'))),
        );
      }
      return;
    }

    if (rawFiles.isEmpty || !mounted) return;
    setState(() => _preparingPhoto = true);
    final compressed = <ChatImageAttachment>[];
    for (final (bytes, name) in rawFiles) {
      final item = await compressCompanionPhoto(bytes, fileName: name);
      if (item != null) compressed.add(item);
    }
    if (!mounted) return;
    setState(() {
      _preparingPhoto = false;
      final slots = JournalEntry.maxPhotos - _totalPhotos;
      if (slots > 0) {
        _newPhotos.addAll(compressed.take(slots));
      }
    });
    if (compressed.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              tr('Could not process that photo. Please try a different image.')),
        ),
      );
    }
  }

  Future<void> _save() async {
    if (_saving || _preparingPhoto) return;
    final body = {
      for (final c in ctrls.entries)
        if (c.value.text.trim().isNotEmpty) c.key: c.value.text.trim(),
    };
    final note = text.text.trim();
    if (mood == null &&
        body.isEmpty &&
        symptoms.isEmpty &&
        note.isEmpty &&
        _totalPhotos == 0) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr(
              'Fill in at least one: mood, symptoms, body changes, a note, or a photo.'))));
      return;
    }

    setState(() => _saving = true);
    final repo = ref.read(repoProvider);
    final addedIds = <String>[];
    for (final photo in _newPhotos) {
      final id = JournalMediaStore.generatePhotoId();
      addedIds.add(id);
      await JournalMediaStore.saveLocal(
        id,
        photo.base64Data,
        uid: repo?.uid,
        predecodedBytes: photo.bytes,
      );
      if (repo != null) {
        unawaited(
          repo
              .saveJournalMedia(
                id,
                photo.base64Data,
                entryId: widget.initial?.id,
              )
              .catchError((_) {}),
        );
      }
    }

    final finalPhotoIds = [
      ..._keptPhotoIds,
      ...addedIds,
    ].take(JournalEntry.maxPhotos).toList();

    final entry = JournalEntry(
      id: widget.initial?.id ?? '',
      at: at,
      mood: mood,
      body: body,
      symptoms: symptoms.toList(),
      text: note.isEmpty ? null : note,
      photoIds: finalPhotoIds,
    );

    if (widget.onSaveEntry != null) {
      await widget.onSaveEntry!(entry);
    } else if (widget.initial == null) {
      unawaited(repo?.addJournal(entry));
    } else {
      unawaited(repo?.updateJournal(entry));
    }

    if (_removedPhotoIds.isNotEmpty) {
      await JournalMediaStore.deleteLocal(_removedPhotoIds, uid: repo?.uid);
      unawaited(
        repo?.deleteJournalMedia(_removedPhotoIds).catchError((_) {}),
      );
    }

    if (mounted) {
      Navigator.pop(context);
    }
  }

  Future<void> _delete() async {
    if (!await confirm(context, tr('Delete this journal entry?')) || !mounted) {
      return;
    }
    final repo = ref.read(repoProvider);
    final ids = widget.initial!.photoIds;
    if (ids.isNotEmpty) {
      await JournalMediaStore.deleteLocal(ids, uid: repo?.uid);
    }
    unawaited(repo?.deleteJournal(widget.initial!.id, photoIds: ids));
    if (mounted) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.initial != null;
    final tokens = context.lunera;
    final repo = ref.watch(repoProvider);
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
      gap(14),
      Row(
        children: [
          Text(
            tr('Photos'),
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: tokens.textPrimary,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '$_totalPhotos/${JournalEntry.maxPhotos}',
            style: TextStyle(fontSize: 12, color: tokens.textSecondary),
          ),
          const Spacer(),
          if (_totalPhotos < JournalEntry.maxPhotos) ...[
            TextButton.icon(
              onPressed: (_preparingPhoto || _saving)
                  ? null
                  : () => _pickPhotos(ImageSource.gallery),
              icon: const Icon(LucideIcons.imagePlus, size: 16),
              label: Text(tr('Gallery')),
            ),
            if (_supportsCamera)
              IconButton(
                tooltip: tr('Camera'),
                onPressed: (_preparingPhoto || _saving)
                    ? null
                    : () => _pickPhotos(ImageSource.camera),
                icon: Icon(LucideIcons.camera,
                    size: 17, color: tokens.brandLavender),
              ),
          ],
        ],
      ),
      if (_preparingPhoto) ...[
        gap(8),
        LuneraProgressBar(
          label: tr('Preparing photo & removing EXIF...'),
          color: tokens.brandLavender,
        ),
      ],
      if (_totalPhotos > 0) ...[
        gap(8),
        SizedBox(
          height: 76,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final id in _keptPhotoIds)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _JournalPhotoThumb(
                    imageId: id,
                    uid: repo?.uid,
                    repo: repo,
                    size: 76,
                    onRemove: _saving
                        ? null
                        : () => setState(() {
                              _keptPhotoIds.remove(id);
                              _removedPhotoIds.add(id);
                            }),
                  ),
                ),
              for (var i = 0; i < _newPhotos.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _MemoryPhotoThumb(
                    bytes: _newPhotos[i].bytes,
                    size: 76,
                    onRemove: _saving
                        ? null
                        : () => setState(() => _newPhotos.removeAt(i)),
                  ),
                ),
            ],
          ),
        ),
      ],
      gap(18),
      Row(children: [
        if (editing)
          TextButton.icon(
              onPressed: _saving ? null : _delete,
              icon: const Icon(LucideIcons.trash2),
              label: Text(tr('Delete'))),
        Expanded(
            child: pillButton(
          editing ? tr('Save changes') : tr('Save'),
          (_saving || _preparingPhoto) ? () {} : _save,
        )),
      ]),
    ]);
  }
}

class _JournalPhotoThumb extends StatefulWidget {
  const _JournalPhotoThumb({
    required this.imageId,
    required this.uid,
    required this.repo,
    this.size = 72,
    this.onRemove,
  });

  final String imageId;
  final String? uid;
  final Repo? repo;
  final double size;
  final VoidCallback? onRemove;

  @override
  State<_JournalPhotoThumb> createState() => _JournalPhotoThumbState();
}

class _JournalPhotoThumbState extends State<_JournalPhotoThumb> {
  Uint8List? _bytes;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _bytes = JournalMediaStore.getCachedBytes(widget.imageId, uid: widget.uid);
    if (_bytes != null) {
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void didUpdateWidget(covariant _JournalPhotoThumb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageId != widget.imageId || oldWidget.uid != widget.uid) {
      _bytes =
          JournalMediaStore.getCachedBytes(widget.imageId, uid: widget.uid);
      _loading = _bytes == null;
      if (_loading) _load();
    }
  }

  Future<void> _load() async {
    final loaded = await JournalMediaStore.loadBytes(
      widget.imageId,
      uid: widget.uid,
      remoteLoader: widget.repo?.loadJournalMedia,
    );
    if (!mounted) return;
    setState(() {
      _bytes = loaded;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    if (_bytes != null) {
      return _MemoryPhotoThumb(
        bytes: _bytes!,
        size: widget.size,
        onRemove: widget.onRemove,
      );
    }
    return Stack(
      children: [
        Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: tokens.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: tokens.border),
          ),
          alignment: Alignment.center,
          child: _loading
              ? const LuneraProgressRing(size: 18, strokeWidth: 2)
              : Icon(LucideIcons.imageOff,
                  size: 18, color: tokens.textSecondary),
        ),
        if (widget.onRemove != null)
          Positioned(
            top: 4,
            right: 4,
            child: _PhotoRemoveBadge(onTap: widget.onRemove!),
          ),
      ],
    );
  }
}

class _MemoryPhotoThumb extends StatelessWidget {
  const _MemoryPhotoThumb({
    required this.bytes,
    required this.size,
    this.onRemove,
  });

  final Uint8List bytes;
  final double size;
  final VoidCallback? onRemove;

  void _openLightbox(BuildContext context) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.9),
      builder: (dCtx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          alignment: Alignment.center,
          children: [
            InteractiveViewer(
              minScale: 0.8,
              maxScale: 4.0,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.memory(bytes, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: 0,
              right: 0,
              child: IconButton(
                tooltip: tr('Close'),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black.withValues(alpha: 0.6),
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.pop(dCtx),
                icon: const Icon(LucideIcons.x, size: 18),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    return Stack(
      children: [
        GestureDetector(
          onTap: () => _openLightbox(context),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: tokens.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: Image.memory(bytes, fit: BoxFit.cover),
          ),
        ),
        if (onRemove != null)
          Positioned(
            top: 4,
            right: 4,
            child: _PhotoRemoveBadge(onTap: onRemove!),
          ),
      ],
    );
  }
}

class _PhotoRemoveBadge extends StatelessWidget {
  const _PhotoRemoveBadge({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.72),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: const Icon(LucideIcons.x, size: 12, color: Colors.white),
      ),
    );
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
