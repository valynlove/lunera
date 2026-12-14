import 'dart:convert';
import 'dart:io';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lunera/l10n.dart';
import 'package:lunera/models.dart';
import 'package:lunera/notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Lunera Notifications & Preferences Tests', () {
    test('Prefs widgetHide, locale, and discreetNotify configuration', () {
      const prefs = Prefs();
      expect(prefs.widgetHide, isTrue);
      expect(prefs.locale, equals('en'));
      expect(prefs.discreetNotify, equals('wellness'));
      final updated = prefs.copy(widgetHide: false, locale: 'id', discreetNotify: 'off');
      expect(updated.widgetHide, isFalse);
      expect(updated.locale, equals('id'));
      expect(updated.discreetNotify, equals('off'));
      expect(updated.toMap()['widgetHide'], isFalse);
      expect(updated.toMap()['locale'], equals('id'));
      expect(updated.toMap()['discreetNotify'], equals('off'));
      expect(updated.toMap().containsKey('geminiApiKey'), isFalse);
      expect(updated.toMap().containsKey('asteriaMode'), isFalse);
    });

    test('Discreet notifications mask medication names across dose, low supply, and expiry alerts', () {
      final therapy = Therapy(
        id: 't1',
        hormoneId: 'estradiol',
        name: 'Estradiol Valerate 40 mg/mL',
        dose: 4,
        doseUnit: 'mg',
        start: DateTime(2026, 11, 1),
        route: 'inj',
      );
      const medSupply = Supply(
        id: 's1',
        name: 'Estradiol Valerate Vial',
        qty: 2,
        initial: 10,
        perDose: 1,
      );

      // Standard mode ('off') shows full details
      const standardPrefs = Prefs(discreetNotify: 'off');
      L10n.notifier.value = 'en';
      final (stdDoseTitle, stdDoseBody) = doseNotificationText(therapy, standardPrefs, place: 'Left thigh');
      expect(stdDoseTitle, contains('Estradiol Valerate 40 mg/mL'));
      expect(stdDoseBody, contains('4 mg'));
      expect(stdDoseBody, contains('Left thigh'));

      final (stdLowTitle, stdLowBody) = lowSupplyNotificationText(medSupply, standardPrefs);
      expect(stdLowTitle, equals('Running low'));
      expect(stdLowBody, contains('Estradiol Valerate Vial'));

      final (stdExpTitle, stdExpBody) = expiryNotificationText(medSupply, 3, standardPrefs);
      expect(stdExpTitle, equals('Medication expiring soon'));
      expect(stdExpBody, contains('Estradiol Valerate Vial'));

      // Wellness & Routine mode ('wellness') masks drug/item names in EN and ID
      const wellnessPrefs = Prefs(discreetNotify: 'wellness');
      for (final lang in ['en', 'id']) {
        L10n.notifier.value = lang;
        final (wDoseTitle, wDoseBody) = doseNotificationText(therapy, wellnessPrefs, place: 'Left thigh');
        expect('$wDoseTitle $wDoseBody', isNot(contains('Estradiol')));
        expect('$wDoseTitle $wDoseBody', isNot(contains('thigh')));

        final (wLowTitle, wLowBody) = lowSupplyNotificationText(medSupply, wellnessPrefs);
        expect('$wLowTitle $wLowBody', isNot(contains('Estradiol')));
        expect('$wLowTitle $wLowBody', isNot(contains('Vial')));
        expect(wLowTitle, equals(lang == 'id' ? 'Perlengkapan Rutin ✦' : 'Routine Supplies ✦'));

        for (final lead in [14, 3, 0]) {
          final (wExpTitle, wExpBody) = expiryNotificationText(medSupply, lead, wellnessPrefs);
          expect('$wExpTitle $wExpBody', isNot(contains('Estradiol')));
          expect('$wExpTitle $wExpBody', isNot(contains('Medication')));
          expect('$wExpTitle $wExpBody', isNot(contains('Obat')));
          expect(wExpTitle, equals(lang == 'id' ? 'Perlengkapan Rutin ✦' : 'Routine Supplies ✦'));
        }
      }

      // Minimal mode ('minimal') masks everything to neutral prompt
      const minimalPrefs = Prefs(discreetNotify: 'minimal');
      L10n.notifier.value = 'en';
      expect(doseNotificationText(therapy, minimalPrefs), equals(('Lunera ✦', 'Gentle reminder.')));
      expect(lowSupplyNotificationText(medSupply, minimalPrefs), equals(('Lunera ✦', 'Gentle reminder.')));
      expect(expiryNotificationText(medSupply, 0, minimalPrefs), equals(('Lunera ✦', 'Gentle reminder.')));
    });

    test('Snooze payload round-trip, action duration mapping, discreet preservation, and pending check', () {
      final therapy = Therapy(
        id: 't1',
        hormoneId: 'estradiol',
        name: 'Estradiol Valerate',
        dose: 4,
        doseUnit: 'mg',
        start: DateTime(2026, 11, 1),
        route: 'inj',
      );
      L10n.notifier.value = 'en';
      final (title, body) = doseNotificationText(
        therapy,
        const Prefs(discreetNotify: 'wellness'),
        place: 'Left thigh',
      );

      final payload = snoozePayload(
        therapyId: 't1',
        slot: '2026-11-21 08:00',
        title: title,
        body: body,
      );
      final parsed = parseSnoozePayload(payload);
      expect(parsed, isNotNull);
      expect(parsed!['tid'], equals('t1'));
      expect(parsed['slot'], equals('2026-11-21 08:00'));
      expect(parsed['title'], equals(title));
      expect(parsed['body'], equals(body));
      expect('$title $body', isNot(contains('Estradiol')));

      expect(parseSnoozePayload(null), isNull);
      expect(parseSnoozePayload('not json'), isNull);
      expect(parseSnoozePayload('{"k":"other","tid":"t1"}'), isNull);

      expect(snoozeMinutes('snooze_15'), equals(15));
      expect(snoozeMinutes('snooze_30'), equals(30));
      expect(snoozeMinutes('other'), isNull);
      expect(snoozeMinutes(null), isNull);

      expect(keepSnooze(payload, {'t1|2026-11-21 08:00'}), isTrue);
      expect(keepSnooze(payload, {'t1|2026-11-21 20:00'}), isFalse);
      expect(keepSnooze('invalid', {'t1|2026-11-21 08:00'}), isFalse);

      // Discreet mode mismatch invalidates stale plaintext snooze payloads
      final plainPayload = snoozePayload(
        therapyId: 't1',
        slot: '2026-11-21 08:00',
        title: 'Estradiol Valerate',
        body: '4 mg',
        discreetMode: 'off',
      );
      expect(
        keepSnooze(plainPayload, {'t1|2026-11-21 08:00'}, discreetMode: 'off'),
        isTrue,
      );
      expect(
        keepSnooze(plainPayload, {'t1|2026-11-21 08:00'}, discreetMode: 'wellness'),
        isFalse,
      );
      expect(
        buildDoseNotificationDetails(withActions: false).android?.visibility,
        equals(NotificationVisibility.private),
      );
    });

    test('Mark taken action and body tap populate pendingQuickDose safely',
        () async {
      AppNotifier.pendingQuickDose.value = null;
      expect(isQuickLogResponse(markTakenActionId), isTrue);
      expect(isQuickLogResponse(null), isTrue);
      expect(isQuickLogResponse('snooze_15'), isFalse);

      final payload = snoozePayload(
        therapyId: 't_e2',
        slot: '2026-11-22 08:00',
        title: 'Routine Reminder',
        body: 'Body',
      );
      await AppNotifier.handleNotificationResponse(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: markTakenActionId,
          payload: payload,
        ),
      );
      expect(
        AppNotifier.pendingQuickDose.value,
        equals(('t_e2', '2026-11-22 08:00')),
      );
      AppNotifier.pendingQuickDose.value = null;
    });

    test('Injection notifications use lunera_chime sound, ongoing mode, and Dismiss action', () {
      L10n.notifier.value = 'en';
      final inj = buildDoseNotificationDetails(withActions: true, ongoing: true);
      final injAndroid = inj.android!;
      expect(injAndroid.ongoing, isTrue);
      expect(injAndroid.autoCancel, isFalse);
      expect(
        injAndroid.sound,
        equals(const RawResourceAndroidNotificationSound('lunera_chime')),
      );
      expect(
        injAndroid.actions?.map((a) => a.id).toList(),
        containsAll([markTakenActionId, dismissDoseActionId]),
      );

      final oral = buildDoseNotificationDetails(withActions: true, ongoing: false);
      final oralAndroid = oral.android!;
      expect(oralAndroid.ongoing, isFalse);
      expect(oralAndroid.autoCancel, isTrue);
      expect(
        oralAndroid.sound,
        equals(const RawResourceAndroidNotificationSound('lunera_chime')),
      );
      expect(
        oralAndroid.actions?.map((a) => a.id).toList(),
        isNot(contains(dismissDoseActionId)),
      );

      final hydroAndroid = AppNotifier.instance.hydrationDetails.android!;
      expect(hydroAndroid.ongoing, isFalse);
      expect(hydroAndroid.autoCancel, isTrue);
      expect(
        hydroAndroid.sound,
        equals(const RawResourceAndroidNotificationSound('lunera_chime')),
      );
    });

    test('Dismiss action does not populate pendingQuickDose and snoozePayload preserves injection flag', () async {
      AppNotifier.pendingQuickDose.value = null;
      final payload = snoozePayload(
        therapyId: 't_inj',
        slot: '2026-11-26 08:00',
        title: 'Time for your injection',
        body: '4 mg',
        isInjection: true,
      );
      final parsed = parseSnoozePayload(payload);
      expect(parsed?['inj'], isTrue);

      await AppNotifier.handleNotificationResponse(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: dismissDoseActionId,
          payload: payload,
        ),
      );
      expect(AppNotifier.pendingQuickDose.value, isNull);
    });

    test('hydrationNotificationText respects lockscreen privacy modes', () {
      L10n.notifier.value = 'en';
      expect(
        hydrationNotificationText(const Prefs(discreetNotify: 'off')),
        equals(('Lunera 💧', 'Time for a gentle sip of water. Stay hydrated!')),
      );
      expect(
        hydrationNotificationText(const Prefs(discreetNotify: 'wellness')),
        equals(('Lunera 💧', 'Time for a gentle sip of water. Stay hydrated!')),
      );
      expect(
        hydrationNotificationText(const Prefs(discreetNotify: 'minimal')),
        equals(('Lunera ✦', 'Gentle reminder.')),
      );
    });

    test('Release build preserves lunera_chime raw resource and R8 notification rules', () {
      final keepXml = File('android/app/src/main/res/raw/keep.xml');
      expect(keepXml.existsSync(), isTrue);
      final keepContent = keepXml.readAsStringSync();
      expect(keepContent, contains('@raw/lunera_chime'));

      final proguard = File('android/app/proguard-rules.pro');
      expect(proguard.existsSync(), isTrue);
      final proguardContent = proguard.readAsStringSync();
      expect(proguardContent, contains('com.dexterous.flutterlocalnotifications'));
      expect(proguardContent, contains('com.google.gson.reflect.TypeToken'));

      final gradle = File('android/app/build.gradle.kts').readAsStringSync();
      expect(gradle, contains('proguard-rules.pro'));

      final dose = buildDoseNotificationDetails(withActions: false);
      expect(dose.android?.channelId, equals('doses'));
      expect(dose.android?.importance, equals(Importance.max));
    });

    test(
        'companionReplyNotificationText respects discreet modes & routes chat payload',
        () async {
      AppNotifier.pendingCompanionChat.value = null;

      for (final lang in ['en', 'id']) {
        L10n.notifier.value = lang;
        final (offTitle, offBody) =
            companionReplyNotificationText(const Prefs(discreetNotify: 'off'));
        expect(offTitle.isNotEmpty, isTrue);
        expect(offBody.isNotEmpty, isTrue);

        final (wellTitle, wellBody) = companionReplyNotificationText(
            const Prefs(discreetNotify: 'wellness'));
        expect('$wellTitle $wellBody', isNot(contains('Chat')));
        expect('$wellTitle $wellBody', isNot(contains('Obrolan')));

        final (minTitle, minBody) = companionReplyNotificationText(
            const Prefs(discreetNotify: 'minimal'));
        expect(minTitle, equals('Lunera ✦'));
        expect(minBody, isNotEmpty);
      }

      final payload = companionChatPayload('chat_abc_123');
      expect(parseCompanionChatPayload(payload), equals('chat_abc_123'));
      expect(parseCompanionChatPayload('not json'), isNull);
      expect(parseCompanionChatPayload('{"k":"snz","sid":"x"}'), isNull);

      await AppNotifier.handleNotificationResponse(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotification,
          payload: payload,
        ),
      );
      expect(AppNotifier.pendingCompanionChat.value, equals('chat_abc_123'));
      AppNotifier.pendingCompanionChat.value = null;

      final chatAndroid = AppNotifier.instance.companionChatDetails.android!;
      expect(chatAndroid.channelId, equals('companion_chat'));
      expect(chatAndroid.importance, equals(Importance.high));
      expect(
        chatAndroid.sound,
        equals(const RawResourceAndroidNotificationSound('lunera_chime')),
      );
    });

    test(
        'custom hydration times, daily check-in text, and quick notification actions work end-to-end',
        () async {
      SharedPreferences.setMockInitialValues({});
      AppNotifier.pendingCheckInStep.value = null;
      AppNotifier.pendingWorkoutNotifyAction.value = null;

      // Custom hydration time normalization (dedup, sort, invalid filter, fallback)
      expect(
        normalizeHydrationTimes(['21:00', '8:30', '08:30', 'bad', '14:15']),
        equals(['08:30', '14:15', '21:00']),
      );
      expect(normalizeHydrationTimes(const []), equals(defaultHydrationTimes));
      expect(normalizeClockTime('9:5'), equals('09:05'));
      expect(normalizeClockTime('invalid'), equals(defaultDailyCheckInTime));

      // Daily check-in discreet privacy copy
      for (final lang in ['en', 'id']) {
        L10n.notifier.value = lang;
        final (offT, offB) =
            dailyCheckInNotificationText(const Prefs(discreetNotify: 'off'));
        expect(offT.isNotEmpty && offB.isNotEmpty, isTrue);
        final (wellT, wellB) = dailyCheckInNotificationText(
            const Prefs(discreetNotify: 'wellness'));
        expect(wellT.isNotEmpty && wellB.isNotEmpty, isTrue);
        final (minT, minB) = dailyCheckInNotificationText(
            const Prefs(discreetNotify: 'minimal'));
        expect(minT, equals('Lunera ✦'));
        expect(minB.isNotEmpty, isTrue);
      }

      // High-importance channels & quick actions on Hydration, Workout, and Daily Check-In
      final hydroA = AppNotifier.instance.hydrationDetails.android!;
      expect(hydroA.importance, equals(Importance.high));
      expect(
        hydroA.actions?.map((a) => a.id).toList(),
        contains(logWaterCupActionId),
      );

      final workA = AppNotifier.instance.workoutDetails.android!;
      expect(workA.importance, equals(Importance.high));
      expect(
        workA.actions?.map((a) => a.id).toList(),
        containsAll([workoutStartActionId, workoutRestActionId]),
      );

      final checkInA = AppNotifier.instance.dailyCheckInDetails.android!;
      expect(checkInA.importance, equals(Importance.high));

      // Quick +1 Cup action increments today's SharedPreferences counter
      final prevWaterTick = AppNotifier.quickWaterLogged.value;
      await AppNotifier.handleNotificationResponse(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: logWaterCupActionId,
          payload: 'hydration_reminder',
        ),
      );
      expect(AppNotifier.quickWaterLogged.value, equals(prevWaterTick + 1));
      final sp = await SharedPreferences.getInstance();
      expect(sp.getInt('cmp_hydration_cups'), equals(1));

      // Hydration & Daily Check-In body taps route to step 1 and step 0
      await AppNotifier.handleNotificationResponse(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotification,
          payload: 'hydration_reminder',
        ),
      );
      expect(AppNotifier.pendingCheckInStep.value, equals(1));
      await AppNotifier.handleNotificationResponse(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotification,
          payload: 'daily_checkin_reminder',
        ),
      );
      expect(AppNotifier.pendingCheckInStep.value, equals(0));
      AppNotifier.pendingCheckInStep.value = null;

      // Workout Start & Rest today quick actions route and persist rest day
      await AppNotifier.handleNotificationResponse(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: workoutStartActionId,
          payload: 'workout_reminder',
        ),
      );
      expect(AppNotifier.pendingWorkoutNotifyAction.value, equals('start'));

      await AppNotifier.handleNotificationResponse(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: workoutRestActionId,
          payload: 'workout_reminder',
        ),
      );
      expect(AppNotifier.pendingWorkoutNotifyAction.value, equals('rest'));
      final rawWorkout = sp.getString('lunera_workout_v1');
      expect(rawWorkout, isNotNull);
      final decoded = (jsonDecode(rawWorkout!) as Map).cast<String, dynamic>();
      final profile = WorkoutProfile.from(
          'default', (decoded['profile'] as Map).cast<String, dynamic>());
      expect(profile.skippedDateIso, isNotNull);
      AppNotifier.pendingWorkoutNotifyAction.value = null;
    });

    test('resolveQuickDoseNotification binds previous-day pending slot and blocks already-logged or expired reminders', () {
      final today = DateTime.now();
      final yesterday = DateTime(today.year, today.month, today.day - 1, 8, 0);
      final tenDaysAgo = DateTime(today.year, today.month, today.day - 10, 8, 0);
      final dailyTherapy = Therapy(
        id: 't_daily',
        hormoneId: 'estradiol',
        name: 'Progynova',
        dose: 2,
        doseUnit: 'mg',
        start: DateTime(today.year, today.month, today.day - 20),
        kind: 'interval',
        everyDays: 1,
        times: const ['08:00'],
        route: 'oral',
      );
      final yesterdayKey =
          '${yesterday.year}-${yesterday.month.toString().padLeft(2, '0')}-${yesterday.day.toString().padLeft(2, '0')} 08:00';
      final oldKey =
          '${tenDaysAgo.year}-${tenDaysAgo.month.toString().padLeft(2, '0')}-${tenDaysAgo.day.toString().padLeft(2, '0')} 08:00';

      // Yesterday's pending notification binds specifically to yesterday's slot (not today)
      final openRes = resolveQuickDoseNotification(
        therapyId: 't_daily',
        targetSlotKey: yesterdayKey,
        therapies: [dailyTherapy],
        logs: const [],
        prefs: const Prefs(),
      );
      expect(openRes.kind, equals(QuickDoseResolutionKind.openSlot));
      expect(openRes.slot, isNotNull);
      expect(openRes.slot!.at.day, equals(yesterday.day));

      // Already logged slot returns alreadyLogged instead of opening a fresh DoseSheet
      final loggedRes = resolveQuickDoseNotification(
        therapyId: 't_daily',
        targetSlotKey: yesterdayKey,
        therapies: [dailyTherapy],
        logs: [
          DoseLog(
            id: 'log_y',
            therapyId: 't_daily',
            at: yesterday,
            slot: yesterdayKey,
          ),
        ],
        prefs: const Prefs(),
      );
      expect(loggedRes.kind, equals(QuickDoseResolutionKind.alreadyLogged));

      // Stale notification older than lookback returns expiredSlot
      final expiredRes = resolveQuickDoseNotification(
        therapyId: 't_daily',
        targetSlotKey: oldKey,
        therapies: [dailyTherapy],
        logs: const [],
        prefs: const Prefs(),
      );
      expect(expiredRes.kind, equals(QuickDoseResolutionKind.expiredSlot));

      // Unknown therapy returns missingTherapy
      final missingRes = resolveQuickDoseNotification(
        therapyId: 'unknown',
        targetSlotKey: yesterdayKey,
        therapies: [dailyTherapy],
        logs: const [],
        prefs: const Prefs(),
      );
      expect(missingRes.kind, equals(QuickDoseResolutionKind.missingTherapy));
    });
  });
}

