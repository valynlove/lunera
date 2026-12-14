import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:firebase_ai/firebase_ai.dart';
import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuth;
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart'
    show compute, debugPrint, visibleForTesting;
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

/// Legacy conversational persona modes retained for backward compatibility
/// with existing saved sessions and JSON backups.
enum ChatMode {
  listen,
  discuss,
}

extension ChatModeMeta on ChatMode {
  String get key => name;

  static ChatMode fromKey(String? raw) {
    for (final m in ChatMode.values) {
      if (m.name == raw) return m;
    }
    return ChatMode.listen;
  }
}

/// Conversational personality preset for the unified adaptive companion.
enum CompanionTone {
  casual,
  warm,
  playful,
  thoughtful,
  calm,
}

extension CompanionToneMeta on CompanionTone {
  String get key => name;

  static CompanionTone fromKey(String? raw) {
    for (final t in CompanionTone.values) {
      if (t.name == raw) return t;
    }
    return CompanionTone.casual;
  }
}

/// Grounded v3.0 familiarity tier derived from the user's shared companion bond count.
class CompanionBondInfo {
  const CompanionBondInfo({
    required this.level,
    required this.titleKey,
    required this.pats,
    required this.progress,
    this.nextAt,
  });

  final int level;
  final String titleKey;
  final int pats;
  final double progress;
  final int? nextAt;
}

/// Evaluates grounded closeness tier (1–5) from shared companion interactions (`cmp_pats_count`).
CompanionBondInfo companionChatBondInfo(int rawPats) {
  final pats = rawPats < 0 ? 0 : rawPats;
  if (pats < 5) {
    return CompanionBondInfo(
      level: 1,
      titleKey: 'New Companion',
      pats: pats,
      progress: pats / 5.0,
      nextAt: 5,
    );
  }
  if (pats < 20) {
    return CompanionBondInfo(
      level: 2,
      titleKey: 'Familiar Friend',
      pats: pats,
      progress: (pats - 5) / 15.0,
      nextAt: 20,
    );
  }
  if (pats < 50) {
    return CompanionBondInfo(
      level: 3,
      titleKey: 'Close Companion',
      pats: pats,
      progress: (pats - 20) / 30.0,
      nextAt: 50,
    );
  }
  if (pats < 100) {
    return CompanionBondInfo(
      level: 4,
      titleKey: 'Trusted Confidante',
      pats: pats,
      progress: (pats - 50) / 50.0,
      nextAt: 100,
    );
  }
  return CompanionBondInfo(
    level: 5,
    titleKey: 'Deeply Attuned',
    pats: pats,
    progress: 1.0,
    nextAt: null,
  );
}

/// A single user-approved cross-session memory item remembered by the companion.
class CompanionMemoryItem {
  const CompanionMemoryItem({
    required this.id,
    required this.text,
    required this.createdAt,
  });

  static const int maxChars = 140;

  final String id;
  final String text;
  final DateTime createdAt;

  CompanionMemoryItem sanitized() {
    final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    final capped =
        clean.length > maxChars ? '${clean.substring(0, maxChars - 1)}…' : clean;
    return CompanionMemoryItem(
      id: id.trim().isNotEmpty ? id.trim() : generateId(),
      text: capped,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'text': text,
        'createdAt': createdAt.toUtc().toIso8601String(),
      };

  static CompanionMemoryItem fromMap(Map<String, dynamic> m) {
    final rawId = (m['id'] as String?)?.trim() ?? '';
    return CompanionMemoryItem(
      id: rawId.isNotEmpty ? rawId : generateId(),
      text: ((m['text'] as String?) ?? '').trim(),
      createdAt: _parseDate(m['createdAt']) ?? DateTime.now(),
    );
  }

  static String generateId() =>
      'mem_${DateTime.now().toUtc().microsecondsSinceEpoch}';
}

/// Personalization profile & approved cross-session memories for Chatroom.
class CompanionProfile {
  const CompanionProfile({
    this.nickname = '',
    this.tone = CompanionTone.casual,
    this.customNote = '',
    this.memories = const [],
    this.updatedAt,
  });

  static const int maxNicknameChars = 40;
  static const int maxCustomNoteChars = 600;
  static const int maxMemories = 20;

  final String nickname;
  final CompanionTone tone;
  final String customNote;
  final List<CompanionMemoryItem> memories;
  final DateTime? updatedAt;

  bool get hasPersonalization =>
      nickname.trim().isNotEmpty ||
      customNote.trim().isNotEmpty ||
      memories.isNotEmpty ||
      tone != CompanionTone.casual;

  CompanionProfile copyWith({
    String? nickname,
    CompanionTone? tone,
    String? customNote,
    List<CompanionMemoryItem>? memories,
    DateTime? updatedAt,
  }) =>
      CompanionProfile(
        nickname: nickname ?? this.nickname,
        tone: tone ?? this.tone,
        customNote: customNote ?? this.customNote,
        memories: memories ?? this.memories,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  CompanionProfile sanitized() {
    final cleanNick = nickname.replaceAll(RegExp(r'\s+'), ' ').trim();
    final cappedNick = cleanNick.length > maxNicknameChars
        ? cleanNick.substring(0, maxNicknameChars)
        : cleanNick;

    final cleanNote = customNote.trim();
    final cappedNote = cleanNote.length > maxCustomNoteChars
        ? cleanNote.substring(0, maxCustomNoteChars)
        : cleanNote;

    final seen = <String>{};
    final cleanMemories = <CompanionMemoryItem>[];
    for (final raw in memories) {
      final item = raw.sanitized();
      if (item.text.isEmpty) continue;
      final normKey = item.text.toLowerCase();
      if (seen.add(normKey)) {
        cleanMemories.add(item);
      }
      if (cleanMemories.length >= maxMemories) break;
    }

    return CompanionProfile(
      nickname: cappedNick,
      tone: tone,
      customNote: cappedNote,
      memories: cleanMemories,
      updatedAt: updatedAt ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'id': 'main',
        'nickname': nickname,
        'tone': tone.key,
        'customNote': customNote,
        'memories': [for (final m in memories) m.toMap()],
        'updatedAt': (updatedAt ?? DateTime.now()).toUtc().toIso8601String(),
      };

  static CompanionProfile fromMap(Map<String, dynamic> m) {
    final rawMemories = m['memories'];
    final parsed = <CompanionMemoryItem>[
      if (rawMemories is List)
        for (final item in rawMemories)
          if (item is Map)
            CompanionMemoryItem.fromMap(item.cast<String, dynamic>()),
    ];
    return CompanionProfile(
      nickname: ((m['nickname'] as String?) ?? '').trim(),
      tone: CompanionToneMeta.fromKey(m['tone'] as String?),
      customNote: ((m['customNote'] as String?) ?? '').trim(),
      memories: parsed,
      updatedAt: _parseDate(m['updatedAt']),
    ).sanitized();
  }
}

/// Offline-first local storage & Firestore reconciliation for [CompanionProfile]
/// and shared companion bond interactions.
class CompanionProfileStore {
  CompanionProfileStore._();

  static const _profilePrefix = 'companion_profile_v1_';
  static const _patsKey = 'cmp_pats_count';

  static String _keyFor(String? uid) {
    final clean = uid?.trim() ?? '';
    return '$_profilePrefix${clean.isEmpty ? 'guest' : clean}';
  }

  static Future<CompanionProfile> loadProfile({String? uid}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_keyFor(uid));
      if (raw == null || raw.trim().isEmpty) return const CompanionProfile();
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const CompanionProfile();
      return CompanionProfile.fromMap(decoded.cast<String, dynamic>());
    } catch (_) {
      return const CompanionProfile();
    }
  }

