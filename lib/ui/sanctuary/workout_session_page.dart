import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../l10n.dart';
import '../../lock.dart';
import '../../models.dart';
import '../../theme.dart';
import '../../workout_catalog.dart';
import '../../workout_coach.dart';
import 'coach_avatar.dart';
import '../responsive.dart';
import 'workout_pose_painter.dart';

const String _kWorkoutDraftKey = 'lunera_active_workout_draft_v1';
const Duration _kWorkoutDraftMaxAge = Duration(hours: 4);
const MethodChannel _kAppUtilsChannel = MethodChannel('com.example.ritme/app_utils');

/// Persisted snapshot of an in-progress [WorkoutSessionPage] so turning off the
/// screen or locking the app never loses the user's current exercise or sets.
class WorkoutSessionDraft {
  const WorkoutSessionDraft({
    required this.routine,
    required this.isLightMode,
    required this.startedAt,
    required this.savedAt,
    required this.index,
    required this.completedSets,
    required this.completedSetsSide2,
    required this.startWithRight,
    required this.activeSide,
    required this.easierVariant,
    required this.showEffortCheck,
  });

  final WorkoutRoutine routine;
  final bool isLightMode;
  final DateTime startedAt;
  final DateTime savedAt;
  final int index;
  final List<List<bool>> completedSets;
  final List<List<bool>> completedSetsSide2;
  final List<bool> startWithRight;
  final List<int> activeSide;
  final List<bool> easierVariant;
  final bool showEffortCheck;

  Map<String, dynamic> toMap() => {
        'routine': routine.toMap(),
        'isLightMode': isLightMode,
        'startedAt': startedAt.toIso8601String(),
        'savedAt': savedAt.toIso8601String(),
        'index': index,
        'completedSets': completedSets,
        'completedSetsSide2': completedSetsSide2,
        'startWithRight': startWithRight,
        'activeSide': activeSide,
        'easierVariant': easierVariant,
        'showEffortCheck': showEffortCheck,
      };

  static WorkoutSessionDraft? fromMap(Map<String, dynamic> m) {
    try {
      final rawRoutine = m['routine'];
      if (rawRoutine is! Map) return null;
      final routineMap = rawRoutine.cast<String, dynamic>();
      final routineId = (routineMap['id'] as String?) ?? 'draft';
      final routine = WorkoutRoutine.from(routineId, routineMap);
      if (routine.items.isEmpty) return null;

      final n = routine.items.length;
      final startedAt = DateTime.tryParse('${m['startedAt'] ?? ''}') ?? DateTime.now();
      final savedAt = DateTime.tryParse('${m['savedAt'] ?? ''}') ?? DateTime.now();
      if (DateTime.now().difference(savedAt) > _kWorkoutDraftMaxAge) {
        return null;
      }

      List<List<bool>> parseMatrix(dynamic raw, List<int> expectedLens) {
        final outer = raw is List ? raw : const [];
        return [
          for (int i = 0; i < n; i++)
            [
              for (int j = 0; j < expectedLens[i]; j++)
                (i < outer.length && outer[i] is List && j < (outer[i] as List).length)
                    ? (outer[i] as List)[j] == true
                    : false,
            ],
        ];
      }

      final lens1 = [for (final item in routine.items) item.sets];
      final lens2 = [
        for (final item in routine.items)
          exerciseById(item.exerciseId)?.sideMode == SideMode.unilateral
              ? item.sets
              : 0,
      ];

      final rawRight = m['startWithRight'] is List ? m['startWithRight'] as List : const [];
      final rawSide = m['activeSide'] is List ? m['activeSide'] as List : const [];
      final rawEasier = m['easierVariant'] is List ? m['easierVariant'] as List : const [];

      return WorkoutSessionDraft(
        routine: routine,
        isLightMode: m['isLightMode'] == true,
        startedAt: startedAt,
        savedAt: savedAt,
        index: ((m['index'] as num?)?.toInt() ?? 0).clamp(0, n - 1),
        completedSets: parseMatrix(m['completedSets'], lens1),
        completedSetsSide2: parseMatrix(m['completedSetsSide2'], lens2),
        startWithRight: [
          for (int i = 0; i < n; i++)
            i < rawRight.length ? rawRight[i] != false : true,
        ],
        activeSide: [
          for (int i = 0; i < n; i++)
            i < rawSide.length && rawSide[i] == 1 ? 1 : 0,
        ],
        easierVariant: [
          for (int i = 0; i < n; i++)
            i < rawEasier.length
                ? rawEasier[i] == true
                : routine.items[i].useEasierVariant,
        ],
        showEffortCheck: m['showEffortCheck'] == true,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<WorkoutSessionDraft?> loadActive() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString(_kWorkoutDraftKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        await sp.remove(_kWorkoutDraftKey);
        return null;
      }
      final draft = fromMap(decoded.cast<String, dynamic>());
      if (draft == null) {
        await sp.remove(_kWorkoutDraftKey);
      }
      return draft;
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(WorkoutSessionDraft draft) async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_kWorkoutDraftKey, jsonEncode(draft.toMap()));
    } catch (_) {}
  }

