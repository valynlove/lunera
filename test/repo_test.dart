import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lunera/models.dart';
import 'package:lunera/repo.dart';

void main() {
  group('Lunera Repository & Backup Validation Tests', () {
    test('Repo backup validation supports lunera and legacy ritme metadata and checks row schema', () {
      final repo = Repo('dummy_uid');

      final validLunera = {
        'metadata': {'app': 'lunera', 'version': 1},
        'data': {
          'therapies': [
            {'id': 't1', 'name': 'Estradiol Valerate', 'hormoneId': 'estradiol', 'dose': 4, 'start': '2026-11-01T00:00:00.000Z'}
          ],
          'logs': [
            {'id': 'l1', 'therapyId': 't1', 'at': '2026-11-01T12:00:00.000Z'}
          ],
          'labs': [
            {'id': 'lab1', 'hormoneId': 'estradiol', 'value': 200, 'at': '2026-11-01T08:00:00.000Z'},
            {'id': 'lab2', 'hormoneId': 'testosterone', 'value': 15, 'cmp': '<', 'at': '2026-11-01T08:00:00.000Z'},
            {'id': 'lab3', 'hormoneId': 'estradiol', 'value': 1000, 'cmp': '>', 'at': '2026-11-01T08:00:00.000Z'},
          ],
          'supplies': [
            {'id': 's1', 'name': 'EV Vial', 'qty': 10}
          ],
          'journal': [
            {'id': 'j1', 'at': '2026-11-01T12:00:00.000Z'}
          ],
          'measurements': [
            {'id': 'm1', 'at': '2026-11-01T12:00:00.000Z'}
          ],
          'targets': [
            {'id': 'estradiol', 'low': 100, 'high': 200}
          ],
        }
      };

      expect(repo.validate(validLunera), equals(9));

      // Test backup containing offline local stores (milestones, moments, consultation)
      final validWithLocalStores = {
        'metadata': {'app': 'lunera', 'version': 1},
        'data': {
          'milestones': [
            {'id': 'ms1', 'at': '2026-11-01T12:00:00.000Z', 'title': 'First Dose'}
          ],
          'moments': [
            {'id': 'mo1', 'at': '2026-11-01T12:00:00.000Z', 'title': 'Euphoria Moment'}
          ],
          'consultation': [
            {'id': 'session_1', 'doctorOrClinic': 'Dr. Emily'}
          ],
        }
      };
      expect(repo.validate(validWithLocalStores), equals(3));

      // Test legacy 'ritme' metadata compatibility
      final validLegacy = {
        'metadata': {'app': 'ritme', 'version': 1},
        'data': {
          'supplies': [
            {'id': 's1', 'name': 'EV Vial', 'qty': 10}
          ]
        }
      };
      expect(repo.validate(validLegacy), equals(1));

      // Rejects unknown app metadata
      expect(
        () => repo.validate({'metadata': {'app': 'unknown'}, 'data': {}}),
        throwsFormatException,
      );

      // Rejects corrupted row (missing vital field)
      final corruptedData = {
        'metadata': {'app': 'lunera'},
        'data': {
          'logs': [
            {'id': 'l1', 'at': '2026-11-01T12:00:00.000Z'} // missing therapyId
          ]
        }
      };
      expect(() => repo.validate(corruptedData), throwsFormatException);

      // Rejects path-traversal/invalid document IDs and non-finite or negative numbers
      expect(
        () => repo.validate({
          'metadata': {'app': 'lunera'},
          'data': {
            'supplies': [
              {'id': 'bad/id', 'name': 'Vial', 'qty': 1}
            ]
          }
        }),
        throwsFormatException,
      );
      expect(
        () => repo.validate({
          'metadata': {'app': 'lunera'},
          'data': {
            'supplies': [
              {'id': '..', 'name': 'Vial', 'qty': 1}
            ]
          }
        }),
        throwsFormatException,
      );
      expect(
        () => repo.validate({
          'metadata': {'app': 'lunera'},
          'data': {
            'supplies': [
              {'id': 's1', 'name': 'Vial', 'qty': -1}
            ]
          }
        }),
        throwsFormatException,
      );
      expect(
        () => repo.validate({
          'metadata': {'app': 'lunera'},
          'data': {
            'labs': [
              {'id': 'lab1', 'hormoneId': 'estradiol', 'value': double.nan, 'at': '2026-11-01T08:00:00.000Z'}
            ]
          }
        }),
        throwsFormatException,
      );
      expect(
        () => repo.validate({
          'metadata': {'app': 'lunera'},
          'data': {
            'labs': [
              {'id': 'lab1', 'hormoneId': 'estradiol', 'value': 100, 'cmp': '~', 'at': '2026-11-01T08:00:00.000Z'}
            ]
          }
        }),
        throwsFormatException,
      );
      expect(
        () => repo.validate({
          'metadata': {'app': 'lunera'},
          'data': {
            'labs': [
              {'id': 'lab1', 'hormoneId': 'estradiol', 'value': 100, 'cmp': 123, 'at': '2026-11-01T08:00:00.000Z'}
            ]
          }
        }),
        throwsFormatException,
      );
    });

    test('SyncState copyWith clears errorMessage cleanly and trackWrite transitions idle -> syncing -> synced', () async {
      Repo.resetSyncStateForTest();
      addTearDown(Repo.resetSyncStateForTest);

      const initial = SyncState();
      expect(initial.status, equals(SyncStatus.idle));
      expect(initial.lastSynced, isNull);
      expect(initial.pendingCount, equals(0));

      final errored = initial.copyWith(
        status: SyncStatus.error,
        errorMessage: 'Network failure',
      );
      expect(errored.errorMessage, equals('Network failure'));
      final cleared = errored.copyWith(status: SyncStatus.synced, errorMessage: null);
      expect(cleared.errorMessage, isNull);

      final completer = Completer<void>();
      final writeFuture = Repo.trackWrite(() => completer.future);

      expect(Repo.syncStateNotifier.value.status, equals(SyncStatus.syncing));
      expect(Repo.syncStateNotifier.value.pendingCount, equals(1));

      completer.complete();
      await writeFuture;

      expect(Repo.syncStateNotifier.value.status, equals(SyncStatus.synced));
      expect(Repo.syncStateNotifier.value.pendingCount, equals(0));
      expect(Repo.syncStateNotifier.value.lastSynced, isNotNull);
    });

    test('trackWrite transitions to queuedOffline only when local queue is verified and recovers on server ack', () async {
      Repo.resetSyncStateForTest();
      addTearDown(Repo.resetSyncStateForTest);

      final serverAck = Completer<void>();
      await Repo.trackWrite(
        () => serverAck.future,
        verifyQueued: () async => true,
        timeout: const Duration(milliseconds: 20),
      );

      expect(Repo.syncStateNotifier.value.status, equals(SyncStatus.queuedOffline));
      expect(Repo.syncStateNotifier.value.pendingCount, equals(1));
      expect(Repo.syncStateNotifier.value.lastSynced, isNull);

      serverAck.complete();
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(Repo.syncStateNotifier.value.status, equals(SyncStatus.synced));
      expect(Repo.syncStateNotifier.value.pendingCount, equals(0));
      expect(Repo.syncStateNotifier.value.lastSynced, isNotNull);
    });

    test('trackWrite refuses queuedOffline on timeout without local queue verification', () async {
      Repo.resetSyncStateForTest();
      addTearDown(Repo.resetSyncStateForTest);

      final hangingOp = Completer<void>();
      await Repo.trackWrite(
        () => hangingOp.future,
        verifyQueued: () async => false,
        timeout: const Duration(milliseconds: 20),
      );

      expect(Repo.syncStateNotifier.value.status, equals(SyncStatus.error));
      expect(Repo.syncStateNotifier.value.errorMessage, isNotEmpty);

      // Server eventually resolves later -> cleanly recovers from timeout error
      hangingOp.complete();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(Repo.syncStateNotifier.value.status, equals(SyncStatus.synced));
    });

    test('trackWrite protects active Error state from stale ops and recovers on subsequent successful write', () async {
      Repo.resetSyncStateForTest();
      addTearDown(Repo.resetSyncStateForTest);

      final op1 = Completer<void>();
      final op2 = Completer<void>();

      final f1 = Repo.trackWrite(() => op1.future, timeout: const Duration(seconds: 2));
      final f2 = Repo.trackWrite(() => op2.future, timeout: const Duration(seconds: 2));

      expect(Repo.syncStateNotifier.value.pendingCount, equals(2));

      // Newer op2 fails before older op1 completes
      op2.completeError(FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied', message: 'Denied'));
      await f2;
      expect(Repo.syncStateNotifier.value.status, equals(SyncStatus.syncing)); // op1 still running

      // Older op1 started BEFORE op2 failed, so op1 completing must NOT overwrite op2's error
      op1.complete();
      await f1;
      expect(Repo.syncStateNotifier.value.status, equals(SyncStatus.error));
      expect(Repo.syncStateNotifier.value.errorMessage, equals('Denied'));

      // Subsequent fresh write started AFTER the error succeeds and recovers to synced
      await Repo.trackWrite(() async {});
      expect(Repo.syncStateNotifier.value.status, equals(SyncStatus.synced));
      expect(Repo.syncStateNotifier.value.errorMessage, isNull);
      expect(Repo.syncStateNotifier.value.pendingCount, equals(0));
    });

    test('executeDoseLogWrite rescues DoseLog when referenced supplies no longer exist', () async {
      final log = DoseLog(
        id: '',
        therapyId: 't1',
        at: DateTime(2026, 11, 15, 9, 0),
        dose: 4.0,
        used: {'sup_ok': 1.0, 'sup_deleted': 2.0},
      );

      // Case 1: existingSupplies filters missing supply before batch runs
      DoseLog? capturedBatchLog;
      Map<String, double>? capturedUsed;
      await Repo.executeDoseLogWrite(
        log,
        existingSupplies: {'sup_ok'},
        commitBatch: (l, used) async {
          capturedBatchLog = l;
          capturedUsed = used;
        },
        commitLogOnly: (_) async => fail('Should not fall back when pre-filtered'),
      );
      expect(capturedUsed, equals({'sup_ok': 1.0}));
      expect(capturedBatchLog?.used, equals({'sup_ok': 1.0}));

      // Case 2: Stale local set causes server not-found -> falls back to logOnly + surviving supply decrement
      DoseLog? rescuedLog;
      final decremented = <String, double>{};
      await Repo.executeDoseLogWrite(
        log,
        commitBatch: (_, __) async => throw FirebaseException(plugin: 'cloud_firestore', code: 'not-found'),
        commitLogOnly: (l) async => rescuedLog = l,
        supplyExists: (id) async => id == 'sup_ok',
        decrementSupply: (id, delta) async => decremented[id] = delta,
      );
      expect(rescuedLog, isNotNull);
      expect(rescuedLog!.used, equals({'sup_ok': 1.0}));
      expect(decremented, equals({'sup_ok': -1.0}));
    });

    test('Repo validates voiceResults backup rows and preserves backward compatibility', () {
      final repo = Repo('dummy_uid');

      final backupWithVoice = {
        'metadata': {'app': 'lunera', 'version': 1},
        'data': {
          'voiceResults': [
            {
              'id': 'vr1',
              'at': {r'$ts': '2026-11-22T18:00:00.000Z'},
              'avgHz': 198.5,
              'minHz': 182.0,
              'maxHz': 214.0,
              'category': 'high',
            },
            {
              'id': 'vr2',
              'at': '2026-11-22T19:00:00.000Z',
              'avgHz': 168.0,
              'minHz': 155.0,
              'maxHz': 180.0,
            },
          ],
        }
      };
      expect(repo.validate(backupWithVoice), equals(2));

      // Backups without voiceResults remain valid (v2.2.0 and earlier)
      expect(
        repo.validate({'metadata': {'app': 'lunera', 'version': 1}, 'data': {}}),
        equals(0),
      );

      // Rejects invalid metrics, dates, or category type
      expect(
        () => repo.validate({
          'metadata': {'app': 'lunera'},
          'data': {
            'voiceResults': [
              {
                'id': 'vr_bad_hz',
                'at': '2026-11-22T18:00:00.000Z',
                'avgHz': 0,
                'minHz': 150.0,
                'maxHz': 180.0,
              }
            ]
          }
        }),
        throwsFormatException,
      );
      expect(
        () => repo.validate({
          'metadata': {'app': 'lunera'},
          'data': {
            'voiceResults': [
              {
                'id': 'vr_bad_cat',
                'at': '2026-11-22T18:00:00.000Z',
                'avgHz': 180.0,
                'minHz': 165.0,
                'maxHz': 195.0,
                'category': 123,
              }
            ]
          }
        }),
        throwsFormatException,
      );
    });

    test('Repo validates syringeType, needleType, and dead space in backups', () {
      final repo = Repo('dummy_uid');

      expect(
        repo.validate({
          'metadata': {'app': 'lunera', 'version': 1},
          'data': {
            'supplies': [
              {
                'id': 'syr1',
                'name': '1mL Syringe',
                'qty': 20,
                'kind': 'generic',
                'gtype': 'syringe',
                'syringeType': 'fixed_needle',
              },
              {
                'id': 'ndl1',
                'name': '25G Needle',
                'qty': 20,
                'kind': 'generic',
                'gtype': 'needle',
                'needleType': 'low_dead_space',
              },
            ],
            'logs': [
              {
                'id': 'l1',
                'therapyId': 't1',
                'at': '2026-12-07T08:00:00.000Z',
                'dead': 17,
              }
            ],
          }
        }),
        equals(3),
      );

      // Rejects invalid syringeType
      expect(
        () => repo.validate({
          'metadata': {'app': 'lunera'},
          'data': {
            'supplies': [
              {
                'id': 'syr_bad',
                'name': 'Bad Syringe',
                'qty': 5,
                'syringeType': 'invalid_type',
              }
            ],
          }
        }),
        throwsFormatException,
      );

      // Rejects negative dead space on logs
      expect(
        () => repo.validate({
          'metadata': {'app': 'lunera'},
          'data': {
            'logs': [
              {
                'id': 'l_bad',
                'therapyId': 't1',
                'at': '2026-12-07T08:00:00.000Z',
                'dead': -5,
              }
            ],
          }
        }),
        throwsFormatException,
      );
    });

    test('Repo.validate rejects stringified numbers, malformed timestamps, invalid base64, and traversal IDs', () {
      final repo = Repo('dummy_uid');
      // Stringified numeric field rejected
      expect(
        () => repo.validate({
          'metadata': {'app': 'lunera'},
          'data': {
            'supplies': [
              {'id': 's1', 'name': 'Vial', 'qty': '10'}
            ],
          }
        }),
        throwsFormatException,
      );
      // Backslash or embedded .. doc IDs rejected
      expect(Repo.isValidDocId(r'a\b'), isFalse);
      expect(Repo.isValidDocId('foo..bar'), isFalse);
      // Malformed nested $ts map rejected
      expect(
        () => repo.validate({
          'metadata': {'app': 'lunera'},
          'data': {
            'journal': [
              {
                'id': 'j1',
                'at': '2026-12-07T08:00:00.000Z',
                'extra': {r'$ts': 'not-a-date'},
              }
            ],
          }
        }),
        throwsFormatException,
      );
      // Invalid base64 in moments rejected
      expect(
        () => repo.validate({
          'metadata': {'app': 'lunera'},
          'data': {
            'moments': [
              {
                'id': 'm1',
                'title': 'Bad photo',
                'at': '2026-12-07T08:00:00.000Z',
                'photoBase64': '!!!not-base64!!!',
              }
            ],
          }
        }),
        throwsFormatException,
      );
    });

    test('JournalEntry photoIds stays backward compatible and validated in Repo.validate',
        () {
      final repo = Repo('dummy_uid');
      final now = DateTime.utc(2026, 12, 10, 6, 0);

      // Legacy entry without photoIds omits key on toMap() and loads cleanly.
      final legacy = JournalEntry(id: 'j_legacy', at: now, mood: 'calm');
      expect(legacy.toMap().containsKey('photoIds'), isFalse);
      final parsedLegacy = JournalEntry.from('j_legacy', legacy.toMap());
      expect(parsedLegacy.photoIds, isEmpty);
      expect(parsedLegacy.hasPhotos, isFalse);

      // Entry with photos deduplicates and caps at JournalEntry.maxPhotos (4).
      final withPhotos = JournalEntry.from('j_photos', {
        'at': now.toIso8601String(),
        'mood': 'happy',
        'photoIds': ['jimg_1', 'jimg_1', 'jimg_2', 'jimg_3', 'jimg_4', 'jimg_5'],
      });
      expect(withPhotos.photoIds, ['jimg_1', 'jimg_2', 'jimg_3', 'jimg_4']);
      expect(withPhotos.hasPhotos, isTrue);

      expect(
        repo.validate({
          'metadata': {'app': 'lunera', 'version': 1},
          'data': {
            'journal': [
              {
                'id': 'j1',
                'at': now.toIso8601String(),
                'mood': 'calm',
                'photoIds': ['jimg_1', 'jimg_2'],
              },
            ],
          },
        }),
        1,
      );

      // More than 4 photoIds rejected.
      expect(
        () => repo.validate({
          'metadata': {'app': 'lunera', 'version': 1},
          'data': {
            'journal': [
              {
                'id': 'j2',
                'at': now.toIso8601String(),
                'photoIds': ['j1', 'j2', 'j3', 'j4', 'j5'],
              },
            ],
          },
        }),
        throwsFormatException,
      );

      // Traversal / invalid doc ID inside photoIds rejected.
      expect(
        () => repo.validate({
          'metadata': {'app': 'lunera', 'version': 1},
          'data': {
            'journal': [
              {
                'id': 'j3',
                'at': now.toIso8601String(),
                'photoIds': ['../escape'],
              },
            ],
          },
        }),
        throwsFormatException,
      );
    });

    test('Repo.validate accepts optional hrtStartDate in prefs and rejects invalid values', () {
      final repo = Repo('dummy_uid');
      // Valid ISO-8601 & legacy prefs omitting hrtStartDate
      expect(
        repo.validate({
          'metadata': {'app': 'lunera', 'version': 1},
          'data': {
            'prefs': [
              {'id': 'main', 'hrtCounter': true, 'hrtStartDate': '2024-06-15T00:00:00.000Z'},
            ],
          },
        }),
        1,
      );
      expect(
        repo.validate({
          'metadata': {'app': 'lunera', 'version': 1},
          'data': {
            'prefs': [
              {'id': 'main', 'hrtCounter': true},
            ],
          },
        }),
        1,
      );
      // Malformed hrtStartDate rejected
      expect(
        () => repo.validate({
          'metadata': {'app': 'lunera', 'version': 1},
          'data': {
            'prefs': [
              {'id': 'main', 'hrtStartDate': 'not-a-date'},
            ],
          },
        }),
        throwsFormatException,
      );
    });
  });
}