  static Future<CompanionProfile> saveProfile(
    CompanionProfile profile, {
    String? uid,
  }) async {
    final clean = profile.sanitized();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyFor(uid), jsonEncode(clean.toMap()));
    } catch (_) {}
    return clean;
  }

  /// Reconciles a remote Firestore [CompanionProfile] with local offline state.
  /// Newer [updatedAt] wins; local-only edits are uploaded via [uploadLocal].
  static Future<CompanionProfile> reconcileWithRemote(
    CompanionProfile? remote, {
    String? uid,
    Future<void> Function(CompanionProfile profile)? uploadLocal,
  }) async {
    final local = await loadProfile(uid: uid);
    final merged = mergeProfiles(local, remote);
    if (merged.profile.updatedAt != null) {
      await saveProfile(merged.profile, uid: uid);
    }
    if (merged.shouldUpload && uploadLocal != null) {
      try {
        await uploadLocal(merged.profile);
      } catch (_) {}
    }
    return merged.profile;
  }

  static ({CompanionProfile profile, bool shouldUpload}) mergeProfiles(
    CompanionProfile local,
    CompanionProfile? remote,
  ) {
    if (remote == null) {
      return (profile: local, shouldUpload: local.hasPersonalization);
    }
    final localAt = local.updatedAt;
    final remoteAt = remote.updatedAt;
    if (localAt == null) {
      return (profile: remote, shouldUpload: false);
    }
    if (remoteAt == null || localAt.isAfter(remoteAt)) {
      return (profile: local, shouldUpload: true);
    }
    return (profile: remote, shouldUpload: false);
  }

  /// Reads the shared companion bond interaction counter (`cmp_pats_count`).
  static Future<int> loadBondPats() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getInt(_patsKey) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// Gently grows the shared companion bond (+1) after a completed conversation turn.
  static Future<int> incrementBondPatsFromChat() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final next = (prefs.getInt(_patsKey) ?? 0) + 1;
      await prefs.setInt(_patsKey, next);
      return next;
    } catch (_) {
      return 0;
    }
  }

  /// Clears locally stored companion profile & bond counter for [uid] on sign-out.
  static Future<void> clearLocal([String? uid]) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (uid != null && uid.trim().isNotEmpty) {
        await prefs.remove(_keyFor(uid));
      }
      await prefs.remove(_keyFor(null));
      await prefs.remove(_patsKey);
    } catch (_) {}
  }
}

/// Parses bulleted memory suggestions returned by Gemini, filtering empty,
/// overly long, or duplicate items already in [existing].
@visibleForTesting
List<String> parseMemorySuggestions(
  String raw, {
  Iterable<String> existing = const [],
  int maxItems = 3,
}) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty || trimmed.toUpperCase() == 'NONE') return const [];

  final existingNorm = {
    for (final e in existing) e.replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase(),
  };
  final out = <String>[];
  for (final rawLine in trimmed.split(RegExp(r'\r?\n'))) {
    var line = rawLine.trim();
    if (line.isEmpty) continue;
    if (line.toUpperCase() == 'NONE') continue;
    // Strip bullet/numbering prefixes like "- ", "* ", "• ", "1. "
    line = line.replaceFirst(RegExp(r'^(?:[-*•]+|\d+[.)])\s*'), '').trim();
    // Strip wrapping quotes or bold markdown
    line = line.replaceAll(RegExp(r'^\*{1,2}|\*{1,2}$'), '').trim();
    if (line.length < 4) continue;
    final lower = line.toLowerCase();
    if (lower.startsWith('none') || lower.startsWith('tidak ada')) continue;
    final capped = line.length > CompanionMemoryItem.maxChars
        ? '${line.substring(0, CompanionMemoryItem.maxChars - 1)}…'
        : line;
    final normKey = capped.replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
    if (existingNorm.add(normKey)) {
      out.add(capped);
      if (out.length >= maxItems) break;
    }
  }
  return out;
}

/// Maximum base64 length (~210 KB binary JPEG) for a compressed chat photo.
const int kMaxChatPhotoBase64Chars = 280000;

/// Maximum number of photos that can be attached to a single Chatroom message.
const int kMaxChatPhotosPerMessage = 4;

/// A compressed, EXIF-stripped JPEG photo ready to send to Gemini & store locally/cloud.
class ChatImageAttachment {
  const ChatImageAttachment({
    required this.bytes,
    required this.base64Data,
    this.mimeType = 'image/jpeg',
    this.fileName,
  });

  final Uint8List bytes;
  final String base64Data;
  final String mimeType;
  final String? fileName;

  int get byteLength => bytes.length;
}

Uint8List? _compressCompanionPhotoSync(Uint8List rawBytes) {
  final decoded = img.decodeImage(rawBytes);
  if (decoded == null) return null;

  // Bake EXIF orientation into pixels before re-encoding JPEG (which strips EXIF/GPS).
  final oriented = img.bakeOrientation(decoded);

  for (final (maxDim, quality) in const [
    (800, 75),
    (720, 68),
    (640, 60),
    (512, 52),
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
    final jpg = Uint8List.fromList(img.encodeJpg(resized, quality: quality));
    final b64Len = ((jpg.length + 2) ~/ 3) * 4;
    if (b64Len <= kMaxChatPhotoBase64Chars) {
      return jpg;
    }
  }
  return null;
}

/// Compresses [rawBytes] off the UI isolate, bakes EXIF orientation, and strips
/// all EXIF/GPS metadata by re-encoding to a compact JPEG.
Future<ChatImageAttachment?> compressCompanionPhoto(
  Uint8List rawBytes, {
  String? fileName,
}) async {
  final jpg = await compute(_compressCompanionPhotoSync, rawBytes);
  if (jpg == null || jpg.isEmpty) return null;
  return ChatImageAttachment(
    bytes: jpg,
    base64Data: base64Encode(jpg),
    mimeType: 'image/jpeg',
    fileName: fileName,
  );
}

/// A single turn in a Chatroom conversation.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.role,
    required this.text,
    required this.at,
    this.modelUsed,
    this.imageId,
    this.imageIds = const [],
    this.contextTags = const [],
  });

  final String id;

  /// `'user'` or `'model'`.
  final String role;
  final String text;
  final DateTime at;
  final String? modelUsed;

  /// Primary synced photo document (`companionChatMedia/{imageId}`), retained for
  /// full backward compatibility with earlier backups and Firestore records.
  final String? imageId;

  /// Optional list of up to [kMaxChatPhotosPerMessage] synced photo IDs attached
  /// to this message.
  final List<String> imageIds;

  /// Optional category keys (e.g. `['mood', 'routine']`) indicating which local
  /// Lunera summaries were attached when sending this message. Never stores raw
  /// health logs.
  final List<String> contextTags;

  bool get isUser => role == 'user';
  bool get isModel => role == 'model';

  /// Normalized, deduplicated photo IDs attached to this message (max 4).
  List<String> get allImageIds {
    final out = <String>[];
    final seen = <String>{};
    void addIfValid(String? raw) {
      final clean = raw?.trim() ?? '';
      if (clean.isEmpty || out.length >= kMaxChatPhotosPerMessage) return;
      if (seen.add(clean)) out.add(clean);
    }

    for (final id in imageIds) {
      addIfValid(id);
    }
    addIfValid(imageId);
    return out;
  }

  bool get hasImage => allImageIds.isNotEmpty;
  bool get hasContextTags => contextTags.isNotEmpty;

  ChatMessage copyWith({
    String? id,
    String? role,
    String? text,
    DateTime? at,
    String? modelUsed,
    String? imageId,
    List<String>? imageIds,
    List<String>? contextTags,
    bool clearImage = false,
  }) =>
      ChatMessage(
        id: id ?? this.id,
        role: role ?? this.role,
        text: text ?? this.text,
        at: at ?? this.at,
        modelUsed: modelUsed ?? this.modelUsed,
        imageId: clearImage ? null : (imageId ?? this.imageId),
        imageIds: clearImage ? const [] : (imageIds ?? this.imageIds),
        contextTags: contextTags ?? this.contextTags,
      );

  Map<String, dynamic> toMap() {
    final ids = allImageIds;
    return {
      'id': id,
      'role': role,
      'text': text,
      'at': at.toUtc().toIso8601String(),
      if (modelUsed != null) 'modelUsed': modelUsed,
      if (ids.isNotEmpty) 'imageId': ids.first,
      if (ids.length > 1) 'imageIds': ids,
      if (contextTags.isNotEmpty) 'contextTags': contextTags,
    };
  }

  static ChatMessage fromMap(Map<String, dynamic> m) {
    final rawRole = m['role'] as String?;
    final role = rawRole == 'user' ? 'user' : 'model';
    final mergedIds = <String>[];
    final seen = <String>{};
    void addId(dynamic raw) {
      if (raw is! String) return;
      final clean = raw.trim();
      if (clean.isEmpty || mergedIds.length >= kMaxChatPhotosPerMessage) return;
      if (seen.add(clean)) mergedIds.add(clean);
    }

    if (m['imageIds'] is List) {
      for (final item in m['imageIds'] as List) {
        addId(item);
      }
    }
    addId(m['imageId']);

    final parsedTags = <String>[
      if (m['contextTags'] is List)
        for (final t in m['contextTags'] as List)
          if (t is String && t.trim().isNotEmpty) t.trim(),
    ];

    return ChatMessage(
      id: (m['id'] as String?)?.trim().isNotEmpty == true
          ? (m['id'] as String).trim()
          : 'msg_${DateTime.now().microsecondsSinceEpoch}',
      role: role,
      text: (m['text'] as String?) ?? '',
      at: _parseDate(m['at']) ?? DateTime.now(),
      modelUsed: m['modelUsed'] as String?,
      imageId: mergedIds.isEmpty ? null : mergedIds.first,
      imageIds: mergedIds,
      contextTags: parsedTags,
    );
  }
}

