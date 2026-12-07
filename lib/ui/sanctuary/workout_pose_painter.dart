import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../l10n.dart';
import '../../theme.dart';
import '../../workout_catalog.dart';

/// Virtual stage dimensions (320x190, floor at y=160) so limb proportions stay
/// anatomically true across every phone, tablet, and desktop aspect ratio.
const double _kStageW = 320.0;
const double _kStageH = 190.0;
const double _kFloorY = 160.0;

/// Joint skeleton in virtual stage coordinates (320x190) used to interpolate
/// smoothly between Start and End poses with constant limb lengths.
class _PoseFrame {
  const _PoseFrame({
    required this.head,
    required this.shoulder,
    required this.hip,
    required this.knee,
    required this.ankle,
    required this.toe,
    required this.elbow,
    required this.hand,
    this.kneeBack,
    this.ankleBack,
    this.toeBack,
    this.elbowBack,
    this.handBack,
    this.spineMid,
    this.faceDir = const Offset(1, 0),
    this.focusJoint,
    this.arrowStart,
    this.arrowControl,
    this.arrowEnd,
    this.hasWall = false,
    this.hasChair = false,
    this.hasMat = false,
    this.hasCushion = false,
    this.hasDumbbells = false,
    this.isFrontView = false,
    this.isHold = false,
  });

  final Offset head;
  final Offset shoulder;
  final Offset hip;
  final Offset knee;
  final Offset ankle;
  final Offset toe;
  final Offset elbow;
  final Offset hand;
  final Offset? kneeBack;
  final Offset? ankleBack;
  final Offset? toeBack;
  final Offset? elbowBack;
  final Offset? handBack;
  final Offset? spineMid;
  final Offset faceDir;
  final Offset? focusJoint;
  final Offset? arrowStart;
  final Offset? arrowControl;
  final Offset? arrowEnd;
  final bool hasWall;
  final bool hasChair;
  final bool hasMat;
  final bool hasCushion;
  final bool hasDumbbells;
  final bool isFrontView;
  final bool isHold;

  static _PoseFrame lerp(_PoseFrame a, _PoseFrame b, double t) {
    Offset lp(Offset p, Offset q) => Offset(
          lerpDouble(p.dx, q.dx, t)!,
          lerpDouble(p.dy, q.dy, t)!,
        );
    Offset? lpOpt(Offset? p, Offset? q) {
      if (p == null && q == null) return null;
      return lp(p ?? q!, q ?? p!);
    }

    return _PoseFrame(
      head: lp(a.head, b.head),
      shoulder: lp(a.shoulder, b.shoulder),
      hip: lp(a.hip, b.hip),
      knee: lp(a.knee, b.knee),
      ankle: lp(a.ankle, b.ankle),
      toe: lp(a.toe, b.toe),
      elbow: lp(a.elbow, b.elbow),
      hand: lp(a.hand, b.hand),
      kneeBack: lpOpt(a.kneeBack, b.kneeBack),
      ankleBack: lpOpt(a.ankleBack, b.ankleBack),
      toeBack: lpOpt(a.toeBack, b.toeBack),
      elbowBack: lpOpt(a.elbowBack, b.elbowBack),
      handBack: lpOpt(a.handBack, b.handBack),
      spineMid: lpOpt(a.spineMid, b.spineMid),
      faceDir: lp(a.faceDir, b.faceDir),
      focusJoint: lpOpt(a.focusJoint, b.focusJoint),
      arrowStart: a.arrowStart ?? b.arrowStart,
      arrowControl: a.arrowControl ?? b.arrowControl,
      arrowEnd: a.arrowEnd ?? b.arrowEnd,
      hasWall: a.hasWall || b.hasWall,
      hasChair: a.hasChair || b.hasChair,
      hasMat: a.hasMat || b.hasMat,
      hasCushion: a.hasCushion || b.hasCushion,
      hasDumbbells: a.hasDumbbells || b.hasDumbbells,
      isFrontView: a.isFrontView || b.isFrontView,
      isHold: a.isHold || b.isHold,
    );
  }
}

