import 'l10n.dart';
import 'models.dart';

/// Styling direction chosen by the user (non-judgmental wardrobe preference).
enum StyleGoal { soft, structured }

/// Classic fashion silhouette categories derived from personal proportions only.
enum SilhouetteType {
  softInvertedTriangle,
  hourglass,
  pear,
  balancedRectangle,
}

class StylingTip {
  const StylingTip({required this.category, required this.body});
  final String category;
  final String body;
}

class BodyStylingProfile {
  const BodyStylingProfile({
    required this.silhouette,
    required this.goal,
    required this.isPartial,
    required this.tags,
    required this.summary,
    required this.tips,
    required this.flatteringCuts,
    required this.lessBalancedCuts,
  });

  final SilhouetteType silhouette;
  final StyleGoal goal;
  final bool isPartial;
  final List<String> tags;
  final String summary;
  final List<StylingTip> tips;
  final List<String> flatteringCuts;
  final List<String> lessBalancedCuts;

  String get silhouetteLabel => switch (silhouette) {
        SilhouetteType.softInvertedTriangle => tr('Soft Inverted Triangle'),
        SilhouetteType.hourglass => tr('Balanced Hourglass'),
        SilhouetteType.pear => tr('Soft Pear / Triangle'),
        SilhouetteType.balancedRectangle => tr('Balanced Rectangle'),
      };

  String get goalLabel => goal == StyleGoal.soft
      ? tr('Soft / Feminine')
      : tr('Structured / Masculine');
}

/// Picks a gentle default styling direction based on active therapies.
/// Users can always toggle freely inside the Styling Guide sheet.
StyleGoal defaultStyleGoalFor(List<Therapy> therapies) {
  final hasT = therapies.any((t) =>
      t.hormoneId == 'testosterone' || t.secondaryHormoneId == 'testosterone');
  final hasE = therapies.any((t) =>
      t.hormoneId == 'estradiol' || t.secondaryHormoneId == 'estradiol');
  if (hasT && !hasE) return StyleGoal.structured;
  return StyleGoal.soft;
}

