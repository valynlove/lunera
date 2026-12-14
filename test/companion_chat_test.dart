import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:intl/date_symbol_data_local.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lunera/companion_chat.dart';
import 'package:lunera/companion_chat_controller.dart';
import 'package:lunera/companion_context.dart';
import 'package:lunera/journal_media.dart';
import 'package:lunera/l10n.dart';
import 'package:lunera/milestones.dart';
import 'package:lunera/models.dart';
import 'package:lunera/moments.dart';
import 'package:lunera/repo.dart';
import 'package:lunera/theme.dart';
import 'package:lunera/ui/journal.dart';
import 'package:lunera/ui/loaders.dart';
import 'package:lunera/ui/sanctuary/companion_chat_page.dart';
import 'package:lunera/voice_pitch.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAiBackend implements CompanionAiBackend {
  _FakeAiBackend({
    this.failModels = const {},
    this.errorText = '429 RESOURCE_EXHAUSTED: quota exceeded',
    this.chunks = const ['Halo, ', 'aku di sini mendengarkan.'],
    this.gate,
  });

  final Set<String> failModels;
  final String errorText;
  final List<String> chunks;
  final Completer<void>? gate;
  final List<String> calledModels = [];
  final List<ChatImageAttachment?> receivedImages = [];
  final List<List<ChatImageAttachment>> receivedImageLists = [];
  final List<String> receivedUserMessages = [];
  final List<double> receivedTemperatures = [];
  final List<String> receivedSystemInstructions = [];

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
    calledModels.add(modelName);
    receivedImages.add(image);
    receivedImageLists.add(images);
    receivedUserMessages.add(userMessage);
    receivedTemperatures.add(temperature);
    receivedSystemInstructions.add(systemInstruction);
    if (gate != null) {
      await gate!.future;
    }
    if (failModels.contains(modelName)) {
      throw Exception(errorText);
    }
    for (final c in chunks) {
      yield c;
    }
  }
}

