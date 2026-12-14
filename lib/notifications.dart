import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'models.dart';
import 'repo.dart';
import 'schedule.dart';
import 'l10n.dart';

String _verb(Therapy t) => switch (t.route) {
      'inj' => tr('Time for your injection'),
      'oral' || 'sublingual' || 'supp' => tr('Time to take your medication'),
      'patch' => tr('Time to change your patch'),
      _ => tr('Time for your medication'),
    };

/// Format judul & isi pengingat dosis sesuai mode privasi layar kunci.
(String, String) doseNotificationText(Therapy t, Prefs prefs,
    {String place = ''}) {
  if (prefs.discreetNotify == 'wellness') {
    return (
      tr('Routine Reminder ✦'),
      tr('Time for your daily hydration and wellness routine.')
    );
  }
  if (prefs.discreetNotify == 'minimal') {
    return ('Lunera ✦', tr('Gentle reminder.'));
  }
  return (
    '${_verb(t)}: ${t.name}',
    '${fmt(t.dose)} ${t.doseUnit}${place.isEmpty ? '' : ', ${tr('site: {0}', [
            tr(place)
          ])}'}',
  );
}

/// Format judul & isi pengingat stok menipis sesuai mode privasi layar kunci.
(String, String) lowSupplyNotificationText(Supply s, Prefs prefs) {
  if (prefs.discreetNotify == 'wellness') {
    return (
      tr('Routine Supplies ✦'),
      tr('One of your daily wellness essentials is running low.')
    );
  }
  if (prefs.discreetNotify == 'minimal') {
    return ('Lunera ✦', tr('Gentle reminder.'));
  }
  return (
    tr('Running low'),
    s.generic
        ? tr('{0}: {1} left', [s.name, fmt(s.qty)])
        : tr('{0}: {1} {1?dose|doses} left', [s.name, s.doses]),
  );
}

/// Format judul & isi pengingat masa simpan / kedaluwarsa sesuai mode privasi layar kunci.
(String, String) expiryNotificationText(Supply s, int leadDays, Prefs prefs) {
  if (prefs.discreetNotify == 'wellness') {
    return (
      tr('Routine Supplies ✦'),
      tr('Check the shelf-life of your daily wellness essentials.')
    );
  }
  if (prefs.discreetNotify == 'minimal') {
    return ('Lunera ✦', tr('Gentle reminder.'));
  }
  return (
    leadDays == 0
        ? tr('Medication expires today')
        : tr('Medication expiring soon'),
    leadDays == 0
        ? s.name
        : tr('{0}: {1} {1?day|days} left', [s.name, leadDays]),
  );
}

/// Format judul & isi pengingat cek lab trough sesuai mode privasi layar kunci.
(String, String) troughLabNotificationText(Slot slot, Prefs prefs) {
  if (prefs.discreetNotify == 'wellness') {
    return (
      tr('Health & Lab Timing ✦'),
      tr('Upcoming schedule check-in reminder.')
    );
  }
  if (prefs.discreetNotify == 'minimal') {
    return ('Lunera ✦', tr('Gentle reminder.'));
  }
  final hhmm =
      '${slot.at.hour.toString().padLeft(2, '0')}:${slot.at.minute.toString().padLeft(2, '0')}';
  return (
    tr('Trough bloodwork window'),
    tr('Consider bloodwork before taking {0} at {1}.', [slot.t.name, hhmm]),
  );
}

/// Format gentle, guilt-free workout reminder copy respecting lockscreen privacy mode.
(String, String) workoutNotificationText(WorkoutProfile profile, Prefs prefs) {
  if (prefs.discreetNotify == 'minimal') {
    return ('Lunera ✦', tr('Gentle reminder.'));
  }
  if (prefs.discreetNotify == 'wellness') {
    return (
      tr('Movement Window ✦'),
      tr('Got 15 minutes? Your gentle session is ready whenever you are.'),
    );
  }
  return (
    tr('Lunera Personal Coach ✦'),
    tr(
      'Got 15 minutes around {0}? Your gentle HRT-friendly session is ready.',
      [profile.reminderTime],
    ),
  );
}

/// Format gentle hydration reminder copy respecting lockscreen privacy mode.
(String, String) hydrationNotificationText(Prefs prefs) {
  if (prefs.discreetNotify == 'minimal') {
    return ('Lunera ✦', tr('Gentle reminder.'));
  }
  return ('Lunera 💧', tr('Time for a gentle sip of water. Stay hydrated!'));
}

/// Format gentle evening daily check-in reminder copy respecting lockscreen privacy mode.
(String, String) dailyCheckInNotificationText(Prefs prefs) {
  if (prefs.discreetNotify == 'minimal') {
    return ('Lunera ✦', tr('Gentle reminder.'));
  }
  if (prefs.discreetNotify == 'wellness') {
    return (
      tr('Evening Check-in ✦'),
      tr('Take a calm minute to check in with yourself today.'),
    );
  }
  return (
    tr('Daily Check-in ✦'),
    tr('How did today feel? Log your mood, hydration, or a quick breath.'),
  );
}

const List<String> defaultHydrationTimes = ['10:00', '14:00', '18:00', '21:00'];
const String defaultDailyCheckInTime = '20:30';

/// Validates, deduplicates, and chronologically sorts custom `HH:mm` reminder times.
List<String> normalizeHydrationTimes(Iterable<String> raw) {
  final seen = <int, String>{};
  for (final item in raw) {
    final parts = item.trim().split(':');
    if (parts.length != 2) continue;
    final h = int.tryParse(parts[0].trim());
    final m = int.tryParse(parts[1].trim());
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) continue;
    final key = h * 60 + m;
    seen[key] =
        '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }
  if (seen.isEmpty) return List<String>.from(defaultHydrationTimes);
  final sortedKeys = seen.keys.toList()..sort();
  return [for (final k in sortedKeys.take(8)) seen[k]!];
}