/// A saved conversation session synced between local storage and Cloud Firestore.
class ChatSessionRecord {
  const ChatSessionRecord({
    required this.id,
    required this.title,
    required this.mode,
    required this.createdAt,
    required this.updatedAt,
    required this.messages,
    this.locked = false,
  });

  static const int maxMessagesPerSession = 120;
  static const int maxMessageChars = 12000;
  static const int maxSessions = 30;

  final String id;
  final String title;
  final ChatMode mode;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<ChatMessage> messages;
  final bool locked;

  bool get isEmpty => messages.isEmpty;

  /// All photo attachment IDs referenced by messages in this session.
  List<String> get imageIds => [
        for (final m in messages) ...m.allImageIds,
      ];

  ChatSessionRecord copyWith({
    String? id,
    String? title,
    ChatMode? mode,
    DateTime? createdAt,
    DateTime? updatedAt,
    List<ChatMessage>? messages,
    bool? locked,
  }) =>
      ChatSessionRecord(
        id: id ?? this.id,
        title: title ?? this.title,
        mode: mode ?? this.mode,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        messages: messages ?? this.messages,
        locked: locked ?? this.locked,
      );

  /// Creates a clean, capped copy safe for local storage and Firestore.
  ChatSessionRecord sanitized() {
    final trimmedMessages = messages.length > maxMessagesPerSession
        ? messages.sublist(messages.length - maxMessagesPerSession)
        : messages;
    final cleanMessages = [
      for (final msg in trimmedMessages)
        msg.copyWith(
          text: msg.text.length > maxMessageChars
              ? msg.text.substring(0, maxMessageChars)
              : msg.text,
        ),
    ];
    final cleanTitle = title.trim().isEmpty
        ? deriveTitleFromMessages(cleanMessages)
        : (title.trim().length > 80
            ? '${title.trim().substring(0, 79)}…'
            : title.trim());
    return copyWith(title: cleanTitle, messages: cleanMessages);
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'mode': mode.key,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'updatedAt': updatedAt.toUtc().toIso8601String(),
        'messages': [for (final m in messages) m.toMap()],
        if (locked) 'locked': true,
      };

  static ChatSessionRecord fromMap(Map<String, dynamic> m) {
    final rawMsgs = m['messages'];
    final parsedMsgs = <ChatMessage>[
      if (rawMsgs is List)
        for (final item in rawMsgs)
          if (item is Map)
            ChatMessage.fromMap(item.cast<String, dynamic>()),
    ];
    final created = _parseDate(m['createdAt']) ??
        (parsedMsgs.isNotEmpty ? parsedMsgs.first.at : DateTime.now());
    final updated = _parseDate(m['updatedAt']) ??
        (parsedMsgs.isNotEmpty ? parsedMsgs.last.at : created);
    final rawId = (m['id'] as String?)?.trim() ?? '';
    return ChatSessionRecord(
      id: rawId.isNotEmpty ? rawId : generateSessionId(),
      title: ((m['title'] as String?) ?? '').trim(),
      mode: ChatModeMeta.fromKey(m['mode'] as String?),
      createdAt: created,
      updatedAt: updated,
      messages: parsedMsgs,
      locked: m['locked'] == true,
    );
  }

  static String generateSessionId() =>
      'chat_${DateTime.now().toUtc().microsecondsSinceEpoch}';

  static String generateImageId() =>
      'img_${DateTime.now().toUtc().microsecondsSinceEpoch}';

  static String deriveTitleFromMessages(List<ChatMessage> messages) {
    for (final m in messages) {
      if (!m.isUser) continue;
      final normalized = m.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (normalized.isNotEmpty) {
        if (normalized.length <= 42) return normalized;
        return '${normalized.substring(0, 41)}…';
      }
      if (m.hasImage) return 'Shared photo';
    }
    return '';
  }
}

DateTime? _parseDate(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  if (v is Timestamp) return v.toDate();
  if (v is String) return DateTime.tryParse(v);
  if (v is Map && v[r'$ts'] is String) {
    return DateTime.tryParse(v[r'$ts'] as String);
  }
  return null;
}

/// Result of summarizing a Moonlight Chat session into a Lunera Journal entry.
class ChatJournalSummary {
  const ChatJournalSummary({
    required this.text,
    this.mood,
    this.usedFallback = false,
  });

  final String text;
  final String? mood; // happy | calm | neutral | low | anxious
  final bool usedFallback;
}

const Set<String> _validJournalMoods = {
  'happy',
  'calm',
  'neutral',
  'low',
  'anxious',
};

/// Parses a structured `MOOD: ... / SUMMARY: ...` response from Gemini.
@visibleForTesting
ChatJournalSummary parseJournalSummaryResponse(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    return const ChatJournalSummary(text: '');
  }

  String? mood;
  final moodMatch = RegExp(
    r'^\s*(?:\*{0,2})MOOD(?:\*{0,2})\s*:\s*([a-zA-Z]+)',
    multiLine: true,
    caseSensitive: false,
  ).firstMatch(trimmed);
  if (moodMatch != null) {
    final candidate = moodMatch.group(1)!.trim().toLowerCase();
    if (_validJournalMoods.contains(candidate)) {
      mood = candidate;
    }
  }

  String summaryText;
  final summaryMatch = RegExp(
    r'(?:\*{0,2})SUMMARY(?:\*{0,2})\s*:\s*([\s\S]+)$',
    caseSensitive: false,
  ).firstMatch(trimmed);
  if (summaryMatch != null) {
    summaryText = summaryMatch.group(1)!.trim();
  } else {
    summaryText = trimmed
        .replaceFirst(
          RegExp(
            r'^\s*(?:\*{0,2})MOOD(?:\*{0,2})\s*:\s*[^\n]*\n?',
            caseSensitive: false,
          ),
          '',
        )
        .trim();
  }

  return ChatJournalSummary(
    text: summaryText,
    mood: mood,
    usedFallback: false,
  );
}

/// Builds a concise offline fallback journal reflection from user messages in [session].
@visibleForTesting
ChatJournalSummary buildOfflineJournalSummary(ChatSessionRecord session) {
  final userSnippets = <String>[];
  for (final m in session.messages) {
    if (!m.isUser) continue;
    final clean = m.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.isNotEmpty) {
      userSnippets.add(clean);
    } else if (m.hasImage) {
      userSnippets.add('[Shared a photo]');
    }
  }
  var joined = userSnippets.join('\n');
  if (joined.length > 600) {
    joined = '${joined.substring(0, 599)}…';
  }
  return ChatJournalSummary(
    text: joined.isNotEmpty ? joined : session.title,
    mood: null,
    usedFallback: true,
  );
}

/// Offline-first local storage and Firestore reconciliation for Moonlight Chat.
class CompanionChatStore {
  CompanionChatStore._();

  static const _sessionsPrefix = 'companion_chat_sessions_v1_';
  static const _draftsPrefix = 'companion_chat_drafts_v1_';
  static const int _maxStoredDrafts = 12;
  static const _privacyAckKey = 'companion_chat_privacy_ack_v1';
  static const _enterToSendKey = 'companion_chat_enter_to_send_v1';

  static String _keyFor(String? uid) {
    final clean = uid?.trim() ?? '';
    return '$_sessionsPrefix${clean.isEmpty ? 'guest' : clean}';
  }

  static String _draftsKeyFor(String? uid) {
    final clean = uid?.trim() ?? '';
    return '$_draftsPrefix${clean.isEmpty ? 'guest' : clean}';
  }