Uint8List _createSamplePngBytes({int width = 64, int height = 48}) {
  final sample = img.Image(width: width, height: height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      sample.setPixelRgba(x, y, 190, 165, 250, 255);
    }
  }
  return Uint8List.fromList(img.encodePng(sample));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    CompanionChatMediaStore.clearMemoryCache();
    JournalMediaStore.clearMemoryCache();
    CompanionChatController.instance.resetForTest();
    await L10n.set('en');
  });

  group('ChatSessionRecord & CompanionChatStore', () {
    test('serializes, sanitizes caps, and derives concise title', () {
      final now = DateTime.utc(2026, 12, 4, 7, 30);
      final longText = 'A' * (ChatSessionRecord.maxMessageChars + 500);
      final session = ChatSessionRecord(
        id: 'chat_1',
        title: '',
        mode: ChatMode.listen,
        createdAt: now,
        updatedAt: now,
        messages: [
          ChatMessage(
            id: 'm1',
            role: 'user',
            text: longText,
            at: now,
          ),
        ],
      ).sanitized();

      expect(session.messages.single.text.length,
          ChatSessionRecord.maxMessageChars);
      expect(session.title.length, lessThanOrEqualTo(42));
      expect(session.title.endsWith('…'), isTrue);

      final roundTrip = ChatSessionRecord.fromMap(session.toMap());
      expect(roundTrip.id, 'chat_1');
      expect(roundTrip.mode, ChatMode.listen);
      expect(roundTrip.messages.length, 1);
      expect(roundTrip.messages.first.isUser, isTrue);
    });

    test('reconcileWithRemote merges newer local & remote deterministically',
        () async {
      final t1 = DateTime.utc(2026, 12, 1, 10, 0);
      final t2 = DateTime.utc(2026, 12, 2, 10, 0);
      final localOnly = ChatSessionRecord(
        id: 'local_only',
        title: 'Local vent',
        mode: ChatMode.listen,
        createdAt: t1,
        updatedAt: t2,
        messages: [
          ChatMessage(id: 'u1', role: 'user', text: 'Capek hari ini', at: t2),
        ],
      );
      final sharedOldLocal = ChatSessionRecord(
        id: 'shared',
        title: 'Shared',
        mode: ChatMode.discuss,
        createdAt: t1,
        updatedAt: t1,
        messages: [
          ChatMessage(id: 'u2', role: 'user', text: 'Old', at: t1),
        ],
      );
      final sharedNewRemote = ChatSessionRecord(
        id: 'shared',
        title: 'Shared Updated',
        mode: ChatMode.discuss,
        createdAt: t1,
        updatedAt: t2,
        messages: [
          ChatMessage(id: 'u2', role: 'user', text: 'Old', at: t1),
          ChatMessage(id: 'b2', role: 'model', text: 'New reply', at: t2),
        ],
      );

      await CompanionChatStore.saveSessions(
        [localOnly, sharedOldLocal],
        uid: 'u_test',
      );

      final uploaded = <String>[];
      final merged = await CompanionChatStore.reconcileWithRemote(
        [sharedNewRemote],
        uid: 'u_test',
        uploadMissing: (s) async => uploaded.add(s.id),
      );

      expect(merged.length, 2);
      expect(uploaded, ['local_only']);
      final sharedResult = merged.firstWhere((s) => s.id == 'shared');
      expect(sharedResult.messages.length, 2);
      expect(sharedResult.title, 'Shared Updated');
    });
  });

  group('buildGeminiHistory & CompanionChatService', () {
    test('enforces alternating user/model turns and drops trailing user turn',
        () {
      final now = DateTime.utc(2026, 12, 4, 8, 0);
      final history = buildGeminiHistory([
        ChatMessage(id: '0', role: 'model', text: 'Greeting', at: now),
        ChatMessage(id: '1', role: 'user', text: 'First', at: now),
        ChatMessage(id: '2', role: 'user', text: 'Second', at: now),
        ChatMessage(id: '3', role: 'model', text: 'Reply', at: now),
        ChatMessage(id: '4', role: 'user', text: 'Dangling', at: now),
      ]);

      expect(history.length, 2);
      expect(history[0].role, 'user');
      expect(history[1].role, 'model');
    });

    test('automatically falls back to lite model on 429 quota error', () async {
      final fake = _FakeAiBackend(
        failModels: {'gemini-3.8-flash'},
        chunks: const ['Fallback ', 'works!'],
      );
      final service = CompanionChatService(
        backend: fake,
        configLoader: () async => const CompanionModelConfig(
          primaryModel: 'gemini-3.8-flash',
          fallbackModel: 'gemini-3.5-flash-lite',
        ),
      );

      final chunks = await service
          .sendMessageStream(
            mode: ChatMode.listen,
            history: const [],
            userMessage: 'Lagi capek banget hari ini',
          )
          .toList();

      expect(fake.calledModels, ['gemini-3.8-flash', 'gemini-3.5-flash-lite']);
      expect(chunks.map((c) => c.delta).join(), 'Fallback works!');
      expect(chunks.last.modelUsed, 'gemini-3.5-flash-lite');
    });

    test('does not fall back on unrelated unexpected errors', () async {
      final fake = _FakeAiBackend(
        failModels: {'gemini-3.8-flash'},
        errorText: 'SocketException: Failed host lookup',
      );
      final service = CompanionChatService(
        backend: fake,
        configLoader: () async => const CompanionModelConfig(
          primaryModel: 'gemini-3.8-flash',
          fallbackModel: 'gemini-3.5-flash-lite',
        ),
      );

      await expectLater(
        service
            .sendMessageStream(
              mode: ChatMode.discuss,
              history: const [],
              userMessage: 'Hello',
            )
            .toList(),
        throwsException,
      );
      expect(fake.calledModels, ['gemini-3.8-flash']);
    });
  });

  group('ProxyCompanionAiBackend & SSE parser', () {
    test('extractTextFromGeminiSseJson skips thought parts and keeps text', () {
      const payload = '''
{"candidates":[{"content":{"role":"model","parts":[{"thought":true,"text":"internal reasoning"},{"text":"Halo "},{"text":"kamu!"}]}}]}
''';
      expect(extractTextFromGeminiSseJson(payload), 'Halo kamu!');
    });

    test('streams SSE chunks via HTTPS proxy with Firebase Bearer token',
        () async {
      Uri? capturedUri;
      String? capturedAuth;
      Map<String, dynamic>? capturedBody;

      final mockClient = MockClient.streaming((request, bodyStream) async {
        capturedUri = request.url;
        capturedAuth = request.headers['Authorization'];
        final bodyStr = await bodyStream.bytesToString();
        capturedBody = jsonDecode(bodyStr) as Map<String, dynamic>;
        const sse =
            'data: {"candidates":[{"content":{"parts":[{"thought":true,"text":"thinking..."}]}}]}\n\n'
            'data: {"candidates":[{"content":{"parts":[{"text":"Hai, "}]}}]}\n\n'
            'data: {"candidates":[{"content":{"parts":[{"text":"aku di sini."}]}}]}\n\n';
        return http.StreamedResponse(
          Stream.value(utf8.encode(sse)),
          200,
          headers: {'content-type': 'text/event-stream'},
        );
      });

      final backend = ProxyCompanionAiBackend(
        proxyBaseUrl: 'https://lunera-chat-proxy.example.workers.dev/',
        httpClient: mockClient,
        idTokenProvider: () async => 'fake-firebase-id-token',
      );

      final out = await backend
          .streamReply(
            modelName: 'gemini-3.8-flash',
            systemInstruction: 'Be kind.',
            history: const [],
            userMessage: 'Halo',
            temperature: 0.75,
          )
          .toList();

      expect(
        capturedUri.toString(),
        'https://lunera-chat-proxy.example.workers.dev/v1/chat/stream',
      );
      expect(capturedAuth, 'Bearer fake-firebase-id-token');
      expect(capturedBody?['model'], 'gemini-3.8-flash');
      expect(out.join(), 'Hai, aku di sini.');
    });

    test('rejects insecure HTTP proxy URLs', () async {
      final backend = ProxyCompanionAiBackend(
        proxyBaseUrl: 'http://insecure.example.com',
        idTokenProvider: () async => 'token',
      );
      await expectLater(
        backend
            .streamReply(
              modelName: 'gemini-3.5-flash-lite',
              systemInstruction: 'Be kind.',
              history: const [],
              userMessage: 'Hi',
              temperature: 0.75,
            )
            .toList(),
        throwsStateError,
      );
    });
  });

  group('Repo.validate companionChats compatibility', () {
    test('accepts valid companionChats and rejects corrupted rows', () {
      final repo = Repo('test_uid');
      final validBackup = {
        'metadata': {'app': 'lunera', 'version': 1},
        'data': {
          'companionChats': [
            {
              'id': 'chat_1',
              'title': 'Capek hari ini',
              'mode': 'listen',
              'createdAt': '2026-12-04T07:00:00.000Z',
              'updatedAt': '2026-12-04T07:05:00.000Z',
              'messages': [
                {
                  'id': 'u1',
                  'role': 'user',
                  'text': 'Hai',
                  'at': '2026-12-04T07:00:00.000Z',
                },
              ],
            },
          ],
        },
      };
      expect(repo.validate(validBackup), 1);

      final badBackup = {
        'metadata': {'app': 'lunera', 'version': 1},
        'data': {
          'companionChats': [
            {
              'id': 'chat_bad',
              'title': 'Corrupt',
              'updatedAt': '2026-12-04T07:05:00.000Z',
              'messages': [
                {
                  'id': 'u1',
                  'role': 'invalid_role',
                  'text': 'Oops',
                  'at': '2026-12-04T07:00:00.000Z',
                },
              ],
            },
          ],
        },
      };
      expect(() => repo.validate(badBackup), throwsFormatException);
    });
  });

  group('CompanionChatPage widget tests', () {
    testWidgets(
        'renders unified Chatroom, opens Companion Profile sheet, and streams reply',
        (tester) async {
      final fake = _FakeAiBackend(
        chunks: const ['Aku dengerin ', 'pelan-pelan ya.'],
      );
      final service = CompanionChatService(
        backend: fake,
        configLoader: () async => const CompanionModelConfig(
          primaryModel: 'gemini-3.8-flash',
          fallbackModel: 'gemini-3.5-flash-lite',
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: CompanionChatPage(service: service),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Chatroom'), findsOneWidget);
      expect(find.text('Listen & Vent'), findsNothing);
      expect(find.text('Casual Chat'), findsNothing);

      // Open Companion Profile & Personality sheet, choose Playful & Witty, set nickname, and save.
      await tester.tap(find.byIcon(LucideIcons.slidersHorizontal));
      await tester.pumpAndSettle();
      expect(find.text('Companion Profile & Personality'), findsOneWidget);
      expect(find.text('Casual & Friendly'), findsOneWidget);
      expect(find.text('Playful & Witty'), findsOneWidget);
      expect(find.text('Thoughtful & Deep'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Playful & Witty'),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Playful & Witty'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.widgetWithText(TextField, 'Nickname (optional)'),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Nickname (optional)'),
        'Naurah',
      );
      await tester.scrollUntilVisible(
        find.text('Save profile'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Save profile'));
      await tester.pumpAndSettle();
      expect(
        find.text('Hi Naurah, I am here whenever you want to talk'),
        findsOneWidget,
      );

      // Send a message via Send button (Enter-to-send defaults to OFF) and verify streamed response persists locally.
      await tester.enterText(find.byType(TextField), 'Pengen ngobrol santai');
      await tester.tap(find.byIcon(LucideIcons.sendHorizontal));
      await tester.pumpAndSettle();

      expect(find.text('Pengen ngobrol santai'), findsOneWidget);
      expect(find.text('Aku dengerin pelan-pelan ya.'), findsOneWidget);

      final saved = await CompanionChatStore.loadSessions();
      expect(saved.length, 1);
      expect(saved.first.messages.length, 2);
      final savedProfile = await CompanionProfileStore.loadProfile();
      expect(savedProfile.nickname, 'Naurah');
      expect(savedProfile.tone, CompanionTone.playful);
      expect(fake.receivedTemperatures.single, 1.0);
    });
  });

  group('CompanionProfile, Bond Closeness & Memory Suggestions', () {
    test('companionChatBondInfo maps pats to grounded v3.0 tiers cleanly', () {
      expect(companionChatBondInfo(0).level, 1);
      expect(companionChatBondInfo(0).titleKey, 'New Companion');
      expect(companionChatBondInfo(10).level, 2);
      expect(companionChatBondInfo(30).level, 3);
      expect(companionChatBondInfo(60).level, 4);
      expect(companionChatBondInfo(120).level, 5);
      expect(companionChatBondInfo(120).titleKey, 'Deeply Attuned');
    });

    test('systemPromptFor merges bond level, nickname, tone, note, memories & bilingual fallback',
        () {
      expect(const CompanionProfile().tone, CompanionTone.casual);
      expect(CompanionProfile.maxCustomNoteChars, 600);
      expect(CompanionToneMeta.fromKey('warm'), CompanionTone.warm);
      expect(CompanionToneMeta.fromKey('playful'), CompanionTone.playful);
      expect(CompanionToneMeta.fromKey('thoughtful'), CompanionTone.thoughtful);
      expect(CompanionToneMeta.fromKey('unknown'), CompanionTone.casual);

      final profile = CompanionProfile(
        nickname: 'Naurah',
        tone: CompanionTone.thoughtful,
        customNote: 'Pakai aku-kamu santai',
        memories: [
          CompanionMemoryItem(
            id: 'm1',
            text: 'Suka desain UI minimalis',
            createdAt: DateTime.utc(2026, 12, 4),
          ),
        ],
      );
      final prompt = CompanionChatService.systemPromptFor(
        ChatMode.listen,
        profile,
        3,
        'id',
      );
      expect(prompt, contains('Adaptive Presence'));
      expect(prompt, contains('Level 3'));
      expect(prompt, contains('Naurah'));
      expect(prompt, contains('Thoughtful & Deep'));
      expect(prompt, contains('Pakai aku-kamu santai'));
      expect(prompt, contains('Suka desain UI minimalis'));
      expect(prompt, contains('natural everyday Indonesian'));

      final lv1Prompt = CompanionChatService.systemPromptFor(
        ChatMode.listen,
        null,
        1,
        'en',
      );
      expect(lv1Prompt, contains('Casual & Friendly'));
      expect(lv1Prompt, isNot(contains('without being overly familiar')));
      expect(lv1Prompt, contains('natural conversational English'));
    });

    testWidgets(
        'Scan & save immediately persists extracted memories with New badge and one-tap delete',
        (tester) async {
      final now = DateTime.utc(2026, 12, 7, 5, 0);
      await CompanionChatStore.upsertSession(
        ChatSessionRecord(
          id: 'chat_mem_scan',
          title: 'Evening chat',
          mode: ChatMode.listen,
          createdAt: now,
          updatedAt: now,
          messages: [
            ChatMessage(
              id: 'u1',
              role: 'user',
              text: 'Aku suka banget minum kopi susu dingin sambil kerja desain.',
              at: now,
            ),
          ],
        ),
      );

      final fake = _FakeAiBackend(
        chunks: const [
          '- Suka minum kopi susu dingin\n- Suka kerja desain\n',
        ],
      );
      final service = CompanionChatService(
        backend: fake,
        configLoader: () async => const CompanionModelConfig(
          primaryModel: 'gemini-3.8-flash',
          fallbackModel: 'gemini-3.5-flash-lite',
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: CompanionChatPage(
            service: service,
            initialSessionId: 'chat_mem_scan',
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(LucideIcons.slidersHorizontal));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Scan & save'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Scan & save'));
      await tester.pumpAndSettle();

      // Saved immediately without a second approval button.
      expect(find.text('Suka minum kopi susu dingin'), findsOneWidget);
      expect(find.text('Suka kerja desain'), findsOneWidget);
      expect(find.text('New'), findsNWidgets(2));

      final stored = await CompanionProfileStore.loadProfile();
      expect(stored.memories.map((m) => m.text).toList(), [
        'Suka minum kopi susu dingin',
        'Suka kerja desain',
      ]);

      // One-tap delete removes an unwanted memory immediately.
      await tester.scrollUntilVisible(
        find.text('Suka minum kopi susu dingin'),
        100,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.byTooltip('Delete').first);
      await tester.pumpAndSettle();

      final afterDelete = await CompanionProfileStore.loadProfile();
      expect(afterDelete.memories.map((m) => m.text).toList(), [
        'Suka kerja desain',
      ]);
    });

    test('parseMemorySuggestions cleans bullets, skips NONE and deduplicates',
        () {
      const raw = '''
- Suka musik lo-fi pas malam
* Sedang belajar desain UI tenang
- Suka musik lo-fi pas malam
- Sudah ada sebelumnya
''';
      final parsed = parseMemorySuggestions(
        raw,
        existing: const ['sudah ada sebelumnya'],
      );
      expect(parsed, [
        'Suka musik lo-fi pas malam',
        'Sedang belajar desain UI tenang',
      ]);
      expect(parseMemorySuggestions('NONE'), isEmpty);
    });

    test('thinkingConfigJsonForModel selects level for Gemini 3+, budget for 2.5, null otherwise',
        () {
      expect(
        thinkingConfigJsonForModel('gemini-3.8-flash'),
        {'thinkingLevel': 'LOW'},
      );
      expect(
        thinkingConfigJsonForModel('gemini-4-hydrogen'),
        {'thinkingLevel': 'LOW'},
      );
      expect(
        thinkingConfigJsonForModel('gemini-2.5-flash'),
        {'thinkingBudget': kCompanionGemini25ThinkingBudget},
      );
      expect(thinkingConfigJsonForModel('gemini-2.0-flash'), isNull);
    });

    test('Repo.validate accepts valid companionProfile and rejects bad rows',
        () {
      final repo = Repo('u_profile_test');
      final valid = {
        'metadata': {'app': 'lunera', 'version': 1},
        'data': {
          'companionProfile': [
            {
              'id': 'main',
              'nickname': 'Naurah',
              'tone': 'warm',
              'customNote': 'Short replies',
              'memories': [
                {
                  'id': 'm1',
                  'text': 'Likes minimalist UI',
                  'createdAt': '2026-12-04T10:00:00.000Z',
                },
              ],
              'updatedAt': '2026-12-04T10:00:00.000Z',
            },
          ],
        },
      };
      expect(repo.validate(valid), 1);

      final bad = {
        'metadata': {'app': 'lunera', 'version': 1},
        'data': {
          'companionProfile': [
            {
              'id': 'main',
              'nickname': 12345,
            },
          ],
        },
      };
      expect(() => repo.validate(bad), throwsFormatException);
    });
  });

  group('Photo chat compression, cross-device media store & multimodal proxy',
      () {
    test('compressCompanionPhoto produces compact JPEG and strips EXIF',
        () async {
      final png = _createSamplePngBytes(width: 96, height: 64);
      final compressed = await compressCompanionPhoto(png, fileName: 'me.png');
      expect(compressed, isNotNull);
      expect(compressed!.mimeType, 'image/jpeg');
      expect(compressed.bytes.length, greaterThan(100));
      expect(compressed.base64Data.length,
          lessThanOrEqualTo(kMaxChatPhotoBase64Chars));
      // JPEG SOI magic bytes (0xFF, 0xD8)
      expect(compressed.bytes[0], 0xFF);
      expect(compressed.bytes[1], 0xD8);
    });

    test('CompanionChatMediaStore caches locally, loads remotely, and cleans up',
        () async {
      final jpg = (await compressCompanionPhoto(_createSamplePngBytes()))!;
      const imgId = 'img_test_1';

      // Save locally and reload offline
      await CompanionChatMediaStore.saveLocal(imgId, jpg.base64Data,
          uid: 'u1');
      CompanionChatMediaStore.clearMemoryCache();
      final localLoaded =
          await CompanionChatMediaStore.loadBytes(imgId, uid: 'u1');
      expect(localLoaded, isNotNull);
      expect(localLoaded!.length, jpg.bytes.length);

      // Remote fallback when opening on another device
      const remoteId = 'img_remote_2';
      var remoteCalls = 0;
      final remoteLoaded = await CompanionChatMediaStore.loadBytes(
        remoteId,
        uid: 'u1',
        remoteLoader: (id) async {
          remoteCalls++;
          return jpg.base64Data;
        },
      );
      expect(remoteLoaded, isNotNull);
      expect(remoteCalls, 1);

      // Subsequent read hits memory/local without remote fetch
      final cachedAgain = await CompanionChatMediaStore.loadBytes(
        remoteId,
        uid: 'u1',
        remoteLoader: (_) async {
          remoteCalls++;
          return jpg.base64Data;
        },
      );
      expect(cachedAgain, isNotNull);
      expect(remoteCalls, 1);

      // Delete removes from memory & SharedPreferences
      await CompanionChatMediaStore.deleteLocal([imgId, remoteId], uid: 'u1');
      expect(
        await CompanionChatMediaStore.loadBytes(imgId, uid: 'u1'),
        isNull,
      );
    });

    test('ProxyCompanionAiBackend includes inlineData for photo messages',
        () async {
      Map<String, dynamic>? capturedBody;
      final mockClient = MockClient.streaming((request, bodyStream) async {
        final bodyStr = await bodyStream.bytesToString();
        capturedBody = jsonDecode(bodyStr) as Map<String, dynamic>;
        const sse =
            'data: {"candidates":[{"content":{"parts":[{"text":"Wah hangat banget suasananya!"}]}}]}\n\n';
        return http.StreamedResponse(
          Stream.value(utf8.encode(sse)),
          200,
          headers: {'content-type': 'text/event-stream'},
        );
      });

      final backend = ProxyCompanionAiBackend(
        proxyBaseUrl: 'https://lunera-chat-proxy.example.workers.dev',
        httpClient: mockClient,
        idTokenProvider: () async => 'fake-token',
      );
      final photo = (await compressCompanionPhoto(_createSamplePngBytes()))!;

      final out = await backend
          .streamReply(
            modelName: 'gemini-3.8-flash',
            systemInstruction: CompanionChatService.systemPromptFor(
                ChatMode.listen),
            history: const [],
            userMessage: '',
            temperature: 0.75,
            image: photo,
          )
          .toList();

      expect(out.join(), 'Wah hangat banget suasananya!');
      final genCfg = capturedBody?['generationConfig'] as Map;
      expect(genCfg['maxOutputTokens'], kCompanionMaxOutputTokens);
      expect(genCfg['thinkingConfig'], {'thinkingLevel': 'LOW'});
      final contents = capturedBody?['contents'] as List;
      final parts = (contents.last as Map)['parts'] as List;
      expect(parts.length, 2);
      expect(parts.first['inlineData']['mimeType'], 'image/jpeg');
      expect(parts.first['inlineData']['data'], photo.base64Data);
      expect((parts.last['text'] as String).isNotEmpty, isTrue);
    });

    test('ChatMessage imageId round-trips and validates in Repo.validate', () {
      final now = DateTime.utc(2026, 12, 4, 12, 0);
      final msg = ChatMessage(
        id: 'u_photo',
        role: 'user',
        text: '',
        at: now,
        imageId: 'img_123',
      );
      final restored = ChatMessage.fromMap(msg.toMap());
      expect(restored.hasImage, isTrue);
      expect(restored.imageId, 'img_123');
      expect(ChatSessionRecord.deriveTitleFromMessages([restored]),
          'Shared photo');

      final repo = Repo('test_uid');
      final backupWithPhoto = {
        'metadata': {'app': 'lunera', 'version': 1},
        'data': {
          'companionChats': [
            {
              'id': 'chat_photo',
              'title': 'Shared photo',
              'mode': 'listen',
              'createdAt': now.toIso8601String(),
              'updatedAt': now.toIso8601String(),
              'messages': [restored.toMap()],
            },
          ],
        },
      };
      expect(repo.validate(backupWithPhoto), 1);

      final badImageIdBackup = {
        'metadata': {'app': 'lunera', 'version': 1},
        'data': {
          'companionChats': [
            {
              'id': 'chat_bad_img',
              'title': 'Bad',
              'updatedAt': now.toIso8601String(),
              'messages': [
                {
                  'id': 'u1',
                  'role': 'user',
                  'text': 'Hi',
                  'at': now.toIso8601String(),
                  'imageId': 12345,
                },
              ],
            },
          ],
        },
      };
      expect(() => repo.validate(badImageIdBackup), throwsFormatException);
    });
  });

  group('CompanionChatController away-notification lifecycle', () {
    test('does not notify when user stays inside visible chat in foreground',
        () async {
      final notified = <String>[];
      final ctrl = CompanionChatController(
        observeLifecycle: false,
        notifyReply: ({required String sessionId, required Prefs prefs}) async {
          notified.add(sessionId);
        },
      );
      ctrl.attachChatPage();
      ctrl.setAppInForegroundForTest(true);

      final service = CompanionChatService(
        backend: _FakeAiBackend(chunks: const ['Aku dengar.']),
        configLoader: () async => const CompanionModelConfig(
          primaryModel: 'gemini-3.8-flash',
          fallbackModel: 'gemini-3.5-flash-lite',
        ),
      );
      final now = DateTime.now();
      final session = ChatSessionRecord(
        id: 'chat_visible',
        title: '',
        mode: ChatMode.listen,
        createdAt: now,
        updatedAt: now,
        messages: const [],
      );

      final done = await ctrl.sendMessage(
        service: service,
        session: session,
        text: 'Halo',
      );
      expect(done, isNotNull);
      expect(notified, isEmpty);
      expect(ctrl.unreadReplyNotice, isNull);
    });

    test('notifies & emits in-app notice when user leaves chat mid-stream',
        () async {
      final notified = <String>[];
      final gate = Completer<void>();
      final ctrl = CompanionChatController(
        observeLifecycle: false,
        notifyReply: ({required String sessionId, required Prefs prefs}) async {
          notified.add(sessionId);
        },
      );
      ctrl.attachChatPage();
      ctrl.setAppInForegroundForTest(true);

      final service = CompanionChatService(
        backend: _FakeAiBackend(chunks: const ['Selesai membalas!'], gate: gate),
        configLoader: () async => const CompanionModelConfig(
          primaryModel: 'gemini-3.8-flash',
          fallbackModel: 'gemini-3.5-flash-lite',
        ),
      );
      final now = DateTime.now();
      final session = ChatSessionRecord(
        id: 'chat_left',
        title: '',
        mode: ChatMode.listen,
        createdAt: now,
        updatedAt: now,
        messages: const [],
      );

      final future = ctrl.sendMessage(
        service: service,
        session: session,
        text: 'Curhat dulu',
      );
      // User leaves Ruang Obrolan before AI finishes
      ctrl.detachChatPage();
      gate.complete();

      final completed = await future;
      expect(completed?.messages.last.text, 'Selesai membalas!');
      expect(notified, ['chat_left']);
      expect(ctrl.unreadReplyNotice?.sessionId, 'chat_left');
    });

    test('notifies without in-app snackbar when app is minimized in background',
        () async {
      final notified = <String>[];
      final gate = Completer<void>();
      final ctrl = CompanionChatController(
        observeLifecycle: false,
        notifyReply: ({required String sessionId, required Prefs prefs}) async {
          notified.add(sessionId);
        },
      );
      ctrl.attachChatPage();
      ctrl.setAppInForegroundForTest(true);

      final service = CompanionChatService(
        backend: _FakeAiBackend(chunks: const ['Balasan background!'], gate: gate),
        configLoader: () async => const CompanionModelConfig(
          primaryModel: 'gemini-3.8-flash',
          fallbackModel: 'gemini-3.5-flash-lite',
        ),
      );
      final now = DateTime.now();
      final session = ChatSessionRecord(
        id: 'chat_bg',
        title: '',
        mode: ChatMode.discuss,
        createdAt: now,
        updatedAt: now,
        messages: const [],
      );

      final future = ctrl.sendMessage(
        service: service,
        session: session,
        text: 'Tunggu ya',
      );
      // User minimizes app while still on chat page
      ctrl.setAppInForegroundForTest(false);
      gate.complete();

      final completed = await future;
      expect(completed?.messages.last.text, 'Balasan background!');
      expect(notified, ['chat_bg']);
      expect(ctrl.unreadReplyNotice, isNull);
    });
  });

  group('Loader widgets & Photo chat UI smoke tests', () {
    testWidgets('renders AI Shimmer, Skeleton, Progress Bar, Ring, Shape Morph',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: const Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  AiShimmerIndicator(label: 'Listening...'),
                  SizedBox(height: 8),
                  LuneraSkeletonBox(width: 120, height: 20),
                  SizedBox(height: 8),
                  LuneraProgressBar(value: 0.65, label: 'Uploading'),
                  SizedBox(height: 8),
                  LuneraProgressRing(value: 0.72, size: 48, showPercent: true),
                  SizedBox(height: 8),
                  LuneraShapeMorph(label: 'Preparing your space...'),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Listening...'), findsOneWidget);
      expect(find.text('Uploading'), findsOneWidget);
      expect(find.text('65%'), findsOneWidget);
      expect(find.text('72%'), findsOneWidget);
      expect(find.text('Preparing your space...'), findsOneWidget);
    });

    testWidgets('attaches and sends a photo inside CompanionChatPage',
        (tester) async {
      final png = _createSamplePngBytes(width: 48, height: 48);
      final fake = _FakeAiBackend(
        chunks: const ['Kelihatannya hangat dan nyaman banget!'],
      );
      final service = CompanionChatService(
        backend: fake,
        configLoader: () async => const CompanionModelConfig(
          primaryModel: 'gemini-3.8-flash',
          fallbackModel: 'gemini-3.5-flash-lite',
        ),
      );
      final ctrl = CompanionChatController(observeLifecycle: false);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: CompanionChatPage(
            service: service,
            controller: ctrl,
            photoPicker: (_) async => png,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open unified Attach (+) sheet, expand Photos, pick from gallery, attach Mood context, and send.
      await tester.tap(find.byIcon(LucideIcons.plus));
      await tester.pumpAndSettle();
      expect(find.text('Attach to this message'), findsOneWidget);
      expect(find.text('Photos'), findsOneWidget);
      expect(find.textContaining('AI'), findsNothing);
      expect(find.textContaining('Gemini'), findsNothing);

      // Expand Photos row and pick 2 photos (testing multi-photo up to 4).
      await tester.tap(find.text('Photos'));
      await tester.pumpAndSettle();
      expect(find.text('Take a photo'), findsOneWidget);
      expect(find.text('Choose from gallery'), findsOneWidget);

      await tester.runAsync(() async {
        await tester.tap(find.text('Choose from gallery'));
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 250));
      });
      await tester.pumpAndSettle();

      await tester.runAsync(() async {
        await tester.tap(find.text('Choose from gallery'));
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 250));
      });
      await tester.pumpAndSettle();

      expect(find.text('2 of 4 photos selected'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Attach (2)'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Attach (2)'));
      await tester.pumpAndSettle();

      // Compact single-line staging pill appears above composer.
      expect(find.text('2 photos'), findsOneWidget);

      // Send photos with caption via Send button.
      await tester.enterText(find.byType(TextField), 'Selfie habis jalan sore');
      await tester.tap(find.byIcon(LucideIcons.sendHorizontal));
      await tester.pumpAndSettle();

      expect(fake.receivedImages.length, 1);
      expect(fake.receivedImageLists.single.length, 2);
      expect(find.text('Selfie habis jalan sore'), findsOneWidget);
      expect(
          find.text('Kelihatannya hangat dan nyaman banget!'), findsOneWidget);
      expect(find.byType(Image), findsWidgets);
    });

    testWidgets(
        'attaches on-device Lunera context for one turn only and keeps next turn private',
        (tester) async {
      final now = DateTime(2026, 12, 7, 13, 0);
      final fake = _FakeAiBackend(
        chunks: const ['Paham banget, istirahat dulu ya malam ini.'],
      );
      final service = CompanionChatService(
        backend: fake,
        configLoader: () async => const CompanionModelConfig(
          primaryModel: 'gemini-3.8-flash',
          fallbackModel: 'gemini-3.5-flash-lite',
        ),
      );
      final ctrl = CompanionChatController(observeLifecycle: false);
      final snapshot = LuneraContextSnapshot(
        now: now,
        journal: [
          JournalEntry(
            id: 'j1',
            at: now.subtract(const Duration(days: 2)),
            mood: 'low',
            symptoms: const ['fatigue'],
            text: 'SECRET PRIVATE DIARY TEXT NEVER SHARE',
          ),
          JournalEntry(
            id: 'j2',
            at: now.subtract(const Duration(hours: 3)),
            mood: 'calm',
            text: 'ANOTHER SECRET ENTRY',
          ),
        ],
        therapies: [
          Therapy(
            id: 't1',
            hormoneId: 'e2',
            name: 'SECRET ESTRADIOL VALERATE 40MG',
            dose: 4,
            doseUnit: 'mg',
            everyDays: 1,
            start: now.subtract(const Duration(days: 30)),
            route: 'oral',
            times: const ['08:00', '20:00'],
          ),
        ],
        logs: [
          DoseLog(
            id: 'l1',
            therapyId: 't1',
            at: DateTime(now.year, now.month, now.day, 8, 5),
            slot: '${now.year}-12-07 08:00',
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: CompanionChatPage(
            service: service,
            controller: ctrl,
            contextSnapshotLoader: () async => snapshot,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open Attach sheet, pick Mood & Routine, inspect verbatim preview, and attach.
      await tester.tap(find.byIcon(LucideIcons.plus));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mood & Check-in'));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Today's Routine"));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Preview shared summary (2)'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Preview shared summary (2)'));
      await tester.pumpAndSettle();
      expect(find.textContaining('low → calm'), findsWidgets);
      expect(find.textContaining('SECRET PRIVATE DIARY'), findsNothing);
      expect(find.textContaining('SECRET ESTRADIOL'), findsNothing);

      await tester.scrollUntilVisible(
        find.text('Attach (2)'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Attach (2)'));
      await tester.pumpAndSettle();

      // Turn 1: sends with attached summary.
      await tester.enterText(find.byType(TextField), 'Hari ini agak capek');
      await tester.tap(find.byIcon(LucideIcons.sendHorizontal));
      await tester.pumpAndSettle();

      expect(fake.receivedUserMessages.length, 1);
      expect(fake.receivedUserMessages.first, contains('[Shared Lunera Context'));
      expect(fake.receivedUserMessages.first, contains('low → calm'));
      expect(fake.receivedUserMessages.first, isNot(contains('SECRET PRIVATE DIARY')));
      expect(fake.receivedUserMessages.first, isNot(contains('SECRET ESTRADIOL')));

      // Saved chat message stores clean text + contextTags only (not raw summary block).
      final sessions = await CompanionChatStore.loadSessions();
      final userMsg = sessions.first.messages.first;
      expect(userMsg.text, 'Hari ini agak capek');
      expect(userMsg.contextTags, ['mood', 'routine']);

      // Turn 2: normal message sends ZERO Lunera context.
      await tester.enterText(find.byType(TextField), 'Makasih ya');
      await tester.tap(find.byIcon(LucideIcons.sendHorizontal));
      await tester.pumpAndSettle();

      expect(fake.receivedUserMessages.length, 2);
      expect(fake.receivedUserMessages.last, 'Makasih ya');
      expect(fake.receivedUserMessages.last, isNot(contains('[Shared Lunera Context')));
    });

    test(
        'LuneraContextSnapshot builds all 8 categories cleanly in ID/EN without leaking raw secrets',
        () {
      final now = DateTime(2026, 12, 7, 13, 0);
      final snap = LuneraContextSnapshot(
        now: now,
        journal: [
          JournalEntry(
            id: 'j1',
            at: now.subtract(const Duration(days: 1)),
            mood: 'low',
            symptoms: const ['headache'],
            text: 'PRIVATE_DIARY_MUST_NOT_APPEAR',
          ),
          JournalEntry(
            id: 'j2',
            at: now,
            mood: 'calm',
            text: 'SECOND_PRIVATE_NOTE',
          ),
        ],
        therapies: [
          Therapy(
            id: 't1',
            hormoneId: 'e2',
            name: 'PRIVATE_MED_NAME',
            dose: 5,
            doseUnit: 'mg',
            everyDays: 7,
            start: now.subtract(const Duration(days: 180)),
            route: 'inj',
            times: const ['09:00'],
          ),
        ],
        logs: [
          DoseLog(
            id: 'l1',
            therapyId: 't1',
            at: now.subtract(const Duration(days: 5)),
          ),
        ],
        workoutLogs: [
          WorkoutSessionLog(
            id: 'w1',
            at: now.subtract(const Duration(days: 1)),
            routineId: 'r1',
            routineTitle: 'Gentle Lower Body',
            durationSec: 1320,
            note: 'PRIVATE_WORKOUT_NOTE',
          ),
        ],
        voiceResults: [
          VoiceTestResult(
            id: 'v1',
            at: now.subtract(const Duration(days: 2)),
            avgHz: 182,
            minHz: 165,
            maxHz: 205,
            category: VoicePitchCategory.softHigh,
          ),
          VoiceTestResult(
            id: 'v2',
            at: now.subtract(const Duration(days: 1)),
            avgHz: 190,
            minHz: 170,
            maxHz: 215,
            category: VoicePitchCategory.softHigh,
          ),
          VoiceTestResult(
            id: 'v3',
            at: now,
            avgHz: 195,
            minHz: 175,
            maxHz: 220,
            category: VoicePitchCategory.softHigh,
          ),
        ],
        milestones: [
          TransitionMilestone(
            id: 'ms1',
            at: now.subtract(const Duration(days: 180)),
            title: 'Started journey',
            note: 'PRIVATE_MILESTONE_NOTE',
          ),
        ],
        moments: [
          Moment(
            id: 'mo1',
            at: now.subtract(const Duration(days: 3)),
            category: 'milestone',
            title: 'Evening walk',
          ),
        ],
        supplies: const [
          Supply(
            id: 's1',
            name: 'PRIVATE_SUPPLY_BRAND',
            qty: 0.2,
            initial: 5.0,
            perDose: 0.125,
            unitLabel: 'mL',
            kind: 'med',
          ),
        ],
        measurements: [
          BodyMeasurement(
            id: 'b1',
            at: now.subtract(const Duration(days: 60)),
            waist: 76.0,
            hips: 95.0,
            note: 'PRIVATE_BODY_NOTE',
          ),
          BodyMeasurement(
            id: 'b2',
            at: now.subtract(const Duration(days: 2)),
            waist: 74.5,
            hips: 96.0,
            note: 'PRIVATE_BODY_NOTE_2',
          ),
        ],
        labs: [
          Lab(
            id: 'lab1',
            hormoneId: 'e2',
            at: now.subtract(const Duration(days: 21)),
            value: 165,
            unit: 'pg/mL',
            note: 'PRIVATE_LAB_NOTE',
          ),
        ],
      );

      final enItems = snap.buildItems(lang: 'en');
      final idItems = snap.buildItems(lang: 'id');
      expect(enItems.length, 9);
      expect(idItems.length, 9);
      expect(enItems.every((i) => i.hasData), isTrue);
      expect(idItems.every((i) => i.hasData), isTrue);

      // Everyday categories strictly exclude medication & supply names.
      final everydayKinds = {
        for (final k in CompanionContextKind.values)
          if (!k.isCareDetail) k,
      };
      final everydayEn = snap.buildAttachedBlock(everydayKinds, lang: 'en');
      final everydayId = snap.buildAttachedBlock(everydayKinds, lang: 'id');
      for (final block in [everydayEn, everydayId]) {
        expect(block, isNot(contains('PRIVATE_MED_NAME')));
        expect(block, isNot(contains('PRIVATE_SUPPLY_BRAND')));
        expect(block, isNot(contains('PRIVATE_DIARY_MUST_NOT_APPEAR')));
      }

      final fullEn = snap.buildAttachedBlock(
        CompanionContextKind.values.toSet(),
        lang: 'en',
      );
      final fullId = snap.buildAttachedBlock(
        CompanionContextKind.values.toSet(),
        lang: 'id',
      );

      // Private free-text diary & notes NEVER leak even when all 9 categories are selected.
      for (final block in [fullEn, fullId]) {
        expect(block, isNot(contains('PRIVATE_DIARY_MUST_NOT_APPEAR')));
        expect(block, isNot(contains('PRIVATE_WORKOUT_NOTE')));
        expect(block, isNot(contains('PRIVATE_MILESTONE_NOTE')));
        expect(block, isNot(contains('PRIVATE_BODY_NOTE')));
        expect(block, isNot(contains('PRIVATE_LAB_NOTE')));
      }
      // Opt-in Active Regimen & Supplies include actionable names only when explicitly chosen.
      expect(fullEn, contains('Active regimen:'));
      expect(fullEn, contains('PRIVATE_MED_NAME'));
      expect(fullEn, contains('PRIVATE_SUPPLY_BRAND'));
      expect(fullEn, contains('Gentle Lower Body'));
      expect(fullEn, contains('189 Hz'));
      expect(fullEn, contains('soft high'));
      expect(fullEn, contains('165 pg/mL'));
      expect(fullId, contains('Terapi aktif:'));
      expect(fullId, contains('Latihan Suara'));
      expect(fullId, contains('Ritme & Lab'));
    });

    test(
        'systemPromptFor supports non-judgmental DIY HRT harm-reduction and active attachment use',
        () {
      final prompt = CompanionChatService.systemPromptFor(
        ChatMode.listen,
        const CompanionProfile(),
        2,
        'id',
      );
      expect(prompt, contains('DIY HRT'));
      expect(prompt, contains('Harm-Reduction'));
      expect(prompt, contains('Never scold'));
      expect(prompt, contains('[Shared Lunera Context]'));
      // Core crisis & non-judgmental photo boundaries remain intact.
      expect(prompt, contains('119 ext 8'));
      expect(prompt, contains('never judge or rank physical appearance'));
    });

    test(
        'LuneraContextSnapshot enriches multi-hormone labs (nmol/L + targets), combination regimen, mood body tags & body WHR while stripping notes',
        () {
      final now = DateTime(2026, 12, 14, 18, 0);
      final snap = LuneraContextSnapshot(
        now: now,
        prefs: const Prefs(units: {'estradiol': 'nmol/L'}),
        therapies: [
          Therapy(
            id: 't_combo',
            hormoneId: 'estradiol',
            name: 'Cyclofem',
            compound: 'ec_inj',
            dose: 5,
            doseUnit: 'mg',
            start: now.subtract(const Duration(days: 60)),
            everyDays: 28,
            route: 'inj',
            injType: 'im',
            pk: 'e2_cypionate',
            secondaryHormoneId: 'progesterone',
            secondaryCompound: 'mpa_comp',
            secondaryDose: 25,
            secondaryDoseUnit: 'mg',
            secondaryPk: 'mpa_susp',
          ),
        ],
        logs: [
          DoseLog(
            id: 'l_combo',
            therapyId: 't_combo',
            at: now.subtract(const Duration(days: 5)),
            dose: 5,
            secondaryDose: 25,
            note: 'PRIVATE_DOSE_NOTE',
          ),
        ],
        journal: [
          JournalEntry(
            id: 'j_body',
            at: now.subtract(const Duration(days: 1)),
            mood: 'calm',
            symptoms: const ['fatigue'],
            body: const {'Skin': 'Smoother', 'Breasts': 'Tender'},
            text: 'SECRET_DIARY_LINE',
          ),
        ],
        labs: [
          Lab(
            id: 'lab_e2',
            hormoneId: 'estradiol',
            at: now.subtract(const Duration(days: 10)),
            value: 0.73,
            unit: 'nmol/L',
            note: 'SECRET_E2_NOTE',
          ),
          Lab(
            id: 'lab_t',
            hormoneId: 'testosterone',
            at: now.subtract(const Duration(days: 10)),
            value: 32,
            unit: 'ng/dL',
            note: 'SECRET_T_NOTE',
          ),
        ],
        targets: const {
          'estradiol': [100.0, 250.0],
          'testosterone': [0.0, 50.0],
        },
        measurements: [
          BodyMeasurement(
            id: 'bm1',
            at: now.subtract(const Duration(days: 2)),
            bust: 88,
            waist: 70,
            hips: 94,
            shoulder: 40,
            weight: 60,
            note: 'SECRET_MEASURE_NOTE',
          ),
        ],
      );

      final blockId = snap.buildAttachedBlock(
        {
          CompanionContextKind.regimen,
          CompanionContextKind.labs,
          CompanionContextKind.mood,
          CompanionContextKind.body,
        },
        lang: 'id',
      );
      expect(blockId, contains('Cyclofem'));
      expect(blockId, contains('Medroxyprogesterone acetate (MPA) 25 mg'));
      expect(blockId, contains('injeksi IM'));
      expect(blockId, contains('Estradiol 0.73 nmol/L'));
      expect(blockId, contains('Testosterone 32 ng/dL'));
      expect(blockId, contains('[dalam target]'));
      expect(blockId, contains('est. Estradiol'));
      expect(blockId, contains('Skin: Smoother'));
      expect(blockId, contains('WHR 0.74'));
      expect(blockId, isNot(contains('PRIVATE_DOSE_NOTE')));
      expect(blockId, isNot(contains('SECRET_DIARY_LINE')));
      expect(blockId, isNot(contains('SECRET_E2_NOTE')));
      expect(blockId, isNot(contains('SECRET_T_NOTE')));
      expect(blockId, isNot(contains('SECRET_MEASURE_NOTE')));
    });

    test(
        'ChatMessage multi-photo imageIds & contextTags stay backward compatible with Repo.validate',
        () {
      final now = DateTime.utc(2026, 12, 7, 13, 0);
      final multi = ChatMessage(
        id: 'u_multi',
        role: 'user',
        text: 'Check these out',
        at: now,
        imageIds: const ['img_1', 'img_2', 'img_3', 'img_4', 'img_5_dropped'],
        contextTags: const ['mood', 'workout'],
      );
      expect(multi.allImageIds, ['img_1', 'img_2', 'img_3', 'img_4']);
      final map = multi.toMap();
      expect(map['imageId'], 'img_1');
      expect(map['imageIds'], ['img_1', 'img_2', 'img_3', 'img_4']);
      expect(map['contextTags'], ['mood', 'workout']);

      final restored = ChatMessage.fromMap(map);
      expect(restored.allImageIds, ['img_1', 'img_2', 'img_3', 'img_4']);
      expect(restored.contextTags, ['mood', 'workout']);

      // Legacy single-image backup format still parses & validates cleanly.
      final legacy = ChatMessage.fromMap({
        'id': 'u_old',
        'role': 'user',
        'text': 'Legacy photo',
        'at': now.toIso8601String(),
        'imageId': 'img_legacy',
      });
      expect(legacy.allImageIds, ['img_legacy']);
      expect(legacy.imageId, 'img_legacy');
      expect(legacy.contextTags, isEmpty);

      final repo = Repo('u_multi_test');
      final validBackup = {
        'metadata': {'app': 'lunera', 'version': 1},
        'data': {
          'companionChats': [
            {
              'id': 'c1',
              'title': 'Multi test',
              'updatedAt': now.toIso8601String(),
              'messages': [map],
            },
          ],
        },
      };
      expect(repo.validate(validBackup), 1);

      // Corrupted imageIds (non-string element) must be rejected.
      final badImageIds = {
        'metadata': {'app': 'lunera', 'version': 1},
        'data': {
          'companionChats': [
            {
              'id': 'c1',
              'title': 'Bad multi',
              'updatedAt': now.toIso8601String(),
              'messages': [
                {
                  'id': 'u1',
                  'role': 'user',
                  'text': 'hi',
                  'at': now.toIso8601String(),
                  'imageIds': [123],
                },
              ],
            },
          ],
        },
      };
      expect(() => repo.validate(badImageIds), throwsFormatException);

      // Corrupted contextTags (non-list) must be rejected.
      final badTags = {
        'metadata': {'app': 'lunera', 'version': 1},
        'data': {
          'companionChats': [
            {
              'id': 'c1',
              'title': 'Bad tags',
              'updatedAt': now.toIso8601String(),
              'messages': [
                {
                  'id': 'u1',
                  'role': 'user',
                  'text': 'hi',
                  'at': now.toIso8601String(),
                  'contextTags': 'mood',
                },
              ],
            },
          ],
        },
      };
      expect(() => repo.validate(badTags), throwsFormatException);
    });

    test('parseJournalSummaryResponse and buildOfflineJournalSummary work cleanly',
        () {
      final parsed = parseJournalSummaryResponse(
        'MOOD: calm\nSUMMARY:\nAku merasa lebih lega setelah cerita hari ini.',
      );
      expect(parsed.mood, 'calm');
      expect(parsed.text, 'Aku merasa lebih lega setelah cerita hari ini.');
      expect(parsed.usedFallback, isFalse);

      final invalidMood = parseJournalSummaryResponse(
        'MOOD: unknown_mood\nSUMMARY:\nJust a quiet reflection.',
      );
      expect(invalidMood.mood, isNull);
      expect(invalidMood.text, 'Just a quiet reflection.');

      final now = DateTime.utc(2026, 12, 4, 21, 0);
      final offline = buildOfflineJournalSummary(
        ChatSessionRecord(
          id: 's1',
          title: 'Capek',
          mode: ChatMode.listen,
          createdAt: now,
          updatedAt: now,
          messages: [
            ChatMessage(id: 'u1', role: 'user', text: 'Hari ini melelahkan', at: now),
            ChatMessage(id: 'm1', role: 'model', text: 'Istirahat ya', at: now),
            ChatMessage(id: 'u2', role: 'user', text: 'Sekarang agak lega', at: now),
          ],
        ),
      );
      expect(offline.usedFallback, isTrue);
      expect(offline.text, contains('Hari ini melelahkan'));
      expect(offline.text, contains('Sekarang agak lega'));
    });

    testWidgets(
        'Enter-to-send defaults OFF, sends on submit when toggled ON, and summarizes chat to Journal before deleting',
        (tester) async {
      final savedJournals = <JournalEntry>[];
      final fake = _FakeAiBackend(
        chunks: const [
          'MOOD: calm\nSUMMARY:\nHari ini aku merasa lebih tenang setelah bercerita.'
        ],
      );
      final service = CompanionChatService(
        backend: fake,
        configLoader: () async => const CompanionModelConfig(
          primaryModel: 'gemini-3.8-flash',
          fallbackModel: 'gemini-3.5-flash-lite',
        ),
      );
      final ctrl = CompanionChatController(observeLifecycle: false);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: CompanionChatPage(
            service: service,
            controller: ctrl,
            onSaveJournal: (e) async => savedJournals.add(e),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Default OFF: receiveAction(send) does not submit.
      await tester.enterText(find.byType(TextField), 'Draft belum selesai');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(fake.calledModels, isEmpty);

      // Open Conversations sheet and toggle "Press Enter to send" ON.
      await tester.tap(find.byIcon(LucideIcons.history));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Press Enter to send'));
      await tester.pumpAndSettle();
      expect(await CompanionChatStore.isEnterToSendEnabled(), isTrue);

      // Close sheet and submit via keyboard action.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Curhat singkat hari ini');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(fake.calledModels.length, 1);

      // Open Conversations sheet, tap delete, choose Summarize to Journal & Delete.
      await tester.tap(find.byIcon(LucideIcons.history));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(LucideIcons.trash2));
      await tester.pumpAndSettle();
      expect(find.text('Summarize to Journal & Delete'), findsOneWidget);

      await tester.tap(find.text('Summarize to Journal & Delete'));
      await tester.pumpAndSettle();

      expect(find.text('Journal Summary Preview'), findsOneWidget);
      expect(
        find.text('Hari ini aku merasa lebih tenang setelah bercerita.'),
        findsOneWidget,
      );

      // Save to Journal & Delete -> journal saved and conversation removed!
      await tester.ensureVisible(find.text('Save to Journal & Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save to Journal & Delete'));
      await tester.pumpAndSettle();

      expect(savedJournals.length, 1);
      expect(savedJournals.single.mood, 'calm');
      expect(
        savedJournals.single.text,
        'Hari ini aku merasa lebih tenang setelah bercerita.',
      );
      expect(await CompanionChatStore.loadSessions(), isEmpty);
    });
  });

  group('Gemini-style chat features (Markdown, Stop, Copy, Regenerate, Edit)',
      () {
    testWidgets(
        'renders Markdown formatting, copies reply, regenerates, and edits & resends last user message',
        (tester) async {
      String? copiedClipboard;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          final args = call.arguments as Map<dynamic, dynamic>;
          copiedClipboard = args['text'] as String?;
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      var callIndex = 0;
      const mdReply = '## Gentle Plan\n'
          'Take **deep breaths** and try *slow exhales* with `4-4-6`.\n'
          '- Dim the lights\n'
          '1. Sip warm water\n'
          '> You are doing fine tonight.\n'
          '```txt\ncalm()\n```';
      final replies = [
        [mdReply],
        ['A **fresh** regenerated answer.'],
        ['Updated response for your edited prompt.'],
      ];
      final receivedInputs = <String>[];
      final backend = _SequenceFakeBackend(
        replies: replies,
        onCall: (input) {
          callIndex++;
          receivedInputs.add(input);
        },
      );
      final service = CompanionChatService(
        backend: backend,
        configLoader: () async => const CompanionModelConfig(
          primaryModel: 'gemini-3.8-flash',
          fallbackModel: 'gemini-3.5-flash-lite',
        ),
      );
      final ctrl = CompanionChatController(observeLifecycle: false);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: CompanionChatPage(service: service, controller: ctrl),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Send initial message and verify Markdown renders without raw markers.
      await tester.enterText(find.byType(TextField), 'Initial prompt');
      await tester.tap(find.byIcon(LucideIcons.sendHorizontal));
      await tester.pumpAndSettle();

      expect(callIndex, 1);
      expect(find.text('Gentle Plan'), findsOneWidget);
      expect(find.text('Dim the lights'), findsOneWidget);
      expect(find.text('Sip warm water'), findsOneWidget);
      expect(find.text('You are doing fine tonight.'), findsOneWidget);
      expect(find.text('calm()'), findsOneWidget);
      expect(find.textContaining('**deep breaths**'), findsNothing);

      // 2. Tap Copy on the AI bubble (last copy button is the bubble copy button; first is code block).
      await tester.tap(find.byIcon(LucideIcons.copy).last);
      await tester.pump();
      expect(copiedClipboard, mdReply);
      expect(find.byIcon(LucideIcons.check), findsOneWidget);

      // 3. Tap Regenerate on the AI bubble -> replaces reply with fresh response.
      await tester.tap(find.byIcon(LucideIcons.rotateCcw));
      await tester.pumpAndSettle();
      expect(callIndex, 2);
      expect(receivedInputs.last, 'Initial prompt');
      expect(find.text('A fresh regenerated answer.'), findsOneWidget);
      expect(find.text('Gentle Plan'), findsNothing);

      // 4. Tap Edit on the last user message -> Save & Resend updates message & reply.
      await tester.tap(find.byIcon(LucideIcons.pencil));
      await tester.pumpAndSettle();
      final editField = find.byKey(const ValueKey('edit_message_field'));
      expect(editField, findsOneWidget);
      await tester.enterText(editField, 'Edited prompt instead');
      await tester.tap(find.text('Save & Resend'));
      await tester.pumpAndSettle();

      expect(callIndex, 3);
      expect(receivedInputs.last, 'Edited prompt instead');
      expect(find.text('Edited prompt instead'), findsOneWidget);
      expect(
        find.text('Updated response for your edited prompt.'),
        findsOneWidget,
      );
      expect(find.text('A fresh regenerated answer.'), findsNothing);

      final saved = await CompanionChatStore.loadSessions();
      expect(saved.single.title, 'Edited prompt instead');
      expect(saved.single.messages.length, 2);
      expect(saved.single.messages.first.text, 'Edited prompt instead');
      expect(
        saved.single.messages.last.text,
        'Updated response for your edited prompt.',
      );
    });

    testWidgets('stops streaming early and keeps partial text without error',
        (tester) async {
      final firstChunkSent = Completer<void>();
      final holdStream = Completer<void>();
      final backend = _GatedStreamFakeBackend(
        streamFactory: () async* {
          yield 'Partial calm reply ';
          if (!firstChunkSent.isCompleted) firstChunkSent.complete();
          await holdStream.future;
          yield 'that should never arrive.';
        },
      );
      final service = CompanionChatService(
        backend: backend,
        configLoader: () async => const CompanionModelConfig(
          primaryModel: 'gemini-3.8-flash',
          fallbackModel: 'gemini-3.5-flash-lite',
        ),
      );
      final ctrl = CompanionChatController(observeLifecycle: false);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: CompanionChatPage(service: service, controller: ctrl),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Tell me a long story');
      await tester.tap(find.byIcon(LucideIcons.sendHorizontal));
      await tester.pump();
      await firstChunkSent.future;
      await tester.pump();

      // Send button has switched to Stop generating button while streaming.
      final stopKey = find.byKey(const ValueKey('send_stop'));
      expect(stopKey, findsOneWidget);

      await tester.tap(stopKey);
      await tester.pumpAndSettle();

      expect(ctrl.isSending, isFalse);
      expect(ctrl.errorBanner, isNull);
      expect(find.text('Partial calm reply'), findsOneWidget);
      expect(find.textContaining('never arrive'), findsNothing);

      final saved = await CompanionChatStore.loadSessions();
      expect(saved.single.messages.length, 2);
      expect(saved.single.messages.last.text, 'Partial calm reply');

      if (!holdStream.isCompleted) holdStream.complete();
    });

    test('stopGenerating before any chunk settles cleanly without error',
        () async {
      final gate = Completer<void>();
      final fake = _FakeAiBackend(
        chunks: const ['Never emitted'],
        gate: gate,
      );
      final service = CompanionChatService(
        backend: fake,
        configLoader: () async => const CompanionModelConfig(
          primaryModel: 'gemini-3.8-flash',
          fallbackModel: 'gemini-3.5-flash-lite',
        ),
      );
      final ctrl = CompanionChatController(observeLifecycle: false);
      final now = DateTime.utc(2026, 12, 10, 0, 10);
      final session = ChatSessionRecord(
        id: 'stop_early_1',
        title: '',
        mode: ChatMode.listen,
        createdAt: now,
        updatedAt: now,
        messages: const [],
      );

      final sendFuture = ctrl.sendMessage(
        service: service,
        session: session,
        text: 'Hello before stop',
      );
      // Let sendMessage enter streaming wait on gate.
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(ctrl.isSending, isTrue);

      ctrl.stopGenerating();
      final result = await sendFuture;

      expect(ctrl.isSending, isFalse);
      expect(ctrl.errorBanner, isNull);
      expect(result, isNotNull);
      expect(result!.messages.length, 1);
      expect(result.messages.single.text, 'Hello before stop');

      if (!gate.isCompleted) gate.complete();
    });
  });

  group('Gemini resilience (fallback chain, fail-fast timeout & soft error copy)',
      () {
    test(
        'shouldFallbackForError recognizes timeout, 502, 504, deadline & high demand',
        () {
      expect(
        CompanionChatService.shouldFallbackForError(
          TimeoutException('Request timed out'),
        ),
        isTrue,
      );
      expect(
        CompanionChatService.shouldFallbackForError(
          Exception('HTTP 503: This model is experiencing high demand'),
        ),
        isTrue,
      );
      expect(
        CompanionChatService.shouldFallbackForError(
          Exception('HTTP 502: Bad Gateway'),
        ),
        isTrue,
      );
      expect(
        CompanionChatService.shouldFallbackForError(
          Exception('HTTP 504: Upstream request timed out'),
        ),
        isTrue,
      );
      expect(
        CompanionChatService.shouldFallbackForError(
          Exception('DEADLINE_EXCEEDED'),
        ),
        isTrue,
      );
    });

    test(
        'falls back across generations (3.x -> 2.5-flash) on high demand and deduplicates chain',
        () async {
      const cfg = CompanionModelConfig(
        primaryModel: 'gemini-3.8-flash',
        fallbackModel: 'gemini-3.5-flash-lite',
      );
      expect(cfg.modelChain(), [
        'gemini-3.8-flash',
        'gemini-3.5-flash-lite',
        'gemini-2.5-flash',
        'gemini-2.5-flash-lite',
      ]);

      final fake = _FakeAiBackend(
        failModels: {'gemini-3.8-flash', 'gemini-3.5-flash-lite'},
        errorText: 'HTTP 503: model is currently experiencing high demand',
        chunks: const ['Ready ', 'on 2.5 flash!'],
      );
      final service = CompanionChatService(
        backend: fake,
        configLoader: () async => cfg,
      );

      final chunks = await service
          .sendMessageStream(
            history: const [],
            userMessage: 'Halo',
          )
          .toList();

      expect(fake.calledModels, [
        'gemini-3.8-flash',
        'gemini-3.5-flash-lite',
        'gemini-2.5-flash',
      ]);
      expect(chunks.map((c) => c.delta).join(), 'Ready on 2.5 flash!');
      expect(chunks.last.modelUsed, 'gemini-2.5-flash');
    });

    test('fails fast on slow primary model and falls back before hanging',
        () async {
      final hangGate = Completer<void>();
      final called = <String>[];
      final backend = _PerModelFakeBackend(
        handler: (modelName) async* {
          called.add(modelName);
          if (modelName == 'gemini-3.8-flash') {
            await hangGate.future;
            yield 'too late';
          } else {
            yield 'Fast fallback worked!';
          }
        },
      );
      final service = CompanionChatService(
        backend: backend,
        configLoader: () async => const CompanionModelConfig(
          primaryModel: 'gemini-3.8-flash',
          fallbackModel: 'gemini-3.5-flash-lite',
        ),
        firstTokenTimeoutText: const Duration(milliseconds: 60),
        finalAttemptTimeout: const Duration(milliseconds: 200),
      );

      final chunks = await service
          .sendMessageStream(
            history: const [],
            userMessage: 'Test timeout fallback',
          )
          .toList();

      expect(called, ['gemini-3.8-flash', 'gemini-3.5-flash-lite']);
      expect(chunks.map((c) => c.delta).join(), 'Fast fallback worked!');
      if (!hangGate.isCompleted) hangGate.complete();
    });

    testWidgets(
        'softens timeout/502/high-demand errors in EN/ID and hides raw technical codes in Chatroom UI',
        (tester) async {
      final enMsg = CompanionChatController.friendlyErrorMessage(
        Exception('HTTP 502: Bad Gateway / high demand timeout'),
      );
      expect(enMsg.toLowerCase(), isNot(contains('502')));
      expect(enMsg.toLowerCase(), isNot(contains('timeout')));
      expect(enMsg.toLowerCase(), isNot(contains('high demand')));
      expect(enMsg.toLowerCase(), isNot(contains('proxy')));

      await L10n.set('id');
      final idMsg = CompanionChatController.friendlyErrorMessage(
        TimeoutException('Model timed out'),
      );
      expect(idMsg, contains('ramai'));
      expect(idMsg.toLowerCase(), isNot(contains('timeout')));
      await L10n.set('en');

      final fake = _FakeAiBackend(
        failModels: {
          'gemini-3.8-flash',
          'gemini-3.5-flash-lite',
          'gemini-2.5-flash',
          'gemini-2.5-flash-lite',
        },
        errorText: 'HTTP 502: Bad Gateway high demand',
      );
      final service = CompanionChatService(
        backend: fake,
        configLoader: () async => const CompanionModelConfig(
          primaryModel: 'gemini-3.8-flash',
          fallbackModel: 'gemini-3.5-flash-lite',
        ),
      );
      final ctrl = CompanionChatController(observeLifecycle: false);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: CompanionChatPage(service: service, controller: ctrl),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Checking error banner');
      await tester.tap(find.byIcon(LucideIcons.sendHorizontal));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Things are a little busy right now and the reply took too long. Give it a moment and try again.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('502'), findsNothing);
      expect(find.textContaining('Bad Gateway'), findsNothing);
      expect(find.textContaining('high demand'), findsNothing);
    });
  });

  group('Chatroom quality-of-life (Drafts, Search/Rename, Keep-Journal, Bubble Save)',
      () {
    testWidgets(
        'auto-saves unsent draft across page reopen, clears on send, and wipes on clearLocal',
        (tester) async {
      final fake = _FakeAiBackend(chunks: const ['Draft received!']);
      final service = CompanionChatService(
        backend: fake,
        configLoader: () async => const CompanionModelConfig(
          primaryModel: 'gemini-3.8-flash',
          fallbackModel: 'gemini-3.5-flash-lite',
        ),
      );
      final ctrl = CompanionChatController(observeLifecycle: false);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: CompanionChatPage(service: service, controller: ctrl),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
          find.byType(TextField), 'Long unsent reflection draft');
      // Leave page immediately (tests dispose flush without waiting for debounce).
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      await tester.pumpAndSettle();

      expect(await CompanionChatStore.loadDraft('__new__'),
          'Long unsent reflection draft');

      // Reopen page -> draft should restore automatically.
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: CompanionChatPage(service: service, controller: ctrl),
        ),
      );
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller?.text, 'Long unsent reflection draft');

      // Send message -> draft clears cleanly.
      await tester.tap(find.byIcon(LucideIcons.sendHorizontal));
      await tester.pumpAndSettle();
      expect(await CompanionChatStore.loadDraft('__new__'), isEmpty);

      // Save another draft and verify clearLocal wipes it on sign-out.
      await CompanionChatStore.saveDraft('s_1', 'Secret draft', uid: 'u1');
      expect(await CompanionChatStore.loadDraft('s_1', uid: 'u1'),
          'Secret draft');
      await CompanionChatStore.clearLocal('u1');
      expect(await CompanionChatStore.loadDraft('s_1', uid: 'u1'), isEmpty);
    });

    testWidgets(
        'searches and renames conversations offline, and summarizes to Journal without deleting',
        (tester) async {
      final now = DateTime.utc(2026, 12, 10, 5, 0);
      await CompanionChatStore.saveSessions([
        ChatSessionRecord(
          id: 's_1',
          title: 'Evening check-in',
          mode: ChatMode.listen,
          createdAt: now,
          updatedAt: now,
          messages: [
            ChatMessage(
                id: 'u1',
                role: 'user',
                text: 'Feeling cozy with chamomile tea',
                at: now),
            ChatMessage(
                id: 'm1', role: 'model', text: 'Sounds really peaceful.', at: now),
          ],
        ),
        ChatSessionRecord(
          id: 's_2',
          title: 'Morning routine',
          mode: ChatMode.listen,
          createdAt: now.subtract(const Duration(hours: 3)),
          updatedAt: now.subtract(const Duration(hours: 3)),
          messages: [
            ChatMessage(
                id: 'u2',
                role: 'user',
                text: 'Started the day with stretching',
                at: now.subtract(const Duration(hours: 3))),
          ],
        ),
      ]);

      final savedJournals = <JournalEntry>[];
      final fake = _FakeAiBackend(
        chunks: const ['MOOD: calm\nSUMMARY:\nA peaceful evening with tea.'],
      );
      final service = CompanionChatService(
        backend: fake,
        configLoader: () async => const CompanionModelConfig(
          primaryModel: 'gemini-3.8-flash',
          fallbackModel: 'gemini-3.5-flash-lite',
        ),
      );
      final ctrl = CompanionChatController(observeLifecycle: false);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: CompanionChatPage(
            service: service,
            controller: ctrl,
            onSaveJournal: (e) async => savedJournals.add(e),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open Conversations sheet -> verify 2/30 capacity badge & search by message text.
      await tester.tap(find.byIcon(LucideIcons.history));
      await tester.pumpAndSettle();
      expect(find.text('2/30'), findsOneWidget);
      expect(find.text('Evening check-in'), findsOneWidget);
      expect(find.text('Morning routine'), findsOneWidget);

      await tester.enterText(
          find.byKey(const ValueKey('history_search_field')), 'chamomile');
      await tester.pumpAndSettle();
      expect(find.text('Evening check-in'), findsOneWidget);
      expect(find.text('Morning routine'), findsNothing);

      // Rename filtered session.
      await tester.tap(find.byTooltip('Rename conversation'));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const ValueKey('rename_session_field')), 'Chamomile night');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Chamomile night'), findsOneWidget);

      final afterRename = await CompanionChatStore.loadSessions();
      expect(
        afterRename.firstWhere((s) => s.id == 's_1').title,
        'Chamomile night',
      );

      // Summarize to Journal WITHOUT deleting the conversation.
      await tester.tap(find.byTooltip('Summarize to Journal'));
      await tester.pumpAndSettle();
      expect(find.text('Journal Summary Preview'), findsOneWidget);
      expect(find.text('Save to Journal'), findsOneWidget);
      await tester.tap(find.text('Save to Journal'));
      await tester.pumpAndSettle();

      expect(savedJournals.length, 1);
      expect(savedJournals.single.mood, 'calm');
      expect(savedJournals.single.text, 'A peaceful evening with tea.');
      // Both conversations must remain intact!
      expect((await CompanionChatStore.loadSessions()).length, 2);
    });

    testWidgets(
        'saves a bubble excerpt to Companion Memories and saves a single bubble note to Journal',
        (tester) async {
      final now = DateTime.utc(2026, 12, 10, 5, 10);
      await CompanionChatStore.saveSessions([
        ChatSessionRecord(
          id: 's_save',
          title: 'Calm talk',
          mode: ChatMode.listen,
          createdAt: now,
          updatedAt: now,
          messages: [
            ChatMessage(
              id: 'u1',
              role: 'user',
              text: 'I love listening to rain lo-fi before bed',
              at: now,
            ),
            ChatMessage(
              id: 'm1',
              role: 'model',
              text: 'Gentle rain sounds are such a cozy anchor for sleep.',
              at: now,
            ),
          ],
        ),
      ]);

      final savedJournals = <JournalEntry>[];
      final service = CompanionChatService(
        backend: _FakeAiBackend(),
        configLoader: () async => const CompanionModelConfig(
          primaryModel: 'gemini-3.8-flash',
          fallbackModel: 'gemini-3.5-flash-lite',
        ),
      );
      final ctrl = CompanionChatController(observeLifecycle: false);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: CompanionChatPage(
            service: service,
            controller: ctrl,
            onSaveJournal: (e) async => savedJournals.add(e),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Open bubble save menu on user bubble -> Remember this -> Save memory.
      await tester.tap(find.byIcon(LucideIcons.bookmarkPlus).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remember this'));
      await tester.pumpAndSettle();
      expect(
          find.byKey(const ValueKey('remember_memory_field')), findsOneWidget);
      await tester.tap(find.text('Save memory'));
      await tester.pumpAndSettle();

      final profile = await CompanionProfileStore.loadProfile();
      expect(profile.memories.length, 1);
      expect(profile.memories.single.text,
          'I love listening to rain lo-fi before bed');

      // 2. Open bubble save menu on AI bubble -> Save to Journal -> Save directly.
      await tester.tap(find.byIcon(LucideIcons.bookmarkPlus).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save to Journal'));
      await tester.pumpAndSettle();
      expect(find.text('Save Note to Journal'), findsOneWidget);
      await tester.tap(find.text('Calm'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save to Journal'));
      await tester.pumpAndSettle();

      expect(savedJournals.length, 1);
      expect(savedJournals.single.mood, 'calm');
      expect(
        savedJournals.single.text,
        'Gentle rain sounds are such a cozy anchor for sleep.',
      );
      expect((await CompanionChatStore.loadSessions()).length, 1);
    });
  });

  group('Journal photos & Chatroom-to-Journal photo bridge', () {
    test(
        'JournalMediaStore copies chat photos into independent IDs that survive chat media deletion and wipe on clearLocal',
        () async {
      final png = _createSamplePngBytes();
      final b64 = base64Encode(png);
      await CompanionChatMediaStore.saveLocal('cimg_1', b64, uid: 'u_j');

      final uploaded = <String>[];
      final copiedIds = await JournalMediaStore.copyFromChatMedia(
        ['cimg_1'],
        uid: 'u_j',
        remoteJournalSaver: (id, data) async => uploaded.add(id),
      );
      expect(copiedIds.length, 1);
      expect(copiedIds.single, startsWith('jimg_'));
      expect(uploaded, copiedIds);

      // Deleting original chat photo must NOT break the copied journal photo!
      await CompanionChatMediaStore.deleteLocal(['cimg_1'], uid: 'u_j');
      expect(
        await CompanionChatMediaStore.loadBytes('cimg_1', uid: 'u_j'),
        isNull,
      );

      JournalMediaStore.clearMemoryCache();
      final loaded =
          await JournalMediaStore.loadBytes(copiedIds.single, uid: 'u_j');
      expect(loaded, isNotNull);
      expect(loaded, equals(png));

      // Sign-out clearLocal wipes journal photos cleanly.
      await JournalMediaStore.clearLocal('u_j');
      expect(
        await JournalMediaStore.loadBytes(copiedIds.single, uid: 'u_j'),
        isNull,
      );
    });

    testWidgets(
        'Summarize to Journal & Delete carries selected chat photos safely into JournalEntry',
        (tester) async {
      final png = _createSamplePngBytes();
      final compressed = await tester.runAsync(
        () => compressCompanionPhoto(png, fileName: 'tea.png'),
      );
      expect(compressed, isNotNull);
      await CompanionChatMediaStore.saveLocal(
        'chat_photo_1',
        compressed!.base64Data,
        predecodedBytes: compressed.bytes,
      );

      final now = DateTime.utc(2026, 12, 10, 6, 15);
      await CompanionChatStore.saveSessions([
        ChatSessionRecord(
          id: 's_photo_bridge',
          title: 'Tea & calm',
          mode: ChatMode.listen,
          createdAt: now,
          updatedAt: now,
          messages: [
            ChatMessage(
              id: 'u1',
              role: 'user',
              text: 'Made myself warm tea tonight',
              imageIds: const ['chat_photo_1'],
              at: now,
            ),
            ChatMessage(
              id: 'm1',
              role: 'model',
              text: 'That looks so comforting.',
              at: now,
            ),
          ],
        ),
      ]);

      final savedJournals = <JournalEntry>[];
      final fake = _FakeAiBackend(
        chunks: const ['MOOD: calm\nSUMMARY:\nWarm tea helped me unwind.'],
      );
      final service = CompanionChatService(
        backend: fake,
        configLoader: () async => const CompanionModelConfig(
          primaryModel: 'gemini-3.8-flash',
          fallbackModel: 'gemini-3.5-flash-lite',
        ),
      );
      final ctrl = CompanionChatController(observeLifecycle: false);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: CompanionChatPage(
            service: service,
            controller: ctrl,
            onSaveJournal: (e) async => savedJournals.add(e),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open Conversations -> Delete -> Summarize to Journal & Delete.
      await tester.tap(find.byIcon(LucideIcons.history));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(LucideIcons.trash2));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Summarize to Journal & Delete'));
      await tester.pumpAndSettle();

      // Verify chat photo bridge section appears with photo pre-selected (1/4).
      expect(find.text('Include photos from chat'), findsOneWidget);
      expect(find.text('1/4'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('journal_bridge_photo_chat_photo_1')),
        findsOneWidget,
      );

      await tester.ensureVisible(find.text('Save to Journal & Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save to Journal & Delete'));
      await tester.pumpAndSettle();

      // Chat & original chat photo are deleted, yet JournalEntry keeps an independent photo copy!
      expect(await CompanionChatStore.loadSessions(), isEmpty);
      expect(await CompanionChatMediaStore.loadBytes('chat_photo_1'), isNull);
      expect(savedJournals.length, 1);
      expect(savedJournals.single.photoIds.length, 1);
      final copiedId = savedJournals.single.photoIds.single;
      expect(copiedId, startsWith('jimg_'));
      expect(await JournalMediaStore.loadBytes(copiedId), isNotNull);
    });

    testWidgets(
        'JournalSheet attaches EXIF-stripped photo directly and saves photoIds',
        (tester) async {
      final png = _createSamplePngBytes();
      JournalEntry? savedEntry;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [repoProvider.overrideWithValue(null)],
          child: MaterialApp(
            theme: buildTheme(Brightness.dark),
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: JournalSheet(
                  photoPicker: (_) async => png,
                  onSaveEntry: (e) async => savedEntry = e,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Attach a photo directly via Gallery button and save photo-only entry.
      await tester.ensureVisible(find.text('Gallery'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('Gallery'));
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 250));
      });
      await tester.pumpAndSettle();
      expect(find.text('1/4'), findsOneWidget);

      await tester.ensureVisible(find.text('Save'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(savedEntry, isNotNull);
      expect(savedEntry!.hasPhotos, isTrue);
      expect(savedEntry!.photoIds.length, 1);
      expect(
        await JournalMediaStore.loadBytes(savedEntry!.photoIds.single),
        isNotNull,
      );
    });
  });

  group('Locked Chats (per-conversation lock, hiding, search isolation & auto-relock)',
      () {
    test(
        'ChatSessionRecord locked flag omits when false, round-trips when true, and validates in Repo.validate',
        () {
      final now = DateTime.utc(2026, 12, 10, 8, 0);
      final unlocked = ChatSessionRecord(
        id: 'c_open',
        title: 'Open chat',
        mode: ChatMode.listen,
        createdAt: now,
        updatedAt: now,
        messages: const [],
      );
      expect(unlocked.toMap().containsKey('locked'), isFalse);
      expect(ChatSessionRecord.fromMap(unlocked.toMap()).locked, isFalse);

      final locked = unlocked.copyWith(id: 'c_secret', locked: true);
      expect(locked.toMap()['locked'], isTrue);
      expect(ChatSessionRecord.fromMap(locked.toMap()).locked, isTrue);

      final repo = Repo('u_lock_test');
      expect(
        repo.validate({
          'metadata': {'app': 'lunera', 'version': 1},
          'data': {
            'companionChats': [
              {
                'id': 'c_secret',
                'title': 'Secret chat',
                'updatedAt': now.toIso8601String(),
                'locked': true,
                'messages': const [],
              },
            ],
          },
        }),
        1,
      );

      // Non-boolean locked field rejected.
      expect(
        () => repo.validate({
          'metadata': {'app': 'lunera', 'version': 1},
          'data': {
            'companionChats': [
              {
                'id': 'c_bad',
                'title': 'Bad locked field',
                'updatedAt': now.toIso8601String(),
                'locked': 'true',
                'messages': const [],
              },
            ],
          },
        }),
        throwsFormatException,
      );
    });

    testWidgets(
        'hides locked chats on open & search, gates folder behind auth, auto-relocks on pause, and unlocks cleanly',
        (tester) async {
      final now = DateTime.utc(2026, 12, 10, 8, 10);
      await CompanionChatStore.saveSessions([
        ChatSessionRecord(
          id: 's_locked',
          title: 'Private diary talk',
          mode: ChatMode.listen,
          createdAt: now,
          updatedAt: now,
          locked: true,
          messages: [
            ChatMessage(
              id: 'u_secret',
              role: 'user',
              text: 'Super secret keyword xylophone',
              at: now,
            ),
          ],
        ),
        ChatSessionRecord(
          id: 's_public',
          title: 'Casual coffee chat',
          mode: ChatMode.listen,
          createdAt: now.subtract(const Duration(hours: 1)),
          updatedAt: now.subtract(const Duration(hours: 1)),
          locked: false,
          messages: [
            ChatMessage(
              id: 'u_pub',
              role: 'user',
              text: 'Had iced latte today',
              at: now.subtract(const Duration(hours: 1)),
            ),
          ],
        ),
      ]);

      var allowAuth = false;
      var authCalls = 0;
      final service = CompanionChatService(
        backend: _FakeAiBackend(),
        configLoader: () async => const CompanionModelConfig(
          primaryModel: 'gemini-3.8-flash',
          fallbackModel: 'gemini-3.5-flash-lite',
        ),
      );
      final ctrl = CompanionChatController(observeLifecycle: false);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: CompanionChatPage(
            service: service,
            controller: ctrl,
            lockedChatAuthenticator: () async {
              authCalls++;
              return allowAuth;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Even though s_locked is newer, opening Chatroom MUST open s_public (never auto-open locked).
      expect(find.text('Had iced latte today'), findsOneWidget);
      expect(find.text('Super secret keyword xylophone'), findsNothing);

      // 2. Open Conversations -> locked chat is hidden from main list and search, shown only as Locked chats folder.
      await tester.tap(find.byIcon(LucideIcons.history));
      await tester.pumpAndSettle();
      expect(find.text('Casual coffee chat'), findsOneWidget);
      expect(find.text('Private diary talk'), findsNothing);
      expect(find.byKey(const ValueKey('locked_chats_folder_tile')),
          findsOneWidget);

      await tester.enterText(
          find.byKey(const ValueKey('history_search_field')), 'xylophone');
      await tester.pumpAndSettle();
      expect(find.text('Private diary talk'), findsNothing);
      expect(find.text('No matching conversations.'), findsOneWidget);

      // 3. Tapping Locked chats when auth fails keeps locked chats hidden.
      await tester.tap(find.byKey(const ValueKey('locked_chats_folder_tile')));
      await tester.pumpAndSettle();
      expect(authCalls, 1);
      expect(find.text('Private diary talk'), findsNothing);

      // 4. Approve auth -> Locked chats folder opens, user can open locked chat & header shows lock badge.
      allowAuth = true;
      await tester.tap(find.byKey(const ValueKey('locked_chats_folder_tile')));
      await tester.pumpAndSettle();
      expect(authCalls, 2);
      expect(find.text('Private diary talk'), findsOneWidget);

      await tester.tap(find.text('Private diary talk'));
      await tester.pumpAndSettle();
      expect(find.text('Super secret keyword xylophone'), findsOneWidget);
      expect(find.byTooltip('Locked chat'), findsOneWidget);

      // 5. App goes to background (paused) and resumes -> auto-relocks and switches away from locked chat!
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Super secret keyword xylophone'), findsNothing);
      expect(find.text('Had iced latte today'), findsOneWidget);

      // 6. Re-authenticate, open Locked chats folder, and unlock the conversation back to regular list.
      await tester.tap(find.byIcon(LucideIcons.history));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('locked_chats_folder_tile')));
      await tester.pumpAndSettle();
      expect(authCalls, 3);
      expect(find.text('Private diary talk'), findsOneWidget);

      await tester.tap(find.byTooltip('Unlock chat'));
      await tester.pumpAndSettle();
      final afterUnlock = await CompanionChatStore.loadSessions();
      expect(
        afterUnlock.firstWhere((s) => s.id == 's_locked').locked,
        isFalse,
      );
      expect(find.text('Private diary talk'), findsOneWidget);
      expect(
          find.byKey(const ValueKey('locked_chats_folder_tile')), findsNothing);
    });

    testWidgets(
        'requires App PIN setup before locking a chat when Lock is disabled',
        (tester) async {
      final now = DateTime.utc(2026, 12, 10, 8, 20);
      await CompanionChatStore.saveSessions([
        ChatSessionRecord(
          id: 's_need_pin',
          title: 'Unprotected chat',
          mode: ChatMode.listen,
          createdAt: now,
          updatedAt: now,
          messages: [
            ChatMessage(id: 'u1', role: 'user', text: 'Hello', at: now),
          ],
        ),
      ]);

      final service = CompanionChatService(
        backend: _FakeAiBackend(),
        configLoader: () async => const CompanionModelConfig(
          primaryModel: 'gemini-3.8-flash',
          fallbackModel: 'gemini-3.5-flash-lite',
        ),
      );
      final ctrl = CompanionChatController(observeLifecycle: false);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: CompanionChatPage(service: service, controller: ctrl),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(LucideIcons.history));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Lock chat'));
      await tester.pumpAndSettle();

      // Default Lock.instance.state.value.enabled is false -> prompts App PIN required and does NOT lock!
      expect(find.text('App PIN required'), findsOneWidget);
      expect(find.text('Open Security'), findsOneWidget);
      final saved = await CompanionChatStore.loadSessions();
      expect(saved.single.locked, isFalse);
    });
  });
}

class _PerModelFakeBackend implements CompanionAiBackend {
  _PerModelFakeBackend({required this.handler});

  final Stream<String> Function(String modelName) handler;

  @override
  Stream<String> streamReply({
    required String modelName,
    required String systemInstruction,
    required List<ChatMessage> history,
    required String userMessage,
    required double temperature,
    ChatImageAttachment? image,
    List<ChatImageAttachment> images = const [],
  }) =>
      handler(modelName);
}

class _SequenceFakeBackend implements CompanionAiBackend {
  _SequenceFakeBackend({
    required this.replies,
    this.onCall,
  });

  final List<List<String>> replies;
  final void Function(String userMessage)? onCall;
  int _idx = 0;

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
    onCall?.call(userMessage);
    final chunks = replies[_idx < replies.length ? _idx++ : replies.length - 1];
    for (final c in chunks) {
      yield c;
    }
  }
}

class _GatedStreamFakeBackend implements CompanionAiBackend {
  _GatedStreamFakeBackend({required this.streamFactory});

  final Stream<String> Function() streamFactory;

  @override
  Stream<String> streamReply({
    required String modelName,
    required String systemInstruction,
    required List<ChatMessage> history,
    required String userMessage,
    required double temperature,
    ChatImageAttachment? image,
    List<ChatImageAttachment> images = const [],
  }) =>
      streamFactory();
}