/// Normalizes a single `HH:mm` time string, falling back to [fallback].
String normalizeClockTime(String? raw, {String fallback = defaultDailyCheckInTime}) {
  if (raw == null || raw.trim().isEmpty) return fallback;
  final parts = raw.trim().split(':');
  if (parts.length != 2) return fallback;
  final h = int.tryParse(parts[0].trim());
  final m = int.tryParse(parts[1].trim());
  if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
    return fallback;
  }
  return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
}

/// Format Moonlight Chat reply notification copy respecting lockscreen privacy mode.
/// Never leaks raw conversation text on the lockscreen.
(String, String) companionReplyNotificationText(Prefs prefs) {
  if (prefs.discreetNotify == 'minimal') {
    return ('Lunera ✦', tr('Gentle reminder.'));
  }
  if (prefs.discreetNotify == 'wellness') {
    return (
      tr('Daily Reflection ✦'),
      tr('Your quiet reflection note is ready to read.'),
    );
  }
  return (
    tr('Chatroom ✦'),
    tr('Your companion has replied. Tap to read.'),
  );
}

const _chatPayloadTag = 'chat';

String companionChatPayload(String sessionId) => jsonEncode({
      'k': _chatPayloadTag,
      'sid': sessionId,
    });

String? parseCompanionChatPayload(String? payload) {
  if (payload == null || payload.isEmpty) return null;
  try {
    final m = jsonDecode(payload);
    if (m is! Map<String, dynamic> || m['k'] != _chatPayloadTag) return null;
    final sid = (m['sid'] as String?)?.trim();
    return (sid != null && sid.isNotEmpty) ? sid : null;
  } catch (_) {
    return null;
  }
}

const _luneraSound = RawResourceAndroidNotificationSound('lunera_chime');
const _snoozeTag = 'snz';
const markTakenActionId = 'mark_taken';
const dismissDoseActionId = 'dismiss_dose';
const logWaterCupActionId = 'log_water_cup';
const workoutStartActionId = 'workout_start';
const workoutRestActionId = 'workout_rest';
const _snooze15Action = 'snooze_15';
const _snooze30Action = 'snooze_30';
const _doseCategory = 'dose_actions';
const _workoutCategory = 'workout_actions';
const _hydrationCategory = 'hydration_actions';

String snoozePayload({
  required String therapyId,
  required String slot,
  required String title,
  required String body,
  bool isInjection = false,
  String? discreetMode,
}) =>
    jsonEncode({
      'k': _snoozeTag,
      'tid': therapyId,
      'slot': slot,
      'title': title,
      'body': body,
      if (isInjection) 'inj': true,
      if (discreetMode != null) 'dm': discreetMode,
    });

Map<String, dynamic>? parseSnoozePayload(String? payload) {
  if (payload == null || payload.isEmpty) return null;
  try {
    final m = jsonDecode(payload);
    if (m is! Map<String, dynamic> || m['k'] != _snoozeTag) return null;
    if (m['tid'] is! String ||
        m['slot'] is! String ||
        m['title'] is! String ||
        m['body'] is! String) {
      return null;
    }
    return m;
  } catch (_) {
    return null;
  }
}

int? snoozeMinutes(String? actionId) => switch (actionId) {
      _snooze15Action => 15,
      _snooze30Action => 30,
      _ => null,
    };

bool isQuickLogResponse(String? actionId) =>
    actionId == markTakenActionId || actionId == null || actionId.isEmpty;

/// Result of resolving a tapped dose notification against current schedules & logs.
enum QuickDoseResolutionKind {
  openSlot,
  alreadyLogged,
  expiredSlot,
  missingTherapy,
}

class QuickDoseResolution {
  const QuickDoseResolution(
    this.kind, {
    this.therapy,
    this.slot,
    this.existingLog,
  });

  final QuickDoseResolutionKind kind;
  final Therapy? therapy;
  final Slot? slot;
  final DoseLog? existingLog;
}

DateTime? _parseSlotKeyDate(String key) {
  final parts = key.trim().split(' ');
  if (parts.isEmpty) return null;
  final d = parts.first.split('-');
  if (d.length != 3) return null;
  final y = int.tryParse(d[0]), m = int.tryParse(d[1]), day = int.tryParse(d[2]);
  if (y == null || m == null || day == null) return null;
  return DateTime(y, m, day);
}

/// Resolves a tapped dose reminder `(therapyId, targetSlotKey)` so stale or
/// already-logged notifications from previous days never double-log today's slot.
QuickDoseResolution resolveQuickDoseNotification({
  required String therapyId,
  required String targetSlotKey,
  required List<Therapy> therapies,
  required List<DoseLog> logs,
  required Prefs prefs,
}) {
  final therapy = therapies.where((t) => t.id == therapyId).firstOrNull;
  if (therapy == null) {
    return const QuickDoseResolution(QuickDoseResolutionKind.missingTherapy);
  }

  final targetDay = _parseSlotKeyDate(targetSlotKey);
  final existing = logs.where((l) {
    if (l.therapyId != therapy.id) return false;
    if (l.slot == targetSlotKey) return true;
    if (l.slot == null &&
        targetDay != null &&
        therapy.times.length <= 1 &&
        sameDay(l.at, targetDay)) {
      return true;
    }
    return false;
  }).firstOrNull;
  if (existing != null) {
    return QuickDoseResolution(
      QuickDoseResolutionKind.alreadyLogged,
      therapy: therapy,
      existingLog: existing,
    );
  }

  final slots = buildSlots([therapy], logs, prefs, back: 7, ahead: 2);
  final matchingSlot = slots
      .where((s) => slotKey(s.at) == targetSlotKey && s.pending)
      .firstOrNull;
  if (matchingSlot != null) {
    return QuickDoseResolution(
      QuickDoseResolutionKind.openSlot,
      therapy: therapy,
      slot: matchingSlot,
    );
  }

  return QuickDoseResolution(
    QuickDoseResolutionKind.expiredSlot,
    therapy: therapy,
  );
}