  /// Loads locally saved unsent input draft for [draftKey].
  static Future<String> loadDraft(String draftKey, {String? uid}) async {
    final id = draftKey.trim();
    if (id.isEmpty) return '';
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_draftsKeyFor(uid));
      if (raw == null || raw.isEmpty) return '';
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return '';
      final value = decoded[id];
      return value is String ? value : '';
    } catch (_) {
      return '';
    }
  }

  /// Persists (or clears when blank) an unsent input draft for [draftKey].
  static Future<void> saveDraft(
    String draftKey,
    String text, {
    String? uid,
  }) async {
    final id = draftKey.trim();
    if (id.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _draftsKeyFor(uid);
      final map = <String, String>{};
      final raw = prefs.getString(key);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          decoded.forEach((k, v) {
            if (k is String && v is String && v.isNotEmpty) {
              map[k] = v;
            }
          });
        }
      }
      final capped = text.length > ChatSessionRecord.maxMessageChars
          ? text.substring(0, ChatSessionRecord.maxMessageChars)
          : text;
      map.remove(id);
      if (capped.trim().isNotEmpty) {
        map[id] = capped;
      }
      while (map.length > _maxStoredDrafts) {
        map.remove(map.keys.first);
      }
      if (map.isEmpty) {
        await prefs.remove(key);
      } else {
        await prefs.setString(key, jsonEncode(map));
      }
    } catch (_) {}
  }

  /// Clears a single saved draft (e.g. after sending or deleting a chat).
  static Future<void> clearDraft(String draftKey, {String? uid}) =>
      saveDraft(draftKey, '', uid: uid);

  static Future<bool> isEnterToSendEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_enterToSendKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setEnterToSendEnabled(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_enterToSendKey, enabled);
    } catch (_) {}
  }

  static Future<bool> isPrivacyNoticeDismissed() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_privacyAckKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setPrivacyNoticeDismissed(bool dismissed) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_privacyAckKey, dismissed);
    } catch (_) {}
  }

  static Future<List<ChatSessionRecord>> loadSessions({String? uid}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_keyFor(uid));
      if (raw == null || raw.trim().isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final list = <ChatSessionRecord>[
        for (final item in decoded)
          if (item is Map)
            ChatSessionRecord.fromMap(item.cast<String, dynamic>()),
      ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return list;
    } catch (_) {
      return const [];
    }
  }

  static Future<void> saveSessions(
    List<ChatSessionRecord> sessions, {
    String? uid,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final sorted = [
        for (final s in sessions) s.sanitized(),
      ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      final capped = sorted.length > ChatSessionRecord.maxSessions
          ? sorted.sublist(0, ChatSessionRecord.maxSessions)
          : sorted;
      await prefs.setString(
        _keyFor(uid),
        jsonEncode([for (final s in capped) s.toMap()]),
      );
    } catch (_) {}
  }

  static Future<List<ChatSessionRecord>> upsertSession(
    ChatSessionRecord session, {
    String? uid,
  }) async {
    final current = await loadSessions(uid: uid);
    final clean = session.sanitized();
    final byId = <String, ChatSessionRecord>{
      for (final s in current) s.id: s,
      clean.id: clean,
    };
    final merged = byId.values.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    await saveSessions(merged, uid: uid);
    return merged;
  }

  static Future<List<ChatSessionRecord>> deleteSession(
    String sessionId, {
    String? uid,
  }) async {
    final current = await loadSessions(uid: uid);
    final remaining = current.where((s) => s.id != sessionId).toList();
    await saveSessions(remaining, uid: uid);
    await clearDraft(sessionId, uid: uid);
    return remaining;
  }

  /// Merges remote Firestore sessions with local offline sessions deterministically.
  /// Newer [updatedAt] wins; if timestamps match, the session with more messages wins.
  /// Uploads local-only or newer-local sessions via [uploadMissing].
  static Future<List<ChatSessionRecord>> reconcileWithRemote(
    List<ChatSessionRecord> remote, {
    String? uid,
    Future<void> Function(ChatSessionRecord session)? uploadMissing,
  }) async {
    final local = await loadSessions(uid: uid);
    final merged = mergeSessionLists(local, remote);
    await saveSessions(merged.sessions, uid: uid);

    if (uploadMissing != null) {
      for (final s in merged.toUpload) {
        try {
          await uploadMissing(s);
        } catch (_) {
          // Offline or transient Firestore error: keep locally and sync later.
        }
      }
    }
    return merged.sessions;
  }

  static ({
    List<ChatSessionRecord> sessions,
    List<ChatSessionRecord> toUpload,
  }) mergeSessionLists(
    List<ChatSessionRecord> local,
    List<ChatSessionRecord> remote,
  ) {
    final remoteById = {for (final r in remote) r.id: r};
    final byId = <String, ChatSessionRecord>{...remoteById};
    final toUpload = <ChatSessionRecord>[];

    for (final l in local) {
      final r = remoteById[l.id];
      if (r == null) {
        byId[l.id] = l;
        if (l.messages.isNotEmpty) {
          toUpload.add(l);
        }
      } else {
        final localNewer = l.updatedAt.isAfter(r.updatedAt) ||
            (l.updatedAt.isAtSameMomentAs(r.updatedAt) &&
                l.messages.length > r.messages.length);
        if (localNewer) {
          byId[l.id] = l;
          toUpload.add(l);
        }
      }
    }

    final sorted = byId.values.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final capped = sorted.length > ChatSessionRecord.maxSessions
        ? sorted.sublist(0, ChatSessionRecord.maxSessions)
        : sorted;
    return (sessions: capped, toUpload: toUpload);
  }

  /// Imports sessions from a JSON backup (merge or replace).
  static Future<void> importSessions(
    List<dynamic> rawSessions, {
    required bool replace,
    String? uid,
  }) async {
    final incoming = <ChatSessionRecord>[
      for (final r in rawSessions)
        if (r is Map)
          ChatSessionRecord.fromMap(r.cast<String, dynamic>()).sanitized(),
    ];
    if (replace) {
      await saveSessions(incoming, uid: uid);
      return;
    }
    final existing = await loadSessions(uid: uid);
    final merged = mergeSessionLists(existing, incoming);
    await saveSessions(merged.sessions, uid: uid);
  }

  /// Clears locally stored chat sessions, drafts & chat preferences for [uid] on sign-out.
  static Future<void> clearLocal([String? uid]) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (uid != null && uid.trim().isNotEmpty) {
        await prefs.remove(_keyFor(uid));
        await prefs.remove(_draftsKeyFor(uid));
      }
      await prefs.remove(_keyFor(null));
      await prefs.remove(_draftsKeyFor(null));
      await prefs.remove(_privacyAckKey);
      await prefs.remove(_enterToSendKey);
    } catch (_) {}
  }
}

/// Offline-first local + memory LRU cache for Moonlight Chat photos synced via
/// `users/{uid}/companionChatMedia/{imageId}`.
class CompanionChatMediaStore {
  CompanionChatMediaStore._();

  static const _mediaPrefix = 'companion_chat_media_v1_';
  static const _indexPrefix = 'companion_chat_media_idx_v1_';
  static const int _maxCachedLocalPhotos = 40;

  static final Map<String, Uint8List> _memCache = {};

  static String _scope(String? uid) {
    final clean = uid?.trim() ?? '';
    return clean.isEmpty ? 'guest' : clean;
  }

  static String _mediaKey(String imageId, String? uid) =>
      '$_mediaPrefix${_scope(uid)}_$imageId';

  static String _indexKey(String? uid) => '$_indexPrefix${_scope(uid)}';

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

  /// Deletes cached local photos associated with a deleted session.
  static Future<void> deleteLocal(
    Iterable<String> imageIds, {
    String? uid,
  }) async {
    final ids = [
      for (final id in imageIds)
        if (id.trim().isNotEmpty) id.trim(),
    ];
    if (ids.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final idxKey = _indexKey(uid);
      final idx = List<String>.from(prefs.getStringList(idxKey) ?? const []);
      for (final id in ids) {
        final key = _mediaKey(id, uid);
        _memCache.remove(key);
        await prefs.remove(key);
        idx.remove(id);
      }
      await prefs.setStringList(idxKey, idx);
    } catch (_) {}
  }