/// Analyzes personal body measurements into a fashion silhouette & wardrobe guide.
/// Returns `null` when fewer than two proportion metrics are available.
BodyStylingProfile? analyzeBodyStyling(
  BodyMeasurement m, {
  StyleGoal goal = StyleGoal.soft,
}) {
  final bust = m.bustCm;
  final underbust = m.underbustCm;
  final waist = m.waistCm;
  final highHip = m.highHipCm;
  final hips = m.hipsCm;
  final shoulder = m.shoulderCm;
  final height = m.height;
  final torso = m.torsoLengthCm;
  final neck = m.neckCm;
  final armLen = m.armLengthCm;

  final hasUpper = bust != null || shoulder != null || underbust != null;
  final hasWaist = waist != null && waist > 0;
  final hasHips = hips != null && hips > 0;

  final metricCount =
      (hasUpper ? 1 : 0) + (hasWaist ? 1 : 0) + (hasHips ? 1 : 0);
  if (metricCount < 2) return null;

  final isPartial = !hasHips || (!hasWaist && !hasUpper) || (bust == null && shoulder == null);
  final whr = (hasWaist && hasHips) ? (waist / hips) : null;

  // Approximate standing hip breadth from full hip circumference (~H / 2.75)
  // so straight-line bideltoid shoulder breadth is compared on the same geometric scale.
  final shoulderToHipIndex = (shoulder != null && shoulder > 0 && hasHips)
      ? shoulder / (hips / 2.75)
      : null;
  final bustToHipRatio =
      (bust != null && bust > 0 && hasHips) ? (bust / hips) : null;

  final SilhouetteType silhouette;
  if (shoulderToHipIndex != null && shoulderToHipIndex >= 1.24) {
    silhouette = SilhouetteType.softInvertedTriangle;
  } else if (bustToHipRatio != null && bustToHipRatio >= 1.07) {
    silhouette = SilhouetteType.softInvertedTriangle;
  } else if (shoulderToHipIndex != null &&
      shoulderToHipIndex <= 1.04 &&
      (bustToHipRatio == null || bustToHipRatio <= 0.96)) {
    silhouette = SilhouetteType.pear;
  } else if (bustToHipRatio != null && bustToHipRatio <= 0.93) {
    silhouette = SilhouetteType.pear;
  } else if (whr != null && whr <= 0.77) {
    if (bust == null && shoulder == null) {
      silhouette = SilhouetteType.pear;
    } else {
      silhouette = SilhouetteType.hourglass;
    }
  } else if (bust == null &&
      shoulder == null &&
      underbust != null &&
      hasHips &&
      (underbust / hips) >= 0.94) {
    silhouette = SilhouetteType.softInvertedTriangle;
  } else {
    silhouette = SilhouetteType.balancedRectangle;
  }

  // Proportion tags
  final tags = <String>[];
  if (height != null && height > 0) {
    if (height < 160) {
      tags.add(tr('Petite · {0} cm', [fmt(height)]));
    } else if (height >= 172) {
      tags.add(tr('Tall · {0} cm', [fmt(height)]));
    }
  }

  tags.add(switch (silhouette) {
    SilhouetteType.softInvertedTriangle => tr('Shoulder-led frame'),
    SilhouetteType.hourglass => tr('Defined waist'),
    SilhouetteType.pear => tr('Hip-led balance'),
    SilhouetteType.balancedRectangle => tr('Even proportions'),
  });

  String? torsoClass;
  if (torso != null && torso > 0 && height != null && height > 0) {
    final ratio = torso / height;
    if (ratio < 0.24) {
      torsoClass = 'short';
      tags.add(tr('Short torso'));
    } else if (ratio > 0.27) {
      torsoClass = 'long';
      tags.add(tr('Long torso'));
    }
  }

  String? highHipNote;
  if (highHip != null && highHip > 0 && hasHips) {
    final diff = hips - highHip;
    if (diff >= 9.0) {
      highHipNote = tr(
          'Your lower hip curves fuller than your high hip—fluid A-line and bias-cut bottoms drape smoothly.');
    } else if (diff <= 4.0) {
      highHipNote = tr(
          'Your high hip sits close to your full hip—mid-to-high rise waistbands fit cleanly without gapping.');
    }
  }

  final isPetite = height != null && height > 0 && height < 160;
  final isTall = height != null && height >= 172;

  String extraTop = '';
  if (neck != null && neck > 0) {
    extraTop = goal == StyleGoal.soft
        ? ' ${tr('Open necklines (V, scoop, or relaxed collars) keep your neckline comfortable and airy.')}'
        : ' ${tr('Structured collars with ~1–2 cm ease around your {0} cm neck sit crisp and comfortable.', [fmt(neck)])}';
  }

  String extraBottom = '';
  if (highHipNote != null) {
    extraBottom = ' $highHipNote';
  }

  final extraPropParts = <String>[];
  if (isPetite) {
    extraPropParts.add(goal == StyleGoal.soft
        ? tr('Cropped layers ending at the natural waist lengthen a petite {0} cm frame.', [fmt(height)])
        : tr('Clean ankle-break hems and waist-length jackets prevent bunching on a petite {0} cm frame.', [fmt(height)]));
  } else if (isTall) {
    extraPropParts.add(goal == StyleGoal.soft
        ? tr('Midi-to-maxi lengths and soft belt contrasts break up vertical lines gracefully on a {0} cm frame.', [fmt(height)])
        : tr('Relaxed outerwear and color-blocked layers add balanced visual weight to a tall {0} cm frame.', [fmt(height)]));
  }
  if (torsoClass == 'short') {
    extraPropParts.add(tr(
        'With a shorter torso, mid-rise bottoms and untucked tops slightly below the waistband elongate your upper line.'));
  } else if (torsoClass == 'long') {
    extraPropParts.add(tr(
        'With a longer torso, high-waisted bottoms and cropped layers create a balanced leg-to-torso proportion.'));
  }
  if (armLen != null && armLen > 0) {
    extraPropParts.add(tr(
        'Keep your {0} cm sleeve length in mind—3/4 or cuffed sleeves are an easy, polished fit.',
        [fmt(armLen)]));
  }

  final content = _contentFor(silhouette, goal);
  final tips = <StylingTip>[
    StylingTip(
      category: tr('Tops & Necklines'),
      body: '${content.tops}$extraTop',
    ),
    StylingTip(
      category: tr('Bottoms & Waist'),
      body: '${content.bottoms}$extraBottom',
    ),
    StylingTip(
      category: tr('Balance & Fit'),
      body: extraPropParts.isEmpty
          ? content.balance
          : '${content.balance} ${extraPropParts.first}',
    ),
  ];

  return BodyStylingProfile(
    silhouette: silhouette,
    goal: goal,
    isPartial: isPartial,
    tags: tags,
    summary: content.summary,
    tips: tips,
    flatteringCuts: content.flattering,
    lessBalancedCuts: content.lessBalanced,
  );
}

