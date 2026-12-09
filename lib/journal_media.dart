import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show Uint8List, visibleForTesting;
import 'package:shared_preferences/shared_preferences.dart';

import 'companion_chat.dart';
import 'models.dart';

/// Offline-first local + memory LRU cache for Journal photo attachments synced
/// via `users/{uid}/journalMedia/{imageId}`.
///
/// Photos are stored separately from [JournalEntry] documents so journal entries
/// and JSON backups stay lightweight while photos survive Chatroom deletion
/// and remain wiped cleanly on sign-out.
class JournalMediaStore {
  JournalMediaStore._();

  static const _mediaPrefix = 'journal_media_v1_';
  static const _indexPrefix = 'journal_media_idx_v1_';
  static const int _maxCachedLocalPhotos = 60;

  static int _idCounter = 0;
  static final Map<String, Uint8List> _memCache = <String, Uint8List>{};

  static String _scope(String? uid) {
    final clean = uid?.trim() ?? '';
    return clean.isEmpty ? 'guest' : clean;
  }

  static String _mediaKey(String imageId, String? uid) =>
      '$_mediaPrefix${_scope(uid)}_${imageId.trim()}';

  static String _indexKey(String? uid) => '$_indexPrefix${_scope(uid)}';

  /// Generates a Firestore-safe document ID for a new journal photo.
  static String generatePhotoId() {
    _idCounter = (_idCounter + 1) % 100000;
    return 'jimg_${DateTime.now().toUtc().microsecondsSinceEpoch}_$_idCounter';
  }

  /// Returns decoded photo bytes synchronously if already warm in memory.
  static Uint8List? getCachedBytes(String imageId, {String? uid}) =>
      _memCache[_mediaKey(imageId, uid)];

  /// Saves compressed photo base64 locally (with LRU eviction) and warms memory cache.
  static Future<void> saveLocal(
    String imageId,
    String base64Data, {
    String? uid,
    Uint8List? predecodedBytes,
  }) async {
    final cleanId = imageId.trim();
    if (cleanId.isEmpty || base64Data.isEmpty) return;
    final key = _mediaKey(cleanId, uid);
    try {
      _memCache[key] = predecodedBytes ?? base64Decode(base64Data);
    } catch (_) {}
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, base64Data);
      final idxKey = _indexKey(uid);
      final idx = List<String>.from(prefs.getStringList(idxKey) ?? const []);
      idx.remove(cleanId);
      idx.insert(0, cleanId);
      while (idx.length > _maxCachedLocalPhotos) {
        final evicted = idx.removeLast();
        final evictedKey = _mediaKey(evicted, uid);
        _memCache.remove(evictedKey);
        await prefs.remove(evictedKey);
      }
      await prefs.setStringList(idxKey, idx);
    } catch (_) {}
  }

  /// Loads photo bytes offline-first (memory -> SharedPreferences -> optional remote loader).
  static Future<Uint8List?> loadBytes(
    String imageId, {
    String? uid,
    Future<String?> Function(String imageId)? remoteLoader,
  }) async {
    final cleanId = imageId.trim();
    if (cleanId.isEmpty) return null;
    final key = _mediaKey(cleanId, uid);
    final mem = _memCache[key];
    if (mem != null) return mem;

    try {
      final prefs = await SharedPreferences.getInstance();
      final localB64 = prefs.getString(key);
      if (localB64 != null && localB64.isNotEmpty) {
        final decoded = base64Decode(localB64);
        _memCache[key] = decoded;
        return decoded;
      }
    } catch (_) {}

    if (remoteLoader != null) {
      try {
        final remoteB64 = await remoteLoader(cleanId);
        if (remoteB64 != null && remoteB64.isNotEmpty) {
          final decoded = base64Decode(remoteB64);
          await saveLocal(
            cleanId,
            remoteB64,
            uid: uid,
            predecodedBytes: decoded,
          );
          return decoded;
        }
      } catch (_) {}
    }
    return null;
  }

  /// Copies selected Chatroom photo attachments into independent Journal photo
  /// records (new IDs) so deleting the original chat session never breaks
  /// photos saved in Journal.
  static Future<List<String>> copyFromChatMedia(
    Iterable<String> chatImageIds, {
    String? uid,
    Future<String?> Function(String imageId)? remoteChatLoader,
    Future<void> Function(String imageId, String base64Data)? remoteJournalSaver,
  }) async {
    final copiedIds = <String>[];
    final seen = <String>{};
    for (final rawId in chatImageIds) {
      if (copiedIds.length >= JournalEntry.maxPhotos) break;
      final clean = rawId.trim();
      if (clean.isEmpty || !seen.add(clean)) continue;
      final bytes = await CompanionChatMediaStore.loadBytes(
        clean,
        uid: uid,
        remoteLoader: remoteChatLoader,
      );
      if (bytes == null || bytes.isEmpty) continue;
      final b64 = base64Encode(bytes);
      final newId = generatePhotoId();
      await saveLocal(
        newId,
        b64,
        uid: uid,
        predecodedBytes: bytes,
      );
      if (remoteJournalSaver != null) {
        unawaited(remoteJournalSaver(newId, b64).catchError((_) {}));
      }
      copiedIds.add(newId);
    }
    return copiedIds;
  }

  /// Deletes cached local photos associated with a deleted or edited journal entry.
  static Future<void> deleteLocal(
    Iterable<String> imageIds, {
    String? uid,
  }) async {
    final ids = [
      for (final id in imageIds)
        if (id.trim().isNotEmpty) id.trim(),
    ];
    if (ids.isEmpty) return;
    for (final id in ids) {
      _memCache.remove(_mediaKey(id, uid));
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final idxKey = _indexKey(uid);
      final idx = List<String>.from(prefs.getStringList(idxKey) ?? const []);
      for (final id in ids) {
        await prefs.remove(_mediaKey(id, uid));
        idx.remove(id);
      }
      await prefs.setStringList(idxKey, idx);
    } catch (_) {}
  }

  /// Clears all locally cached journal photos & RAM cache for [uid] on sign-out.
  static Future<void> clearLocal([String? uid]) async {
    _memCache.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      final scopes = <String>{'guest'};
      if (uid != null && uid.trim().isNotEmpty) {
        scopes.add(uid.trim());
      }
      for (final scope in scopes) {
        final idxKey = '$_indexPrefix$scope';
        final idx = prefs.getStringList(idxKey) ?? const <String>[];
        for (final id in idx) {
          await prefs.remove('$_mediaPrefix${scope}_$id');
        }
        await prefs.remove(idxKey);
        final prefix = '$_mediaPrefix${scope}_';
        for (final key in prefs.getKeys().toList()) {
          if (key.startsWith(prefix)) {
            await prefs.remove(key);
          }
        }
      }
    } catch (_) {}
  }

  @visibleForTesting
  static void clearMemoryCache() => _memCache.clear();
}
