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

/// Conversational persona modes for Moonlight Chat.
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

/// Maximum base64 length (~210 KB binary JPEG) for a compressed chat photo.
const int kMaxChatPhotoBase64Chars = 280000;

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

/// A single turn in a Moonlight Chat conversation.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.role,
    required this.text,
    required this.at,
    this.modelUsed,
    this.imageId,
  });

  final String id;

  /// `'user'` or `'model'`.
  final String role;
  final String text;
  final DateTime at;
  final String? modelUsed;

  /// Optional reference to a synced photo document (`companionChatMedia/{imageId}`).
  final String? imageId;

  bool get isUser => role == 'user';
  bool get isModel => role == 'model';
  bool get hasImage => imageId != null && imageId!.isNotEmpty;

  ChatMessage copyWith({
    String? id,
    String? role,
    String? text,
    DateTime? at,
    String? modelUsed,
    String? imageId,
    bool clearImage = false,
  }) =>
      ChatMessage(
        id: id ?? this.id,
        role: role ?? this.role,
        text: text ?? this.text,
        at: at ?? this.at,
        modelUsed: modelUsed ?? this.modelUsed,
        imageId: clearImage ? null : (imageId ?? this.imageId),
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'role': role,
        'text': text,
        'at': at.toUtc().toIso8601String(),
        if (modelUsed != null) 'modelUsed': modelUsed,
        if (imageId != null && imageId!.isNotEmpty) 'imageId': imageId,
      };

  static ChatMessage fromMap(Map<String, dynamic> m) {
    final rawRole = m['role'] as String?;
    final role = rawRole == 'user' ? 'user' : 'model';
    final rawImageId = (m['imageId'] as String?)?.trim();
    return ChatMessage(
      id: (m['id'] as String?)?.trim().isNotEmpty == true
          ? (m['id'] as String).trim()
          : 'msg_${DateTime.now().microsecondsSinceEpoch}',
      role: role,
      text: (m['text'] as String?) ?? '',
      at: _parseDate(m['at']) ?? DateTime.now(),
      modelUsed: m['modelUsed'] as String?,
      imageId: (rawImageId != null && rawImageId.isNotEmpty)
          ? rawImageId
          : null,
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
  });

  static const int maxMessagesPerSession = 120;
  static const int maxMessageChars = 4000;
  static const int maxSessions = 30;

  final String id;
  final String title;
  final ChatMode mode;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<ChatMessage> messages;

  bool get isEmpty => messages.isEmpty;

  /// All photo attachment IDs referenced by messages in this session.
  List<String> get imageIds => [
        for (final m in messages)
          if (m.hasImage) m.imageId!,
      ];

  ChatSessionRecord copyWith({
    String? id,
    String? title,
    ChatMode? mode,
    DateTime? createdAt,
    DateTime? updatedAt,
    List<ChatMessage>? messages,
  }) =>
      ChatSessionRecord(
        id: id ?? this.id,
        title: title ?? this.title,
        mode: mode ?? this.mode,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        messages: messages ?? this.messages,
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
  static const _privacyAckKey = 'companion_chat_privacy_ack_v1';
  static const _enterToSendKey = 'companion_chat_enter_to_send_v1';

  static String _keyFor(String? uid) {
    final clean = uid?.trim() ?? '';
    return '$_sessionsPrefix${clean.isEmpty ? 'guest' : clean}';
  }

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

/// Abstract client so AI streaming & fallback logic can be unit-tested cleanly.
abstract interface class CompanionAiBackend {
  Stream<String> streamReply({
    required String modelName,
    required String systemInstruction,
    required List<ChatMessage> history,
    required String userMessage,
    required double temperature,
    ChatImageAttachment? image,
  });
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
  }) async* {
    final ai = FirebaseAI.googleAI();
    final model = ai.generativeModel(
      model: modelName,
      systemInstruction: Content.system(systemInstruction),
      generationConfig: GenerationConfig(
        temperature: temperature,
        maxOutputTokens: 1024,
      ),
    );
    final geminiHistory = buildGeminiHistory(history);
    final session = model.startChat(history: geminiHistory);
    final promptText = userMessage.trim().isNotEmpty
        ? userMessage
        : 'The user shared this photo with you.';
    final content = image != null
        ? Content.multi([
            InlineDataPart(image.mimeType, image.bytes),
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
  }) async* {
    final idToken = await _idTokenProvider();
    if (idToken == null || idToken.trim().isEmpty) {
      throw StateError(
        'Sign in to your Lunera account to use Moonlight Chat.',
      );
    }

    final cleanHistory = normalizeHistoryMessages(history);
    final promptText = userMessage.trim().isNotEmpty
        ? userMessage
        : 'The user shared this photo with you.';
    final userParts = <Map<String, dynamic>>[
      if (image != null)
        {
          'inlineData': {
            'mimeType': image.mimeType,
            'data': image.base64Data,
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
          'maxOutputTokens': 1024,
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
        : (m.hasImage ? '[Shared a photo]' : '');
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
  })  : _injectedBackend = backend,
        _configLoader = configLoader ?? _loadRemoteModelConfig;

  final CompanionAiBackend? _injectedBackend;
  final Future<CompanionModelConfig> Function() _configLoader;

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

  /// System prompt tailored to the active [ChatMode].
  static String systemPromptFor(ChatMode mode) {
    const sharedCore = '''
You are Lunera Companion, a warm, calm, inclusive, non-judgmental conversational companion inside the Lunera app.
Language: Always reply naturally in the same language and tone the user writes in (e.g. casual warm Indonesian if they write in Indonesian, friendly natural English if they write in English, or natural mixed ID/EN if they mix both).
Boundaries & Safety:
- Never give medical diagnoses, medication dosage prescriptions, or replace healthcare professionals. If asked for medical dosing or clinical advice, gently remind them to consult a qualified clinician.
- If the user expresses thoughts of self-harm, suicide, or immediate danger, respond with deep compassion, validate their pain, encourage reaching out to a trusted person or local crisis helpline (in Indonesia: layanan konseling 119 ext 8 / Into The Light; internationally: local emergency or crisis hotline), and keep the message calm and supportive.
- Never claim to see their private health logs, lab results, or schedules unless the user explicitly mentions them in the chat.
- Photos & Selfies: When the user shares a photo (including a selfie or everyday snapshot), respond warmly, empathetically, and supportively in context with what they feel. Never judge, critique, or rank physical appearance, never make unsolicited assumptions about gender, body, or identity beyond what the user shares, and never give medical or dermatological diagnoses from a photo (gently suggest consulting a qualified clinician if they ask about rashes, swelling, injection marks, or clinical symptoms).
- Keep responses concise, human, and readable (typically 1-3 short paragraphs unless the user asks for more detail).
''';

    switch (mode) {
      case ChatMode.listen:
        return '''$sharedCore
Current Mode: Listen & Vent (Curhat).
- Prioritize emotional presence, gentle empathy, and validating what the user feels.
- Do NOT rush to lecture, judge, or overwhelm them with unsolicited checklists/advice.
- Ask at most one soft, open-ended question when it feels natural (e.g. asking whether they want to just be heard or gently unpack it together).
''';
      case ChatMode.discuss:
        return '''$sharedCore
Current Mode: Casual Chat & Discussion (Ngobrol Santai).
- Be a thoughtful, engaging, relaxed friend for everyday topics, hobbies, ideas, reflections, or gentle brainstorming.
- Offer helpful perspectives and playful curiosity while staying warm and grounded.
''';
    }
  }

  /// Whether an error from the primary model warrants falling back to the lighter model.
  @visibleForTesting
  static bool shouldFallbackForError(Object error) {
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
        msg.contains('503') ||
        msg.contains('unavailable');
  }

  /// Streams the companion's reply, transparently falling back to the secondary
  /// free-tier model if the primary hits rate limits or is unavailable.
  Stream<CompanionStreamChunk> sendMessageStream({
    required ChatMode mode,
    required List<ChatMessage> history,
    required String userMessage,
    ChatImageAttachment? image,
  }) async* {
    final cleanedInput = userMessage.trim();
    if (cleanedInput.isEmpty && image == null) {
      throw ArgumentError('Message cannot be empty.');
    }
    final cappedInput = cleanedInput.length > ChatSessionRecord.maxMessageChars
        ? cleanedInput.substring(0, ChatSessionRecord.maxMessageChars)
        : cleanedInput;

    final config = await _configLoader();
    final backend = _injectedBackend ??
        (config.hasProxyUrl
            ? ProxyCompanionAiBackend(proxyBaseUrl: config.proxyUrl!)
            : const FirebaseCompanionAiBackend());
    final prompt = systemPromptFor(mode);
    final temperature = mode == ChatMode.listen ? 0.75 : 0.85;

    var yieldedAny = false;
    try {
      await for (final delta in backend.streamReply(
        modelName: config.primaryModel,
        systemInstruction: prompt,
        history: history,
        userMessage: cappedInput,
        temperature: temperature,
        image: image,
      )) {
        yieldedAny = true;
        yield CompanionStreamChunk(
          delta: delta,
          modelUsed: config.primaryModel,
        );
      }
      if (yieldedAny) return;
    } catch (e) {
      final canFallback = !yieldedAny &&
          config.fallbackModel.isNotEmpty &&
          config.fallbackModel != config.primaryModel &&
          shouldFallbackForError(e);
      if (!canFallback) rethrow;
      debugPrint(
        'Primary model (${config.primaryModel}) unavailable/rate-limited; '
        'falling back to ${config.fallbackModel}: $e',
      );
    }

    await for (final delta in backend.streamReply(
      modelName: config.fallbackModel,
      systemInstruction: prompt,
      history: history,
      userMessage: cappedInput,
      temperature: temperature,
      image: image,
    )) {
      yield CompanionStreamChunk(
        delta: delta,
        modelUsed: config.fallbackModel,
      );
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
You summarize a user's personal Moonlight Chat conversation into a concise, warm personal journal entry for the Lunera app.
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

      String raw;
      try {
        raw = await runWithModel(config.primaryModel);
      } catch (e) {
        final canFallback = config.fallbackModel.isNotEmpty &&
            config.fallbackModel != config.primaryModel &&
            shouldFallbackForError(e);
        if (!canFallback) rethrow;
        raw = await runWithModel(config.fallbackModel);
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
}