class _StyleCopy {
  const _StyleCopy({
    required this.summary,
    required this.tops,
    required this.bottoms,
    required this.balance,
    required this.flattering,
    required this.lessBalanced,
  });

  final String summary;
  final String tops;
  final String bottoms;
  final String balance;
  final List<String> flattering;
  final List<String> lessBalanced;
}

_StyleCopy _contentFor(SilhouetteType s, StyleGoal goal) {
  final soft = goal == StyleGoal.soft;
  switch (s) {
    case SilhouetteType.softInvertedTriangle:
      if (soft) {
        return _StyleCopy(
          summary: tr(
              'Softening the shoulder line and adding gentle volume at the hips creates an effortless hourglass balance.'),
          tops: tr(
              'V-neck, scoop neck, wrap tops, and soft raglan or 3/4 sleeves draw the eye inward and soften shoulder width.'),
          bottoms: tr(
              'High-waisted A-line skirts, pleated skirts, wide-leg trousers, or flare jeans add natural lower-body curve.'),
          balance: tr(
              'Pairing slightly darker or matte tops with lighter or textured bottoms naturally balances upper and lower proportions.'),
          flattering: [
            tr('V-neck & wrap tops'),
            tr('High-waist A-line / wide-leg'),
            tr('Soft raglan or 3/4 sleeves'),
          ],
          lessBalanced: [
            tr('Wide stiff boat necks'),
            tr('Shoulder pads / stiff caps'),
            tr('Ultra-tight low-rise skinnies'),
          ],
        );
      }
      return _StyleCopy(
        summary: tr(
            'Your natural shoulder frame already reads crisp and athletic—clean vertical lines keep proportions sharp.'),
        tops: tr(
            'Structured overshirts, crewnecks, and boxy cropped jackets highlight a clean athletic V-taper.'),
        bottoms: tr(
            'Straight-leg or relaxed tapered trousers worn slightly lower keep a grounded, balanced line.'),
        balance: tr(
            'Monochrome layers and mid-weight fabrics drape cleanly without clinging or exaggerating taper.'),
        flattering: [
          tr('Boxy tees & overshirts'),
          tr('Straight / athletic taper'),
          tr('Clean mid-weight fabrics'),
        ],
        lessBalanced: [
          tr('Overly long boxy shirts'),
          tr('Heavy pooled trouser cuffs'),
          tr('Thin clingy jersey knits'),
        ],
      );

    case SilhouetteType.hourglass:
      if (soft) {
        return _StyleCopy(
          summary: tr(
              'Shoulders and hips align naturally with a clear waist—following your natural lines works effortlessly.'),
          tops: tr(
              'Sweetheart, scoop, and fitted wrap tops follow your balanced upper frame without adding extra bulk.'),
          bottoms: tr(
              'High-rise tailored trousers, midi slip skirts, or belted dresses highlight your natural waist cleanly.'),
          balance: tr(
              'Soft draping fabrics keep the silhouette fluid instead of hiding your waist under stiff boxy layers.'),
          flattering: [
            tr('Wrap & belted silhouettes'),
            tr('High-rise tailored pants'),
            tr('Soft draping fabrics'),
          ],
          lessBalanced: [
            tr('Unshaped boxy shifts'),
            tr('Stiff bulk at the waist'),
            tr('Heavy hip cargo pockets'),
          ],
        );
      }
      return _StyleCopy(
        summary: tr(
            'Structured outer layers straighten the midsection cleanly when you want a streamlined, architectural outline.'),
        tops: tr(
            'Open utility jackets, straight-cut button-downs, and mid-weight tees create a clean straight torso line.'),
        bottoms: tr(
            'Mid-rise straight or relaxed carpenter pants reduce taper contrast from waist to hip.'),
        balance: tr(
            'Slightly heavier cotton, twill, or denim holds its own clean straight line over curves.'),
        flattering: [
          tr('Straight-cut overshirts'),
          tr('Mid-rise straight denim'),
          tr('Structured cotton & twill'),
        ],
        lessBalanced: [
          tr('Cinching waist belts'),
          tr('Clingy stretch knits'),
          tr('High-rise tapered cuts'),
        ],
      );

    case SilhouetteType.pear:
      if (soft) {
        return _StyleCopy(
          summary: tr(
              'Drawing subtle attention upward balances your fuller hip line while keeping your waist softly defined.'),
          tops: tr(
              'Boat necks, square necks, light tones, or gentle puff and flutter sleeves visually open the upper frame.'),
          bottoms: tr(
              'A-line skirts, wide-leg trousers, and soft fluid fabrics skim comfortably over the hips.'),
          balance: tr(
              'Brighter or textured tops paired with clean darker bottoms create effortless top-to-bottom harmony.'),
          flattering: [
            tr('Square & boat necklines'),
            tr('Light or textured tops'),
            tr('Flowy A-line / wide-leg'),
          ],
          lessBalanced: [
            tr('Heavy hip-level pockets'),
            tr('Hems ending at widest hip'),
            tr('Very dark tight tops'),
          ],
        );
      }
      return _StyleCopy(
        summary: tr(
            'Adding crisp structure up top evens out the torso-to-hip line for a relaxed, squared-off silhouette.'),
        tops: tr(
            'Structured chore or denim jackets and crisp layered collars broaden the upper frame cleanly.'),
        bottoms: tr(
            'Dark straight-leg or relaxed-fit trousers keep the lower half streamlined and balanced.'),
        balance: tr(
            'Untucked tops ending right at the upper hip bone smooth the transition from waist to hip.'),
        flattering: [
          tr('Chore & denim jackets'),
          tr('Dark straight trousers'),
          tr('Layered collar shirts'),
        ],
        lessBalanced: [
          tr('Tight tapered skinnies'),
          tr('Short clingy cropped tops'),
          tr('High-contrast hip belts'),
        ],
      );

    case SilhouetteType.balancedRectangle:
      if (soft) {
        return _StyleCopy(
          summary: tr(
              'Even proportions give you total flexibility—gentle waist emphasis creates soft curve wherever you like.'),
          tops: tr(
              'Wrap tops, peplum hems, or French-tucked blouses create instant waist definition without effort.'),
          bottoms: tr(
              'High-waisted pleated skirts, paperbag waists, or mom jeans add gentle fullness at the hips.'),
          balance: tr(
              'Belts, tie-waists, and subtle color contrast at the waist naturally shape the silhouette.'),
          flattering: [
            tr('Wrap & tie-waist tops'),
            tr('Pleated / paperbag waists'),
            tr('Waist-level color contrast'),
          ],
          lessBalanced: [
            tr('Shapeless straight shifts'),
            tr('Stiff low-rise tubes'),
            tr('Single-column boxy cuts'),
          ],
        );
      }
      return _StyleCopy(
        summary: tr(
            'Clean straight lines suit your balanced frame effortlessly—play with texture and crisp layering.'),
        tops: tr(
            'Crisp button-downs, boxy tees, and minimal overshirts sit cleanly without pulling or bunching.'),
        bottoms: tr(
            'Straight-leg chinos or relaxed denim keep proportions modern, crisp, and effortless.'),
        balance: tr(
            'Layering an open overshirt or jacket over a fitted base adds subtle shoulder and chest dimension.'),
        flattering: [
          tr('Minimal overshirts'),
          tr('Relaxed straight chinos'),
          tr('Clean layered textures'),
        ],
        lessBalanced: [
          tr('Overly cinched waists'),
          tr('Excessive waist frills'),
          tr('Overly long shapeless drapes'),
        ],
      );
  }
}