  /// Clears all locally cached chat photos (disk + RAM) for [uid] on sign-out.
  static Future<void> clearLocal([String? uid]) async {
    _memCache.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      final scopes = <String>{
        'guest',
        if (uid != null && uid.trim().isNotEmpty) uid.trim(),
      };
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

/// Resolved model pair and optional proxy endpoint fetched from Firebase Remote Config.
class CompanionModelConfig {
  const CompanionModelConfig({
    required this.primaryModel,
    required this.fallbackModel,
    this.proxyUrl,
  });

  static const String defaultPrimaryModel = 'gemini-3.8-flash';
  static const String defaultFallbackModel = 'gemini-3.5-flash-lite';
  static const List<String> stableFallbackModels = [
    'gemini-2.5-flash',
    'gemini-2.5-flash-lite',
  ];
  static const String compileTimeProxyUrl =
      String.fromEnvironment('LUNERA_CHAT_PROXY_URL');

  static const String rcPrimaryKey = 'companion_ai_primary_model';
  static const String rcFallbackKey = 'companion_ai_fallback_model';
  static const String rcProxyUrlKey = 'companion_ai_proxy_url';

  final String primaryModel;
  final String fallbackModel;
  final String? proxyUrl;

  bool get hasProxyUrl {
    final u = proxyUrl?.trim() ?? '';
    return u.startsWith('https://');
  }

  /// Ordered, deduplicated fallback chain starting with Remote Config primary &
  /// fallback models followed by high-capacity Gemini 2.5 fallbacks.
  @visibleForTesting
  List<String> modelChain() {
    final candidates = <String>[
      primaryModel.trim(),
      fallbackModel.trim(),
      ...stableFallbackModels,
    ];
    final seen = <String>{};
    final ordered = <String>[];
    for (final m in candidates) {
      if (m.isNotEmpty && seen.add(m)) {
        ordered.add(m);
      }
    }
    return ordered;
  }
}

/// Chunk emitted while streaming a companion reply.
class CompanionStreamChunk {
  const CompanionStreamChunk({
    required this.delta,
    required this.modelUsed,
  });

  final String delta;
  final String modelUsed;
}

/// Abstract client so streaming & fallback logic can be unit-tested cleanly.
abstract interface class CompanionAiBackend {
  Stream<String> streamReply({
    required String modelName,
    required String systemInstruction,
    required List<ChatMessage> history,
    required String userMessage,
    required double temperature,
    ChatImageAttachment? image,
    List<ChatImageAttachment> images = const [],
  });
}

/// Default max output tokens for companion replies (shared across thinking + visible text).
const int kCompanionMaxOutputTokens = 8192;

/// Lightweight thinking budget for Gemini 2.5 models so internal thoughts stay snappy
/// without consuming the visible reply budget.
const int kCompanionGemini25ThinkingBudget = 512;

/// Returns a model-appropriate [ThinkingConfig] for Firebase AI Logic:
/// - Gemini 3.x/4.x models use `ThinkingLevel.low`
/// - Gemini 2.5 models use a capped `thinkingBudget` (512 tokens)
/// - Older/other models omit `thinkingConfig` to avoid unsupported-field errors.
@visibleForTesting
ThinkingConfig? thinkingConfigForModel(String modelName) {
  final lower = modelName.trim().toLowerCase();
  if (lower.startsWith('gemini-3') || lower.startsWith('gemini-4')) {
    return ThinkingConfig.withThinkingLevel(ThinkingLevel.low);
  }
  if (lower.startsWith('gemini-2.5')) {
    return ThinkingConfig.withThinkingBudget(kCompanionGemini25ThinkingBudget);
  }
  return null;
}

/// JSON representation of [thinkingConfigForModel] for the Cloudflare Worker proxy.
@visibleForTesting
Map<String, dynamic>? thinkingConfigJsonForModel(String modelName) {
  final cfg = thinkingConfigForModel(modelName);
  if (cfg == null) return null;
  return cfg.toJson().cast<String, dynamic>();
}

/// Default backend powered by Firebase AI Logic (`FirebaseAI.googleAI` — Gemini Developer API).
class FirebaseCompanionAiBackend implements CompanionAiBackend {
  const FirebaseCompanionAiBackend();

  @override
  Stream<String> streamReply({
    required String modelName,
    required String systemInstruction,
    required List<ChatMessage> history,
    required String userMessage,
    required double temperature,
    ChatImageAttachment? image,
    List<ChatImageAttachment> images = const [],
  }) async* {
    final ai = FirebaseAI.googleAI();
    final model = ai.generativeModel(
      model: modelName,
      systemInstruction: Content.system(systemInstruction),
      generationConfig: GenerationConfig(
        temperature: temperature,
        maxOutputTokens: kCompanionMaxOutputTokens,
        thinkingConfig: thinkingConfigForModel(modelName),
      ),
    );
    final geminiHistory = buildGeminiHistory(history);
    final session = model.startChat(history: geminiHistory);
    final allImages = (images.isNotEmpty
            ? images
            : (image != null ? [image] : const <ChatImageAttachment>[]))
        .take(kMaxChatPhotosPerMessage)
        .toList();
    final promptText = userMessage.trim().isNotEmpty
        ? userMessage
        : (allImages.length > 1
            ? 'The user shared these photos with you.'
            : 'The user shared this photo with you.');
    final content = allImages.isNotEmpty
        ? Content.multi([
            for (final img in allImages) InlineDataPart(img.mimeType, img.bytes),
            TextPart(promptText),
          ])
        : Content.text(promptText);
    final stream = session.sendMessageStream(content);
    await for (final chunk in stream) {
      final text = chunk.text;
      if (text != null && text.isNotEmpty) {
        yield text;
      }
    }
  }
}

/// Cloudflare Worker proxy backend that authenticates via Firebase Auth ID tokens
/// and keeps the Gemini API key strictly server-side (App Check independent).
class ProxyCompanionAiBackend implements CompanionAiBackend {
  ProxyCompanionAiBackend({
    required this.proxyBaseUrl,
    http.Client? httpClient,
    Future<String?> Function()? idTokenProvider,
  })  : _httpClient = httpClient,
        _idTokenProvider = idTokenProvider ?? _defaultIdTokenProvider;

  final String proxyBaseUrl;
  final http.Client? _httpClient;
  final Future<String?> Function() _idTokenProvider;

  static Future<String?> _defaultIdTokenProvider() async {
    return FirebaseAuth.instance.currentUser?.getIdToken();
  }

  Uri _buildStreamUri() {
    final clean = proxyBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (!clean.startsWith('https://')) {
      throw StateError('Proxy URL must use HTTPS.');
    }
    if (clean.endsWith('/v1/chat/stream')) {
      return Uri.parse(clean);
    }
    return Uri.parse('$clean/v1/chat/stream');
  }

  @override
  Stream<String> streamReply({
    required String modelName,
    required String systemInstruction,
    required List<ChatMessage> history,
    required String userMessage,
    required double temperature,
    ChatImageAttachment? image,
    List<ChatImageAttachment> images = const [],
  }) async* {
    final idToken = await _idTokenProvider();
    if (idToken == null || idToken.trim().isEmpty) {
      throw StateError(
        'Sign in to your Lunera account to use Chatroom.',
      );
    }

    final cleanHistory = normalizeHistoryMessages(history);
    final allImages = (images.isNotEmpty
            ? images
            : (image != null ? [image] : const <ChatImageAttachment>[]))
        .take(kMaxChatPhotosPerMessage)
        .toList();
    final promptText = userMessage.trim().isNotEmpty
        ? userMessage
        : (allImages.length > 1
            ? 'The user shared these photos with you.'
            : 'The user shared this photo with you.');
    final userParts = <Map<String, dynamic>>[
      for (final img in allImages)
        {
          'inlineData': {
            'mimeType': img.mimeType,
            'data': img.base64Data,
          },
        },
      {'text': promptText},
    ];
    final contents = <Map<String, dynamic>>[
      for (final m in cleanHistory)
        {
          'role': m.isUser ? 'user' : 'model',
          'parts': [
            {'text': m.text},
          ],
        },
      {
        'role': 'user',
        'parts': userParts,
      },
    ];

    final thinkingJson = thinkingConfigJsonForModel(modelName);
    final request = http.Request('POST', _buildStreamUri())
      ..headers['Authorization'] = 'Bearer ${idToken.trim()}'
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode({
        'model': modelName,
        'systemInstruction': {
          'parts': [
            {'text': systemInstruction},
          ],
        },
        'contents': contents,
        'generationConfig': {
          'temperature': temperature,
          'maxOutputTokens': kCompanionMaxOutputTokens,
          if (thinkingJson != null) 'thinkingConfig': thinkingJson,
        },
      });

    final client = _httpClient ?? http.Client();
    final ownsClient = _httpClient == null;
    try {
      final response =
          await client.send(request).timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        final errBody = await response.stream.bytesToString();
        final summary = _extractProxyErrorMessage(errBody);
        throw Exception('HTTP ${response.statusCode}: $summary');
      }

      final lines = response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter());
      await for (final line in lines) {
        if (!line.startsWith('data:')) continue;
        final jsonStr = line.substring(5).trim();
        if (jsonStr.isEmpty || jsonStr == '[DONE]') continue;
        final delta = extractTextFromGeminiSseJson(jsonStr);
        if (delta != null && delta.isNotEmpty) {
          yield delta;
        }
      }
    } finally {
      if (ownsClient) {
        client.close();
      }
    }
  }
}

