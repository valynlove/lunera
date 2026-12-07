import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart' show IconData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'l10n.dart';
import 'profile.dart';
import 'repo.dart';

/// Predefined category for visual milestone moments.
class MomentCategory {
  const MomentCategory({
    required this.id,
    required this.nameEn,
    required this.icon,
  });

  final String id;
  final String nameEn;
  final IconData icon;

  String get name => tr(nameEn);
}

const List<MomentCategory> momentCategories = [
  MomentCategory(
    id: 'milestone',
    nameEn: 'Milestones & Anniversaries',
    icon: LucideIcons.sparkles,
  ),
  MomentCategory(
    id: 'physical',
    nameEn: 'Physical & Body Shifts',
    icon: LucideIcons.heartPulse,
  ),
  MomentCategory(
    id: 'style',
    nameEn: 'Affirming Style & Self',
    icon: LucideIcons.shirt,
  ),
  MomentCategory(
    id: 'reflection',
    nameEn: 'Soul & Reflections',
    icon: LucideIcons.feather,
  ),
];

MomentCategory categoryOfMoment(String id) => momentCategories.firstWhere(
      (c) => c.id == id,
      orElse: () => momentCategories.first,
    );

/// A single visual keepsake entry celebrating a personal transition milestone.
class Moment {
  const Moment({
    required this.id,
    required this.at,
    required this.title,
    this.note,
    this.photoBase64,
    this.category = 'milestone',
  });

  final String id;
  final DateTime at;
  final String title;
  final String? note;
  final String? photoBase64;
  final String category;

  bool get hasPhoto => photoBase64 != null && photoBase64!.isNotEmpty;
  bool get hasNote => note != null && note!.trim().isNotEmpty;

  Moment copyWith({
    String? id,
    DateTime? at,
    String? title,
    String? note,
    String? photoBase64,
    bool clearPhoto = false,
    String? category,
  }) =>
      Moment(
        id: id ?? this.id,
        at: at ?? this.at,
        title: title ?? this.title,
        note: note ?? this.note,
        photoBase64: clearPhoto ? null : (photoBase64 ?? this.photoBase64),
        category: category ?? this.category,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'at': at.toIso8601String(),
        'title': title,
        if (note != null && note!.isNotEmpty) 'note': note,
        if (photoBase64 != null && photoBase64!.isNotEmpty)
          'photoBase64': photoBase64,
        'category': category,
      };

  factory Moment.fromMap(Map<String, dynamic> m) => Moment(
        id: m['id'] as String? ?? 'm_${DateTime.now().millisecondsSinceEpoch}',
        at: m['at'] is String
            ? DateTime.tryParse(m['at'] as String) ?? DateTime.now()
            : DateTime.now(),
        title: m['title'] as String? ?? '',
        note: m['note'] as String?,
        photoBase64: m['photoBase64'] as String?,
        category: m['category'] as String? ?? 'milestone',
      );
}

const int kMaxMomentPhotoChars = 700000;

String? _fitMomentPhotoSync(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  // Always bake EXIF orientation and re-encode as JPEG so EXIF/GPS/device metadata is stripped.
  final oriented = img.bakeOrientation(decoded);

  for (final (maxDim, quality) in const [
    (1080, 82),
    (1080, 70),
    (800, 60),
    (640, 50),
  ]) {
    final img.Image resized;
    if (oriented.width > maxDim || oriented.height > maxDim) {
      if (oriented.width >= oriented.height) {
        resized = img.copyResize(oriented, width: maxDim);
      } else {
        resized = img.copyResize(oriented, height: maxDim);
      }
    } else {
      resized = oriented;
    }
    final encoded = base64Encode(img.encodeJpg(resized, quality: quality));
    if (encoded.length <= kMaxMomentPhotoChars) return encoded;
  }
  return null;
}

/// Compresses and encodes [bytes] so its base64 string stays under [kMaxMomentPhotoChars].
Future<String?> fitMomentPhoto(Uint8List bytes) =>
    compute(_fitMomentPhotoSync, bytes);