/// Quick reference how-to-measure guides for all 20 body measurement fields.
class MeasurementGuideItem {
  const MeasurementGuideItem(this.labelKey, this.hintKey);
  final String labelKey;
  final String hintKey;
}

const measurementGuides = <MeasurementGuideItem>[
  MeasurementGuideItem('Full Bust',
      'Wrap tape horizontally around the fullest part of your chest/bust while breathing normally.'),
  MeasurementGuideItem('Underbust',
      'Wrap tape snugly directly beneath your chest/bust line (bra band line) on a relaxed exhale.'),
  MeasurementGuideItem('Natural Waist',
      'Wrap tape around the narrowest part of your torso, usually slightly above your navel.'),
  MeasurementGuideItem('High Hip',
      'Wrap tape around your upper hip bones (about 7–10 cm below natural waist, mid-rise line).'),
  MeasurementGuideItem('Full Hips',
      'Stand with feet together and wrap tape horizontally around the fullest part of your hips/buttocks.'),
  MeasurementGuideItem('Shoulder (Straight)',
      'Measure a straight line across the outer edges of both shoulders (wall-to-wall), NOT wrapped around.'),
  MeasurementGuideItem('Neck',
      'Wrap tape loosely around the base of your neck where a shirt collar rests (one finger ease).'),
  MeasurementGuideItem('Upper Arm',
      'Relax your arm at your side and wrap tape around the fullest part of your upper arm.'),
  MeasurementGuideItem('Wrist',
      'Wrap tape gently right above the wrist bone for cuff, watch, and frame scale sizing.'),
  MeasurementGuideItem('Arm / Sleeve Length',
      'Measure from the outer shoulder point down along a slightly bent elbow to your wrist bone.'),
  MeasurementGuideItem('Torso Length',
      'Measure down the center of your back from the base of your neck to your natural waistline.'),
  MeasurementGuideItem('Thigh',
      'Stand relaxed and wrap tape horizontally around the fullest part of your upper thigh.'),
  MeasurementGuideItem('Calf',
      'Wrap tape horizontally around the widest part of your lower leg/calf while standing.'),
  MeasurementGuideItem('Ankle',
      'Wrap tape just above your ankle bone for cropped trousers and boot fit.'),
  MeasurementGuideItem('Inseam',
      'Measure vertically along the inside of your leg from crotch seam down to your ankle bone.'),
  MeasurementGuideItem('Outseam',
      'Measure along the outside of your leg from your natural waist down to your ankle bone.'),
  MeasurementGuideItem('Foot Length',
      'Stand on paper with heel against a wall, mark longest toe, and measure straight from wall to mark.'),
  MeasurementGuideItem('Height & Weight',
      'Measure barefoot standing tall against a wall; weigh consistently (e.g. morning).'),
];