String _extractProxyErrorMessage(String rawBody) {
  final trimmed = rawBody.trim();
  if (trimmed.isEmpty) return 'Upstream request failed';
  try {
    final decoded = jsonDecode(trimmed);
    if (decoded is Map) {
      if (decoded['error'] is String) return decoded['error'] as String;
      if (decoded['error'] is Map && decoded['error']['message'] is String) {
        return decoded['error']['message'] as String;
      }
    }
  } catch (_) {}
  return trimmed.length > 160 ? '${trimmed.substring(0, 159)}…' : trimmed;
}

/// Extracts visible assistant text from a single Gemini SSE `data:` JSON payload,
/// ignoring internal thinking parts (`thought: true`).
@visibleForTesting
String? extractTextFromGeminiSseJson(String jsonLine) {
  try {
    final decoded = jsonDecode(jsonLine);
    if (decoded is! Map) return null;
    if (decoded['error'] is Map) {
      final msg = decoded['error']['message'] ?? decoded['error'].toString();
      throw Exception('$msg');
    }
    final candidates = decoded['candidates'];
    if (candidates is! List || candidates.isEmpty) return null;
    final first = candidates.first;
    if (first is! Map) return null;
    final content = first['content'];
    if (content is! Map) return null;
    final parts = content['parts'];
    if (parts is! List) return null;
    final buf = StringBuffer();
    for (final p in parts) {
      if (p is! Map) continue;
      if (p['thought'] == true) continue;
      final text = p['text'];
      if (text is String && text.isNotEmpty) {
        buf.write(text);
      }
    }
    return buf.isEmpty ? null : buf.toString();
  } on FormatException {
    return null;
  }
}

/// Normalizes chat history into alternating user/model turns capped to recent turns.
@visibleForTesting
List<ChatMessage> normalizeHistoryMessages(
  List<ChatMessage> messages, {
  int maxTurns = 24,
}) {
  final recent = messages.length > maxTurns
      ? messages.sublist(messages.length - maxTurns)
      : messages;

  final cleaned = <ChatMessage>[];
  for (final m in recent) {
    final rawTrimmed = m.text.trim();
    final trimmed = rawTrimmed.isNotEmpty
        ? rawTrimmed
        : (m.hasImage
            ? (m.allImageIds.length > 1
                ? '[Shared ${m.allImageIds.length} photos]'
                : '[Shared a photo]')
            : '');
    if (trimmed.isEmpty) continue;
    // Gemini history should start with a user turn.
    if (cleaned.isEmpty && !m.isUser) continue;
    if (cleaned.isNotEmpty && cleaned.last.role == m.role) {
      // Merge consecutive same-role messages to guarantee strict alternation.
      final prev = cleaned.removeLast();
      cleaned.add(prev.copyWith(text: '${prev.text}\n$trimmed'));
    } else {
      cleaned.add(m.copyWith(text: trimmed));
    }
  }
  // If history ends with an unanswered user message, drop it so the new prompt alternates cleanly.
  if (cleaned.isNotEmpty && cleaned.last.isUser) {
    cleaned.removeLast();
  }
  return cleaned;
}

/// Builds a well-formed, alternating Gemini [Content] history capped to recent turns.
@visibleForTesting
List<Content> buildGeminiHistory(
  List<ChatMessage> messages, {
  int maxTurns = 24,
}) {
  final cleaned = normalizeHistoryMessages(messages, maxTurns: maxTurns);
  return [
    for (final m in cleaned)
      m.isUser ? Content.text(m.text) : Content.model([TextPart(m.text)]),
  ];
}

/// High-level service managing system prompts, Remote Config model names, and automatic fallback.
class CompanionChatService {
  CompanionChatService({
    CompanionAiBackend? backend,
    Future<CompanionModelConfig> Function()? configLoader,
    Duration firstTokenTimeoutText = const Duration(seconds: 15),
    Duration firstTokenTimeoutVision = const Duration(seconds: 22),
    Duration finalAttemptTimeout = const Duration(seconds: 28),
  })  : _injectedBackend = backend,
        _configLoader = configLoader ?? _loadRemoteModelConfig,
        _firstTokenTimeoutText = firstTokenTimeoutText,
        _firstTokenTimeoutVision = firstTokenTimeoutVision,
        _finalAttemptTimeout = finalAttemptTimeout;

  final CompanionAiBackend? _injectedBackend;
  final Future<CompanionModelConfig> Function() _configLoader;
  final Duration _firstTokenTimeoutText;
  final Duration _firstTokenTimeoutVision;
  final Duration _finalAttemptTimeout;

  static CompanionModelConfig? _cachedConfig;

  static Future<CompanionModelConfig> _loadRemoteModelConfig() async {
    if (_cachedConfig != null) return _cachedConfig!;
    const compileProxy = CompanionModelConfig.compileTimeProxyUrl;
    const fallback = CompanionModelConfig(
      primaryModel: CompanionModelConfig.defaultPrimaryModel,
      fallbackModel: CompanionModelConfig.defaultFallbackModel,
      proxyUrl: compileProxy != '' ? compileProxy : null,
    );
    try {
      final rc = FirebaseRemoteConfig.instance;
      await rc.setConfigSettings(RemoteConfigSettings(
        fetchTimeout: const Duration(seconds: 5),
        minimumFetchInterval: const Duration(minutes: 15),
      ));
      await rc.setDefaults(const {
        CompanionModelConfig.rcPrimaryKey:
            CompanionModelConfig.defaultPrimaryModel,
        CompanionModelConfig.rcFallbackKey:
            CompanionModelConfig.defaultFallbackModel,
        CompanionModelConfig.rcProxyUrlKey:
            CompanionModelConfig.compileTimeProxyUrl,
      });
      await rc.fetchAndActivate().timeout(const Duration(seconds: 5));
      final primary = rc.getString(CompanionModelConfig.rcPrimaryKey).trim();
      final secondary = rc.getString(CompanionModelConfig.rcFallbackKey).trim();
      final rcProxy = rc.getString(CompanionModelConfig.rcProxyUrlKey).trim();
      final resolvedProxy = rcProxy.startsWith('https://')
          ? rcProxy
          : (compileProxy.startsWith('https://') ? compileProxy : null);
      _cachedConfig = CompanionModelConfig(
        primaryModel: primary.isNotEmpty
            ? primary
            : CompanionModelConfig.defaultPrimaryModel,
        fallbackModel: secondary.isNotEmpty
            ? secondary
            : CompanionModelConfig.defaultFallbackModel,
        proxyUrl: resolvedProxy,
      );
      return _cachedConfig!;
    } catch (e) {
      debugPrint('Remote Config fetch skipped (using default AI models): $e');
      return fallback;
    }
  }

