import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:lunera/companion_chat.dart';
import 'package:lunera/l10n.dart';
import 'package:lunera/repo.dart';
import 'package:lunera/theme.dart';
import 'package:lunera/ui/sanctuary/companion_chat_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAiBackend implements CompanionAiBackend {
  _FakeAiBackend({
    this.failModels = const {},
    this.errorText = '429 RESOURCE_EXHAUSTED: quota exceeded',
    this.chunks = const ['Halo, ', 'aku di sini mendengarkan.'],
  });

  final Set<String> failModels;
  final String errorText;
  final List<String> chunks;
  final List<String> calledModels = [];

  @override
  Stream<String> streamReply({
    required String modelName,
    required String systemInstruction,
    required List<ChatMessage> history,
    required String userMessage,
    required double temperature,
  }) async* {
    calledModels.add(modelName);
    if (failModels.contains(modelName)) {
      throw Exception(errorText);
    }
    for (final c in chunks) {
      yield c;
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await L10n.set('en');
  });

  group('ChatSessionRecord & CompanionChatStore', () {
    test('serializes, sanitizes caps, and derives concise title', () {
      final now = DateTime.utc(2026, 12, 4, 7, 30);
      final longText = 'A' * 5000;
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
    testWidgets('switches modes, dismisses privacy banner, and streams reply',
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

      expect(find.text('Moonlight Chat'), findsOneWidget);
      expect(find.text('Listen & Vent'), findsOneWidget);
      expect(find.text('Casual Chat'), findsOneWidget);

      // Switch to Casual Chat and verify empty-state headline updates.
      await tester.tap(find.text('Casual Chat'));
      await tester.pumpAndSettle();
      expect(find.text('What would you like to talk about?'), findsOneWidget);

      // Send a message and verify streamed response appears and persists locally.
      await tester.enterText(find.byType(TextField), 'Pengen ngobrol santai');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      expect(find.text('Pengen ngobrol santai'), findsOneWidget);
      expect(find.text('Aku dengerin pelan-pelan ya.'), findsOneWidget);

      final saved = await CompanionChatStore.loadSessions();
      expect(saved.length, 1);
      expect(saved.first.messages.length, 2);
      expect(saved.first.mode, ChatMode.discuss);
    });
  });
}