(_PoseFrame start, _PoseFrame end) _framesFor(PoseKind kind) {
  switch (kind) {
    // 1. Glute Bridge: supine on mat, heels grounded, hips drive up into a straight line.
    case PoseKind.gluteBridge:
      const a = _PoseFrame(
        head: Offset(72, 146),
        shoulder: Offset(92, 148),
        hip: Offset(138, 151),
        knee: Offset(168, 118),
        ankle: Offset(186, 153),
        toe: Offset(201, 154),
        kneeBack: Offset(173, 120),
        ankleBack: Offset(191, 153),
        toeBack: Offset(205, 154),
        elbow: Offset(114, 152),
        hand: Offset(138, 153),
        faceDir: Offset(0.15, -1),
        focusJoint: Offset(138, 151),
        arrowStart: Offset(138, 142),
        arrowControl: Offset(130, 126),
        arrowEnd: Offset(135, 108),
        hasMat: true,
      );
      const b = _PoseFrame(
        head: Offset(72, 146),
        shoulder: Offset(92, 145),
        hip: Offset(136, 114),
        knee: Offset(172, 112),
        ankle: Offset(186, 153),
        toe: Offset(201, 154),
        kneeBack: Offset(177, 114),
        ankleBack: Offset(191, 153),
        toeBack: Offset(205, 154),
        elbow: Offset(114, 152),
        hand: Offset(138, 153),
        faceDir: Offset(0.15, -1),
        focusJoint: Offset(136, 114),
        hasMat: true,
      );
      return (a, b);

    // 2. Bodyweight / Chair Squat: stand tall in front of chair, send hips back & down.
    case PoseKind.squat:
      const a = _PoseFrame(
        head: Offset(166, 30),
        shoulder: Offset(166, 46),
        hip: Offset(164, 90),
        knee: Offset(166, 124),
        ankle: Offset(164, 155),
        toe: Offset(180, 155),
        kneeBack: Offset(161, 124),
        ankleBack: Offset(159, 155),
        toeBack: Offset(174, 155),
        elbow: Offset(172, 70),
        hand: Offset(180, 90),
        faceDir: Offset(1, 0),
        focusJoint: Offset(164, 90),
        arrowStart: Offset(156, 86),
        arrowControl: Offset(136, 94),
        arrowEnd: Offset(128, 112),
        hasChair: true,
      );
      const b = _PoseFrame(
        head: Offset(164, 58),
        shoulder: Offset(154, 73),
        hip: Offset(130, 116),
        knee: Offset(169, 118),
        ankle: Offset(164, 155),
        toe: Offset(180, 155),
        kneeBack: Offset(164, 119),
        ankleBack: Offset(159, 155),
        toeBack: Offset(174, 155),
        elbow: Offset(178, 76),
        hand: Offset(202, 72),
        faceDir: Offset(1, 0.1),
        focusJoint: Offset(130, 116),
        hasChair: true,
      );
      return (a, b);

    // 3. Supported Split Squat: staggered stance with back heel lifted, drop back knee down.
    case PoseKind.splitSquat:
      const a = _PoseFrame(
        head: Offset(160, 30),
        shoulder: Offset(160, 46),
        hip: Offset(158, 90),
        knee: Offset(180, 122),
        ankle: Offset(186, 155),
        toe: Offset(202, 155),
        kneeBack: Offset(134, 122),
        ankleBack: Offset(118, 146),
        toeBack: Offset(129, 155),
        elbow: Offset(164, 70),
        hand: Offset(176, 84),
        elbowBack: Offset(148, 70),
        handBack: Offset(146, 86),
        faceDir: Offset(1, 0),
        focusJoint: Offset(180, 122),
        arrowStart: Offset(146, 98),
        arrowControl: Offset(145, 116),
        arrowEnd: Offset(145, 134),
      );
      const b = _PoseFrame(
        head: Offset(160, 56),
        shoulder: Offset(160, 72),
        hip: Offset(158, 115),
        knee: Offset(190, 120),
        ankle: Offset(186, 155),
        toe: Offset(202, 155),
        kneeBack: Offset(144, 148),
        ankleBack: Offset(118, 146),
        toeBack: Offset(129, 155),
        elbow: Offset(168, 92),
        hand: Offset(186, 94),
        elbowBack: Offset(148, 92),
        handBack: Offset(146, 108),
        faceDir: Offset(1, 0),
        focusJoint: Offset(190, 120),
      );
      return (a, b);

    // 4. Side-Lying Clamshell: 3/4 side-lying on mat, head propped comfortably on
    // bottom forearm, feet stay touching together while top knee opens wide upward.
    case PoseKind.clamshell:
      const a = _PoseFrame(
        head: Offset(86, 106),
        shoulder: Offset(108, 124),
        hip: Offset(156, 136),
        knee: Offset(192, 138),
        ankle: Offset(168, 153),
        toe: Offset(181, 154),
        kneeBack: Offset(193, 146),
        ankleBack: Offset(168, 155),
        toeBack: Offset(181, 156),
        elbow: Offset(132, 130),
        hand: Offset(152, 128),
        elbowBack: Offset(90, 151),
        handBack: Offset(88, 120),
        faceDir: Offset(0.9, 0.25),
        focusJoint: Offset(192, 138),
        arrowStart: Offset(198, 134),
        arrowControl: Offset(204, 112),
        arrowEnd: Offset(186, 94),
        hasMat: true,
      );
      const b = _PoseFrame(
        head: Offset(86, 106),
        shoulder: Offset(108, 124),
        hip: Offset(156, 136),
        knee: Offset(178, 96),
        ankle: Offset(168, 153),
        toe: Offset(181, 154),
        kneeBack: Offset(193, 146),
        ankleBack: Offset(168, 155),
        toeBack: Offset(181, 156),
        elbow: Offset(132, 130),
        hand: Offset(152, 128),
        elbowBack: Offset(90, 151),
        handBack: Offset(88, 120),
        faceDir: Offset(0.9, 0.25),
        focusJoint: Offset(178, 96),
        hasMat: true,
      );
      return (a, b);

    // 5. Quadruped Hip Abduction (Fire Hydrant): hands & knees facing left, 3/4 view
    // showing bent 90-degree leg swinging clearly out & up to the side.
    case PoseKind.quadrupedHip:
      const a = _PoseFrame(
        head: Offset(88, 86),
        shoulder: Offset(110, 96),
        hip: Offset(156, 96),
        knee: Offset(156, 132),
        ankle: Offset(178, 152),
        toe: Offset(189, 154),
        kneeBack: Offset(162, 134),
        ankleBack: Offset(184, 152),
        toeBack: Offset(195, 154),
        elbow: Offset(110, 125),
        hand: Offset(110, 154),
        elbowBack: Offset(117, 125),
        handBack: Offset(117, 154),
        faceDir: Offset(-0.7, 0.7),
        focusJoint: Offset(156, 112),
        arrowStart: Offset(166, 130),
        arrowControl: Offset(186, 114),
        arrowEnd: Offset(192, 84),
        hasMat: true,
      );
      const b = _PoseFrame(
        head: Offset(88, 86),
        shoulder: Offset(110, 96),
        hip: Offset(156, 96),
        knee: Offset(186, 80),
        ankle: Offset(208, 102),
        toe: Offset(219, 106),
        kneeBack: Offset(162, 134),
        ankleBack: Offset(184, 152),
        toeBack: Offset(195, 154),
        elbow: Offset(110, 125),
        hand: Offset(110, 154),
        elbowBack: Offset(117, 125),
        handBack: Offset(117, 154),
        faceDir: Offset(-0.7, 0.7),
        focusJoint: Offset(172, 88),
        hasMat: true,
      );
      return (a, b);

    // 6. Dead Bug: supine on mat, arms up & knees 90 deg tabletop -> extend front leg
    // forward low and reach front arm cleanly overhead with clear headroom.
    case PoseKind.deadBug:
      const a = _PoseFrame(
        head: Offset(90, 145),
        shoulder: Offset(110, 148),
        hip: Offset(154, 149),
        knee: Offset(156, 112),
        ankle: Offset(190, 112),
        toe: Offset(196, 100),
        kneeBack: Offset(149, 116),
        ankleBack: Offset(181, 116),
        toeBack: Offset(187, 105),
        elbow: Offset(110, 121),
        hand: Offset(110, 96),
        elbowBack: Offset(118, 122),
        handBack: Offset(118, 98),
        faceDir: Offset(0, -1),
        focusJoint: Offset(134, 148),
        arrowStart: Offset(188, 118),
        arrowControl: Offset(208, 126),
        arrowEnd: Offset(224, 138),
        hasMat: true,
      );
      const b = _PoseFrame(
        head: Offset(90, 145),
        shoulder: Offset(110, 148),
        hip: Offset(154, 149),
        knee: Offset(190, 142),
        ankle: Offset(224, 142),
        toe: Offset(230, 130),
        kneeBack: Offset(149, 116),
        ankleBack: Offset(181, 116),
        toeBack: Offset(187, 105),
        elbow: Offset(86, 126),
        hand: Offset(62, 122),
        elbowBack: Offset(118, 122),
        handBack: Offset(118, 98),
        faceDir: Offset(0, -1),
        focusJoint: Offset(134, 148),
        hasMat: true,
      );
      return (a, b);

    // 7. Bird-Dog: hands & knees neutral spine -> extend opposite arm forward & leg back.
    case PoseKind.birdDog:
      const a = _PoseFrame(
        head: Offset(98, 86),
        shoulder: Offset(118, 96),
        hip: Offset(164, 96),
        knee: Offset(164, 132),
        ankle: Offset(184, 152),
        toe: Offset(195, 154),
        kneeBack: Offset(170, 134),
        ankleBack: Offset(190, 152),
        toeBack: Offset(200, 154),
        elbow: Offset(118, 125),
        hand: Offset(118, 154),
        elbowBack: Offset(124, 125),
        handBack: Offset(124, 154),
        faceDir: Offset(-0.7, 0.7),
        focusJoint: Offset(142, 96),
        arrowStart: Offset(198, 120),
        arrowControl: Offset(214, 106),
        arrowEnd: Offset(234, 96),
        hasMat: true,
      );
      const b = _PoseFrame(
        head: Offset(98, 86),
        shoulder: Offset(118, 96),
        hip: Offset(164, 96),
        knee: Offset(200, 96),
        ankle: Offset(234, 96),
        toe: Offset(240, 108),
        kneeBack: Offset(168, 133),
        ankleBack: Offset(188, 152),
        toeBack: Offset(198, 154),
        elbow: Offset(92, 94),
        hand: Offset(66, 93),
        elbowBack: Offset(122, 125),
        handBack: Offset(122, 154),
        faceDir: Offset(-0.8, 0.5),
        focusJoint: Offset(142, 96),
        hasMat: true,
      );
      return (a, b);

    // 8. Push-Up: crisp straight body line on mat, elbows track ~45 deg back as chest lowers.
    case PoseKind.pushUp:
      const a = _PoseFrame(
        head: Offset(86, 82),
        shoulder: Offset(104, 94),
        hip: Offset(146, 114),
        knee: Offset(180, 130),
        ankle: Offset(212, 145),
        toe: Offset(215, 155),
        elbow: Offset(102, 124),
        hand: Offset(100, 154),
        faceDir: Offset(-0.35, 0.9),
        focusJoint: Offset(104, 94),
        arrowStart: Offset(92, 98),
        arrowControl: Offset(92, 114),
        arrowEnd: Offset(92, 130),
        hasMat: true,
      );
      const b = _PoseFrame(
        head: Offset(84, 122),
        shoulder: Offset(104, 130),
        hip: Offset(148, 136),
        knee: Offset(182, 142),
        ankle: Offset(212, 148),
        toe: Offset(215, 155),
        elbow: Offset(124, 136),
        hand: Offset(100, 154),
        faceDir: Offset(-0.35, 0.9),
        focusJoint: Offset(104, 130),
        hasMat: true,
      );
      return (a, b);

    // 9. Wall Push-Up: standing facing wall at left, palms flat on wall, heels stay down.
    case PoseKind.wallPushUp:
      const a = _PoseFrame(
        head: Offset(158, 34),
        shoulder: Offset(162, 50),
        hip: Offset(174, 92),
        knee: Offset(184, 124),
        ankle: Offset(194, 155),
        toe: Offset(178, 155),
        elbow: Offset(126, 54),
        hand: Offset(88, 56),
        faceDir: Offset(-1, 0),
        focusJoint: Offset(162, 50),
        arrowStart: Offset(150, 62),
        arrowControl: Offset(138, 64),
        arrowEnd: Offset(126, 66),
        hasWall: true,
      );
      const b = _PoseFrame(
        head: Offset(122, 40),
        shoulder: Offset(128, 56),
        hip: Offset(154, 94),
        knee: Offset(174, 125),
        ankle: Offset(194, 155),
        toe: Offset(178, 155),
        elbow: Offset(120, 78),
        hand: Offset(88, 56),
        faceDir: Offset(-1, 0.1),
        focusJoint: Offset(128, 56),
        hasWall: true,
      );
      return (a, b);

    // 10. Overhead Shoulder Press: front-facing stance holding dumbbells at shoulders -> press up.
    case PoseKind.overheadPress:
      const a = _PoseFrame(
        head: Offset(160, 44),
        shoulder: Offset(160, 60),
        hip: Offset(160, 102),
        knee: Offset(151, 130),
        ankle: Offset(150, 155),
        toe: Offset(140, 156),
        kneeBack: Offset(169, 130),
        ankleBack: Offset(170, 155),
        toeBack: Offset(180, 156),
        elbow: Offset(130, 74),
        hand: Offset(128, 52),
        elbowBack: Offset(190, 74),
        handBack: Offset(192, 52),
        faceDir: Offset(0, 0),
        focusJoint: Offset(160, 60),
        arrowStart: Offset(120, 48),
        arrowControl: Offset(124, 32),
        arrowEnd: Offset(134, 18),
        hasDumbbells: true,
        isFrontView: true,
      );
      const b = _PoseFrame(
        head: Offset(160, 44),
        shoulder: Offset(160, 60),
        hip: Offset(160, 102),
        knee: Offset(151, 130),
        ankle: Offset(150, 155),
        toe: Offset(140, 156),
        kneeBack: Offset(169, 130),
        ankleBack: Offset(170, 155),
        toeBack: Offset(180, 156),
        elbow: Offset(140, 34),
        hand: Offset(142, 16),
        elbowBack: Offset(180, 34),
        handBack: Offset(178, 16),
        faceDir: Offset(0, 0),
        focusJoint: Offset(160, 60),
        hasDumbbells: true,
        isFrontView: true,
      );
      return (a, b);

    // 11. Upper-Back Bent Row: hinged flat torso facing left, dumbbell pulls up toward ribs.
    case PoseKind.row:
      const a = _PoseFrame(
        head: Offset(118, 56),
        shoulder: Offset(134, 68),
        hip: Offset(174, 90),
        knee: Offset(164, 124),
        ankle: Offset(168, 155),
        toe: Offset(152, 155),
        kneeBack: Offset(176, 124),
        ankleBack: Offset(182, 155),
        toeBack: Offset(166, 155),
        elbow: Offset(132, 95),
        hand: Offset(132, 120),
        elbowBack: Offset(146, 94),
        handBack: Offset(152, 114),
        faceDir: Offset(-0.7, 0.7),
        focusJoint: Offset(150, 74),
        arrowStart: Offset(142, 116),
        arrowControl: Offset(158, 98),
        arrowEnd: Offset(164, 72),
        hasDumbbells: true,
      );
      const b = _PoseFrame(
        head: Offset(118, 56),
        shoulder: Offset(134, 68),
        hip: Offset(174, 90),
        knee: Offset(164, 124),
        ankle: Offset(168, 155),
        toe: Offset(152, 155),
        kneeBack: Offset(176, 124),
        ankleBack: Offset(182, 155),
        toeBack: Offset(166, 155),
        elbow: Offset(160, 62),
        hand: Offset(152, 86),
        elbowBack: Offset(166, 66),
        handBack: Offset(158, 90),
        faceDir: Offset(-0.7, 0.7),
        focusJoint: Offset(154, 72),
        hasDumbbells: true,
      );
      return (a, b);

    // 12. Forearm Plank Hold: horizontal body line, elbows directly under shoulders,
    // forearms resting flat forward on mat, steady isometric core brace.
    case PoseKind.plank:
      const a = _PoseFrame(
        head: Offset(86, 117),
        shoulder: Offset(108, 121),
        hip: Offset(154, 124),
        knee: Offset(190, 132),
        ankle: Offset(224, 144),
        toe: Offset(228, 155),
        elbow: Offset(108, 151),
        hand: Offset(84, 153),
        faceDir: Offset(0, 1),
        focusJoint: Offset(144, 124),
        hasMat: true,
        isHold: true,
      );
      const b = _PoseFrame(
        head: Offset(86, 114),
        shoulder: Offset(108, 118),
        hip: Offset(154, 120),
        knee: Offset(190, 129),
        ankle: Offset(224, 144),
        toe: Offset(228, 155),
        elbow: Offset(108, 151),
        hand: Offset(84, 153),
        faceDir: Offset(0, 1),
        focusJoint: Offset(144, 120),
        hasMat: true,
        isHold: true,
      );
      return (a, b);

    // 13. Prone Back & Shoulder Sweep (Reverse Snow Angel): lying face down on mat,
    // arms sweep in a wide arc from beside hips to overhead with gentle chest lift.
    case PoseKind.backExtension:
      const a = _PoseFrame(
        head: Offset(88, 143),
        shoulder: Offset(110, 146),
        hip: Offset(156, 149),
        knee: Offset(192, 151),
        ankle: Offset(226, 152),
        toe: Offset(236, 154),
        elbow: Offset(136, 144),
        hand: Offset(160, 145),
        elbowBack: Offset(134, 149),
        handBack: Offset(158, 150),
        faceDir: Offset(0, 1),
        focusJoint: Offset(124, 145),
        arrowStart: Offset(158, 138),
        arrowControl: Offset(112, 102),
        arrowEnd: Offset(62, 116),
        hasMat: true,
      );
      const b = _PoseFrame(
        head: Offset(84, 128),
        shoulder: Offset(110, 134),
        hip: Offset(156, 149),
        knee: Offset(192, 151),
        ankle: Offset(226, 152),
        toe: Offset(236, 154),
        elbow: Offset(84, 124),
        hand: Offset(60, 120),
        elbowBack: Offset(88, 130),
        handBack: Offset(64, 126),
        faceDir: Offset(-0.35, 0.85),
        focusJoint: Offset(114, 134),
        hasMat: true,
      );
      return (a, b);

    // 14. Brisk Step March: upright standing march with high knee lift + opposite arm swing.
    case PoseKind.stepMarch:
      const a = _PoseFrame(
        head: Offset(160, 30),
        shoulder: Offset(160, 46),
        hip: Offset(160, 90),
        knee: Offset(164, 124),
        ankle: Offset(164, 155),
        toe: Offset(180, 155),
        kneeBack: Offset(154, 124),
        ankleBack: Offset(154, 155),
        toeBack: Offset(169, 155),
        elbow: Offset(150, 70),
        hand: Offset(146, 92),
        elbowBack: Offset(170, 70),
        handBack: Offset(174, 92),
        faceDir: Offset(1, 0),
        focusJoint: Offset(164, 124),
        arrowStart: Offset(174, 124),
        arrowControl: Offset(188, 110),
        arrowEnd: Offset(192, 92),
      );
      const b = _PoseFrame(
        head: Offset(160, 29),
        shoulder: Offset(160, 45),
        hip: Offset(160, 89),
        knee: Offset(194, 92),
        ankle: Offset(192, 126),
        toe: Offset(206, 128),
        kneeBack: Offset(156, 124),
        ankleBack: Offset(156, 155),
        toeBack: Offset(172, 155),
        elbow: Offset(142, 68),
        hand: Offset(128, 82),
        elbowBack: Offset(174, 66),
        handBack: Offset(194, 56),
        faceDir: Offset(1, 0),
        focusJoint: Offset(194, 92),
      );
      return (a, b);

    // 15. Standing Calf Raise: full flat foot at Start -> heels lift clearly high onto toes!
    case PoseKind.calfRaise:
      const a = _PoseFrame(
        head: Offset(160, 38),
        shoulder: Offset(160, 54),
        hip: Offset(160, 96),
        knee: Offset(162, 128),
        ankle: Offset(158, 155),
        toe: Offset(176, 155),
        kneeBack: Offset(157, 128),
        ankleBack: Offset(153, 155),
        toeBack: Offset(170, 155),
        elbow: Offset(150, 78),
        hand: Offset(162, 94),
        faceDir: Offset(1, 0),
        focusJoint: Offset(160, 146),
        arrowStart: Offset(140, 154),
        arrowControl: Offset(138, 142),
        arrowEnd: Offset(140, 130),
      );
      const b = _PoseFrame(
        head: Offset(160, 22),
        shoulder: Offset(160, 38),
        hip: Offset(160, 80),
        knee: Offset(162, 112),
        ankle: Offset(162, 139),
        toe: Offset(176, 155),
        kneeBack: Offset(157, 112),
        ankleBack: Offset(157, 139),
        toeBack: Offset(170, 155),
        elbow: Offset(150, 62),
        hand: Offset(162, 78),
        faceDir: Offset(1, 0),
        focusJoint: Offset(162, 136),
      );
      return (a, b);

    // 16. Cat-Cow Spinal Flow: smooth gentle belly dip (Cow) <-> rounded dome arch (Cat).
    case PoseKind.catCow:
      const a = _PoseFrame(
        head: Offset(90, 78),
        shoulder: Offset(114, 94),
        spineMid: Offset(140, 110),
        hip: Offset(166, 94),
        knee: Offset(166, 130),
        ankle: Offset(186, 152),
        toe: Offset(197, 154),
        elbow: Offset(114, 124),
        hand: Offset(114, 154),
        faceDir: Offset(-0.9, -0.35),
        focusJoint: Offset(140, 104),
        arrowStart: Offset(140, 106),
        arrowControl: Offset(140, 90),
        arrowEnd: Offset(140, 72),
        hasMat: true,
      );
      const b = _PoseFrame(
        head: Offset(96, 110),
        shoulder: Offset(114, 92),
        spineMid: Offset(140, 64),
        hip: Offset(166, 94),
        knee: Offset(166, 130),
        ankle: Offset(186, 152),
        toe: Offset(197, 154),
        elbow: Offset(114, 124),
        hand: Offset(114, 154),
        faceDir: Offset(-0.3, 0.9),
        focusJoint: Offset(140, 76),
        hasMat: true,
      );
      return (a, b);

    // 17. Kneeling Hip Flexor Stretch: half-kneeling on cushion, clear forward pelvic glide.
    case PoseKind.hipStretch:
      const a = _PoseFrame(
        head: Offset(146, 44),
        shoulder: Offset(146, 60),
        hip: Offset(146, 104),
        knee: Offset(180, 106),
        ankle: Offset(180, 155),
        toe: Offset(196, 155),
        kneeBack: Offset(140, 150),
        ankleBack: Offset(106, 152),
        toeBack: Offset(95, 154),
        elbow: Offset(156, 84),
        hand: Offset(172, 100),
        faceDir: Offset(1, 0),
        focusJoint: Offset(146, 108),
        arrowStart: Offset(148, 96),
        arrowControl: Offset(160, 96),
        arrowEnd: Offset(174, 96),
        hasMat: true,
        hasCushion: true,
      );
      const b = _PoseFrame(
        head: Offset(170, 48),
        shoulder: Offset(170, 64),
        hip: Offset(170, 110),
        knee: Offset(196, 110),
        ankle: Offset(182, 155),
        toe: Offset(198, 155),
        kneeBack: Offset(138, 150),
        ankleBack: Offset(104, 152),
        toeBack: Offset(93, 154),
        elbow: Offset(180, 88),
        hand: Offset(194, 104),
        faceDir: Offset(1, 0),
        focusJoint: Offset(164, 118),
        hasMat: true,
        hasCushion: true,
      );
      return (a, b);

    // 18. Thoracic Open-Book Stretch: side-lying knees stacked forward, bottom arm anchored
    // forward while top arm sweeps open in a wide rainbow arc to the opposite side.
    case PoseKind.thoracicTwist:
      const a = _PoseFrame(
        head: Offset(120, 132),
        shoulder: Offset(140, 135),
        hip: Offset(178, 140),
        knee: Offset(208, 130),
        ankle: Offset(190, 151),
        toe: Offset(201, 153),
        kneeBack: Offset(211, 137),
        ankleBack: Offset(193, 154),
        toeBack: Offset(204, 155),
        elbow: Offset(166, 127),
        hand: Offset(192, 125),
        elbowBack: Offset(166, 134),
        handBack: Offset(192, 133),
        faceDir: Offset(0.85, -0.25),
        focusJoint: Offset(140, 135),
        arrowStart: Offset(192, 116),
        arrowControl: Offset(140, 68),
        arrowEnd: Offset(84, 112),
        hasMat: true,
      );
      const b = _PoseFrame(
        head: Offset(120, 132),
        shoulder: Offset(140, 135),
        hip: Offset(178, 140),
        knee: Offset(208, 130),
        ankle: Offset(190, 151),
        toe: Offset(201, 153),
        kneeBack: Offset(211, 137),
        ankleBack: Offset(193, 154),
        toeBack: Offset(204, 155),
        elbow: Offset(114, 116),
        hand: Offset(86, 120),
        elbowBack: Offset(166, 134),
        handBack: Offset(192, 133),
        faceDir: Offset(-0.65, -0.65),
        focusJoint: Offset(140, 135),
        hasMat: true,
      );
      return (a, b);

    // 19. Restorative Child's Pose: hips seated low onto heels, forehead low toward mat,
    // arms softly extended ahead, calm rib-breathing settle.
    case PoseKind.childsPose:
      const a = _PoseFrame(
        head: Offset(118, 132),
        shoulder: Offset(138, 123),
        spineMid: Offset(166, 112),
        hip: Offset(196, 124),
        knee: Offset(164, 152),
        ankle: Offset(200, 153),
        toe: Offset(214, 154),
        elbow: Offset(104, 142),
        hand: Offset(74, 152),
        faceDir: Offset(-0.25, 0.95),
        focusJoint: Offset(166, 118),
        hasMat: true,
        isHold: true,
      );
      const b = _PoseFrame(
        head: Offset(116, 142),
        shoulder: Offset(138, 133),
        spineMid: Offset(166, 122),
        hip: Offset(198, 128),
        knee: Offset(164, 152),
        ankle: Offset(200, 153),
        toe: Offset(214, 154),
        elbow: Offset(100, 147),
        hand: Offset(70, 153),
        faceDir: Offset(0, 1),
        focusJoint: Offset(166, 126),
        hasMat: true,
        isHold: true,
      );
      return (a, b);
  }
}