  static Future<void> clear() async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.remove(_kWorkoutDraftKey);
    } catch (_) {}
  }
}

/// Distraction-free active workout mode with 2-pose diagram, step-by-step form
/// cues, flexible rest/hold timers, and a guilt-free post-session effort check.
class WorkoutSessionPage extends ConsumerStatefulWidget {
  const WorkoutSessionPage({
    super.key,
    required this.routine,
    this.isLightMode = false,
    this.initialDraft,
  });

  final WorkoutRoutine routine;
  final bool isLightMode;
  final WorkoutSessionDraft? initialDraft;

  @override
  ConsumerState<WorkoutSessionPage> createState() => _WorkoutSessionPageState();
}

enum _RestKind { betweenSets, sideSwitch, nextExercise }

class _WorkoutSessionPageState extends ConsumerState<WorkoutSessionPage>
    with WidgetsBindingObserver {
  late final DateTime _startedAt;
  late final List<List<bool>> _completedSets;
  late final List<List<bool>> _completedSetsSide2;
  late final List<bool> _startWithRight;
  late final List<int> _activeSide;
  late final List<bool> _easierVariant;

  int _index = 0;
  bool _guideExpanded = true;
  bool _showEffortCheck = false;
  bool _saving = false;
  bool _explicitlyClosed = false;
  int _restCueIndex = 0;
  int _effortMoodIndex = 0;

  Timer? _restTimer;
  int? _restSecondsLeft;
  _RestKind? _restKind;

  Timer? _holdTimer;
  int? _holdSecondsLeft;
  bool _holdRunning = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final draft = widget.initialDraft;
    if (draft != null && draft.routine.items.length == widget.routine.items.length) {
      _startedAt = draft.startedAt;
      _completedSets = [for (final row in draft.completedSets) [...row]];
      _completedSetsSide2 = [for (final row in draft.completedSetsSide2) [...row]];
      _startWithRight = [...draft.startWithRight];
      _activeSide = [...draft.activeSide];
      _easierVariant = [...draft.easierVariant];
      _index = draft.index.clamp(0, widget.routine.items.isEmpty ? 0 : widget.routine.items.length - 1);
      _showEffortCheck = draft.showEffortCheck;
    } else {
      _startedAt = DateTime.now();
      _completedSets = [
        for (final item in widget.routine.items)
          List<bool>.filled(item.sets, false),
      ];
      _completedSetsSide2 = [
        for (final item in widget.routine.items)
          exerciseById(item.exerciseId)?.sideMode == SideMode.unilateral
              ? List<bool>.filled(item.sets, false)
              : <bool>[],
      ];
      _startWithRight = List<bool>.filled(widget.routine.items.length, true);
      _activeSide = List<int>.filled(widget.routine.items.length, 0);
      _easierVariant = [
        for (final item in widget.routine.items) item.useEasierVariant,
      ];
    }
    _resetHoldTimerForCurrent();
    _setKeepScreenOn(true);
    if (widget.routine.items.isNotEmpty) {
      _persistDraft();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if ((state == AppLifecycleState.inactive || state == AppLifecycleState.paused) &&
        !_explicitlyClosed &&
        widget.routine.items.isNotEmpty) {
      _persistDraft();
    }
  }

  void _setKeepScreenOn(bool keepOn) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    final isTestEnv =
        WidgetsBinding.instance.runtimeType.toString().contains('Test');
    if (isTestEnv) return;
    _kAppUtilsChannel
        .invokeMethod<bool>('setKeepScreenOn', {'keepOn': keepOn})
        .catchError((_) => false);
  }

  void _persistDraft() {
    if (_explicitlyClosed || widget.routine.items.isEmpty) return;
    unawaited(
      WorkoutSessionDraft.save(
        WorkoutSessionDraft(
          routine: widget.routine,
          isLightMode: widget.isLightMode,
          startedAt: _startedAt,
          savedAt: DateTime.now(),
          index: _index,
          completedSets: _completedSets,
          completedSetsSide2: _completedSetsSide2,
          startWithRight: _startWithRight,
          activeSide: _activeSide,
          easierVariant: _easierVariant,
          showEffortCheck: _showEffortCheck,
        ),
      ),
    );
  }

  void _clearDraftOnExplicitExit() {
    _explicitlyClosed = true;
    unawaited(WorkoutSessionDraft.clear());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _setKeepScreenOn(false);
    _restTimer?.cancel();
    _holdTimer?.cancel();
    super.dispose();
  }

  WorkoutExerciseItem get _currentItem => widget.routine.items[_index];

  ExerciseSpec? get _currentSpec => exerciseById(_currentItem.exerciseId);

  SideMode get _currentSideMode =>
      _currentSpec?.sideMode ?? SideMode.bilateral;

  bool get _isUnilateral => _currentSideMode == SideMode.unilateral;

  String _sideLabel(int exIdx, int sideIdx) {
    final rightFirst = _startWithRight[exIdx];
    final isRight = (sideIdx == 0) ? rightFirst : !rightFirst;
    return isRight ? tr('Right side') : tr('Left side');
  }

  List<bool> get _activeSetsList =>
      (_isUnilateral && _activeSide[_index] == 1)
          ? _completedSetsSide2[_index]
          : _completedSets[_index];

  bool _isExerciseFullyDone(int exIdx) {
    final s1 = _completedSets[exIdx].every((d) => d);
    final s2 = _completedSetsSide2[exIdx].isEmpty ||
        _completedSetsSide2[exIdx].every((d) => d);
    return s1 && s2;
  }

  int get _totalCompletedSets =>
      _completedSets.fold<int>(
        0,
        (sum, list) => sum + list.where((done) => done).length,
      ) +
      _completedSetsSide2.fold<int>(
        0,
        (sum, list) => sum + list.where((done) => done).length,
      );

  int get _totalPlannedSets =>
      _completedSets.fold<int>(0, (sum, list) => sum + list.length) +
      _completedSetsSide2.fold<int>(0, (sum, list) => sum + list.length);

  int _transitionRestSeconds(int fromIdx, int toIdx) {
    final fromPhase = widget.routine.items[fromIdx].phase;
    final toPhase = widget.routine.items[toIdx].phase;
    if (fromPhase == 'warmup' && toPhase == 'warmup') return 15;
    if (fromPhase == 'warmup' && toPhase == 'main') return 30;
    if (fromPhase == 'main' && toPhase == 'cooldown') return 30;
    if (fromPhase == 'cooldown' && toPhase == 'cooldown') return 15;
    return widget.isLightMode ? 30 : widget.routine.items[fromIdx].restSeconds;
  }

  void _resetHoldTimerForCurrent() {
    _holdTimer?.cancel();
    _holdRunning = false;
    _holdSecondsLeft =
        widget.routine.items.isNotEmpty ? _currentItem.seconds : null;
  }

  void _startRestTimer(int seconds, _RestKind kind) {
    _restTimer?.cancel();
    setState(() {
      _restSecondsLeft = seconds;
      _restKind = kind;
    });
    _restTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      final next = (_restSecondsLeft ?? 1) - 1;
      if (next <= 0) {
        t.cancel();
        HapticFeedback.lightImpact();
        _finishRestAction();
      } else {
        setState(() => _restSecondsLeft = next);
      }
    });
  }

  void _finishRestAction() {
    final kind = _restKind;
    if (kind == _RestKind.nextExercise &&
        _index < widget.routine.items.length - 1) {
      _goToExercise(_index + 1);
      return;
    }
    setState(() {
      _restSecondsLeft = null;
      _restKind = null;
    });
  }

  void _skipRest() {
    HapticFeedback.selectionClick();
    _restTimer?.cancel();
    _finishRestAction();
  }

  void _addRestTime() {
    HapticFeedback.selectionClick();
    setState(() {
      _restSecondsLeft = (_restSecondsLeft ?? 0) + 15;
    });
  }

  void _toggleHoldTimer() {
    HapticFeedback.selectionClick();
    if (_holdRunning) {
      _holdTimer?.cancel();
      setState(() => _holdRunning = false);
      return;
    }
    final initial = _holdSecondsLeft ?? _currentItem.seconds ?? 30;
    setState(() {
      _holdSecondsLeft = initial <= 0 ? (_currentItem.seconds ?? 30) : initial;
      _holdRunning = true;
    });
    _holdTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      final next = (_holdSecondsLeft ?? 1) - 1;
      if (next <= 0) {
        t.cancel();
        HapticFeedback.mediumImpact();
        setState(() {
          _holdSecondsLeft = 0;
          _holdRunning = false;
        });
        _completeNextIncompleteSet();
      } else {
        setState(() => _holdSecondsLeft = next);
      }
    });
  }

  void _toggleSet(int setIdx) {
    HapticFeedback.lightImpact();
    final activeList = _activeSetsList;
    final wasDone = activeList[setIdx];
    setState(() {
      activeList[setIdx] = !wasDone;
    });
    if (!wasDone) {
      final activeSideDone = activeList.every((d) => d);
      if (!activeSideDone) {
        _startRestTimer(_currentItem.restSeconds, _RestKind.betweenSets);
      } else if (_isUnilateral &&
          _activeSide[_index] == 0 &&
          !_completedSetsSide2[_index].every((d) => d)) {
        setState(() {
          _activeSide[_index] = 1;
          _resetHoldTimerForCurrent();
        });
        _startRestTimer(15, _RestKind.sideSwitch);
      } else if (_isExerciseFullyDone(_index)) {
        if (_index < widget.routine.items.length - 1) {
          _startRestTimer(
            _transitionRestSeconds(_index, _index + 1),
            _RestKind.nextExercise,
          );
        } else {
          _restTimer?.cancel();
          setState(() {
            _restSecondsLeft = null;
            _restKind = null;
          });
        }
      }
    }
    _persistDraft();
  }

  void _completeNextIncompleteSet() {
    final sets = _activeSetsList;
    final nextIdx = sets.indexWhere((done) => !done);
    if (nextIdx >= 0) {
      _toggleSet(nextIdx);
      return;
    }
    if (_isUnilateral &&
        _activeSide[_index] == 0 &&
        !_completedSetsSide2[_index].every((d) => d)) {
      setState(() {
        _activeSide[_index] = 1;
        _resetHoldTimerForCurrent();
      });
      _persistDraft();
      return;
    }
    _goNextOrFinish();
  }

  void _goToExercise(int nextIndex) {
    HapticFeedback.selectionClick();
    _restTimer?.cancel();
    setState(() {
      _restSecondsLeft = null;
      _restKind = null;
      _index = nextIndex.clamp(0, widget.routine.items.length - 1);
      _resetHoldTimerForCurrent();
    });
    _persistDraft();
  }

  void _skipCurrentPhase() {
    final phase = _currentItem.phase;
    final nextIdx = widget.routine.items
        .indexWhere((item) => item.phase != phase, _index + 1);
    if (nextIdx >= 0) {
      _goToExercise(nextIdx);
    } else {
      _restTimer?.cancel();
      _holdTimer?.cancel();
      HapticFeedback.mediumImpact();
      setState(() {
        _restSecondsLeft = null;
        _restKind = null;
        _holdRunning = false;
        _showEffortCheck = true;
      });
      _persistDraft();
    }
  }

  void _goNextOrFinish() {
    if (_index < widget.routine.items.length - 1) {
      _goToExercise(_index + 1);
    } else {
      _restTimer?.cancel();
      _holdTimer?.cancel();
      HapticFeedback.mediumImpact();
      setState(() {
        _restSecondsLeft = null;
        _restKind = null;
        _holdRunning = false;
        _showEffortCheck = true;
      });
      _persistDraft();
    }
  }

  Future<bool> _confirmLeaveIfActive() async {
    if (_showEffortCheck || _totalCompletedSets == 0) return true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(tr('Leave session?')),
        content: Text(
          tr('You have completed {0} {0?set|sets}. Leaving now discards this unfinished session.',
              [_totalCompletedSets]),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: Text(tr('Keep going')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text(tr('Leave')),
          ),
        ],
      ),
    );
    return leave ?? false;
  }

  Future<void> _submitEffort(String effort) async {
    if (_saving) return;
    HapticFeedback.mediumImpact();
    setState(() => _saving = true);
    final elapsedSec = DateTime.now().difference(_startedAt).inSeconds;
    final log = WorkoutSessionLog(
      id: 'w_${DateTime.now().millisecondsSinceEpoch}',
      at: DateTime.now(),
      routineId: widget.routine.id,
      routineTitle: widget.routine.title,
      category: widget.routine.category,
      durationSec: elapsedSec < 10 ? 60 : elapsedSec,
      completedSets: _totalCompletedSets > 0 ? _totalCompletedSets : 1,
      totalSets: _totalPlannedSets > 0 ? _totalPlannedSets : 1,
      effort: effort,
      wasLightMode: widget.isLightMode,
    );
    final notice = await ref
        .read(workoutProvider.notifier)
        .completeSession(log, effort);
    _clearDraftOnExplicitExit();
    if (!mounted) return;
    Navigator.pop(context, notice ?? tr('Session saved. Nice work today!'));
  }

  @override
  Widget build(BuildContext context) {
    if (widget.routine.items.isEmpty) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(tr('This routine has no exercises yet.')),
                gap(12),
                pillButton(tr('Back'), () => Navigator.pop(context)),
              ],
            ),
          ),
        ),
      );
    }

    return PopScope(
      canPop: _showEffortCheck || _totalCompletedSets == 0,
      onPopInvokedWithResult: (didPop, _) async {
        final lockedOut = Lock.instance.isLocked.value ||
            (Lock.instance.state.value.enabled && !Lock.instance.sessionUnlocked);
        if (didPop) {
          if (!lockedOut) {
            _clearDraftOnExplicitExit();
          }
          return;
        }
        if (lockedOut) return;
        final nav = Navigator.of(context);
        final ok = await _confirmLeaveIfActive();
        if (ok && mounted) {
          _clearDraftOnExplicitExit();
          nav.pop();
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: AdaptivePageFrame(
            reading: true,
            child: _showEffortCheck
                ? _buildEffortCheckView(context)
                : _buildActiveWorkoutView(context),
          ),
        ),
      ),
    );
  }

  Widget _buildActiveWorkoutView(BuildContext context) {
    final item = _currentItem;
    final spec = _currentSpec;
    final title = item.customName?.trim().isNotEmpty == true
        ? item.customName!.trim()
        : (spec?.name ?? item.exerciseId);
    final sets = _activeSetsList;
    final allExerciseDone = _isExerciseFullyDone(_index);
    final isLast = _index == widget.routine.items.length - 1;
    final targetLabel = item.isTimed
        ? tr('{0} sec hold / pace', [item.seconds ?? 30])
        : tr('{0} reps', [item.reps ?? 10]);

    final (phaseLabel, phaseColor) = switch (item.phase) {
      'warmup' => (tr('Warm-up'), Pastel.mint),
      'cooldown' => (tr('Cool-down'), Pastel.sky),
      _ => (tr('Main Workout'), C.lavender),
    };
    final isPrepPhase = item.phase == 'warmup' || item.phase == 'cooldown';

    return Column(
      children: [
        // Top header bar
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 16, 4),
          child: Row(
            children: [
              IconButton(
                tooltip: tr('Close session'),
                onPressed: () async {
                  final nav = Navigator.of(context);
                  final ok = await _confirmLeaveIfActive();
                  if (ok && mounted) {
                    _clearDraftOnExplicitExit();
                    nav.pop();
                  }
                },
                icon: const Icon(LucideIcons.x),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: phaseColor.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: phaseColor.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Text(
                            phaseLabel,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: phaseColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          tr('Exercise {0} of {1}',
                              [_index + 1, widget.routine.items.length]),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: C.lavender,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: (_index + 1) / widget.routine.items.length,
                        minHeight: 5,
                        backgroundColor: C.nebula,
                        valueColor: AlwaysStoppedAnimation(
                          isPrepPhase ? phaseColor : C.aurora,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (isPrepPhase) ...[
                const SizedBox(width: 6),
                TextButton(
                  onPressed: _skipCurrentPhase,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: Text(
                    item.phase == 'warmup'
                        ? tr('Skip warm-up')
                        : tr('Skip cool-down'),
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
              ],
              if (widget.isLightMode) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Pastel.mint.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: Pastel.mint.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    tr('Light Mode'),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Pastel.mint,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),

        // Scrollable content
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            children: [
              // 2-pose diagram
              if (spec != null)
                WorkoutPoseStage(
                  poseKind: spec.poseKind,
                  height: 172,
                  accent: C.lavender,
                )
              else
                Container(
                  height: 120,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: C.midnight.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: C.lavender.withValues(alpha: 0.22),
                    ),
                  ),
                  child: Icon(
                    LucideIcons.dumbbell,
                    size: 36,
                    color: C.lavender,
                  ),
                ),
              gap(14),

              // Live Coach Session Strip (active when not resting)
              if (_restSecondsLeft == null) ...[
                Builder(builder: (context) {
                  final (cueMood, cueText, cueColor) = _holdRunning
                      ? (
                          CoachMood.focus,
                          tr('Hold steady—smooth breath, strong form.'),
                          C.aurora,
                        )
                      : (_easierVariant[_index] || widget.isLightMode)
                          ? (
                              CoachMood.gentle,
                              tr('Lighter pace active—smooth form beats intensity.'),
                              Pastel.mint,
                            )
                          : (allExerciseDone && isLast)
                              ? (
                                  CoachMood.effort,
                                  tr('Final set done! Catch your breath and finish strong.'),
                                  C.coral,
                                )
                              : widget.routine.category == 'recovery'
                                  ? (
                                      CoachMood.stretch,
                                      tr('Move smoothly through comfortable range—no forcing.'),
                                      Pastel.mint,
                                    )
                                  : _totalCompletedSets == 0
                                      ? (
                                          CoachMood.ready,
                                          tr('Warmed up and ready—start at your own pace.'),
                                          C.lavender,
                                        )
                                      : (
                                          CoachMood.cheer,
                                          tr('Steady rhythm—you are doing great.'),
                                          C.aurora,
                                        );
                  return AppCard(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    onTap: spec != null && !_easierVariant[_index]
                        ? () {
                            HapticFeedback.selectionClick();
                            setState(() => _easierVariant[_index] = true);
                          }
                        : null,
                    child: Row(
                      children: [
                        CoachAvatar(
                          mood: cueMood,
                          size: 56,
                          glowColor: cueColor,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                cueText,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: Pastel.mist.withValues(alpha: 0.92),
                                ),
                              ),
                              if (spec != null && !_easierVariant[_index])
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    tr('Tap to switch to easier pace'),
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: cueColor.withValues(alpha: 0.9),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }),
                gap(12),
              ],

              // Title & easier variant switch
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: display(26,
                              color: C.mist, weight: FontWeight.w600),
                        ),
                        gap(4),
                        Text(
                          _isUnilateral
                              ? '${sets.length} ${tr('sets')} / ${tr('side')} · $targetLabel'
                              : '${sets.length} ${tr('sets')} · $targetLabel',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: C.lavender,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        if (_currentSideMode == SideMode.alternating) ...[
                          gap(6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: C.lavender.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              tr('Alternate L/R within each set'),
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: C.lavender,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (spec != null)
                    FilterChip(
                      label: Text(
                        tr('Make it easier'),
                        style: const TextStyle(fontSize: 12),
                      ),
                      selected: _easierVariant[_index],
                      onSelected: (v) {
                        HapticFeedback.selectionClick();
                        setState(() => _easierVariant[_index] = v);
                      },
                    ),
                ],
              ),

              if (_isUnilateral) ...[
                gap(10),
                Row(
                  children: [
                    for (var side = 0; side < 2; side++) ...[
                      Expanded(
                        child: ChoiceChip(
                          label: SizedBox(
                            width: double.infinity,
                            child: Text(
                              _sideLabel(_index, side),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          avatar: Icon(
                            (side == 0
                                    ? _completedSets[_index].every((d) => d)
                                    : _completedSetsSide2[_index]
                                        .every((d) => d))
                                ? LucideIcons.circleCheck
                                : LucideIcons.circleDot,
                            size: 15,
                          ),
                          selected: _activeSide[_index] == side,
                          onSelected: (_) {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _activeSide[_index] = side;
                              _resetHoldTimerForCurrent();
                            });
                          },
                        ),
                      ),
                      if (side == 0) const SizedBox(width: 8),
                    ],
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: tr('Swap starting side'),
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        setState(() {
                          _startWithRight[_index] = !_startWithRight[_index];
                        });
                      },
                      icon: const Icon(LucideIcons.arrowLeftRight, size: 18),
                    ),
                  ],
                ),
              ],

              if (_easierVariant[_index] && spec != null) ...[
                gap(10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Pastel.mint.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: Pastel.mint.withValues(alpha: 0.32),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(LucideIcons.sparkles,
                          size: 16, color: Pastel.mint),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${tr('Easier variation')}: ${spec.easierVariant}',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Pastel.mist.withValues(alpha: 0.92),
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // Inline Rest Timer Banner (when active)
              if (_restSecondsLeft != null) ...[
                gap(12),
                Builder(builder: (context) {
                  final nextItem = _index < widget.routine.items.length - 1
                      ? widget.routine.items[_index + 1]
                      : null;
                  final nextSpec = nextItem != null
                      ? exerciseById(nextItem.exerciseId)
                      : null;
                  final nextName = nextItem?.customName?.trim().isNotEmpty == true
                      ? nextItem!.customName!.trim()
                      : (nextSpec?.name ?? nextItem?.exerciseId ?? '');

                  final restCues = <(CoachMood, String)>[
                    (CoachMood.hydrate, tr('Sip water whenever you need.')),
                    (
                      CoachMood.breathe,
                      tr('Slow inhale, drop your shoulders.')
                    ),
                    (
                      CoachMood.cheer,
                      tr('Next set is yours whenever you are ready.')
                    ),
                  ];
                  final (restMood, defaultCueText) =
                      restCues[_restCueIndex % restCues.length];

                  final (bannerTitle, bannerSubtitle, bannerMood, skipLabel) =
                      switch (_restKind) {
                    _RestKind.sideSwitch => (
                        tr('Switch to {0} · {1}s', [
                          _sideLabel(_index, _activeSide[_index]),
                          _restSecondsLeft!,
                        ]),
                        tr('Get comfortable on the other side.'),
                        CoachMood.ready,
                        tr('Ready now'),
                      ),
                    _RestKind.nextExercise => (
                        tr('Next movement in {0}s', [_restSecondsLeft!]),
                        tr('Next up: {0}', [nextName]),
                        CoachMood.cheer,
                        tr('Start next'),
                      ),
                    _ => (
                        tr('Catch your breath · {0}s', [_restSecondsLeft!]),
                        defaultCueText,
                        restMood,
                        tr('Skip'),
                      ),
                  };

                  return AppCard(
                    highlight: true,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _restCueIndex++);
                          },
                          child: CoachAvatar(
                            mood: bannerMood,
                            size: 72,
                            glowColor: Pastel.mint,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                bannerTitle,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: C.mist,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                              Text(
                                bannerSubtitle,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Pastel.mist.withValues(alpha: 0.8),
                                ),
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: _addRestTime,
                          child: const Text('+15s'),
                        ),
                        TextButton(
                          onPressed: _skipRest,
                          child: Text(skipLabel),
                        ),
                      ],
                    ),
                  );
                }),
              ],

              // Timed exercise countdown (for Plank, Step March, Stretches)
              if (item.isTimed) ...[
                gap(12),
                AppCard(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      Icon(LucideIcons.timer,
                          size: 20, color: C.lavender),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          '${_holdSecondsLeft ?? item.seconds ?? 30}s',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: C.mist,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: _toggleHoldTimer,
                        icon: Icon(
                          _holdRunning ? LucideIcons.pause : LucideIcons.play,
                          size: 16,
                        ),
                        label: Text(
                          _holdRunning ? tr('Pause') : tr('Start timer'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              gap(14),

              // Set checklist (no nested cards inside AppCard)
              AppCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _isUnilateral
                          ? '${tr('Sets checklist')} · ${_sideLabel(_index, _activeSide[_index])}'
                          : tr('Sets checklist'),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: C.lavender,
                      ),
                    ),
                    gap(8),
                    for (var s = 0; s < sets.length; s++) ...[
                      InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _toggleSet(s),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 48),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: sets[s]
                                ? Pastel.mint.withValues(alpha: 0.14)
                                : C.midnight.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: sets[s]
                                  ? Pastel.mint.withValues(alpha: 0.45)
                                  : C.lavender.withValues(alpha: 0.16),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                sets[s]
                                    ? LucideIcons.circleCheck
                                    : LucideIcons.circle,
                                size: 20,
                                color:
                                    sets[s] ? Pastel.mint : C.iconDefault,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  tr('Set {0}', [s + 1]),
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: sets[s]
                                        ? Colors.white
                                        : Pastel.mist.withValues(alpha: 0.9),
                                  ),
                                ),
                              ),
                              Text(
                                targetLabel,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: sets[s]
                                      ? Pastel.mint
                                      : Pastel.mist.withValues(alpha: 0.72),
                                  fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (s < sets.length - 1) gap(8),
                    ],
                  ],
                ),
              ),

              // Collapsible Form & Breathing Guide
              if (spec != null) ...[
                gap(14),
                AppCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _guideExpanded = !_guideExpanded);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              CoachAvatar(
                                mood: _guideExpanded
                                    ? CoachMood.breathe
                                    : CoachMood.explain,
                                size: 56,
                                showGlow: false,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  tr('Form & Breathing Guide'),
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: C.mist,
                                  ),
                                ),
                              ),
                              Icon(
                                _guideExpanded
                                    ? LucideIcons.chevronUp
                                    : LucideIcons.chevronDown,
                                size: 18,
                                color: C.iconDefault,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_guideExpanded) ...[
                        gap(10),
                        for (var i = 0; i < spec.steps.length; i++) ...[
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${i + 1}.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: C.lavender,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  spec.steps[i],
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: Pastel.mist.withValues(alpha: 0.9),
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          gap(6),
                        ],
                        gap(4),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(LucideIcons.wind,
                                size: 15, color: Pastel.mint),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                spec.breathCue,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Pastel.mint,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
                        gap(6),
                        Text(
                          '${tr('Reference')}: ${spec.sourceRef}',
                          style: TextStyle(
                            fontSize: 11,
                            color: Pastel.mist.withValues(alpha: 0.62),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),

        // Bottom thumb-zone navigation & primary action
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          decoration: BoxDecoration(
            color: C.voidBg.withValues(alpha: 0.85),
            border: Border(
              top: BorderSide(color: C.lavender.withValues(alpha: 0.14)),
            ),
          ),
          child: Row(
            children: [
              if (_index > 0) ...[
                IconButton.outlined(
                  tooltip: tr('Previous exercise'),
                  onPressed: () => _goToExercise(_index - 1),
                  icon: const Icon(LucideIcons.chevronLeft),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: pillButton(
                  allExerciseDone
                      ? (isLast
                          ? tr('Finish session')
                          : tr('Next exercise'))
                      : tr('Complete set'),
                  allExerciseDone
                      ? _goNextOrFinish
                      : _completeNextIncompleteSet,
                  icon: allExerciseDone
                      ? (isLast
                          ? LucideIcons.check
                          : LucideIcons.arrowRight)
                      : LucideIcons.circleCheck,
                ),
              ),
              if (!allExerciseDone && !isLast) ...[
                const SizedBox(width: 8),
                TextButton(
                  onPressed: _goNextOrFinish,
                  child: Text(tr('Skip')),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEffortCheckView(BuildContext context) {
    final elapsedMins =
        (DateTime.now().difference(_startedAt).inSeconds / 60).ceil().clamp(1, 180);
    final totalDoneSoFar = ref.read(workoutProvider).logs.length + 1;
    final isMilestone =
        totalDoneSoFar == 1 || totalDoneSoFar % 5 == 0;

    final effortMoods = isMilestone
        ? const [
            CoachMood.proud,
            CoachMood.celebrate,
            CoachMood.effort,
            CoachMood.listen,
          ]
        : const [
            CoachMood.listen,
            CoachMood.celebrate,
            CoachMood.effort,
            CoachMood.proud,
          ];
    final currentEffortMood =
        effortMoods[_effortMoodIndex % effortMoods.length];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      children: [
        Center(
          child: GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _effortMoodIndex++);
            },
            child: CoachAvatar(
              mood: currentEffortMood,
              size: 130,
              glowColor: Pastel.mint,
              enablePulse: true,
            ),
          ),
        ),
        gap(14),
        Text(
          tr('You showed up today'),
          textAlign: TextAlign.center,
          style: display(30, color: C.mist, weight: FontWeight.w600),
        ),
        gap(6),
        Text(
          tr('{0} {0?set|sets} completed · ~{1} min',
              [_totalCompletedSets > 0 ? _totalCompletedSets : 1, elapsedMins]),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13.5,
            color: Pastel.mint,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        gap(22),
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr("How did today's session feel?"),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: C.mist,
                ),
              ),
              gap(4),
              Text(
                tr('This helps me adjust your future pace gently—never as a test.'),
                style: TextStyle(
                  fontSize: 12.5,
                  color: Pastel.mist.withValues(alpha: 0.8),
                ),
              ),
              gap(14),
              _EffortOptionTile(
                icon: LucideIcons.feather,
                color: Pastel.mint,
                title: tr('Too easy'),
                subtitle: tr('I felt I had plenty of energy left.'),
                busy: _saving,
                onTap: () => _submitEffort('easy'),
              ),
              gap(10),
              _EffortOptionTile(
                icon: LucideIcons.sparkles,
                color: C.lavender,
                title: tr('Just right'),
                subtitle: tr('Challenging enough, steady and comfortable.'),
                busy: _saving,
                onTap: () => _submitEffort('right'),
              ),
              gap(10),
              _EffortOptionTile(
                icon: LucideIcons.heartHandshake,
                color: C.coral,
                title: tr('A bit tough'),
                subtitle: tr('Felt demanding today—keep future targets gentle.'),
                busy: _saving,
                onTap: () => _submitEffort('tough'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EffortOptionTile extends StatelessWidget {
  const _EffortOptionTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.busy,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: busy ? null : onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: C.midnight.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            iconBadge(icon, color, size: 40, iconSize: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: C.mist,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: Pastel.mist.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ),
            Icon(LucideIcons.chevronRight,
                size: 18, color: C.iconDefault),
          ],
        ),
      ),
    );
  }
}
