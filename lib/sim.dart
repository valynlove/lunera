import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'l10n.dart';
import 'models.dart';
import 'schedule.dart';

/// Profil farmakokinetik. Injeksi: p = [F, auc, k1, k2, k3] (model 3 kompartemen).
/// Oral / Transdermal: p = [gain satuan per mg, ka, ke] per hari (model 1 kompartemen).
/// Parameter ester estradiol diambil dari Mona (AGPL-3.0, "inferred by alix, WHSAH Collective").
/// Parameter testosteron dan progestin dimodelkan berdasarkan data farmakokinetik klinis.
class PkProfile {
  const PkProfile(this.id, this.en, this.oral, this.p, {this.hormoneId = 'estradiol'});
  final String id, en;
  String get name => tr(en);
  final bool oral;
  final List<double> p;
  final String hormoneId;
}

const pkProfiles = <PkProfile>[
  // Estradiol (E2) - satuan dasar pg/mL
  PkProfile('e2_enanthate', 'Enanthate', false, [0.708, 875.4, 0.09441, 3.354, 0.4078], hormoneId: 'estradiol'),
  PkProfile('e2_valerate', 'Valerate', false, [0.764, 621.3, 0.2230, 17.62, 1.305], hormoneId: 'estradiol'),
  PkProfile('e2_benzoate', 'Benzoate', false, [0.723, 889.9, 0.5220, 521.9, 5.223], hormoneId: 'estradiol'),
  PkProfile('e2_cypionate', 'Cypionate', false, [0.687, 554.5, 0.0880, 17.95, 0.7177], hormoneId: 'estradiol'),
  PkProfile('e2_cyp_susp', 'Cypionate suspension', false, [0.687, 852.6, 0.0973, 218.67, 6.624], hormoneId: 'estradiol'),
  PkProfile('e2_undecylate', 'Undecylate', false, [0.618, 385.8, 0.02189, 183.4, 1.564], hormoneId: 'estradiol'),
  PkProfile('e2_oral', 'Oral estradiol (rough)', true, [27.6, 8.4, 1.188], hormoneId: 'estradiol'),
  // Perkiraan populasi kasar untuk gel estradiol transdermal harian (model 1 kompartemen [gain/mg, ka, ke]/hari).
  PkProfile('e2_gel', 'Transdermal gel (daily, rough)', true, [23.0, 2.0, 0.46], hormoneId: 'estradiol'),

  // Testosterone (T) - satuan dasar ng/dL
  PkProfile('t_enanthate', 'Enanthate', false, [0.72, 160.0, 0.154, 0.85, 3.2], hormoneId: 'testosterone'),
  PkProfile('t_cypionate', 'Cypionate', false, [0.70, 165.0, 0.140, 0.80, 3.0], hormoneId: 'testosterone'),
  PkProfile('t_propionate', 'Propionate', false, [0.837, 70.0, 0.65, 2.5, 5.0], hormoneId: 'testosterone'),
  PkProfile('t_undecanoate', 'Undecanoate (Nebido)', false, [0.63, 100.0, 0.022, 0.15, 1.5], hormoneId: 'testosterone'),
  PkProfile('t_gel', 'Transdermal gel (daily)', true, [15.0, 2.8, 0.7], hormoneId: 'testosterone'),

  // Progesterone & Progestins (P4) - satuan dasar ng/mL
  PkProfile('mpa_susp', 'Medroxyprogesterone suspension (MPA)', false, [1.0, 1.8, 0.045, 0.45, 3.0], hormoneId: 'progesterone'),
  PkProfile('p4_oral', 'Oral micronized (rough)', true, [0.065, 9.0, 1.8], hormoneId: 'progesterone'),
  PkProfile('p4_rectal', 'Rectal micronized (rough)', true, [0.12, 6.0, 1.2], hormoneId: 'progesterone'),
];

PkProfile? pkOf(String? id) => id == null ? null : pkProfiles.where((p) => p.id == id).firstOrNull;

List<PkProfile> pkProfilesFor(String hormoneId, String route) {
  return pkProfiles.where((p) {
    if (p.hormoneId != hormoneId) return false;
    if (route == 'inj') return !p.oral;
    if (route == 'oral') return p.oral && !p.id.contains('rectal') && !p.id.contains('gel');
    if (route == 'supp') return p.id.contains('rectal');
    if (route == 'gel') return p.id.contains('gel');
    return false;
  }).toList();
}

class Intake {
  const Intake(this.at, this.dose, this.pk);
  final DateTime at;
  final double dose; // mg
  final PkProfile pk;
}

double mgOf(double d, String u) => switch (u.trim().toLowerCase()) {
      'mcg' || 'µg' || 'ug' => d / 1000,
      'g' => d * 1000,
      _ => d,
    };

final double _inactiveDecay = math.log(1e6);
const double _equalRatesThreshold = 1e-8;

double _activeDays(PkProfile m) {
  final kMin = m.oral
      ? math.min(m.p[1], m.p[2])
      : math.min(m.p[2], math.min(m.p[3], m.p[4]));
  return kMin <= 0 ? 0.0 : _inactiveDecay / kMin;
}

double _repeatedRateLimit(double r, double s, double dt) {
  final gap = s - r;
  return (math.exp(-s * dt) + math.exp(-r * dt) * (gap * dt - 1)) / (gap * gap);
}

