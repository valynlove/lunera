import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lunera/moments.dart';
import 'package:lunera/profile.dart';
import 'package:lunera/repo.dart';
import 'package:lunera/ui/moments_page.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
    await initializeDateFormatting('id');
  });

  group('Moment Model & Serialization Tests', () {
    test('round-trip serialization toMap and fromMap preserves fields', () {
      final now = DateTime(2026, 11, 24, 10, 0);
      final moment = Moment(
        id: 'm1',
        at: now,
        title: 'Six Months on Estradiol!',
        note: 'Feeling peaceful and aligned with myself.',
        photoBase64: 'fake_base64_data',
        category: 'milestone',
      );

      final map = moment.toMap();
      final restored = Moment.fromMap(map);

      expect(restored.id, 'm1');
      expect(restored.title, 'Six Months on Estradiol!');
      expect(restored.note, 'Feeling peaceful and aligned with myself.');
      expect(restored.photoBase64, 'fake_base64_data');
      expect(restored.category, 'milestone');
      expect(restored.hasPhoto, isTrue);
      expect(restored.hasNote, isTrue);
    });

    test('categoryOfMoment fallback defaults to first category', () {
      final cat = categoryOfMoment('unknown_category');
      expect(cat.id, 'milestone');
    });
  });

  group('Moments Cloud Sync & Compression Tests', () {
    test('fitMomentPhoto re-encodes small valid images as JPEG (stripping EXIF) and rejects invalid bytes', () async {
      final tinyImg = img.Image(width: 8, height: 8);
      for (final p in tinyImg) {
        p
          ..r = 120
          ..g = 100
          ..b = 200
          ..a = 255;
      }
      final pngBytes = Uint8List.fromList(img.encodePng(tinyImg));
      final result = await fitMomentPhoto(pngBytes);
      expect(result, isNotNull);
      final decoded = base64Decode(result!);
      expect(decoded[0], 0xFF);
      expect(decoded[1], 0xD8);

      final invalid = Uint8List.fromList([1, 2, 3]);
      expect(await fitMomentPhoto(invalid), isNull);
    });

    test('fitMomentPhoto compresses large noisy PNG to JPEG under limit',
        () async {
      final rng = math.Random(42);
      final large = img.Image(width: 2500, height: 2500);
      for (final p in large) {
        p
          ..r = rng.nextInt(256)
          ..g = rng.nextInt(256)
          ..b = rng.nextInt(256)
          ..a = 255;
      }
      final pngBytes = Uint8List.fromList(img.encodePng(large));
      expect(pngBytes.length, greaterThan(700000));

      final fitted = await fitMomentPhoto(pngBytes);
      expect(fitted, isNotNull);
      expect(fitted!.length, lessThanOrEqualTo(kMaxMomentPhotoChars));

      final decoded = base64Decode(fitted);
      expect(decoded.length, greaterThanOrEqualTo(2));
      expect(decoded[0], 0xFF);
      expect(decoded[1], 0xD8);
    });

    test('fitMomentPhoto returns null for undecodable oversized bytes',
        () async {
      final invalid = Uint8List(800000);
      final fitted = await fitMomentPhoto(invalid);
      expect(fitted, isNull);
    });

    test('mergeForFirstSync prefers remote items and keeps local-only items',
        () {
      final t1 = DateTime(2026, 11, 1);
      final t2 = DateTime(2026, 11, 2);
      final remote = [
        Moment(id: 'a', at: t1, title: 'R'),
      ];
      final local = [
        Moment(id: 'a', at: t1, title: 'L'),
        Moment(id: 'b', at: t2, title: 'Local Only'),
      ];

      final merged = MomentsController.mergeForFirstSync(remote, local);
      expect(merged.length, 2);
      final a = merged.firstWhere((m) => m.id == 'a');
      expect(a.title, 'R');
      expect(merged.first.id, 'b');
    });

    test('fitMomentForCloud clears photo when oversized base64 is invalid',
        () async {
      final badB64 = base64Encode(Uint8List(800000));
      final m = Moment(
        id: 'bad_photo',
        at: DateTime(2026, 11, 1),
        title: 'Bad Photo',
        photoBase64: badB64,
      );
      final fitted = await fitMomentForCloud(m);
      expect(fitted.hasPhoto, isFalse);
    });
  });

  group('MomentsPage Widget Tests', () {
    testWidgets('renders empty state and allows opening new moment editor',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            userProvider.overrideWith((ref) => Stream.value(null)),
            therapiesProvider.overrideWith((ref) => Stream.value(const [])),
            logsProvider.overrideWith((ref) => Stream.value(const [])),
          ],
          child: const MaterialApp(
            home: MomentsPage(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Lunera Moments'), findsOneWidget);
      expect(find.text('No visual moments yet'), findsOneWidget);
      expect(find.text('Create First Moment'), findsOneWidget);

      // Tap Create First Moment button: opens editor sheet
      await tester.tap(find.text('Create First Moment'));
      await tester.pumpAndSettle();

      expect(find.text('Add Visual Moment'), findsOneWidget);
      expect(find.text('Moment Title'), findsOneWidget);
      expect(find.text('Save Moment'), findsOneWidget);
    });

    testWidgets('renders existing moments in list with category badge',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final now = DateTime.now();
      final existingMoment = Moment(
        id: 'm_test',
        at: now,
        title: 'First Affirming Haircut',
        note: 'Loved the new texture!',
        category: 'style',
      );

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          userProvider.overrideWith((ref) => Stream.value(null)),
          therapiesProvider.overrideWith((ref) => Stream.value(const [])),
          logsProvider.overrideWith((ref) => Stream.value(const [])),
        ],
      );
      addTearDown(container.dispose);

      container.read(momentsProvider.notifier).addMoment(existingMoment);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: MomentsPage(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('First Affirming Haircut'), findsOneWidget);
      expect(find.text('Loved the new texture!'), findsOneWidget);
      expect(find.text('Affirming Style & Self'), findsWidgets);
    });
  });
}
