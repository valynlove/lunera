import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lunera/models.dart';
import 'package:lunera/schedule.dart';
import 'package:lunera/sim.dart';

void main() {
  group('Lunera Simulation & Pharmacokinetics Tests', () {
    test('Pharmacokinetic simulation levelAt, simSpots, and calibration calculations', () {
      final pk = pkOf('e2_valerate')!;
      final t0 = DateTime(2026, 11, 1, 8, 0);

      // Single 4 mg EV dose
      final intakes = [Intake(t0, 4.0, pk)];

      // Concentration at t0 should be 0 (dt <= 0)
      expect(levelAt(intakes, t0), equals(0.0));

      // Level 24 hours later should be strictly positive
      final t1 = t0.add(const Duration(hours: 24));
      final levelDay1 = levelAt(intakes, t1);
      expect(levelDay1, greaterThan(100.0));

      // Level after 14 days should decay significantly
      final t14 = t0.add(const Duration(days: 14));
      final levelDay14 = levelAt(intakes, t14);
      expect(levelDay14, lessThan(levelDay1));

      // Simulation spots generation
      final spots = simSpots(intakes, t0, t14, n: 10);
      expect(spots.length, equals(11));
      expect(spots.first.y, equals(0.0));

      // Calibration with sample lab test
      final labs = [
        Lab(id: 'l1', hormoneId: 'estradiol', at: t1, value: levelDay1 * 1.2, unit: 'pg/mL'),
        Lab(id: 'l2', hormoneId: 'estradiol', at: t1, value: levelDay1 * 5.0, unit: 'pg/mL', cmp: '<'),
        Lab(id: 'l3', hormoneId: 'estradiol', at: t1, value: levelDay1 * 10.0, unit: 'pg/mL', cmp: '>'),
      ];
      final (scale, count) = calibration(intakes, labs);
      expect(count, equals(1));
      expect(scale, closeTo(1.2, 0.05));
    });

    test('Long-acting esters (e2_undecylate & t_undecanoate) extend past 150 days and decay to threshold', () {
      final t0 = DateTime(2026, 1, 1, 8, 0);
      final eun = [Intake(t0, 10.0, pkOf('e2_undecylate')!)];
      final tu = [Intake(t0, 1000.0, pkOf('t_undecanoate')!)];

      // Previously cut off at 150 days; now still positive at day 200 and drops to 0 after ~632 days
      expect(levelAt(eun, t0.add(const Duration(days: 200))), greaterThan(0.5));
      expect(levelAt(tu, t0.add(const Duration(days: 200))), greaterThan(1.0));
      expect(levelAt(eun, t0.add(const Duration(days: 700))), equals(0.0));
      expect(levelAt(tu, t0.add(const Duration(days: 700))), equals(0.0));
    });

    test('Equal-rate limit forms avoid NaN/Infinity for injection and oral models', () {
      final t0 = DateTime(2026, 11, 1, 8, 0);
      final t2 = t0.add(const Duration(days: 2));

      const injTwoEqual = PkProfile('test_inj_2eq', 'Test 2eq', false, [0.7, 500.0, 0.5, 0.5, 2.0]);
      const injAllEqual = PkProfile('test_inj_3eq', 'Test 3eq', false, [0.7, 500.0, 0.5, 0.5, 0.5]);
      const oralEqual = PkProfile('test_oral_eq', 'Test oral eq', true, [20.0, 1.5, 1.5]);

      for (final pk in [injTwoEqual, injAllEqual, oralEqual]) {
        final v = levelAt([Intake(t0, 5.0, pk)], t2);
        expect(v.isFinite, isTrue);
        expect(v, greaterThan(0.0));
      }
    });

    test('Negative and non-finite doses are ignored in simulation and intakesFor', () {
      final t0 = DateTime(2026, 11, 1, 8, 0);
      final t1 = t0.add(const Duration(days: 1));
      final pk = pkOf('e2_valerate')!;

      final badIntakes = [
        Intake(t0, -4.0, pk),
        Intake(t0, 0.0, pk),
        Intake(t0, double.infinity, pk),
        Intake(t0, double.nan, pk),
      ];
      expect(levelAt(badIntakes, t1), equals(0.0));
      expect(simSpots(badIntakes, t0, t1, n: 4).every((s) => s.y == 0.0), isTrue);

      final therapy = Therapy(
        id: 't1',
        hormoneId: 'estradiol',
        name: 'EV',
        dose: 4.0,
        doseUnit: 'mg',
        start: t0,
        route: 'inj',
        pk: 'e2_valerate',
      );
      final logs = [
        DoseLog(id: 'bad1', therapyId: 't1', at: t0, dose: -2.0),
        DoseLog(id: 'bad2', therapyId: 't1', at: t0, dose: double.nan),
        DoseLog(id: 'good', therapyId: 't1', at: t0, dose: 4.0),
      ];
      final parsed = intakesFor('estradiol', [therapy], logs);
      expect(parsed.length, equals(1));
      expect(parsed.first.dose, equals(4.0));
    });

    test('projectedIntakes returns future pending scheduled doses and excludes taken or skipped slots', () {
      final now = DateTime.now();
      final start = DateTime(now.year, now.month, now.day - 14);
      final therapy = Therapy(
        id: 't_ev',
        hormoneId: 'estradiol',
        name: 'EV',
        dose: 4.0,
        doseUnit: 'mg',
        start: start,
        route: 'inj',
        everyDays: 7,
        times: const ['08:00'],
        pk: 'e2_valerate',
      );
      const prefs = Prefs();
      final allFuture = projectedIntakes('estradiol', [therapy], const [], prefs, aheadDays: 21, now: now);
      expect(allFuture, isNotEmpty);
      expect(allFuture.every((i) => i.at.isAfter(now) && i.dose == 4.0), isTrue);

      final nextAt = allFuture.first.at;
      final skippedLog = DoseLog(
        id: 'skip1',
        therapyId: 't_ev',
        at: nextAt,
        slot: slotKey(nextAt),
        skipped: true,
      );
      final afterSkip = projectedIntakes('estradiol', [therapy], [skippedLog], prefs, aheadDays: 21, now: now);
      expect(afterSkip.length, equals(allFuture.length - 1));
      expect(afterSkip.any((i) => i.at == nextAt), isFalse);
    });

    test('peakTrough skips leading zeros, computes min/max, and handles all-zero spots', () {
      expect(peakTrough(const [FlSpot(0, 0), FlSpot(1, 0)]), isNull);
      expect(peakTrough(const []), isNull);

      final res = peakTrough(const [
        FlSpot(0, 0),
        FlSpot(1, 0),
        FlSpot(2, 120),
        FlSpot(3, 350),
        FlSpot(4, 90),
      ]);
      expect(res, isNotNull);
      expect(res!.peak, equals(350));
      expect(res.trough, equals(90));
    });

    test('e2_gel rough PK profile simulates absorption and decays to 0 after 31 days', () {
      final gel = pkOf('e2_gel');
      expect(gel, isNotNull);
      expect(gel!.oral, isTrue);
      final t0 = DateTime(2026, 11, 1, 8, 0);
      final intakes = [Intake(t0, 1.0, gel)];
      expect(levelAt(intakes, t0.add(const Duration(hours: 12))), greaterThan(10.0));
      expect(levelAt(intakes, t0.add(const Duration(days: 31))), equals(0.0));
    });

    test('calibration ignores non-positive/non-finite labs and clamps scale to [0.1, 10.0]', () {
      final pk = pkOf('e2_valerate')!;
      final t0 = DateTime(2026, 11, 1, 8, 0);
      final t1 = t0.add(const Duration(hours: 24));
      final intakes = [Intake(t0, 4.0, pk)];
      final simAtT1 = levelAt(intakes, t1);
      expect(simAtT1, greaterThan(1.0));

      final invalidOnly = [
        Lab(id: 'z', hormoneId: 'estradiol', at: t1, value: 0.0, unit: 'pg/mL'),
        Lab(id: 'neg', hormoneId: 'estradiol', at: t1, value: -50.0, unit: 'pg/mL'),
        Lab(id: 'nan', hormoneId: 'estradiol', at: t1, value: double.nan, unit: 'pg/mL'),
      ];
      expect(calibration(intakes, invalidOnly), equals((1.0, 0)));

      final highOutlier = [
        ...invalidOnly,
        Lab(id: 'hi', hormoneId: 'estradiol', at: t1, value: simAtT1 * 50.0, unit: 'pg/mL'),
      ];
      expect(calibration(intakes, highOutlier), equals((10.0, 1)));

      final lowOutlier = [
        Lab(id: 'lo', hormoneId: 'estradiol', at: t1, value: simAtT1 * 0.01, unit: 'pg/mL'),
      ];
      expect(calibration(intakes, lowOutlier), equals((0.1, 1)));
    });

    test('Estradiol patch PK (estrannaise.js) simulates twice-weekly, once-weekly, removal decay, and release-rate guard', () {
      expect(pkProfilesFor('estradiol', 'patch').map((p) => p.id), contains('e2_patch'));
      expect(pkProfilesFor('estradiol', 'inj').map((p) => p.id), isNot(contains('e2_patch')));

      final t0 = DateTime(2026, 11, 1, 8, 0);
      final twiceWeeklyTherapy = Therapy(
        id: 't_patch_tw',
        hormoneId: 'estradiol',
        name: 'Estradot 100',
        dose: 100,
        doseUnit: 'µg/day',
        start: t0,
        everyDays: 3,
        route: 'patch',
        pk: 'e2_patch',
      );
      final twLogs = [
        DoseLog(id: 'p1', therapyId: 't_patch_tw', at: t0, dose: 100),
        DoseLog(
          id: 'p2',
          therapyId: 't_patch_tw',
          at: t0.add(const Duration(hours: 84)), // 3.5 days
          dose: 100,
        ),
      ];
      final twIntakes = intakesFor('estradiol', [twiceWeeklyTherapy], twLogs);
      expect(twIntakes.length, equals(2));
      expect(twIntakes.first.pk.id, equals('e2_patch'));
      expect(twIntakes.first.daysWorn, closeTo(3.5, 0.01));

      // Single-patch curve peaks ~70-110 pg/mL around day 1 and drops sharply after removal at 3.5d
      final singlePatch = [twIntakes.first];
      final day1 = levelAt(singlePatch, t0.add(const Duration(days: 1)));
      final day3 = levelAt(singlePatch, t0.add(const Duration(days: 3)));
      final afterRemoval = levelAt(singlePatch, t0.add(const Duration(days: 4)));
      expect(day1, inInclusiveRange(70.0, 120.0));
      expect(afterRemoval, lessThan(day3 * 0.35));

      // Once-weekly patches (7-day gaps) pick weekly parameters and sustain levels across the week
      final weeklyTherapy = Therapy(
        id: 't_patch_wk',
        hormoneId: 'estradiol',
        name: 'Climara 100',
        dose: 100,
        doseUnit: 'µg/hari', // Indonesian unit variant
        start: t0,
        everyDays: 7,
        route: 'patch',
        pk: 'e2_patch',
      );
      final wkLogs = [
        DoseLog(id: 'w1', therapyId: 't_patch_wk', at: t0, dose: 100),
        DoseLog(id: 'w2', therapyId: 't_patch_wk', at: t0.add(const Duration(days: 7)), dose: 100),
      ];
      final wkIntakes = intakesFor('estradiol', [weeklyTherapy], wkLogs);
      expect(wkIntakes.length, equals(2));
      expect(wkIntakes.first.pk.id, equals('e2_patch_weekly'));
      expect(wkIntakes.first.daysWorn, closeTo(7.0, 0.01));
      expect(levelAt([wkIntakes.first], t0.add(const Duration(days: 5))), greaterThan(35.0));

      // Single-log fallback uses therapy schedule cadence (everyDays == 7 -> weekly)
      final singleWk = intakesFor('estradiol', [weeklyTherapy], [wkLogs.first]);
      expect(singleWk.single.pk.id, equals('e2_patch_weekly'));
      expect(singleWk.single.daysWorn, equals(7.0));

      // Mass-based patch (mg) is NOT simulated under release-rate patch PK
      final massPatch = Therapy(
        id: 't_patch_mg',
        hormoneId: 'estradiol',
        name: 'Mass patch',
        dose: 3.9,
        doseUnit: 'mg',
        start: t0,
        everyDays: 7,
        route: 'patch',
        pk: 'e2_patch',
      );
      expect(
        intakesFor('estradiol', [massPatch], [DoseLog(id: 'm1', therapyId: 't_patch_mg', at: t0)]),
        isEmpty,
      );

      // intakesWithProjection terminates the last logged patch at the first upcoming projected slot
      final now = DateTime.now();
      final pStart = DateTime(now.year, now.month, now.day - 2);
      final schedPatch = Therapy(
        id: 't_patch_proj',
        hormoneId: 'estradiol',
        name: 'Estradot 100',
        dose: 100,
        doseUnit: 'µg/day',
        start: pStart,
        everyDays: 3,
        times: const ['08:00'],
        route: 'patch',
        pk: 'e2_patch',
      );
      final loggedAt = DateTime(pStart.year, pStart.month, pStart.day, 8, 0);
      final combined = intakesWithProjection(
        'estradiol',
        [schedPatch],
        [DoseLog(id: 'l0', therapyId: 't_patch_proj', at: loggedAt, slot: slotKey(loggedAt))],
        const Prefs(),
        aheadDays: 12,
        now: now,
      );
      expect(combined.length, greaterThan(1));
      expect(combined.first.daysWorn, closeTo(3.0, 0.05));
    });
  });
}