double _batemanSum(double k1, double k2, double k3, double dt) {
  bool equal(double a, double b) => (a - b).abs() * dt <= _equalRatesThreshold;
  final k1k2 = equal(k1, k2), k1k3 = equal(k1, k3), k2k3 = equal(k2, k3);
  if ((k1k2 && k1k3) || (k1k2 && k2k3) || (k1k3 && k2k3)) {
    return dt * dt * math.exp(-k1 * dt) / 2;
  }
  if (k1k2) return _repeatedRateLimit(k1, k3, dt);
  if (k1k3) return _repeatedRateLimit(k1, k2, dt);
  if (k2k3) return _repeatedRateLimit(k2, k1, dt);
  final a = math.exp(-k1 * dt) / ((k1 - k2) * (k1 - k3));
  final b = math.exp(-k2 * dt) / ((k1 - k2) * (k2 - k3));
  final c = math.exp(-k3 * dt) / ((k1 - k3) * (k2 - k3));
  return a - b + c;
}

double _conc(Intake i, DateTime t) {
  if (i.dose <= 0 || !i.dose.isFinite) return 0;
  final dt = t.difference(i.at).inMinutes / 1440.0;
  final m = i.pk;
  if (dt <= 0 || dt >= _activeDays(m)) return 0;
  if (m.oral) {
    final g = m.p[0], ka = m.p[1], ke = m.p[2];
    if ((ka - ke).abs() * dt <= _equalRatesThreshold) {
      return i.dose * g * ka * dt * math.exp(-ke * dt);
    }
    return i.dose * g * ka / (ka - ke) * (math.exp(-ke * dt) - math.exp(-ka * dt));
  }
  final f = m.p[0], auc = m.p[1], k1 = m.p[2], k2 = m.p[3], k3 = m.p[4];
  return i.dose * f * auc * k1 * k2 * k3 * _batemanSum(k1, k2, k3, dt);
}

/// Level (dalam satuan dasar hormon) pada waktu [t].
double levelAt(List<Intake> xs, DateTime t) => xs.fold(0.0, (s, i) => s + _conc(i, t));

/// Ubah catatan dosis jadi daftar asupan untuk satu hormon (hanya terapi yang punya profil simulasi).
List<Intake> intakesFor(String hormoneId, List<Therapy> ths, List<DoseLog> logs) {
  final byId = {for (final t in ths) t.id: t};
  final out = <Intake>[];
  for (final l in logs) {
    if (l.skipped) continue;
    final t = byId[l.therapyId];
    if (t == null) continue;
    final pkPrimary = pkOf(t.pk);
    if (pkPrimary != null && t.hormoneId == hormoneId) {
      final d1 = mgOf(l.dose ?? t.dose, t.doseUnit);
      if (d1 > 0 && d1.isFinite) out.add(Intake(l.at, d1, pkPrimary));
    }
    final pkSecondary = pkOf(t.secondaryPk);
    final secDose = l.secondaryDose ?? t.secondaryDose;
    if (pkSecondary != null && t.secondaryHormoneId == hormoneId && secDose != null) {
      final d2 = mgOf(secDose, t.secondaryDoseUnit ?? 'mg');
      if (d2 > 0 && d2.isFinite) out.add(Intake(l.at, d2, pkSecondary));
    }
  }
  return out;
}

List<FlSpot> simSpots(List<Intake> xs, DateTime t0, DateTime t1, {double scale = 1, int n = 300}) {
  if (xs.isEmpty) return [];
  final active = [
    for (final i in xs)
      if (i.dose > 0 &&
          i.dose.isFinite &&
          i.at.isBefore(t1) &&
          t0.difference(i.at).inMinutes / 1440.0 < _activeDays(i.pk))
        i,
  ];
  final minutes = t1.difference(t0).inMinutes.toDouble();
  return [
    for (var k = 0; k <= n; k++)
      FlSpot(minutes * k / n / 1440, levelAt(active, t0.add(Duration(minutes: (minutes * k / n).round()))) * scale),
  ];
}

/// Faktor skala (median lab / simulasi, dibatasi 0.1..10.0) dan jumlah hasil lab yang dipakai.
(double, int) calibration(List<Intake> xs, List<Lab> labs) {
  final r = <double>[];
  for (final l in labs) {
    if (l.cmp != null || !l.base.isFinite || l.base <= 0) continue;
    final s = levelAt(xs, l.at);
    if (s > 1) r.add(l.base / s);
  }
  if (r.isEmpty) return (1.0, 0);
  r.sort();
  final mid = r.length ~/ 2;
  final median = r.length.isOdd ? r[mid] : (r[mid - 1] + r[mid]) / 2;
  return (median.clamp(0.1, 10.0).toDouble(), r.length);
}

/// Asupan perkiraan dari jadwal mendatang (dosis bawaan terapi), untuk pratinjau kurva.
List<Intake> projectedIntakes(
  String hormoneId,
  List<Therapy> ths,
  List<DoseLog> logs,
  Prefs prefs, {
  int aheadDays = 60,
  DateTime? now,
}) {
  final t0 = now ?? DateTime.now();
  final fake = [
    for (final s in buildSlots(ths, logs, prefs, back: 0, ahead: aheadDays))
      if (s.pending && s.at.isAfter(t0))
        DoseLog(id: 'proj', therapyId: s.t.id, at: s.at),
  ];
  return intakesFor(hormoneId, ths, fake);
}

/// Puncak dan titik terendah kurva (melewati nol di awal sebelum dosis pertama).
({double peak, double trough})? peakTrough(List<FlSpot> spots) {
  final i0 = spots.indexWhere((s) => s.y > 0);
  if (i0 < 0) return null;
  final ys = spots.sublist(i0).map((s) => s.y);
  return (peak: ys.reduce(math.max), trough: ys.reduce(math.min));
}