/// Computes the signed difference (`latest - baseline`) converted into [latestUnit]
/// when [convertUnits] is true, so mixed `cm`/`in` logs still produce accurate deltas.
double? measurementDelta(
  double? latestVal,
  double? baselineVal, {
  String latestUnit = 'cm',
  String baselineUnit = 'cm',
  bool convertUnits = true,
}) {
  if (latestVal == null || baselineVal == null) return null;
  double baseInLatest = baselineVal;
  if (convertUnits && latestUnit != baselineUnit) {
    baseInLatest =
        latestUnit == 'cm' ? baselineVal * 2.54 : baselineVal / 2.54;
  }
  return latestVal - baseInLatest;
}

/// Formats a signed delta string such as `+2` or `-1.5`; returns null for negligible changes.
String? formatMeasurementDelta(double? delta) {
  if (delta == null || !delta.isFinite || delta.abs() < 0.05) return null;
  final sign = delta > 0 ? '+' : '-';
  return '$sign${fmt(delta.abs())}';
}

/// Matching Movement Coach focus suggestion for the current styling profile.
({String title, String subtitle}) suggestedMovementFor(
    BodyStylingProfile profile) {
  if (profile.goal == StyleGoal.structured) {
    return (
      title: tr('Upper Body & Core Routine'),
      subtitle: tr('Shoulders, back & core strength in Movement Coach'),
    );
  }
  if (profile.silhouette == SilhouetteType.softInvertedTriangle ||
      profile.silhouette == SilhouetteType.balancedRectangle) {
    return (
      title: tr('Lower Body & Posture Routine'),
      subtitle: tr('Glutes, hips & gentle posture flow in Movement Coach'),
    );
  }
  return (
    title: tr('Posture, Core & Grace Flow'),
    subtitle: tr('Balanced lower-body strength & posture in Movement Coach'),
  );
}

