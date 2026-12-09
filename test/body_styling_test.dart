import 'package:flutter_test/flutter_test.dart';
import 'package:lunera/body_styling.dart';
import 'package:lunera/models.dart';
import 'package:lunera/repo.dart';

void main() {
  group('BodyMeasurement extended tailoring schema & backup validation', () {
    test('restores legacy backup JSON cleanly and omits null new keys in toMap',
        () {
      final legacy = BodyMeasurement.from('m_legacy', {
        'at': '2026-10-01T08:00:00.000Z',
        'unit': 'cm',
        'bust': 88,
        'underbust': 76,
        'waist': 70,
        'hips': 92,
      });

      expect(legacy.bust, equals(88));
      expect(legacy.highHip, isNull);
      expect(legacy.neck, isNull);
      expect(legacy.upperArm, isNull);
      expect(legacy.wrist, isNull);
      expect(legacy.armLength, isNull);
      expect(legacy.torsoLength, isNull);
      expect(legacy.outseam, isNull);
      expect(legacy.ankle, isNull);

      final outMap = legacy.toMap();
      for (final key in const [
        'highHip',
        'neck',
        'upperArm',
        'wrist',
        'armLength',
        'torsoLength',
        'outseam',
        'ankle',
      ]) {
        expect(outMap.containsKey(key), isFalse,
            reason: 'Null new field "$key" should be omitted for rules compat');
      }
    });

    test('round-trips all 20 fields and converts inches to cm accurately', () {
      final full = BodyMeasurement(
        id: 'm_full',
        at: DateTime(2026, 12, 9, 10, 0),
        unit: 'in',
        bust: 35,
        underbust: 31.5,
        waist: 30,
        highHip: 33,
        hips: 35.5,
        shoulder: 18,
        neck: 13.5,
        upperArm: 11,
        wrist: 6.2,
        armLength: 22,
        torsoLength: 16,
        thigh: 21,
        calf: 14,
        ankle: 8.5,
        inseam: 29,
        outseam: 38.5,
        footLength: 9.6,
        shoeSize: 'EU 39',
        weight: 63,
        height: 158,
        note: 'Full tailoring log',
      );

      final restored = BodyMeasurement.from('m_full', full.toMap());
      expect(restored.highHip, equals(33));
      expect(restored.neck, equals(13.5));
      expect(restored.upperArm, equals(11));
      expect(restored.wrist, equals(6.2));
      expect(restored.armLength, equals(22));
      expect(restored.torsoLength, equals(16));
      expect(restored.ankle, equals(8.5));
      expect(restored.outseam, equals(38.5));

      // Verify cm conversions
      expect(restored.highHipCm, closeTo(33 * 2.54, 0.01));
      expect(restored.neckCm, closeTo(13.5 * 2.54, 0.01));
      expect(restored.upperArmCm, closeTo(11 * 2.54, 0.01));
      expect(restored.wristCm, closeTo(6.2 * 2.54, 0.01));
      expect(restored.armLengthCm, closeTo(22 * 2.54, 0.01));
      expect(restored.torsoLengthCm, closeTo(16 * 2.54, 0.01));
      expect(restored.ankleCm, closeTo(8.5 * 2.54, 0.01));
      expect(restored.outseamCm, closeTo(38.5 * 2.54, 0.01));

      final copied = restored.copy(neck: 14.0, wrist: 6.5);
      expect(copied.neck, equals(14.0));
      expect(copied.wrist, equals(6.5));
      expect(copied.outseam, equals(38.5));
    });

    test('Repo.validate accepts valid legacy/new backups and rejects bad rows',
        () {
      final repo = Repo('dummy_uid');

      final valid = {
        'metadata': {'app': 'lunera', 'version': 1},
        'data': {
          'measurements': [
            {'id': 'legacy_1', 'at': '2026-10-01T08:00:00.000Z'},
            {
              'id': 'full_2',
              'at': '2026-12-09T08:00:00.000Z',
              'unit': 'cm',
              'underbust': 80,
              'waist': 76,
              'highHip': 84,
              'hips': 90,
              'shoulder': 46,
              'neck': 34,
              'upperArm': 27,
              'wrist': 15.5,
              'armLength': 55,
              'torsoLength': 40,
              'ankle': 21,
              'outseam': 94,
              'height': 158,
              'weight': 63,
            },
          ],
        },
      };
      expect(repo.validate(valid), equals(2));

      // Negative measurement rejected
      expect(
        () => repo.validate({
          'metadata': {'app': 'lunera'},
          'data': {
            'measurements': [
              {'id': 'bad_1', 'at': '2026-12-09T08:00:00.000Z', 'neck': -3},
            ],
          },
        }),
        throwsFormatException,
      );

      // Out-of-bounds wrist rejected (> 100)
      expect(
        () => repo.validate({
          'metadata': {'app': 'lunera'},
          'data': {
            'measurements': [
              {'id': 'bad_2', 'at': '2026-12-09T08:00:00.000Z', 'wrist': 150},
            ],
          },
        }),
        throwsFormatException,
      );

      // Invalid unit rejected
      expect(
        () => repo.validate({
          'metadata': {'app': 'lunera'},
          'data': {
            'measurements': [
              {'id': 'bad_3', 'at': '2026-12-09T08:00:00.000Z', 'unit': 'mm'},
            ],
          },
        }),
        throwsFormatException,
      );

      // Non-numeric measurement rejected
      expect(
        () => repo.validate({
          'metadata': {'app': 'lunera'},
          'data': {
            'measurements': [
              {
                'id': 'bad_4',
                'at': '2026-12-09T08:00:00.000Z',
                'highHip': 'wide',
              },
            ],
          },
        }),
        throwsFormatException,
      );
    });
  });

  group('Silhouette & Styling Guide engine', () {
    test('detects Soft Inverted Triangle + Petite + tailoring enrichments', () {
      final m = BodyMeasurement(
        id: 'm1',
        at: DateTime(2026, 12, 9),
        underbust: 80,
        waist: 76,
        highHip: 84,
        hips: 90,
        shoulder: 46,
        neck: 34,
        torsoLength: 44, // 44 / 158 = 0.278 -> Long torso
        height: 158,
        weight: 63,
      );

      final soft = analyzeBodyStyling(m, goal: StyleGoal.soft);
      expect(soft, isNotNull);
      expect(soft!.silhouette, equals(SilhouetteType.softInvertedTriangle));
      expect(soft.tags.any((t) => t.contains('Petite')), isTrue);
      expect(soft.tags.any((t) => t.contains('Long torso')), isTrue);
      expect(soft.tips.length, equals(3));
      expect(soft.flatteringCuts.length, equals(3));
      expect(soft.lessBalancedCuts.length, equals(3));

      final structured = analyzeBodyStyling(m, goal: StyleGoal.structured);
      expect(structured, isNotNull);
      expect(structured!.silhouette, equals(SilhouetteType.softInvertedTriangle));
      expect(structured.summary, isNot(equals(soft.summary)));
      expect(structured.tips.first.body, contains('34'));
    });

    test('detects Hourglass, Pear, and Balanced Rectangle silhouettes', () {
      final hourglass = analyzeBodyStyling(BodyMeasurement(
        id: 'h',
        at: DateTime(2026, 12, 9),
        bust: 92,
        waist: 66,
        hips: 94,
        shoulder: 39,
      ));
      expect(hourglass?.silhouette, equals(SilhouetteType.hourglass));

      final pear = analyzeBodyStyling(BodyMeasurement(
        id: 'p',
        at: DateTime(2026, 12, 9),
        bust: 84,
        waist: 68,
        hips: 98,
        shoulder: 37,
        height: 175,
      ));
      expect(pear?.silhouette, equals(SilhouetteType.pear));
      expect(pear!.tags.any((t) => t.contains('Tall')), isTrue);

      final rect = analyzeBodyStyling(BodyMeasurement(
        id: 'r',
        at: DateTime(2026, 12, 9),
        bust: 88,
        waist: 74,
        hips: 90,
        shoulder: 39,
      ));
      expect(rect?.silhouette, equals(SilhouetteType.balancedRectangle));
    });

    test('handles partial measurements gracefully and returns null when empty',
        () {
      final insufficient = analyzeBodyStyling(BodyMeasurement(
        id: 'empty',
        at: DateTime(2026, 12, 9),
        weight: 60,
        height: 162,
      ));
      expect(insufficient, isNull);

      final partial = analyzeBodyStyling(BodyMeasurement(
        id: 'partial',
        at: DateTime(2026, 12, 9),
        waist: 72,
        hips: 94,
      ));
      expect(partial, isNotNull);
      expect(partial!.isPartial, isTrue);
      expect(partial.tips.length, equals(3));
    });

    test('defaultStyleGoalFor adapts to active therapies', () {
      final tOnly = <Therapy>[
        Therapy(
          id: 't1',
          hormoneId: 'testosterone',
          name: 'T Cypionate',
          dose: 50,
          doseUnit: 'mg',
          start: DateTime(2026, 1, 1),
        ),
      ];
      final eOnly = <Therapy>[
        Therapy(
          id: 'e1',
          hormoneId: 'estradiol',
          name: 'EV',
          dose: 4,
          doseUnit: 'mg',
          start: DateTime(2026, 1, 1),
        ),
      ];
      expect(defaultStyleGoalFor(tOnly), equals(StyleGoal.structured));
      expect(defaultStyleGoalFor(eOnly), equals(StyleGoal.soft));
      expect(defaultStyleGoalFor(const []), equals(StyleGoal.soft));
    });

    test('measurementDelta handles same-unit, mixed-unit, and negligible diffs',
        () {
      expect(
        formatMeasurementDelta(measurementDelta(92.5, 90.0)),
        equals('+2.5'),
      );
      expect(
        formatMeasurementDelta(measurementDelta(74.0, 76.0)),
        equals('-2'),
      );
      expect(
        formatMeasurementDelta(measurementDelta(90.02, 90.0)),
        isNull,
      );
      // Mixed units: baseline 35 in (= 88.9 cm), latest 91.4 cm -> +2.5 cm
      expect(
        formatMeasurementDelta(measurementDelta(
          91.4,
          35.0,
          latestUnit: 'cm',
          baselineUnit: 'in',
        )),
        equals('+2.5'),
      );
      // Weight does not convert cm/in
      expect(
        formatMeasurementDelta(measurementDelta(
          62.0,
          63.5,
          latestUnit: 'in',
          baselineUnit: 'cm',
          convertUnits: false,
        )),
        equals('-1.5'),
      );
    });

    test('formatSizeCard builds clean tailor card and excludes private notes',
        () {
      final m = BodyMeasurement(
        id: 'm_card',
        at: DateTime(2026, 12, 9),
        bust: 88,
        underbust: 80,
        waist: 76,
        highHip: 84,
        hips: 90,
        shoulder: 46,
        neck: 34,
        height: 158,
        weight: 63,
        shoeSize: 'EU 39',
        note: 'PRIVATE MEDICAL NOTE DO NOT SHARE',
      );
      final styling = analyzeBodyStyling(m, goal: StyleGoal.soft);
      final card = formatSizeCard(m, styling: styling);

      expect(card, contains('Size & Measurements Card'));
      expect(card, contains('EU 39'));
      expect(card, contains('Soft Inverted Triangle'));
      expect(card, contains('158 cm'));
      expect(card, contains('46 cm'));
      expect(card, contains('34 cm'));
      expect(card, isNot(contains('PRIVATE MEDICAL NOTE')));
      expect(card, isNot(contains('63 kg')));
    });

    test('suggestedMovementFor matches styling goal and silhouette', () {
      final inv = BodyMeasurement(
        id: 'm1',
        at: DateTime(2026, 12, 9),
        underbust: 80,
        waist: 76,
        hips: 90,
        shoulder: 46,
      );
      final softProfile = analyzeBodyStyling(inv, goal: StyleGoal.soft)!;
      final structProfile =
          analyzeBodyStyling(inv, goal: StyleGoal.structured)!;

      expect(suggestedMovementFor(softProfile).title,
          contains('Lower Body & Posture'));
      expect(suggestedMovementFor(structProfile).title,
          contains('Upper Body & Core'));

      final pearProfile = analyzeBodyStyling(
        BodyMeasurement(
          id: 'm2',
          at: DateTime(2026, 12, 9),
          bust: 84,
          waist: 68,
          hips: 98,
          shoulder: 37,
        ),
        goal: StyleGoal.soft,
      )!;
      expect(suggestedMovementFor(pearProfile).title,
          contains('Posture, Core & Grace'));
    });
  });
}