bool keepSnooze(
  String? payload,
  Set<String> pendingKeys, {
  String? discreetMode,
}) {
  final p = parseSnoozePayload(payload);
  if (p == null || !pendingKeys.contains('${p['tid']}|${p['slot']}')) {
    return false;
  }
  if (discreetMode != null) {
    final payloadMode = p['dm'] as String?;
    if (payloadMode != discreetMode) return false;
  }
  return true;
}

NotificationDetails buildDoseNotificationDetails({
  bool withActions = true,
  bool ongoing = false,
}) =>
    NotificationDetails(
      android: AndroidNotificationDetails(
        'doses',
        tr('Dose reminders'),
        channelDescription: tr('Medication and injection schedule reminders'),
        importance: Importance.max,
        priority: Priority.max,
        visibility: NotificationVisibility.private,
        sound: _luneraSound,
        playSound: true,
        ongoing: ongoing,
        autoCancel: !ongoing,
        actions: withActions
            ? [
                AndroidNotificationAction(
                  markTakenActionId,
                  tr('Mark taken'),
                  showsUserInterface: true,
                  cancelNotification: true,
                ),
                AndroidNotificationAction(
                  _snooze15Action,
                  tr('Snooze 15 min'),
                  showsUserInterface: false,
                  cancelNotification: true,
                ),
                if (ongoing)
                  AndroidNotificationAction(
                    dismissDoseActionId,
                    '✕ ${tr('Dismiss')}',
                    showsUserInterface: false,
                    cancelNotification: true,
                  )
                else
                  AndroidNotificationAction(
                    _snooze30Action,
                    tr('Snooze 30 min'),
                    showsUserInterface: false,
                    cancelNotification: true,
                  ),
              ]
            : null,
      ),
      iOS: DarwinNotificationDetails(
        categoryIdentifier: withActions ? _doseCategory : null,
        interruptionLevel: InterruptionLevel.timeSensitive,
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse response) {
  if (response.actionId == dismissDoseActionId) {
    final id = response.id;
    if (id != null) {
      FlutterLocalNotificationsPlugin().cancel(id: id);
    }
    return;
  }
  if (response.actionId == logWaterCupActionId) {
    AppNotifier.logQuickWaterCup();
    return;
  }
  if (response.actionId == workoutRestActionId) {
    AppNotifier.markWorkoutRestTodayLocal();
    return;
  }
  AppNotifier.snoozeFromResponse(response);
}

/// Pengingat dosis lewat notifikasi lokal (Android dan iOS). Dijadwalkan ulang
/// setiap terapi, catatan, atau pengaturan berubah, jadi tetap muncul saat offline.
class AppNotifier {
  AppNotifier._();
  static final instance = AppNotifier._();

  /// Holds a pending `(therapyId, slotKey)` triggered by tapping a dose
  /// notification or its "Mark taken" action so the foreground shell opens
  /// the confirmation sheet safely behind LockGate.
  static final pendingQuickDose = ValueNotifier<(String, String)?>(null);

  /// Holds a pending Moonlight Chat `sessionId` triggered by tapping an AI
  /// reply notification so the foreground shell opens the right chat safely
  /// behind LockGate.
  static final pendingCompanionChat = ValueNotifier<String?>(null);

  /// Holds a pending Daily Check-In step (`0` = mood/reflection, `1` = hydration)
  /// triggered by tapping a Daily Check-In or Hydration notification.
  static final pendingCheckInStep = ValueNotifier<int?>(null);

  /// Holds a pending Movement Coach notification action (`'coach'`, `'start'`, or `'rest'`).
  static final pendingWorkoutNotifyAction = ValueNotifier<String?>(null);

  /// Incremented when the user taps "+1 Cup" from a Hydration notification in foreground.
  static final quickWaterLogged = ValueNotifier<int>(0);

  /// Clears in-memory pending notification routes on sign-out.
  static void clearPendingState() {
    pendingQuickDose.value = null;
    pendingCompanionChat.value = null;
    pendingCheckInStep.value = null;
    pendingWorkoutNotifyAction.value = null;
  }

  /// Clears locally stored notification schedules/preferences on sign-out.
  static Future<void> clearLocalReminderPrefs() async {
    try {
      final sp = await SharedPreferences.getInstance();
      for (final k in const [
        _troughReminderPrefKey,
        _troughReminderModePrefKey,
        _hydrationPrefKey,
        _hydrationTimesPrefKey,
        _dailyCheckInPrefKey,
        _dailyCheckInTimePrefKey,
      ]) {
        await sp.remove(k);
      }
    } catch (_) {}
  }

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  Future<void> _chain = Future.value();

  bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
  IOSFlutterLocalNotificationsPlugin? get _ios =>
      _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();

  /// Increments today's hydration water cup counter directly in SharedPreferences
  /// (safe to call from foreground or background notification quick actions).
  static Future<int> logQuickWaterCup({DateTime? now}) async {
    try {
      final sp = await SharedPreferences.getInstance();
      final refNow = now ?? DateTime.now();
      final todayStr =
          '${refNow.year.toString().padLeft(4, '0')}-${refNow.month.toString().padLeft(2, '0')}-${refNow.day.toString().padLeft(2, '0')}';
      final current = sp.getString('cmp_hydration_date') == todayStr
          ? (sp.getInt('cmp_hydration_cups') ?? 0)
          : 0;
      final next = current + 1;
      await sp.setString('cmp_hydration_date', todayStr);
      await sp.setInt('cmp_hydration_cups', next);
      return next;
    } catch (_) {
      return 0;
    }
  }

  /// Marks today as a guilt-free Movement Coach rest day directly in local storage
  /// when tapped from a Workout notification quick action.
  static Future<void> markWorkoutRestTodayLocal({DateTime? now}) async {
    try {
      final sp = await SharedPreferences.getInstance();
      final refNow = now ?? DateTime.now();
      final todayIso =
          '${refNow.year.toString().padLeft(4, '0')}-${refNow.month.toString().padLeft(2, '0')}-${refNow.day.toString().padLeft(2, '0')}';
      final workoutKeys = [
        for (final k in sp.getKeys())
          if (k == 'lunera_workout_v1' || k.startsWith('lunera_workout_v1_')) k,
      ];
      if (workoutKeys.isEmpty) {
        workoutKeys.add('lunera_workout_v1');
      }
      for (final key in workoutKeys) {
        final raw = sp.getString(key);
        final decoded = (raw != null && raw.isNotEmpty)
            ? Map<String, dynamic>.from(jsonDecode(raw) as Map)
            : <String, dynamic>{};
        final rawProfile = decoded['profile'];
        final profile = rawProfile is Map
            ? WorkoutProfile.from('default', rawProfile.cast<String, dynamic>())
            : const WorkoutProfile();
        decoded['profile'] =
            profile.copyWith(skippedDateIso: todayIso).toMap();
        await sp.setString(key, jsonEncode(decoded));
      }
    } catch (_) {}
  }

  /// Handles foreground notification responses (dismiss, snooze, Mark taken,
  /// Hydration quick log, Workout actions, Daily Check-In, and Moonlight Chat).
  static Future<void> handleNotificationResponse(NotificationResponse r) async {
    if (r.actionId == dismissDoseActionId) {
      final id = r.id;
      if (id != null) {
        try {
          await FlutterLocalNotificationsPlugin().cancel(id: id);
        } catch (_) {}
      }
      return;
    }
    if (r.actionId == logWaterCupActionId) {
      await logQuickWaterCup();
      quickWaterLogged.value++;
      return;
    }
    if (r.actionId == workoutRestActionId) {
      await markWorkoutRestTodayLocal();
      pendingWorkoutNotifyAction.value = 'rest';
      return;
    }
    if (r.actionId == workoutStartActionId) {
      pendingWorkoutNotifyAction.value = 'start';
      return;
    }
    if (snoozeMinutes(r.actionId) != null) {
      await snoozeFromResponse(r);
      return;
    }
    if (isQuickLogResponse(r.actionId)) {
      if (r.payload == _hydrationPayload) {
        pendingCheckInStep.value = 1;
        return;
      }
      if (r.payload == _dailyCheckInPayload) {
        pendingCheckInStep.value = 0;
        return;
      }
      if (r.payload == _workoutPayload) {
        pendingWorkoutNotifyAction.value = 'coach';
        return;
      }
      final chatSid = parseCompanionChatPayload(r.payload);
      if (chatSid != null) {
        pendingCompanionChat.value = chatSid;
        return;
      }
      final p = parseSnoozePayload(r.payload);
      if (p != null) {
        pendingQuickDose.value = (p['tid'] as String, p['slot'] as String);
      }
    }
  }

  static Future<void> _configureLocalTimezone() async {
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
      return;
    } catch (_) {}
    try {
      final offset = DateTime.now().timeZoneOffset;
      for (final loc in tz.timeZoneDatabase.locations.values) {
        if (loc.currentTimeZone.offset == offset) {
          tz.setLocalLocation(loc);
          return;
        }
      }
    } catch (_) {}
    tz.setLocalLocation(tz.UTC);
  }

  static Future<void> snoozeFromResponse(NotificationResponse r) async {
    final m = snoozeMinutes(r.actionId);
    final p = parseSnoozePayload(r.payload);
    if (m == null || p == null) return;
    try {
      await _configureLocalTimezone();
      final plugin = FlutterLocalNotificationsPlugin();
      final exact = (await plugin
              .resolvePlatformSpecificImplementation<
                  AndroidFlutterLocalNotificationsPlugin>()
              ?.canScheduleExactNotifications()) ??
          false;
      final mode = exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle;
      final id = ('${p['tid']}|${p['slot']}|$_snoozeTag').hashCode & 0x7fffffff;
      await plugin.zonedSchedule(
        id: id,
        title: p['title'] as String,
        body: p['body'] as String,
        scheduledDate: tz.TZDateTime.now(tz.local).add(Duration(minutes: m)),
        notificationDetails: buildDoseNotificationDetails(
          withActions: true,
          ongoing: p['inj'] == true,
        ),
        androidScheduleMode: mode,
        payload: r.payload,
      );
    } catch (e) {
      debugPrint('Snooze failed: $e');
    }
  }

  Future<void> init() async {
    if (_ready || !supported) return;
    await _configureLocalTimezone();
    await _plugin.initialize(
      settings: InitializationSettings(
        android: const AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
          notificationCategories: [
            DarwinNotificationCategory(
              _doseCategory,
              actions: [
                DarwinNotificationAction.plain(
                  markTakenActionId,
                  tr('Mark taken'),
                  options: {DarwinNotificationActionOption.foreground},
                ),
                DarwinNotificationAction.plain(
                  _snooze15Action,
                  tr('Snooze 15 min'),
                ),
                DarwinNotificationAction.plain(
                  _snooze30Action,
                  tr('Snooze 30 min'),
                ),
              ],
            ),
            DarwinNotificationCategory(
              _workoutCategory,
              actions: [
                DarwinNotificationAction.plain(
                  workoutStartActionId,
                  tr('Start'),
                  options: {DarwinNotificationActionOption.foreground},
                ),
                DarwinNotificationAction.plain(
                  workoutRestActionId,
                  tr('Rest today'),
                ),
              ],
            ),
            DarwinNotificationCategory(
              _hydrationCategory,
              actions: [
                DarwinNotificationAction.plain(
                  logWaterCupActionId,
                  tr('+1 Cup'),
                ),
              ],
            ),
          ],
        ),
      ),
      onDidReceiveNotificationResponse: handleNotificationResponse,
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );
    try {
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp == true &&
          launch?.notificationResponse != null) {
        await handleNotificationResponse(launch!.notificationResponse!);
      }
    } catch (_) {}
    _ready = true;
  }

  NotificationDetails get _details => buildDoseNotificationDetails(withActions: false);

  Future<bool> requestPermission() async {
    if (!supported) return false;
    await init();
    final a = _android;
    if (a != null) {
      final ok = await a.requestNotificationsPermission();
      await a.requestExactAlarmsPermission();
      return ok ?? false;
    }
    return await _ios?.requestPermissions(
            alert: true, badge: true, sound: true) ??
        false;
  }

  Future<bool> _canExact() async =>
      (await _android?.canScheduleExactNotifications()) ?? false;

  int _id(Therapy t, DateTime at) =>
      '${t.id}|${slotKey(at)}'.hashCode & 0x7fffffff;

  Future<void> test([Prefs? prefs]) async {
    if (!supported) return;
    await init();
    String title = 'Lunera';
    String body = tr('Reminder notifications are working.');
    if (prefs?.discreetNotify == 'wellness') {
      title = tr('Routine Reminder ✦');
      body = tr('Time for your daily hydration and wellness routine.');
    } else if (prefs?.discreetNotify == 'minimal') {
      title = 'Lunera ✦';
      body = tr('Gentle reminder.');
    }
    await _plugin.show(
        id: 1, title: title, body: body, notificationDetails: _details);
  }

  static const _troughReminderPrefKey = 'labs.trough_reminder_at';
  static const _troughReminderModePrefKey = 'labs.trough_reminder_discreet';
  static const _troughPayload = 'trough_lab';
  static const _workoutPayload = 'workout_reminder';
  static const _hydrationPrefKey = 'hydration_notify_enabled';
  static const _hydrationTimesPrefKey = 'hydration_notify_times_v1';
  static const _hydrationPayload = 'hydration_reminder';
  static const _dailyCheckInPrefKey = 'daily_checkin_notify_enabled';
  static const _dailyCheckInTimePrefKey = 'daily_checkin_notify_time_v1';
  static const _dailyCheckInPayload = 'daily_checkin_reminder';
  static int get _troughReminderId =>
      'trough_lab_reminder'.hashCode & 0x7fffffff;

  NotificationDetails get workoutDetails => NotificationDetails(
        android: AndroidNotificationDetails(
          'workout_coach',
          tr('Movement Coach reminders'),
          channelDescription:
              tr('Gentle optional movement reminders in your comfort window'),
          importance: Importance.high,
          priority: Priority.high,
          visibility: NotificationVisibility.private,
          sound: _luneraSound,
          playSound: true,
          ongoing: false,
          autoCancel: true,
          actions: [
            AndroidNotificationAction(
              workoutStartActionId,
              tr('Start'),
              showsUserInterface: true,
              cancelNotification: true,
            ),
            AndroidNotificationAction(
              workoutRestActionId,
              tr('Rest today'),
              showsUserInterface: false,
              cancelNotification: true,
            ),
          ],
        ),
        iOS: const DarwinNotificationDetails(
          categoryIdentifier: _workoutCategory,
          interruptionLevel: InterruptionLevel.active,
          presentAlert: true,
          presentBadge: false,
          presentSound: true,
        ),
      );

  NotificationDetails get hydrationDetails => NotificationDetails(
        android: AndroidNotificationDetails(
          'hydration',
          tr('Hydration reminders'),
          channelDescription: tr('Gentle daily water check-in reminders'),
          importance: Importance.high,
          priority: Priority.high,
          visibility: NotificationVisibility.private,
          sound: _luneraSound,
          playSound: true,
          ongoing: false,
          autoCancel: true,
          actions: [
            AndroidNotificationAction(
              logWaterCupActionId,
              tr('+1 Cup'),
              showsUserInterface: false,
              cancelNotification: true,
            ),
          ],
        ),
        iOS: const DarwinNotificationDetails(
          categoryIdentifier: _hydrationCategory,
          interruptionLevel: InterruptionLevel.active,
          presentAlert: true,
          presentBadge: false,
          presentSound: true,
        ),
      );

  NotificationDetails get dailyCheckInDetails => NotificationDetails(
        android: AndroidNotificationDetails(
          'daily_checkin',
          tr('Daily check-in reminders'),
          channelDescription:
              tr('Gentle evening check-in reminders for mood and reflection'),
          importance: Importance.high,
          priority: Priority.high,
          visibility: NotificationVisibility.private,
          sound: _luneraSound,
          playSound: true,
          ongoing: false,
          autoCancel: true,
        ),
        iOS: const DarwinNotificationDetails(
          interruptionLevel: InterruptionLevel.active,
          presentAlert: true,
          presentBadge: false,
          presentSound: true,
        ),
      );

  NotificationDetails get companionChatDetails => NotificationDetails(
        android: AndroidNotificationDetails(
          'companion_chat',
          tr('Chatroom replies'),
          channelDescription: tr(
              'Notifies you when your companion finishes replying while you are away'),
          importance: Importance.high,
          priority: Priority.high,
          visibility: NotificationVisibility.private,
          sound: _luneraSound,
          playSound: true,
          ongoing: false,
          autoCancel: true,
        ),
        iOS: const DarwinNotificationDetails(
          interruptionLevel: InterruptionLevel.active,
          presentAlert: true,
          presentBadge: false,
          presentSound: true,
        ),
      );

  static int get _companionReplyNotifId =>
      'companion_chat_reply'.hashCode & 0x7fffffff;

  /// Shows a discreet local notification when Moonlight Chat finishes replying
  /// while the user has left the chat page or minimized the app.
  Future<void> showCompanionReplyNotification({
    required String sessionId,
    required Prefs prefs,
  }) async {
    if (!supported || !prefs.notify) return;
    try {
      await init();
      final (title, body) = companionReplyNotificationText(prefs);
      await _plugin.show(
        id: _companionReplyNotifId,
        title: title,
        body: body,
        notificationDetails: companionChatDetails,
        payload: companionChatPayload(sessionId),
      );
    } catch (e) {
      debugPrint('Failed to show companion reply notification: $e');
    }
  }

  Future<bool> isHydrationReminderEnabled() async {
    final sp = await SharedPreferences.getInstance();
    return sp.getBool(_hydrationPrefKey) ?? false;
  }

  Future<List<String>> getHydrationReminderTimes() async {
    final sp = await SharedPreferences.getInstance();
    final stored = sp.getStringList(_hydrationTimesPrefKey);
    if (stored == null || stored.isEmpty) {
      return List<String>.from(defaultHydrationTimes);
    }
    return normalizeHydrationTimes(stored);
  }

  Future<void> setHydrationReminderTimes(
      List<String> times, Prefs prefs) async {
    final sp = await SharedPreferences.getInstance();
    final clean = normalizeHydrationTimes(times);
    await sp.setStringList(_hydrationTimesPrefKey, clean);
    await syncHydrationReminders(prefs);
  }

  Future<void> setHydrationReminderEnabled(bool enabled, Prefs prefs) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setBool(_hydrationPrefKey, enabled);
    await syncHydrationReminders(prefs);
  }

  Future<void> syncHydrationReminders(Prefs prefs, {DateTime? now}) async {
    if (!supported) return;
    await init();
    for (final req in await _plugin.pendingNotificationRequests()) {
      if (req.payload == _hydrationPayload) {
        await _plugin.cancel(id: req.id);
      }
    }
    final enabled = await isHydrationReminderEnabled();
    if (!enabled) return;

    final refNow = now ?? DateTime.now();
    final mode = await _canExact()
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
    final (title, body) = hydrationNotificationText(prefs);
    final times = await getHydrationReminderTimes();

    for (var d = 0; d < 7; d++) {
      for (final slot in times) {
        final parts = slot.split(':');
        final h = int.parse(parts[0]);
        final m = int.parse(parts[1]);
        final at = DateTime(refNow.year, refNow.month, refNow.day + d, h, m);
        if (!at.isAfter(refNow)) continue;
        final dateIso =
            '${at.year.toString().padLeft(4, '0')}-${at.month.toString().padLeft(2, '0')}-${at.day.toString().padLeft(2, '0')}';
        final id = 'hydration|$dateIso|$slot'.hashCode & 0x7fffffff;
        await _plugin.zonedSchedule(
          id: id,
          title: title,
          body: body,
          scheduledDate: tz.TZDateTime(
              tz.local, at.year, at.month, at.day, at.hour, at.minute),
          notificationDetails: hydrationDetails,
          androidScheduleMode: mode,
          payload: _hydrationPayload,
        );
      }
    }
  }

  Future<bool> isDailyCheckInReminderEnabled() async {
    final sp = await SharedPreferences.getInstance();
    return sp.getBool(_dailyCheckInPrefKey) ?? false;
  }

  Future<String> getDailyCheckInReminderTime() async {
    final sp = await SharedPreferences.getInstance();
    return normalizeClockTime(sp.getString(_dailyCheckInTimePrefKey));
  }

  Future<void> setDailyCheckInReminderEnabled(
      bool enabled, Prefs prefs) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setBool(_dailyCheckInPrefKey, enabled);
    await syncDailyCheckInReminders(prefs);
  }

  Future<void> setDailyCheckInReminderTime(String hhmm, Prefs prefs) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_dailyCheckInTimePrefKey, normalizeClockTime(hhmm));
    await syncDailyCheckInReminders(prefs);
  }

  Future<void> syncDailyCheckInReminders(Prefs prefs, {DateTime? now}) async {
    if (!supported) return;
    await init();
    for (final req in await _plugin.pendingNotificationRequests()) {
      if (req.payload == _dailyCheckInPayload) {
        await _plugin.cancel(id: req.id);
      }
    }
    final enabled = await isDailyCheckInReminderEnabled();
    if (!enabled) return;

    final refNow = now ?? DateTime.now();
    final timeStr = await getDailyCheckInReminderTime();
    final parts = timeStr.split(':');
    final h = int.parse(parts[0]);
    final m = int.parse(parts[1]);
    final mode = await _canExact()
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
    final (title, body) = dailyCheckInNotificationText(prefs);

    for (var d = 0; d < 14; d++) {
      final at = DateTime(refNow.year, refNow.month, refNow.day + d, h, m);
      if (!at.isAfter(refNow)) continue;
      final dateIso =
          '${at.year.toString().padLeft(4, '0')}-${at.month.toString().padLeft(2, '0')}-${at.day.toString().padLeft(2, '0')}';
      final id = 'daily_checkin|$dateIso'.hashCode & 0x7fffffff;
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: tz.TZDateTime(
            tz.local, at.year, at.month, at.day, at.hour, at.minute),
        notificationDetails: dailyCheckInDetails,
        androidScheduleMode: mode,
        payload: _dailyCheckInPayload,
      );
    }
  }

  /// Schedules or cancels optional guilt-free workout reminders independently
  /// from the critical medication `doses` channel.
  Future<void> syncWorkoutReminders(
    WorkoutProfile profile,
    Prefs prefs, {
    DateTime? now,
  }) async {
    if (!supported) return;
    await init();
    for (final req in await _plugin.pendingNotificationRequests()) {
      if (req.payload == _workoutPayload) {
        await _plugin.cancel(id: req.id);
      }
    }
    if (!profile.notifyWorkout || profile.weekdays.isEmpty) return;

    final refNow = now ?? DateTime.now();
    final parts = profile.reminderTime.split(':');
    final hour = parts.length == 2 ? (int.tryParse(parts[0]) ?? 18).clamp(0, 23) : 18;
    final minute = parts.length == 2 ? (int.tryParse(parts[1]) ?? 0).clamp(0, 59) : 0;
    final mode = await _canExact()
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
    final (title, body) = workoutNotificationText(profile, prefs);

    for (var d = 0; d < 14; d++) {
      final candidate =
          DateTime(refNow.year, refNow.month, refNow.day + d, hour, minute);
      if (!candidate.isAfter(refNow)) continue;
      if (!profile.weekdays.contains(candidate.weekday)) continue;
      final candidateIso =
          '${candidate.year.toString().padLeft(4, '0')}-${candidate.month.toString().padLeft(2, '0')}-${candidate.day.toString().padLeft(2, '0')}';
      if (profile.skippedDateIso == candidateIso) continue;
      final id = 'workout|$candidateIso'.hashCode & 0x7fffffff;
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: tz.TZDateTime(tz.local, candidate.year, candidate.month,
            candidate.day, candidate.hour, candidate.minute),
        notificationDetails: workoutDetails,
        androidScheduleMode: mode,
        payload: _workoutPayload,
      );
    }
  }

  /// Returns the currently scheduled future trough bloodwork reminder time, if any.
  Future<DateTime?> getScheduledTroughReminder({DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_troughReminderPrefKey);
    if (raw == null || raw.isEmpty) return null;
    final at = DateTime.tryParse(raw);
    final refNow = now ?? DateTime.now();
    if (at == null || !at.isAfter(refNow)) {
      await prefs.remove(_troughReminderPrefKey);
      return null;
    }
    return at;
  }

  /// Schedules a one-shot trough bloodwork reminder 2 hours before [slot] (or 15 min
  /// prior if <2h remain while [slot] is still in the future). Returns null if past.
  Future<DateTime?> scheduleTroughLabReminder({
    required Slot slot,
    required Prefs prefs,
    DateTime? now,
  }) async {
    final refNow = now ?? DateTime.now();
    var alertAt = slot.at.subtract(const Duration(hours: 2));
    if (!alertAt.isAfter(refNow)) {
      alertAt = slot.at.subtract(const Duration(minutes: 15));
      if (!alertAt.isAfter(refNow)) return null;
    }
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_troughReminderPrefKey, alertAt.toIso8601String());
    await sp.setString(_troughReminderModePrefKey, prefs.discreetNotify);

    if (supported) {
      try {
        await init();
        final mode = await _canExact()
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle;
        final (title, body) = troughLabNotificationText(slot, prefs);
        await _plugin.zonedSchedule(
          id: _troughReminderId,
          title: title,
          body: body,
          scheduledDate: tz.TZDateTime(tz.local, alertAt.year, alertAt.month,
              alertAt.day, alertAt.hour, alertAt.minute),
          notificationDetails: _details,
          androidScheduleMode: mode,
          payload: _troughPayload,
        );
      } catch (e) {
        debugPrint('Failed to schedule trough lab reminder: $e');
      }
    }
    return alertAt;
  }

  /// Cancels any active or stored trough bloodwork reminder.
  Future<void> cancelTroughLabReminder() async {
    final sp = await SharedPreferences.getInstance();
    await sp.remove(_troughReminderPrefKey);
    await sp.remove(_troughReminderModePrefKey);
    if (!supported) return;
    try {
      await init();
      await _plugin.cancel(id: _troughReminderId);
    } catch (_) {}
  }

  Future<void> cancelAll() async {
    if (!supported) return;
    await init();
    await _plugin.cancelAll();
  }

  /// Jadwalkan ulang semua pengingat (diserialkan agar tidak saling menimpa).
  Future<void> sync(
    List<Therapy> ths,
    List<DoseLog> logs,
    List<Supply> supplies,
    Prefs prefs, {
    String? uid,
  }) {
    _chain = _chain
        .then((_) => _sync(ths, logs, supplies, prefs, uid: uid))
        .catchError((Object e) {
      debugPrint(tr('Failed to schedule notifications: {0}', [e]));
    });
    return _chain;
  }

  Future<WorkoutProfile?> _loadStoredWorkoutProfile(String? uid) async {
    try {
      final sp = await SharedPreferences.getInstance();
      final scoped = (uid != null && uid.trim().isNotEmpty)
          ? 'lunera_workout_v1_${uid.trim()}'
          : null;
      final raw =
          (scoped != null ? sp.getString(scoped) : null) ??
              sp.getString('lunera_workout_v1');
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map || decoded['profile'] is! Map) return null;
      return WorkoutProfile.from(
        'default',
        (decoded['profile'] as Map).cast<String, dynamic>(),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _syncAuxiliaryReminders(Prefs prefs, {String? uid}) async {
    try {
      await syncHydrationReminders(prefs);
    } catch (_) {}
    try {
      await syncDailyCheckInReminders(prefs);
    } catch (_) {}
    try {
      final profile = await _loadStoredWorkoutProfile(uid);
      if (profile != null) {
        await syncWorkoutReminders(profile, prefs);
      }
    } catch (_) {}
  }

  Future<void> _sync(
    List<Therapy> ths,
    List<DoseLog> logs,
    List<Supply> supplies,
    Prefs prefs, {
    String? uid,
  }) async {
    if (!supported) return;
    await init();
    if (!prefs.notify) {
      for (final req in await _plugin.pendingNotificationRequests()) {
        if (req.payload != _workoutPayload &&
            req.payload != _hydrationPayload &&
            req.payload != _dailyCheckInPayload) {
          await _plugin.cancel(id: req.id);
        }
      }
      await _syncAuxiliaryReminders(prefs, uid: uid);
      return;
    }
    // If the user switched discreetNotify (e.g. off -> wellness/minimal), re-mask any
    // pending trough lab alert so old plaintext medication/bloodwork copy cannot leak on lockscreen.
    try {
      final sp = await SharedPreferences.getInstance();
      final scheduledTrough = await getScheduledTroughReminder();
      final troughMode = sp.getString(_troughReminderModePrefKey);
      if (scheduledTrough != null && troughMode != prefs.discreetNotify) {
        await _plugin.cancel(id: _troughReminderId);
        final mode = await _canExact()
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle;
        final maskedTitle = prefs.discreetNotify == 'minimal'
            ? 'Lunera ✦'
            : tr('Routine Reminder ✦');
        final maskedBody = prefs.discreetNotify == 'minimal'
            ? tr('Gentle reminder.')
            : tr('Friendly reminder for your upcoming scheduled check-in.');
        await _plugin.zonedSchedule(
          id: _troughReminderId,
          title: maskedTitle,
          body: maskedBody,
          scheduledDate: tz.TZDateTime(
            tz.local,
            scheduledTrough.year,
            scheduledTrough.month,
            scheduledTrough.day,
            scheduledTrough.hour,
            scheduledTrough.minute,
          ),
          notificationDetails: _details,
          androidScheduleMode: mode,
          payload: _troughPayload,
        );
        await sp.setString(_troughReminderModePrefKey, prefs.discreetNotify);
      }
    } catch (_) {}
    final pendingKeys = {
      for (final s in buildSlots(ths, logs, prefs, back: 2, ahead: 1))
        if (s.pending) '${s.t.id}|${slotKey(s.at)}',
    };
    try {
      // Only clear active medication-channel alerts so Hydration, Workout,
      // Daily Check-in, and Moonlight Chat notifications stay visible.
      for (final n in await _plugin.getActiveNotifications()) {
        final id = n.id;
        final ch = n.channelId;
        if (id != null && (ch == null || ch == 'doses')) {
          await _plugin.cancel(id: id, tag: n.tag);
        }
      }
    } catch (_) {}
    for (final req in await _plugin.pendingNotificationRequests()) {
      if (!keepSnooze(req.payload, pendingKeys,
              discreetMode: prefs.discreetNotify) &&
          req.payload != _troughPayload &&
          req.payload != _workoutPayload &&
          req.payload != _hydrationPayload &&
          req.payload != _dailyCheckInPayload) {
        await _plugin.cancel(id: req.id);
      }
    }
    final now = DateTime.now();
    final mode = await _canExact()
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
    final desc = [...logs]..sort((a, b) => b.at.compareTo(a.at));
    final slots = [
      for (final s in buildSlots(ths, logs, prefs, back: 0, ahead: 21))
        if (s.pending && s.at.isAfter(now)) s,
    ];
    for (final s in slots.take(60)) {
      final t = s.t;
      final place = t.adm.places ? suggestPlace(prefs, desc, t.id) : '';
      final (title, body) = doseNotificationText(t, prefs, place: place);
      final slot = slotKey(s.at);
      final isInj = t.route == 'inj';

      await _plugin.zonedSchedule(
        id: _id(t, s.at),
        title: title,
        body: body,
        scheduledDate: tz.TZDateTime(
            tz.local, s.at.year, s.at.month, s.at.day, s.at.hour, s.at.minute),
        notificationDetails:
            buildDoseNotificationDetails(withActions: true, ongoing: isInj),
        androidScheduleMode: mode,
        payload: snoozePayload(
          therapyId: t.id,
          slot: slot,
          title: title,
          body: body,
          isInjection: isInj,
          discreetMode: prefs.discreetNotify,
        ),
      );
    }

    // Stok hampir habis: pagi pukul 09:00, tiga hari berturut-turut selama masih menipis.
    Future<void> at9(DateTime at, String key, String title, String body) =>
        _plugin.zonedSchedule(
          id: key.hashCode & 0x7fffffff,
          title: title,
          body: body,
          scheduledDate: tz.TZDateTime(
              tz.local, at.year, at.month, at.day, at.hour, at.minute),
          notificationDetails: _details,
          androidScheduleMode: mode,
        );
    final firstMorning = now.hour < 9
        ? DateTime(now.year, now.month, now.day, 9)
        : DateTime(now.year, now.month, now.day + 1, 9);
    for (final s in supplies) {
      if (s.low && !s.expired) {
        final (title, body) = lowSupplyNotificationText(s, prefs);
        for (var d = 0; d < 3; d++) {
          await at9(
              DateTime(firstMorning.year, firstMorning.month,
                  firstMorning.day + d, 9),
              'low|${s.id}|$d',
              title,
              body);
        }
      }
      final e = s.effectiveExpiry;
      if (e != null) {
        for (final lead in const [14, 3, 0]) {
          final at = DateTime(e.year, e.month, e.day - lead, 9);
          if (!at.isAfter(now)) continue;
          final (title, body) = expiryNotificationText(s, lead, prefs);
          await at9(at, 'exp|${s.id}|$lead', title, body);
        }
      }
    }
    await _syncAuxiliaryReminders(prefs, uid: uid);
  }
}

/// Dipantau dari Shell: menjadwalkan ulang notifikasi saat data berubah.
final notifySyncProvider = Provider<void>((ref) {
  ref.watch(langProvider); // teks notifikasi ikut bahasa
  final uid = ref.watch(repoProvider)?.uid;
  final ths = ref.watch(therapiesProvider).value;
  final logs = ref.watch(logsProvider).value;
  final supplies = ref.watch(suppliesProvider).value;
  final prefs = ref.watch(prefsProvider).value;
  if (ths == null || logs == null || supplies == null || prefs == null) return;
  AppNotifier.instance.sync(ths, logs, supplies, prefs, uid: uid);
});
