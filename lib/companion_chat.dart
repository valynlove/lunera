import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:firebase_ai/firebase_ai.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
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

/// A single turn in a Moonlight Chat conversation.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.role,
    required this.text,
    required this.at,
    this.modelUsed,
  });

  final String id;

  /// `'user'` or `'model'`.
  final String role;
  final String text;
  final DateTime at;
  final String? modelUsed;

  bool get isUser => role == 'user';
  bool get isModel => role == 'model';

  ChatMessage copyWith({
    String? id,
    String? role,
    String? text,
    DateTime? at,
    String? modelUsed,
  }) =>
      ChatMessage(
        id: id ?? this.id,
        role: role ?? this.role,
        text: text ?? this.text,
        at: at ?? this.at,
        modelUsed: modelUsed ?? this.modelUsed,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'role': role,
        'text': text,
        'at': at.toUtc().toIso8601String(),
        if (modelUsed != null) 'modelUsed': modelUsed,
      };

  static ChatMessage fromMap(Map<String, dynamic> m) {
    final rawRole = m['role'] as String?;
    final role = rawRole == 'user' ? 'user' : 'model';
    return ChatMessage(
      id: (m['id'] as String?)?.trim().isNotEmpty == true
          ? (m['id'] as String).trim()
          : 'msg_${DateTime.now().microsecondsSinceEpoch}',
      role: role,
      text: (m['text'] as String?) ?? '',
      at: _parseDate(m['at']) ?? DateTime.now(),
      modelUsed: m['modelUsed'] as String?,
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

  static String deriveTitleFromMessages(List<ChatMessage> messages) {
    for (final m in messages) {
      if (!m.isUser) continue;
      final normalized = m.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (normalized.isEmpty) continue;
      if (normalized.length <= 42) return normalized;
      return '${normalized.substring(0, 41)}…';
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

/// Offline-first local storage and Firestore reconciliation for Moonlight Chat.
class CompanionChatStore {
  CompanionChatStore._();

  static const _sessionsPrefix = 'companion_chat_sessions_v1_';
  static const _privacyAckKey = 'companion_chat_privacy_ack_v1';

  static String _keyFor(String? uid) {
    final clean = uid?.trim() ?? '';
    return '$_sessionsPrefix${clean.isEmpty ? 'guest' : clean}';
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

/// Resolved model pair fetched from Firebase Remote Config (or safe defaults).
class CompanionModelConfig {
  const CompanionModelConfig({
    required this.primaryModel,
    required this.fallbackModel,
  });

  static const String defaultPrimaryModel = 'gemini-3.8-flash';
  static const String defaultFallbackModel = 'gemini-3.5-flash-lite';

  static const String rcPrimaryKey = 'companion_ai_primary_model';
  static const String rcFallbackKey = 'companion_ai_fallback_model';

  final String primaryModel;
  final String fallbackModel;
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
    final stream = session.sendMessageStream(Content.text(userMessage));
    await for (final chunk in stream) {
      final text = chunk.text;
      if (text != null && text.isNotEmpty) {
        yield text;
      }
    }
  }
}

/// Builds a well-formed, alternating Gemini [Content] history capped to recent turns.
@visibleForTesting
List<Content> buildGeminiHistory(
  List<ChatMessage> messages, {
  int maxTurns = 24,
}) {
  final recent = messages.length > maxTurns
      ? messages.sublist(messages.length - maxTurns)
      : messages;

  final cleaned = <ChatMessage>[];
  for (final m in recent) {
    final trimmed = m.text.trim();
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
  })  : _backend = backend ?? const FirebaseCompanionAiBackend(),
        _configLoader = configLoader ?? _loadRemoteModelConfig;

  final CompanionAiBackend _backend;
  final Future<CompanionModelConfig> Function() _configLoader;

  static CompanionModelConfig? _cachedConfig;

  static Future<CompanionModelConfig> _loadRemoteModelConfig() async {
    if (_cachedConfig != null) return _cachedConfig!;
    const fallback = CompanionModelConfig(
      primaryModel: CompanionModelConfig.defaultPrimaryModel,
      fallbackModel: CompanionModelConfig.defaultFallbackModel,
    );
    try {
      final rc = FirebaseRemoteConfig.instance;
      await rc.setConfigSettings(RemoteConfigSettings(
        fetchTimeout: const Duration(seconds: 5),
        minimumFetchInterval: const Duration(hours: 6),
      ));
      await rc.setDefaults(const {
        CompanionModelConfig.rcPrimaryKey:
            CompanionModelConfig.defaultPrimaryModel,
        CompanionModelConfig.rcFallbackKey:
            CompanionModelConfig.defaultFallbackModel,
      });
      await rc.fetchAndActivate().timeout(const Duration(seconds: 5));
      final primary = rc.getString(CompanionModelConfig.rcPrimaryKey).trim();
      final secondary = rc.getString(CompanionModelConfig.rcFallbackKey).trim();
      _cachedConfig = CompanionModelConfig(
        primaryModel: primary.isNotEmpty
            ? primary
            : CompanionModelConfig.defaultPrimaryModel,
        fallbackModel: secondary.isNotEmpty
            ? secondary
            : CompanionModelConfig.defaultFallbackModel,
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
  }) async* {
    final cleanedInput = userMessage.trim();
    if (cleanedInput.isEmpty) {
      throw ArgumentError('Message cannot be empty.');
    }
    final cappedInput = cleanedInput.length > ChatSessionRecord.maxMessageChars
        ? cleanedInput.substring(0, ChatSessionRecord.maxMessageChars)
        : cleanedInput;

    final config = await _configLoader();
    final prompt = systemPromptFor(mode);
    final temperature = mode == ChatMode.listen ? 0.75 : 0.85;

    var yieldedAny = false;
    try {
      await for (final delta in _backend.streamReply(
        modelName: config.primaryModel,
        systemInstruction: prompt,
        history: history,
        userMessage: cappedInput,
        temperature: temperature,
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

    await for (final delta in _backend.streamReply(
      modelName: config.fallbackModel,
      systemInstruction: prompt,
      history: history,
      userMessage: cappedInput,
      temperature: temperature,
    )) {
      yield CompanionStreamChunk(
        delta: delta,
        modelUsed: config.fallbackModel,
      );
    }
  }
}
