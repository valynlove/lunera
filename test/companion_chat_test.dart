import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:intl/date_symbol_data_local.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lunera/companion_chat.dart';
import 'package:lunera/companion_chat_controller.dart';
import 'package:lunera/l10n.dart';
import 'package:lunera/models.dart';
import 'package:lunera/repo.dart';
import 'package:lunera/theme.dart';
import 'package:lunera/ui/loaders.dart';
import 'package:lunera/ui/sanctuary/companion_chat_page.dart';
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
  }) async* {
    calledModels.add(modelName);
    receivedImages.add(image);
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

      // Open photo source bottom sheet (Android test default) and choose gallery.
      await tester.tap(find.byIcon(LucideIcons.imagePlus));
      await tester.pumpAndSettle();
      expect(find.text('Attach a photo'), findsOneWidget);
      expect(find.text('Take a photo'), findsOneWidget);
      expect(find.text('Choose from gallery'), findsOneWidget);

      await tester.runAsync(() async {
        await tester.tap(find.text('Choose from gallery'));
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 250));
      });
      await tester.pumpAndSettle();

      expect(find.text('Photo ready to share'), findsOneWidget);

      // Send photo with caption via Send button.
      await tester.enterText(find.byType(TextField), 'Selfie habis jalan sore');
      await tester.tap(find.byIcon(LucideIcons.sendHorizontal));
      await tester.pumpAndSettle();

      expect(fake.receivedImages.length, 1);
      expect(fake.receivedImages.first, isNotNull);
      expect(find.text('Selfie habis jalan sore'), findsOneWidget);
      expect(
          find.text('Kelihatannya hangat dan nyaman banget!'), findsOneWidget);
      expect(find.byType(Image), findsWidgets);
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
}