/// Interactive 2-pose animated diagram widget for exercise form inspection.
///
/// Automatically respects system Reduce Motion and Flutter widget test environments
/// by using a static pose with manual Start/End pose controls instead of looping.
class WorkoutPoseStage extends StatefulWidget {
  const WorkoutPoseStage({
    super.key,
    required this.poseKind,
    this.height = 188,
    this.accent = C.brandLavender,
  });

  final PoseKind poseKind;
  final double height;
  final Color accent;

  @override
  State<WorkoutPoseStage> createState() => _WorkoutPoseStageState();
}

class _WorkoutPoseStageState extends State<WorkoutPoseStage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _manualPoseEnd = false;
  bool _isPlaying = true;

  bool get _disableAutoLoop {
    final isTestEnv =
        WidgetsBinding.instance.runtimeType.toString().contains('Test');
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return isTestEnv || reduceMotion;
  }

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2100),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncLoop();
  }

  @override
  void didUpdateWidget(covariant WorkoutPoseStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.poseKind != widget.poseKind) {
      _manualPoseEnd = false;
      _syncLoop();
    }
  }

  void _syncLoop() {
    if (_disableAutoLoop || !_isPlaying) {
      _ctrl.stop();
      _ctrl.value = _manualPoseEnd ? 1.0 : 0.0;
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _selectPose(bool endPose) {
    HapticFeedback.selectionClick();
    setState(() {
      _isPlaying = false;
      _manualPoseEnd = endPose;
    });
    _ctrl.stop();
    _ctrl.value = endPose ? 1.0 : 0.0;
  }

  void _togglePlay() {
    if (_disableAutoLoop) {
      _selectPose(!_manualPoseEnd);
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _isPlaying = !_isPlaying);
    _syncLoop();
  }

  String _phaseBadge(double t, bool isHold) {
    if (isHold) {
      return t < 0.5 ? tr('Breathe in') : tr('Breathe out');
    }
    if (t <= 0.18) return tr('Ready');
    if (t >= 0.82) return tr('Peak');
    return tr('Moving');
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    final canAutoPlay = !_disableAutoLoop;
    final (startFrame, _) = _framesFor(widget.poseKind);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          height: widget.height,
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                tokens.elevatedSurface.withValues(alpha: 0.72),
                tokens.background,
              ],
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: tokens.border),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: AnimatedBuilder(
              animation: _ctrl,
              builder: (context, _) {
                final t = _isPlaying && canAutoPlay
                    ? Curves.easeInOutCubic.transform(_ctrl.value)
                    : (_manualPoseEnd ? 1.0 : 0.0);
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    CustomPaint(
                      painter: WorkoutPosePainter(
                        poseKind: widget.poseKind,
                        progress: t,
                        accent: widget.accent,
                      ),
                    ),
                    Positioned(
                      top: 10,
                      left: 12,
                      child: IgnorePointer(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.background.withValues(alpha: 0.76),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: tokens.border),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: t >= 0.82
                                      ? Pastel.mint
                                      : tokens.brandLavender,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _phaseBadge(t, startFrame.isHold),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: tokens.textSecondary,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _PosePillButton(
              label: tr('Start pose'),
              selected: (!_isPlaying || !canAutoPlay) && !_manualPoseEnd,
              onTap: () => _selectPose(false),
            ),
            const SizedBox(width: 8),
            if (canAutoPlay) ...[
              Tooltip(
                message: _isPlaying ? tr('Pause diagram') : tr('Play diagram'),
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: _togglePlay,
                  child: Container(
                    constraints:
                        const BoxConstraints(minWidth: 44, minHeight: 38),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: _isPlaying ? C.moonlight : tokens.surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: _isPlaying ? C.moonlight : tokens.border,
                      ),
                    ),
                    child: Icon(
                      _isPlaying ? LucideIcons.pause : LucideIcons.play,
                      size: 15,
                      color: _isPlaying ? C.obsidianInk : tokens.textPrimary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            _PosePillButton(
              label: tr('End pose'),
              selected: (!_isPlaying || !canAutoPlay) && _manualPoseEnd,
              onTap: () => _selectPose(true),
            ),
          ],
        ),
      ],
    );
  }
}