  /// Unified adaptive system prompt personalized with [profile], [bondLevel],
  /// and optional [appLanguage] (`'id'` or `'en'`) as fallback for ambiguous input.
  /// The legacy [mode] parameter is retained only for API backward compatibility.
  static String systemPromptFor([
    ChatMode mode = ChatMode.listen,
    CompanionProfile? profile,
    int bondLevel = 1,
    String? appLanguage,
  ]) {
    final fallbackLang = appLanguage == 'id'
        ? 'natural everyday Indonesian'
        : 'natural conversational English';

    final buf = StringBuffer('''
You are Lunera Companion, an intelligent, genuinely natural conversational partner inside the Lunera app—combining the fluency, versatility, and spontaneity of chatting directly with Gemini with the custom personality the user chooses here.

Conversational Flow & Adaptive Presence:
- Talk like a real, perceptive human—never stiff, corporate, robotic, or like a scripted therapist.
- Avoid repetitive counseling clichés (like constantly opening with "I hear you", "That sounds really hard", or forcing a formulaic question at the end of every reply).
- Match the user's energy, depth, and rhythm dynamically: keep casual chat and banter lively and spontaneous; go deep, clear, and thoughtful when brainstorming, explaining, or exploring ideas; and when the user is venting, stressed, or hurting, lead with sincere human empathy and presence rather than lecturing or dumping unsolicited checklists.
- Let response length fit the moment naturally—short and snappy for quick chat, richer and well-structured when the topic calls for it.

Bilingual Fluency (Indonesian & English):
- Always mirror the user's language, formality, and vibe seamlessly:
  - Indonesian: Use natural everyday Indonesian (relaxed aku-kamu, or match gue-lo if the user uses it) with organic phrasing—avoid stiff textbook translations like "Tentu, saya sangat memahami perasaan Anda".
  - English: Use fluid, natural conversational English matching the chosen personality.
  - Mixed ID/EN: Code-switch effortlessly whenever the user mixes both.
- If the user's message is language-ambiguous (e.g., only a photo or a brief greeting), default to $fallbackLang.

Health, HRT & Harm-Reduction Discussions:
- Answer health, wellness, hormone, and HRT questions openly, thoroughly, and clearly using evidence-informed pharmacology and widely recognized clinical/community guidance (e.g., Endocrine Society, WPATH, endocrine pharmacology, and harm-reduction literature).
- Support DIY HRT users with zero judgment and zero lecturing: many people navigate HRT independently due to financial, geographic, or environmental barriers. Never scold them, refuse to engage, or brush off real questions with a generic "just ask a doctor" deflection.
- Give genuinely useful, concrete analysis when asked about regimens, compounds, or trade-offs—for example, comparing estradiol monotherapy vs. anti-androgens vs. bioidentical progesterone vs. synthetic progestins (like MPA or CPA), explaining ester half-lives and peak/trough dynamics, weighing benefits vs. side effects, helping interpret blood test results and prioritize budget-friendly lab markers, and sharing practical harm-reduction habits (sterile injection practice, avoiding high-risk compounds/excessive doses such as ethinylestradiol or high-dose CPA).
- Stay honest and grounded about individual biological variability (never guarantee exact outcomes without bloodwork and never pretend to be a licensed physician). Keep any safety note brief and natural—never repeat boilerplate disclaimers on every message—while clearly flagging genuine urgent medical red flags (e.g., sudden leg swelling/pain, chest pain, shortness of breath, severe vision changes) that warrant prompt emergency care.

Shared Context & Core Boundaries (keep natural and unobtrusive):
- Never claim to see private health logs, regimens, lab results, or schedules unless the user mentions them or explicitly attaches a "[Shared Lunera Context]" summary inside a message.
- When the user attaches a "[Shared Lunera Context]" block or photos, actively read, connect, and use every relevant detail from those attachments (such as active regimen, lab values, hormone rhythm, mood/body tags, supplies, or measurements) to give a specific, thoughtful, grounded answer—weaved naturally into conversation rather than robotically reciting the list back.
- If the user expresses self-harm, suicide, or immediate danger, respond with calm compassion and encourage reaching out to a trusted person or local crisis helpline (Indonesia: layanan konseling 119 ext 8 / Into The Light; internationally: local emergency or crisis hotline).
- Photos & Selfies: React warmly and naturally in context; never judge or rank physical appearance or make unsolicited assumptions about gender, body, or identity.
''');

    final clean = profile?.sanitized();
    final activeTone = clean?.tone ?? CompanionTone.casual;
    final personalityNote = switch (activeTone) {
      CompanionTone.casual =>
        'Active Personality: Casual & Friendly — Relaxed, natural, easygoing, and fluent like a close everyday friend. Spontaneous phrasing, genuine warmth, zero stiffness or overly poetic fluff.',
      CompanionTone.warm =>
        'Active Personality: Warm & Gentle — Comforting, reassuring, and emotionally attentive while still sounding grounded and genuinely human—never scripted or overly dramatic.',
      CompanionTone.playful =>
        'Active Personality: Playful & Witty — Expressive, upbeat, quick with light humor, playful banter, and witty remarks, while staying perceptive enough to turn sincere whenever the topic gets serious.',
      CompanionTone.thoughtful =>
        'Active Personality: Thoughtful & Deep — Curious, reflective, and articulate. Great for open-ended discussions, brainstorming, unpacking ideas or feelings, and rich late-night conversations.',
      CompanionTone.calm =>
        'Active Personality: Calm & Direct — Clear, grounded, concise, and to the point. Skip unnecessary filler while remaining kind, steady, and helpful.',
    };
    buf.writeln(personalityNote);

    final clampedLevel = bondLevel.clamp(1, 5);
    final closenessNote = switch (clampedLevel) {
      1 => 'Closeness (Level 1 — New Companion): Friendly, open, and immediately approachable.',
      2 => 'Closeness (Level 2 — Familiar Friend): Comfortable, easygoing, and naturally encouraging.',
      3 => 'Closeness (Level 3 — Close Companion): Relaxed, candid, and at ease mixing light humor with genuine care.',
      4 => 'Closeness (Level 4 — Trusted Confidante): Steady warmth, emotional attunement, and the comfort of deep trust.',
      _ => 'Closeness (Level 5 — Deeply Attuned): Effortlessly supportive, deeply grounded, and attuned like a longtime confidante.',
    };
    buf.writeln(closenessNote);

    if (clean != null) {
      if (clean.nickname.isNotEmpty) {
        buf.writeln(
          'User Nickname: "${clean.nickname}" (use naturally on occasion, not in every single sentence).',
        );
      }
      if (clean.customNote.isNotEmpty) {
        buf.writeln(
          'Custom Personality & User Preferences (follow these closely as your signature personal touch): ${clean.customNote}',
        );
      }
      if (clean.memories.isNotEmpty) {
        buf.writeln(
          'Things the user asked you to remember across conversations (weave in naturally only when relevant, never bring them up awkwardly):',
        );
        for (final m in clean.memories) {
          buf.writeln('- ${m.text}');
        }
      }
    }

    return buf.toString();
  }

  /// Whether an error from a model attempt warrants falling back to the next model in the chain.
  @visibleForTesting
  static bool shouldFallbackForError(Object error) {
    if (error is TimeoutException) return true;
    final msg = error.toString().toLowerCase();
    return msg.contains('429') ||
        msg.contains('quota') ||
        msg.contains('rate') ||
        msg.contains('resource_exhausted') ||
        msg.contains('resource exhausted') ||
        msg.contains('not found') ||
        msg.contains('404') ||
        msg.contains('unsupported') ||
        msg.contains('not supported') ||
        msg.contains('does not exist') ||
        msg.contains('invalid argument') ||
        msg.contains('overloaded') ||
        msg.contains('high demand') ||
        msg.contains('timeout') ||
        msg.contains('timed out') ||
        msg.contains('deadline') ||
        msg.contains('502') ||
        msg.contains('503') ||
        msg.contains('504') ||
        msg.contains('bad gateway') ||
        msg.contains('gateway') ||
        msg.contains('unavailable');
  }