/// Ensures [m]'s photo fits within Firestore's document size budget before syncing.
Future<Moment> fitMomentForCloud(Moment m) async {
  if (!m.hasPhoto || m.photoBase64!.length <= kMaxMomentPhotoChars) {
    return m;
  }
  final Uint8List bytes;
  try {
    bytes = base64Decode(m.photoBase64!);
  } catch (_) {
    return m.copyWith(clearPhoto: true);
  }
  final fitted = await fitMomentPhoto(bytes);
  if (fitted == null) return m.copyWith(clearPhoto: true);
  return m.copyWith(photoBase64: fitted);
}

const String _kMomentsPrefsKey = 'lunera_visual_moments';

/// Riverpod controller managing visual milestone scrapbook items.
class MomentsController extends Notifier<List<Moment>> {
  int _epoch = 0;

  static List<Moment> mergeForFirstSync(
    List<Moment> remote,
    List<Moment> local,
  ) {
    final remoteIds = {for (final m in remote) m.id};
    return [
      ...remote,
      for (final m in local)
        if (!remoteIds.contains(m.id)) m,
    ]..sort((a, b) => b.at.compareTo(a.at));
  }

  SharedPreferences? _getPrefs() {
    try {
      return ref.read(sharedPreferencesProvider);
    } catch (_) {
      return null;
    }
  }

  Repo? _repoOrNull() {
    try {
      return ref.read(repoProvider);
    } catch (_) {
      return null;
    }
  }

  String _storageKey() {
    String? uid;
    try {
      uid = ref.watch(userProvider).value?.uid;
    } catch (_) {}
    if (uid != null && uid.isNotEmpty) {
      return '${_kMomentsPrefsKey}_$uid';
    }
    return _kMomentsPrefsKey;
  }

  @override
  List<Moment> build() {
    final epoch = ++_epoch;
    var local = const <Moment>[];
    final prefs = _getPrefs();
    if (prefs != null) {
      final key = _storageKey();
      // Legacy migration: if scoped key is empty but un-scoped legacy key exists, migrate it
      if (key != _kMomentsPrefsKey &&
          !prefs.containsKey(key) &&
          prefs.containsKey(_kMomentsPrefsKey)) {
        final legacy = prefs.getString(_kMomentsPrefsKey);
        if (legacy != null) {
          prefs.setString(key, legacy);
          prefs.remove(_kMomentsPrefsKey);
        }
      }
      final raw = prefs.getString(key);
      if (raw != null && raw.isNotEmpty) {
        try {
          final list = jsonDecode(raw) as List;
          local = [
            for (final item in list)
              if (item is Map) Moment.fromMap(item.cast<String, dynamic>())
          ]..sort((a, b) => b.at.compareTo(a.at));
        } catch (_) {}
      }
    }

    Repo? repo;
    try {
      repo = ref.watch(repoProvider);
    } catch (_) {}
    if (repo != null) {
      final activeRepo = repo;
      final sub = activeRepo.moments().listen(
            (r) => _onRemote(activeRepo, r, epoch),
            onError: (_) {},
          );
      ref.onDispose(() {
        ++_epoch;
        sub.cancel();
      });
    } else {
      ref.onDispose(() => ++_epoch);
    }

    return local;
  }

  Future<void> _onRemote(Repo repo, List<Moment> remote, int epoch) async {
    final prefs = _getPrefs() ?? await SharedPreferences.getInstance();
    if (epoch != _epoch) return;

    final flagKey = '${_kMomentsPrefsKey}_cloud_migrated_${repo.uid}';
    final migrated = prefs.getBool(flagKey) ?? false;
    final List<Moment> next;
    if (!migrated) {
      await prefs.setBool(flagKey, true);
      if (epoch != _epoch) return;
      final remoteIds = {for (final m in remote) m.id};
      final pending = [
        for (final m in state)
          if (!remoteIds.contains(m.id)) m,
      ];
      for (final m in pending) {
        unawaited(() async {
          await repo.setMoment(await fitMomentForCloud(m));
        }());
      }
      next = mergeForFirstSync(remote, state);
    } else {
      next = [...remote]..sort((a, b) => b.at.compareTo(a.at));
    }

    state = next;
    final jsonStr = jsonEncode([for (final m in next) m.toMap()]);
    await prefs.setString(_resolveStorageKey(repo.uid), jsonStr);
  }