class _PosePillButton extends StatelessWidget {
  const _PosePillButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 38),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? C.moonlight : tokens.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? C.moonlight : tokens.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: selected ? C.obsidianInk : tokens.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// CustomPainter drawing an anatomically proportioned Obsidian athletic figure
/// with tapered limbs, Lunera sporty outfit, swinging ponytail, ghost trail,
/// curved motion guidance arrows, active muscle glow, and studio props.
class WorkoutPosePainter extends CustomPainter {
  const WorkoutPosePainter({
    required this.poseKind,
    required this.progress,
    this.accent = C.brandLavender,
  });

  final PoseKind poseKind;
  final double progress;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final (start, end) = _framesFor(poseKind);
    final t = progress.clamp(0.0, 1.0);
    final frame = _PoseFrame.lerp(start, end, t);

    // Uniform scale preserving true Euclidean limb proportions on every screen width
    final scale = math.min(size.width / _kStageW, size.height / _kStageH);
    final ox = (size.width - _kStageW * scale) * 0.5;
    final oy = (size.height - _kStageH * scale) * 0.5;

    canvas.save();
    canvas.translate(ox, oy);
    canvas.scale(scale, scale);

    _drawStudioBackdrop(canvas, frame);
    _drawProps(canvas, frame);

    // Ghost outline of Start pose so movement range stays unmistakable
    if (t > 0.08 && !frame.isHold) {
      _drawGhostSilhouette(canvas, start, (t * 0.18).clamp(0.0, 0.16));
    }