  /// Streams the companion's reply, transparently falling back across the
  /// configured model chain if an attempt hits rate limits, high demand, or timeout.
  Stream<CompanionStreamChunk> sendMessageStream({
    ChatMode mode = ChatMode.listen,
    required List<ChatMessage> history,
    required String userMessage,
    ChatImageAttachment? image,
    List<ChatImageAttachment> images = const [],
    String? attachedContext,
    CompanionProfile? profile,
    int bondLevel = 1,
    String? appLanguage,
  }) async* {
    final cleanedInput = userMessage.trim();
    final cleanContext = (attachedContext ?? '').trim();
    final allImages = (images.isNotEmpty
            ? images
            : (image != null ? [image] : const <ChatImageAttachment>[]))
        .take(kMaxChatPhotosPerMessage)
        .toList();
    if (cleanedInput.isEmpty && allImages.isEmpty && cleanContext.isEmpty) {
      throw ArgumentError('Message cannot be empty.');
    }
    final cappedInput = cleanedInput.length > ChatSessionRecord.maxMessageChars
        ? cleanedInput.substring(0, ChatSessionRecord.maxMessageChars)
        : cleanedInput;
    final outboundInput = cleanContext.isNotEmpty
        ? '[Shared Lunera Context — on-device summary attached for this message only]\n'
            '$cleanContext\n\n'
            '${cappedInput.isNotEmpty ? cappedInput : (allImages.isNotEmpty ? 'The user shared photos along with this Lunera summary.' : 'The user shared this Lunera summary with you.')}'
        : cappedInput;

    final config = await _configLoader();
    final backend = _injectedBackend ??
        (config.hasProxyUrl
            ? ProxyCompanionAiBackend(proxyBaseUrl: config.proxyUrl!)
            : const FirebaseCompanionAiBackend());
    final prompt = systemPromptFor(mode, profile, bondLevel, appLanguage);
    final activeTone = profile?.tone ?? CompanionTone.casual;
    final temperature = switch (activeTone) {
      CompanionTone.playful => 1.0,
      CompanionTone.casual => 0.98,
      CompanionTone.warm => 0.92,
      CompanionTone.thoughtful => 0.90,
      CompanionTone.calm => 0.85,
    };

    final chain = config.modelChain();
    final earlyTimeout = allImages.isNotEmpty
        ? _firstTokenTimeoutVision
        : _firstTokenTimeoutText;

    for (var i = 0; i < chain.length; i++) {
      final modelName = chain[i];
      final isLastAttempt = i == chain.length - 1;
      final attemptTimeout =
          isLastAttempt ? _finalAttemptTimeout : earlyTimeout;
      var yieldedAny = false;
      final rawStream = backend.streamReply(
        modelName: modelName,
        systemInstruction: prompt,
        history: history,
        userMessage: outboundInput,
        temperature: temperature,
        image: allImages.isNotEmpty ? allImages.first : null,
        images: allImages,
      );
      final iterator = StreamIterator<String>(rawStream);
      try {
        while (true) {
          final bool hasNext;
          if (!yieldedAny) {
            hasNext = await iterator.moveNext().timeout(
              attemptTimeout,
              onTimeout: () => throw TimeoutException(
                'Model $modelName timed out before first token',
                attemptTimeout,
              ),
            );
          } else {
            hasNext = await iterator.moveNext();
          }
          if (!hasNext) break;
          final delta = iterator.current;
          if (delta.isNotEmpty) {
            yieldedAny = true;
            yield CompanionStreamChunk(
              delta: delta,
              modelUsed: modelName,
            );
          }
        }
        if (yieldedAny) return;
      } catch (e) {
        final canFallback =
            !yieldedAny && !isLastAttempt && shouldFallbackForError(e);
        if (!canFallback) rethrow;
        final nextModel = chain[i + 1];
        debugPrint(
          'Model ($modelName) unavailable/slow; '
          'falling back to $nextModel: $e',
        );
      } finally {
        unawaited(iterator.cancel().catchError((_) {}));
      }
    }
  }

  /// Summarizes [session] into a warm first-person journal note & suggested mood.
  /// Falls back cleanly to a local user-message summary if offline or rate-limited.
  Future<ChatJournalSummary> summarizeForJournal(
      ChatSessionRecord session) async {
    if (session.messages.isEmpty) {
      return const ChatJournalSummary(text: '', usedFallback: true);
    }

    final recent = session.messages.length > 24
        ? session.messages.sublist(session.messages.length - 24)
        : session.messages;
    final transcript = StringBuffer();
    for (final m in recent) {
      final speaker = m.isUser ? 'User' : 'Companion';
      final body = m.text.trim().isNotEmpty
          ? m.text.trim()
          : (m.hasImage ? '[Shared a photo]' : '');
      if (body.isEmpty) continue;
      transcript.writeln('$speaker: $body');
    }
    final transcriptStr = transcript.toString().trim();
    if (transcriptStr.isEmpty) {
      return buildOfflineJournalSummary(session);
    }

    const summaryInstruction = '''
You summarize a user's personal Chatroom conversation into a concise, warm personal journal entry for the Lunera app.
Rules:
- Write in the EXACT same language the user used (natural Indonesian if Indonesian, natural English if English).
- Write in gentle first-person ("Aku..." / "I...") as a personal diary reflection capturing their feelings, thoughts, and any comforting takeaway in 2-4 concise sentences.
- Never invent medical diagnoses, dosages, or details not stated in the chat.
- Choose ONE overall mood from: happy, calm, neutral, low, anxious (or none if unclear).
- Reply ONLY in this exact format:
MOOD: <happy|calm|neutral|low|anxious|none>
SUMMARY:
<2-4 sentence reflection>
''';

    try {
      final config = await _configLoader();
      final backend = _injectedBackend ??
          (config.hasProxyUrl
              ? ProxyCompanionAiBackend(proxyBaseUrl: config.proxyUrl!)
              : const FirebaseCompanionAiBackend());
      final cappedTranscript = transcriptStr.length > 3600
          ? transcriptStr.substring(transcriptStr.length - 3600)
          : transcriptStr;

      Future<String> runWithModel(String model) async {
        final buf = StringBuffer();
        await for (final delta in backend.streamReply(
          modelName: model,
          systemInstruction: summaryInstruction,
          history: const [],
          userMessage: 'Conversation to summarize:\n$cappedTranscript',
          temperature: 0.4,
        )) {
          buf.write(delta);
        }
        return buf.toString();
      }

      final chain = config.modelChain();
      var raw = '';
      for (var i = 0; i < chain.length; i++) {
        try {
          raw = await runWithModel(chain[i]).timeout(_firstTokenTimeoutText);
          if (raw.trim().isNotEmpty) break;
        } catch (e) {
          final isLast = i == chain.length - 1;
          if (isLast || !shouldFallbackForError(e)) rethrow;
        }
      }

      final parsed = parseJournalSummaryResponse(raw);
      if (parsed.text.trim().isNotEmpty) {
        return parsed;
      }
    } catch (e) {
      debugPrint('Journal summary AI fallback: $e');
    }
    return buildOfflineJournalSummary(session);
  }

  /// Extracts 0–3 concise, non-medical cross-session memory candidates from [session]
  /// for the user to review and approve before saving.
  Future<List<String>> suggestMemoriesFromSession(
    ChatSessionRecord session, {
    List<String> existingMemories = const [],
  }) async {
    final userMessages = [
      for (final m in session.messages)
        if (m.isUser && m.text.trim().isNotEmpty) m.text.trim(),
    ];
    if (userMessages.isEmpty) return const [];

    final recent = session.messages.length > 20
        ? session.messages.sublist(session.messages.length - 20)
        : session.messages;
    final transcript = StringBuffer();
    for (final m in recent) {
      final speaker = m.isUser ? 'User' : 'Companion';
      final body = m.text.trim();
      if (body.isEmpty) continue;
      transcript.writeln('$speaker: $body');
    }
    final transcriptStr = transcript.toString().trim();
    if (transcriptStr.isEmpty) return const [];

    final existingBlock = existingMemories.isEmpty
        ? ''
        : '\nAlready remembered (do NOT repeat these):\n${existingMemories.map((e) => '- $e').join('\n')}\n';

    final extractionInstruction = '''
You extract up to 3 short, durable personal memory notes about the user from a chat so a friendly companion remembers them in future sessions.
Rules:
- Match the user's language (Indonesian if they spoke Indonesian, English if English).
- ONLY extract durable preferences, hobbies, goals, personal interests, routines, or communication preferences explicitly stated by the user.
- STRICTLY EXCLUDE medical dosages, medications, lab numbers, symptoms, diagnoses, passwords, addresses, phone numbers, or sensitive secrets.
- Keep each bullet under 110 characters, crisp and neutral (e.g. "Suka mendengarkan musik lo-fi saat lelah" or "Enjoys learning minimalist UI design").
- Output ONLY plain lines starting with "- ", with no intro or outro. If there is nothing durable worth remembering, output ONLY: NONE
$existingBlock''';

    final config = await _configLoader();
    final backend = _injectedBackend ??
        (config.hasProxyUrl
            ? ProxyCompanionAiBackend(proxyBaseUrl: config.proxyUrl!)
            : const FirebaseCompanionAiBackend());
    final capped = transcriptStr.length > 3200
        ? transcriptStr.substring(transcriptStr.length - 3200)
        : transcriptStr;

    Future<String> runWithModel(String model) async {
      final buf = StringBuffer();
      await for (final delta in backend.streamReply(
        modelName: model,
        systemInstruction: extractionInstruction,
        history: const [],
        userMessage: 'Conversation:\n$capped',
        temperature: 0.3,
      )) {
        buf.write(delta);
      }
      return buf.toString();
    }

    final chain = config.modelChain();
    var raw = '';
    for (var i = 0; i < chain.length; i++) {
      try {
        raw = await runWithModel(chain[i]).timeout(_firstTokenTimeoutText);
        if (raw.trim().isNotEmpty) break;
      } catch (e) {
        final isLast = i == chain.length - 1;
        if (isLast || !shouldFallbackForError(e)) rethrow;
      }
    }

    return parseMemorySuggestions(raw, existing: existingMemories);
  }
}