/// Formats a clean, shopping- and tailor-ready plain-text size card.
/// Private notes are strictly excluded.
String formatSizeCard(BodyMeasurement m, {BodyStylingProfile? styling}) {
  final lines = <String>[tr('Size & Measurements Card')];
  final u = m.unit;

  final fitLines = <String>[];
  final bra = m.braSize;
  if (bra != null) {
    fitLines.add('${tr('Bra')}: ${bra.usUk} / ${bra.euId} (Cup ${bra.cup})');
  }
  if (m.topSize != null) {
    fitLines.add('${tr('Top / Shirt')}: ${m.topSize}');
  }
  if (m.bottomSize != null) {
    fitLines.add('${tr('Bottom / Pants')}: ${m.bottomSize}');
  }
  if (m.displayShoeSize != null) {
    fitLines.add('${tr('Shoes')}: ${m.displayShoeSize}');
  }
  if (styling != null) {
    fitLines.add('${tr('Silhouette')}: ${styling.silhouetteLabel}');
  }
  if (fitLines.isNotEmpty) {
    lines.add('');
    lines.addAll(fitLines);
  }

  final measureLines = <String>[];
  void add(String label, double? val, String unit) {
    if (val != null) measureLines.add('• $label: ${fmt(val)} $unit');
  }

  add(tr('Height'), m.height, 'cm');
  add(tr('Full Bust'), m.bust, u);
  add(tr('Underbust'), m.underbust, u);
  add(tr('Waist'), m.waist, u);
  add(tr('High Hip'), m.highHip, u);
  add(tr('Hips'), m.hips, u);
  add(tr('Shoulder'), m.shoulder, u);
  add(tr('Neck'), m.neck, u);
  add(tr('Upper Arm'), m.upperArm, u);
  add(tr('Wrist'), m.wrist, u);
  add(tr('Arm Length'), m.armLength, u);
  add(tr('Torso Length'), m.torsoLength, u);
  add(tr('Thigh'), m.thigh, u);
  add(tr('Calf'), m.calf, u);
  add(tr('Ankle'), m.ankle, u);
  add(tr('Inseam'), m.inseam, u);
  add(tr('Outseam'), m.outseam, u);
  add(tr('Foot Length'), m.footLength, u);

  if (measureLines.isNotEmpty) {
    lines.add('');
    lines.addAll(measureLines);
  }

  return lines.join('\n');
}