    // Active muscle engagement radial glow
    if (frame.focusJoint != null) {
      _drawMuscleGlow(canvas, frame.focusJoint!, t, frame.isHold);
    }

    // Curved directional motion arrow
    if (!frame.isHold &&
        frame.arrowStart != null &&
        frame.arrowControl != null &&
        frame.arrowEnd != null) {
      _drawCurvedArrow(
        canvas,
        frame.arrowStart!,
        frame.arrowControl!,
        frame.arrowEnd!,
        t,
      );
    }

    // Main Lunera athletic silhouette
    _drawAthleticFigure(canvas, frame, t);

    canvas.restore();
  }

  void _drawStudioBackdrop(Canvas canvas, _PoseFrame frame) {
    // Soft overhead studio spotlight
    const spotRect = Rect.fromLTWH(28, 6, _kStageW - 56, _kStageH - 20);
    canvas.drawRect(
      spotRect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -0.35),
          radius: 0.85,
          colors: [
            accent.withValues(alpha: 0.10),
            Colors.transparent,
          ],
        ).createShader(spotRect),
    );

    // Quiet floor horizon gradient
    const floorRect = Rect.fromLTWH(24, _kFloorY - 2, _kStageW - 48, 3);
    canvas.drawRect(
      floorRect,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.transparent,
            C.lavender.withValues(alpha: 0.24),
            C.lavender.withValues(alpha: 0.24),
            Colors.transparent,
          ],
          stops: const [0.0, 0.18, 0.82, 1.0],
        ).createShader(floorRect),
    );

    // Soft contact ground shadow under the figure's horizontal span
    final xs = <double>[
      frame.head.dx,
      frame.hip.dx,
      frame.ankle.dx,
      frame.toe.dx,
      frame.hand.dx,
      if (frame.ankleBack != null) frame.ankleBack!.dx,
    ];
    final minX = xs.reduce(math.min) - 10;
    final maxX = xs.reduce(math.max) + 10;
    canvas.drawOval(
      Rect.fromLTRB(minX, _kFloorY - 4, maxX, _kFloorY + 5),
      Paint()..color = Colors.black.withValues(alpha: 0.34),
    );
  }

  void _drawProps(Canvas canvas, _PoseFrame frame) {
    if (frame.hasMat) {
      final matRect = RRect.fromRectAndRadius(
        const Rect.fromLTWH(44, _kFloorY - 4.5, 232, 6),
        const Radius.circular(3),
      );
      canvas.drawRRect(
        matRect,
        Paint()
          ..shader = LinearGradient(
            colors: [
              accent.withValues(alpha: 0.18),
              accent.withValues(alpha: 0.34),
              accent.withValues(alpha: 0.18),
            ],
          ).createShader(matRect.outerRect),
      );
      canvas.drawLine(
        const Offset(48, _kFloorY - 4.2),
        const Offset(272, _kFloorY - 4.2),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.18)
          ..strokeWidth = 0.8,
      );
    }

    if (frame.hasCushion) {
      final pad = RRect.fromRectAndRadius(
        const Rect.fromLTWH(122, _kFloorY - 9, 34, 6),
        const Radius.circular(3),
      );
      canvas.drawRRect(
        pad,
        Paint()..color = Pastel.sky.withValues(alpha: 0.34),
      );
    }

    if (frame.hasWall) {
      final wall = RRect.fromRectAndRadius(
        const Rect.fromLTWH(76, 18, 10, _kFloorY - 18),
        const Radius.circular(3),
      );
      canvas.drawRRect(
        wall,
        Paint()..color = C.surface.withValues(alpha: 0.95),
      );
      canvas.drawRRect(
        wall,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.16)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }

    if (frame.hasChair) {
      final chairStroke = Paint()
        ..color = C.lavender.withValues(alpha: 0.30)
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round;
      // Backrest & rear leg
      canvas.drawLine(
        const Offset(84, 80),
        const Offset(84, _kFloorY),
        chairStroke,
      );
      // Seat cushion
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(83, 120, 40, 5),
          const Radius.circular(2.5),
        ),
        Paint()..color = C.lavender.withValues(alpha: 0.28),
      );
      // Front leg
      canvas.drawLine(
        const Offset(120, 124),
        const Offset(120, _kFloorY),
        chairStroke,
      );
    }
  }

  void _drawGhostSilhouette(Canvas canvas, _PoseFrame f, double alpha) {
    final p = Paint()
      ..color = C.moonlight.withValues(alpha: alpha)
      ..strokeWidth = 6.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    canvas.drawLine(f.hip, f.knee, p);
    canvas.drawLine(f.knee, f.ankle, p);
    if (f.spineMid != null) {
      final sp = Path()
        ..moveTo(f.hip.dx, f.hip.dy)
        ..quadraticBezierTo(
          f.spineMid!.dx,
          f.spineMid!.dy,
          f.shoulder.dx,
          f.shoulder.dy,
        );
      canvas.drawPath(sp, p);
    } else {
      canvas.drawLine(f.hip, f.shoulder, p);
    }
    canvas.drawLine(f.shoulder, f.elbow, p);
    canvas.drawLine(f.elbow, f.hand, p);
    canvas.drawCircle(f.head, 9.5, p..strokeWidth = 1.6);
  }

  void _drawMuscleGlow(Canvas canvas, Offset center, double t, bool isHold) {
    final pulse =
        isHold ? (0.88 + 0.22 * math.sin(t * math.pi)) : (0.75 + 0.35 * t);
    final radius = 24.0 * pulse;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Pastel.mint.withValues(alpha: 0.26),
            accent.withValues(alpha: 0.14),
            Colors.transparent,
          ],
          stops: const [0.0, 0.52, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
    canvas.drawCircle(
      center,
      7.5 * pulse,
      Paint()
        ..color = Pastel.mint.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  void _drawCurvedArrow(
    Canvas canvas,
    Offset start,
    Offset control,
    Offset end,
    double t,
  ) {
    final path = Path()
      ..moveTo(start.dx, start.dy)
      ..quadraticBezierTo(control.dx, control.dy, end.dx, end.dy);

    final arrowColor = Pastel.mint.withValues(alpha: 0.56 + 0.22 * t);
    final linePaint = Paint()
      ..color = arrowColor
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    // Dashed path along curve
    for (final metric in path.computeMetrics()) {
      double dist = 0;
      const dashLen = 4.5;
      const gapLen = 3.5;
      while (dist < metric.length) {
        final next = math.min(dist + dashLen, metric.length);
        canvas.drawPath(metric.extractPath(dist, next), linePaint);
        dist += dashLen + gapLen;
      }
    }

    // Crisp arrowhead tangent to the Bezier end
    final tangent = end - control;
    if (tangent.distance > 1) {
      final angle = math.atan2(tangent.dy, tangent.dx);
      const headLen = 6.5;
      final headPaint = Paint()
        ..color = arrowColor
        ..strokeWidth = 2.1
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        end,
        end -
            Offset(
              math.cos(angle - 0.55) * headLen,
              math.sin(angle - 0.55) * headLen,
            ),
        headPaint,
      );
      canvas.drawLine(
        end,
        end -
            Offset(
              math.cos(angle + 0.55) * headLen,
              math.sin(angle + 0.55) * headLen,
            ),
        headPaint,
      );
    }
  }

  void _drawAthleticFigure(Canvas canvas, _PoseFrame f, double t) {
    const skinFront = Color(0xFFECEAF4);
    const skinBack = Color(0xFF7D7899);
    const shortsColor = Color(0xFF282B3E);
    const shortsTrim = C.brandLavender;
    const hairColor = Color(0xFF8E63C8);
    const sneakerFront = Color(0xFFF4F3F9);
    const sneakerBack = Color(0xFF948EB2);

    // 1. Back limbs (drawn behind torso for crisp depth)
    if (f.kneeBack != null && f.ankleBack != null) {
      _drawTaperedLimb(canvas, f.hip, f.kneeBack!, 6.4, 4.7, skinBack);
      _drawTaperedLimb(canvas, f.kneeBack!, f.ankleBack!, 4.6, 3.1, skinBack);
      if (f.toeBack != null) {
        _drawSneaker(canvas, f.ankleBack!, f.toeBack!, sneakerBack,
            accent.withValues(alpha: 0.45));
      }
    }
    if (f.elbowBack != null && f.handBack != null) {
      _drawTaperedLimb(canvas, f.shoulder, f.elbowBack!, 4.4, 3.4, skinBack);
      _drawTaperedLimb(canvas, f.elbowBack!, f.handBack!, 3.3, 2.5, skinBack);
      canvas.drawCircle(f.handBack!, 3.2, Paint()..color = skinBack);
      if (f.hasDumbbells && f.isFrontView) {
        _drawDumbbell(canvas, f.handBack!, horizontal: true);
      }
    }

    // 2. Front lower limb (thigh -> shorts cap -> calf -> sneaker)
    _drawTaperedLimb(canvas, f.hip, f.knee, 7.0, 5.0, skinFront);
    // Athletic shorts segment covering hip -> upper 42% of thigh
    final shortsEnd = Offset.lerp(f.hip, f.knee, 0.42)!;
    _drawTaperedLimb(canvas, f.hip, shortsEnd, 8.2, 7.0, shortsColor);
    canvas.drawCircle(
      f.hip,
      8.0,
      Paint()..color = shortsColor,
    );
    // Subtle lavender waistband trim
    final waistMid = Offset.lerp(f.hip, f.shoulder, 0.14)!;
    canvas.drawCircle(
      waistMid,
      6.4,
      Paint()
        ..color = shortsTrim.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3,
    );

    _drawTaperedLimb(canvas, f.knee, f.ankle, 4.9, 3.3, skinFront);
    _drawSneaker(canvas, f.ankle, f.toe, sneakerFront, accent);

    // 3. Neck & Torso (Lunera Lavender Sporty Crop-Top)
    final neckStart = Offset.lerp(f.shoulder, f.head, 0.35)!;
    _drawTaperedLimb(canvas, f.shoulder, neckStart, 4.2, 3.6, skinFront);

    if (f.spineMid != null) {
      final spinePath = Path()
        ..moveTo(f.hip.dx, f.hip.dy)
        ..quadraticBezierTo(
          f.spineMid!.dx,
          f.spineMid!.dy,
          f.shoulder.dx,
          f.shoulder.dy,
        );
      canvas.drawPath(
        spinePath,
        Paint()
          ..color = accent
          ..strokeWidth = 13.5
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke,
      );
      canvas.drawPath(
        spinePath,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.22)
          ..strokeWidth = 2.0
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke,
      );
    } else if (f.isFrontView) {
      // Structured athletic front-view torso
      final torsoRect = RRect.fromRectAndRadius(
        Rect.fromLTRB(
          f.shoulder.dx - 11.5,
          f.shoulder.dy - 2,
          f.shoulder.dx + 11.5,
          f.hip.dy + 4,
        ),
        const Radius.circular(9),
      );
      canvas.drawRRect(
        torsoRect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [accent, accent.withValues(alpha: 0.80)],
          ).createShader(torsoRect.outerRect),
      );
      // Shorts overlay on lower pelvis in front view
      final pelvisRect = RRect.fromRectAndRadius(
        Rect.fromLTRB(
          f.hip.dx - 11.5,
          f.hip.dy - 7,
          f.hip.dx + 11.5,
          f.hip.dy + 10,
        ),
        const Radius.circular(7),
      );
      canvas.drawRRect(pelvisRect, Paint()..color = shortsColor);
    } else {
      _drawTaperedLimb(canvas, f.shoulder, f.hip, 8.6, 7.2, accent);
      // Subtle specular highlight along upper back/chest edge
      final dir = f.hip - f.shoulder;
      if (dir.distance > 1) {
        final norm = Offset(-dir.dy, dir.dx) / dir.distance;
        canvas.drawLine(
          f.shoulder + norm * 3.5,
          f.hip + norm * 3.0,
          Paint()
            ..color = Colors.white.withValues(alpha: 0.18)
            ..strokeWidth = 1.6
            ..strokeCap = StrokeCap.round,
        );
      }
    }

    // 4. Head + Swinging Ponytail (secondary motion tuned to Lunera Coach!)
    _drawHeadAndPonytail(canvas, f, t, skinFront, hairColor);

    // 5. Front upper limb (drawn over torso so elbow/hand read cleanly)
    _drawTaperedLimb(
        canvas, f.shoulder, f.elbow, 4.8, 3.7, accent.withValues(alpha: 0.92));
    _drawTaperedLimb(canvas, f.elbow, f.hand, 3.6, 2.7, skinFront);
    canvas.drawCircle(f.hand, 3.5, Paint()..color = skinFront);

    if (f.hasDumbbells) {
      _drawDumbbell(canvas, f.hand, horizontal: true);
    }
  }

  void _drawHeadAndPonytail(
    Canvas canvas,
    _PoseFrame f,
    double t,
    Color skinColor,
    Color hairColor,
  ) {
    final head = f.head;
    const headR = 10.2;

    // Swinging ponytail trailing naturally behind head without piercing floor/mat
    if (f.faceDir.distance > 0.1) {
      final gaze = f.faceDir / f.faceDir.distance;
      // Supine looking up: rest ponytail gracefully left along mat;
      // Prone looking down: trail back toward shoulders instead of sticking straight up.
      final Offset backDir;
      if (gaze.dy < -0.72) {
        backDir = const Offset(-0.96, 0.14);
      } else if (gaze.dy > 0.72) {
        final toShoulder = f.shoulder - head;
        final sx = toShoulder.dx >= 0 ? 1.0 : -1.0;
        backDir = Offset(sx * 0.90, -0.32);
      } else {
        backDir = Offset(-gaze.dx, -gaze.dy * 0.45);
      }
      final perp = Offset(-backDir.dy, backDir.dx);
      final sway = math.sin(t * math.pi) * 2.8;

      final anchor = head + backDir * (headR - 1.5) + const Offset(0, -1.0);
      final rawTip =
          anchor + backDir * 12.5 + const Offset(0, 4.0) + perp * sway;
      final tip = Offset(rawTip.dx, math.min(rawTip.dy, _kFloorY - 6.0));
      final ctrl = Offset.lerp(anchor, tip, 0.5)! +
          const Offset(0, -3.0) +
          perp * (sway * 0.5);

      final tailPath = Path()
        ..moveTo(anchor.dx, anchor.dy)
        ..quadraticBezierTo(ctrl.dx, ctrl.dy, tip.dx, tip.dy);
      canvas.drawPath(
        tailPath,
        Paint()
          ..color = hairColor
          ..strokeWidth = 6.0
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke,
      );
      canvas.drawPath(
        tailPath,
        Paint()
          ..color = C.rose.withValues(alpha: 0.52)
          ..strokeWidth = 2.0
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke,
      );
    }

    // Head base
    canvas.drawCircle(head, headR, Paint()..color = skinColor);

    // Subtle hair crown cap
    canvas.drawArc(
      Rect.fromCircle(center: head, radius: headR),
      math.pi * 0.95,
      math.pi * 1.1,
      false,
      Paint()
        ..color = hairColor
        ..strokeWidth = 4.0
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke,
    );

    // Crisp rim outline
    canvas.drawCircle(
      head,
      headR,
      Paint()
        ..color = accent.withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    // Subtle gaze eye dot
    if (f.faceDir.distance > 0.1) {
      final gaze = f.faceDir / f.faceDir.distance;
      canvas.drawCircle(
        head + gaze * 5.0,
        1.9,
        Paint()..color = C.obsidianInk,
      );
    } else {
      // Front-view balanced eyes
      canvas.drawCircle(
          head + const Offset(-3.2, 0.5), 1.5, Paint()..color = C.obsidianInk);
      canvas.drawCircle(
          head + const Offset(3.2, 0.5), 1.5, Paint()..color = C.obsidianInk);
    }
  }

  void _drawTaperedLimb(
    Canvas canvas,
    Offset p1,
    Offset p2,
    double r1,
    double r2,
    Color color,
  ) {
    final delta = p2 - p1;
    final dist = delta.distance;
    final paint = Paint()..color = color;
    if (dist < 0.5) {
      canvas.drawCircle(p1, math.max(r1, r2), paint);
      return;
    }
    final perp = Offset(-delta.dy / dist, delta.dx / dist);
    final path = Path()
      ..moveTo(p1.dx + perp.dx * r1, p1.dy + perp.dy * r1)
      ..lineTo(p2.dx + perp.dx * r2, p2.dy + perp.dy * r2)
      ..lineTo(p2.dx - perp.dx * r2, p2.dy - perp.dy * r2)
      ..lineTo(p1.dx - perp.dx * r1, p1.dy - perp.dy * r1)
      ..close();
    canvas.drawPath(path, paint);
    canvas.drawCircle(p1, r1, paint);
    canvas.drawCircle(p2, r2, paint);
  }

  void _drawSneaker(
    Canvas canvas,
    Offset ankle,
    Offset toe,
    Color upperColor,
    Color soleAccent,
  ) {
    _drawTaperedLimb(canvas, ankle, toe, 4.2, 3.2, upperColor);
    // Subtle lavender sole stripe
    final delta = toe - ankle;
    if (delta.distance > 1) {
      canvas.drawLine(
        ankle + const Offset(0, 2.2),
        toe + const Offset(0, 2.0),
        Paint()
          ..color = soleAccent.withValues(alpha: 0.72)
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  void _drawDumbbell(Canvas canvas, Offset hand, {required bool horizontal}) {
    final platePaint = Paint()..color = C.powderBlue;
    final barPaint = Paint()
      ..color = C.moonlight
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    if (horizontal) {
      canvas.drawLine(
        hand + const Offset(-8, 0),
        hand + const Offset(8, 0),
        barPaint,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
              center: hand + const Offset(-7.5, 0), width: 4.5, height: 10),
          const Radius.circular(2),
        ),
        platePaint,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
              center: hand + const Offset(7.5, 0), width: 4.5, height: 10),
          const Radius.circular(2),
        ),
        platePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant WorkoutPosePainter oldDelegate) =>
      oldDelegate.poseKind != poseKind ||
      oldDelegate.progress != progress ||
      oldDelegate.accent != accent;
}