  Future<void> _persist() async {
    final prefs = _getPrefs() ?? await SharedPreferences.getInstance();
    final jsonStr = jsonEncode([for (final m in state) m.toMap()]);
    await prefs.setString(_storageKey(), jsonStr);
  }

  void _push(Moment m) {
    final repo = _repoOrNull();
    if (repo == null) return;
    unawaited(() async {
      await repo.setMoment(await fitMomentForCloud(m));
    }());
  }

  void addMoment(Moment m) {
    state = [m, ...state]..sort((a, b) => b.at.compareTo(a.at));
    _persist();
    _push(m);
  }

  void updateMoment(Moment m) {
    state = [
      for (final existing in state)
        if (existing.id == m.id) m else existing,
    ]..sort((a, b) => b.at.compareTo(a.at));
    _persist();
    _push(m);
  }

  void deleteMoment(String id) {
    state = [for (final m in state) if (m.id != id) m];
    _persist();
    _repoOrNull()?.deleteMoment(id);
  }

  static String _resolveStorageKey([String? uid]) {
    if (uid != null && uid.isNotEmpty) {
      return '${_kMomentsPrefsKey}_$uid';
    }
    return _kMomentsPrefsKey;
  }

  static Future<List<Moment>> loadDirect(
      [String? uid, SharedPreferences? prefs]) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    final key = _resolveStorageKey(uid);
    if (key != _kMomentsPrefsKey &&
        !p.containsKey(key) &&
        p.containsKey(_kMomentsPrefsKey)) {
      final legacy = p.getString(_kMomentsPrefsKey);
      if (legacy != null) {
        p.setString(key, legacy);
        p.remove(_kMomentsPrefsKey);
      }
    }
    final raw = p.getString(key);
    if (raw != null && raw.isNotEmpty) {
      try {
        final list = jsonDecode(raw) as List;
        return [
          for (final item in list)
            if (item is Map) Moment.fromMap(item.cast<String, dynamic>())
        ]..sort((a, b) => b.at.compareTo(a.at));
      } catch (_) {}
    }
    return const [];
  }

  static Future<void> importMoments(
    List<dynamic> rawList, {
    required bool replace,
    String? uid,
    SharedPreferences? prefs,
  }) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    final key = _resolveStorageKey(uid);
    final items = <Moment>[];
    for (final r in rawList) {
      if (r is Map) {
        items.add(Moment.fromMap(r.cast<String, dynamic>()));
      }
    }
    if (replace) {
      final jsonStr = jsonEncode([for (final m in items) m.toMap()]);
      await p.setString(key, jsonStr);
    } else {
      final existing = await loadDirect(uid, p);
      final existingIds = {for (final m in existing) m.id};
      final merged = [
        ...existing,
        ...items.where((m) => !existingIds.contains(m.id)),
      ]..sort((a, b) => b.at.compareTo(a.at));
      final jsonStr = jsonEncode([for (final m in merged) m.toMap()]);
      await p.setString(key, jsonStr);
    }
  }

  /// Purges local stored moments for [uid] on logout.
  static Future<void> clearLocal([String? uid, SharedPreferences? prefs]) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    if (uid != null && uid.isNotEmpty) {
      await p.remove('${_kMomentsPrefsKey}_$uid');
      await p.remove('${_kMomentsPrefsKey}_cloud_migrated_$uid');
    }
    await p.remove(_kMomentsPrefsKey);
  }
}

final momentsProvider =
    NotifierProvider<MomentsController, List<Moment>>(MomentsController.new);
