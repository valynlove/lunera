import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../companion_chat_controller.dart';
import '../l10n.dart';
import '../lock.dart';
import '../models.dart';
import '../notifications.dart';
import '../repo.dart';
import '../schedule.dart';
import '../theme.dart';
import '../update_checker.dart';
import '../widget_sync.dart';
import '../workout_coach.dart';
import 'ambient_companion.dart';
import 'calendar.dart';
import 'daily_checkin_sheet.dart';
import 'home.dart';
import 'levels.dart';
import 'more.dart';
import 'responsive.dart';
import 'sanctuary/companion_chat_page.dart';
import 'sanctuary/workout_page.dart';
import 'sanctuary/workout_session_page.dart';
import 'sheets.dart';
import 'supplies.dart';

class _NavDest {
  const _NavDest(this.tabIndex, this.icon, this.labelKey, this.shortcutHint);
  final int tabIndex;
  final IconData icon;
  final String labelKey;
  final String shortcutHint;
}

const List<_NavDest> _compactNavOrder = [
  _NavDest(0, LucideIcons.activity, 'Levels', 'Alt+2'),
  _NavDest(1, LucideIcons.calendar, 'Calendar', 'Alt+3'),
  _NavDest(2, LucideIcons.house, 'Home', 'Alt+1'),
  _NavDest(3, LucideIcons.package, 'Supplies', 'Alt+4'),
  _NavDest(4, LucideIcons.layoutGrid, 'More', 'Alt+5'),
];

const List<_NavDest> _wideNavOrder = [
  _NavDest(2, LucideIcons.house, 'Home', 'Alt+1'),
  _NavDest(0, LucideIcons.activity, 'Levels', 'Alt+2'),
  _NavDest(1, LucideIcons.calendar, 'Calendar', 'Alt+3'),
  _NavDest(3, LucideIcons.package, 'Supplies', 'Alt+4'),
  _NavDest(4, LucideIcons.layoutGrid, 'More', 'Alt+5'),
];

class Shell extends ConsumerStatefulWidget {
  const Shell({super.key});

  @override
  ConsumerState<Shell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<Shell> {
  final GlobalKey _stackKey = GlobalKey();
  bool _openingQuickDose = false;
  bool _openingCompanionChat = false;
  bool _openingWorkoutWidget = false;
  bool _resumingWorkoutDraft = false;
  bool _openingCompanionRitual = false;
  bool _sidebarCollapsed = false;
  StreamSubscription<Uri?>? _widgetClickSub;

  @override
  void initState() {
    super.initState();
    AppNotifier.pendingQuickDose.addListener(_onQuickDosePending);
    AppNotifier.pendingCompanionChat.addListener(_onCompanionChatPending);
    AppNotifier.pendingCheckInStep.addListener(_onCheckInNotifyPending);
    AppNotifier.pendingWorkoutNotifyAction.addListener(_onWorkoutNotifyPending);
    AppNotifier.quickWaterLogged.addListener(_onQuickWaterLogged);
    CompanionChatController.instance
        .addListener(_onCompanionReplyNoticeChanged);
    WidgetSync.pendingWorkoutAction.addListener(_onWorkoutActionPending);
    WidgetSync.pendingCompanionAction.addListener(_onCompanionActionPending);
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        HomeWidget.initiallyLaunchedFromHomeWidget().then(_handleWidgetUri);
        _widgetClickSub = HomeWidget.widgetClicked.listen(_handleWidgetUri);
      } catch (_) {}
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (AppNotifier.instance.supported) {
        final prefs = ref.read(prefsProvider).value;
        if (prefs == null || prefs.notify) {
          AppNotifier.instance.requestPermission();
        }
      }
      _tryOpenQuickDose();
      _tryOpenCompanionChat();
      _tryOpenCheckInNotify();
      _tryHandleWorkoutNotify();
      _tryOpenWorkoutWidget();
      _tryOpenCompanionWidget();
      _tryResumeActiveWorkout();
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted &&
            (!Lock.instance.state.value.enabled ||
                Lock.instance.sessionUnlocked)) {
          UpdateCheckerService.checkAndNotify(ref, context: context);
        }
      });
    });
  }

  @override
  void dispose() {
    AppNotifier.pendingQuickDose.removeListener(_onQuickDosePending);
    AppNotifier.pendingCompanionChat.removeListener(_onCompanionChatPending);
    AppNotifier.pendingCheckInStep.removeListener(_onCheckInNotifyPending);
    AppNotifier.pendingWorkoutNotifyAction
        .removeListener(_onWorkoutNotifyPending);
    AppNotifier.quickWaterLogged.removeListener(_onQuickWaterLogged);
    CompanionChatController.instance
        .removeListener(_onCompanionReplyNoticeChanged);
    WidgetSync.pendingWorkoutAction.removeListener(_onWorkoutActionPending);
    WidgetSync.pendingCompanionAction.removeListener(_onCompanionActionPending);
    _widgetClickSub?.cancel();
    super.dispose();
  }

  void _handleWidgetUri(Uri? uri) {
    if (uri == null) {
      return;
    }
    if (uri.host == 'companion') {
      WidgetSync.pendingCompanionAction.value = 'open';
      return;
    }
    if (uri.host != 'workout') return;
    final action = uri.path == '/start' ? 'start' : 'coach';
    WidgetSync.pendingWorkoutAction.value = action;
  }

  void _onCompanionActionPending() {
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _tryOpenCompanionWidget());
  }

  Future<void> _tryOpenCompanionWidget() async {
    if (!mounted || _openingCompanionRitual) {
      return;
    }
    final action = WidgetSync.pendingCompanionAction.value;
    if (action == null) {
      return;
    }
    WidgetSync.pendingCompanionAction.value = null;
    _openingCompanionRitual = true;
    try {
      ref.read(tabProvider.notifier).state = 2;
      ref.read(ambientCompanionDismissedProvider.notifier).state = false;
      await showSheet<bool>(context, const DailyCheckInSheet());
    } finally {
      _openingCompanionRitual = false;
    }
  }

  void _onWorkoutActionPending() {
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _tryOpenWorkoutWidget());
  }

  Future<void> _tryOpenWorkoutWidget() async {
    if (!mounted || _openingWorkoutWidget) return;
    final action = WidgetSync.pendingWorkoutAction.value;
    if (action == null) return;
    WidgetSync.pendingWorkoutAction.value = null;
    _openingWorkoutWidget = true;
    try {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => WorkoutCoachPage(autoStartToday: action == 'start'),
        ),
      );
    } finally {
      _openingWorkoutWidget = false;
    }
  }

  Future<void> _tryResumeActiveWorkout() async {
    if (!mounted ||
        _resumingWorkoutDraft ||
        _openingWorkoutWidget ||
        _openingQuickDose ||
        _openingCompanionChat ||
        WidgetSync.pendingWorkoutAction.value != null ||
        AppNotifier.pendingQuickDose.value != null ||
        AppNotifier.pendingCompanionChat.value != null ||
        AppNotifier.pendingCheckInStep.value != null ||
        AppNotifier.pendingWorkoutNotifyAction.value != null) {
      return;
    }
    _resumingWorkoutDraft = true;
    try {
      final draft = await WorkoutSessionDraft.loadActive();
      if (draft == null || !mounted) return;
      final notice = await Navigator.of(context).push<String>(
        MaterialPageRoute<String>(
          builder: (_) => WorkoutSessionPage(
            routine: draft.routine,
            isLightMode: draft.isLightMode,
            initialDraft: draft,
          ),
        ),
      );
      if (notice != null && notice.isNotEmpty && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(notice)),
        );
      }
    } finally {
      _resumingWorkoutDraft = false;
    }
  }

  void _onCompanionChatPending() {
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _tryOpenCompanionChat());
  }

  Future<void> _tryOpenCompanionChat() async {
    if (!mounted || _openingCompanionChat) return;
    final sid = AppNotifier.pendingCompanionChat.value;
    if (sid == null) return;
    AppNotifier.pendingCompanionChat.value = null;
    await _openCompanionChatSession(sid);
  }

  void _onCompanionReplyNoticeChanged() {
    final notice = CompanionChatController.instance.unreadReplyNotice;
    if (!mounted || notice == null) return;
    final sid = notice.sessionId;
    CompanionChatController.instance.consumeUnreadReplyNotice();
    final prefs = ref.read(prefsProvider).value ?? const Prefs();
    final (title, body) = companionReplyNotificationText(prefs);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      if (messenger == null) return;
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 5),
          content: Text('$title — $body'),
          action: SnackBarAction(
            label: tr('Open'),
            onPressed: () => unawaited(_openCompanionChatSession(sid)),
          ),
        ),
      );
    });
  }

  Future<void> _openCompanionChatSession(String sessionId) async {
    if (!mounted || _openingCompanionChat) return;
    _openingCompanionChat = true;
    try {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CompanionChatPage(initialSessionId: sessionId),
        ),
      );
    } finally {
      _openingCompanionChat = false;
    }
  }

  void _onCheckInNotifyPending() {
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _tryOpenCheckInNotify());
  }

  Future<void> _tryOpenCheckInNotify() async {
    if (!mounted || _openingCompanionRitual) return;
    final step = AppNotifier.pendingCheckInStep.value;
    if (step == null) return;
    AppNotifier.pendingCheckInStep.value = null;
    _openingCompanionRitual = true;
    try {
      ref.read(tabProvider.notifier).state = 2;
      await showSheet<bool>(context, DailyCheckInSheet(initialStep: step));
    } finally {
      _openingCompanionRitual = false;
    }
  }

  void _onWorkoutNotifyPending() {
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _tryHandleWorkoutNotify());
  }

  Future<void> _tryHandleWorkoutNotify() async {
    if (!mounted || _openingWorkoutWidget) return;
    final action = AppNotifier.pendingWorkoutNotifyAction.value;
    if (action == null) return;
    AppNotifier.pendingWorkoutNotifyAction.value = null;
    if (action == 'rest') {
      await ref
          .read(workoutProvider.notifier)
          .markRestToday(DateTime.now());
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(tr('Rest day honored. Take care of yourself today.')),
          ),
        );
      }
      return;
    }
    _openingWorkoutWidget = true;
    try {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => WorkoutCoachPage(autoStartToday: action == 'start'),
        ),
      );
    } finally {
      _openingWorkoutWidget = false;
    }
  }

  void _onQuickWaterLogged() {
    unawaited(_syncQuickWaterFeedback());
  }

  Future<void> _syncQuickWaterFeedback() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final todayStr = DateFormat('yyyy-MM-dd').format(DateTime.now());
      final cups = sp.getString('cmp_hydration_date') == todayStr
          ? (sp.getInt('cmp_hydration_cups') ?? 0)
          : 0;
      final pats = sp.getInt('cmp_pats_count') ?? 0;
      await WidgetSync.syncCompanionStats(pats: pats, waterCups: cups);
      if (mounted && cups > 0) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('💧 ${tr('Water today: {0} / 8', [cups])}'),
          ),
        );
      }
    } catch (_) {}
  }

  void _onQuickDosePending() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _tryOpenQuickDose());
  }

  Future<void> _tryOpenQuickDose() async {
    if (!mounted || _openingQuickDose) return;
    final pending = AppNotifier.pendingQuickDose.value;
    if (pending == null) return;

    final ths = ref.read(therapiesProvider).value;
    final logs = ref.read(logsProvider).value;
    final supplies = ref.read(suppliesProvider).value;
    final prefs = ref.read(prefsProvider).value;
    if (ths == null || logs == null || supplies == null || prefs == null) {
      return;
    }

    AppNotifier.pendingQuickDose.value = null;
    final therapy = ths.where((t) => t.id == pending.$1).firstOrNull;
    if (therapy == null) return;

    final slots = buildSlots([therapy], logs, prefs, back: 3, ahead: 2);
    final matchingSlot = slots
        .where((s) => slotKey(s.at) == pending.$2 && s.pending)
        .firstOrNull;
    final descLogs = [...logs]..sort((a, b) => b.at.compareTo(a.at));
    final suggested =
        therapy.adm.places ? suggestPlace(prefs, descLogs, therapy.id) : '';

    _openingQuickDose = true;
    try {
      await showSheet(
        context,
        DoseSheet(
          t: therapy,
          slot: matchingSlot,
          supplies: supplies,
          prefs: prefs,
          suggested: suggested,
        ),
      );
    } finally {
      _openingQuickDose = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(
        notifySyncProvider); // jadwalkan ulang pengingat saat data berubah
    ref.watch(widgetSyncProvider); // perbarui widget layar utama
    ref.listen<AsyncValue<List<Therapy>>>(
      therapiesProvider,
      (_, __) => _tryOpenQuickDose(),
    );
    final i = ref.watch(tabProvider);
    final sizeClass = context.windowSizeClass;

    void selectTab(int k) {
      if (k != i) {
        HapticFeedback.selectionClick();
        ref.read(tabProvider.notifier).state = k;
      }
    }

    void openAddTherapy() {
      HapticFeedback.lightImpact();
      final supplies = ref.read(suppliesProvider).value ?? const <Supply>[];
      showSheet(context, TherapySheet(supplies: supplies));
    }

    final pageStack = SafeArea(
      bottom: sizeClass != WindowSizeClass.compact,
      child: KeyedSubtree(
        key: _stackKey,
        child: _SmoothTabStack(
          index: i,
          children: const [
            LevelsPage(),
            CalendarPage(),
            HomePage(),
            SuppliesPage(),
            MorePage(),
          ],
        ),
      ),
    );

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.digit1, alt: true): () =>
            selectTab(2),
        const SingleActivator(LogicalKeyboardKey.digit2, alt: true): () =>
            selectTab(0),
        const SingleActivator(LogicalKeyboardKey.digit3, alt: true): () =>
            selectTab(1),
        const SingleActivator(LogicalKeyboardKey.digit4, alt: true): () =>
            selectTab(3),
        const SingleActivator(LogicalKeyboardKey.digit5, alt: true): () =>
            selectTab(4),
      },
      child: Focus(
        autofocus: false,
        child: PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) async {
            if (didPop) return;
            if (i != 2) {
              ref.read(tabProvider.notifier).state = 2;
              return;
            }
            final shouldExit = await _showExitDialog(context);
            if (shouldExit && context.mounted) {
              SystemNavigator.pop();
            }
          },
          child: Scaffold(
            body: switch (sizeClass) {
              WindowSizeClass.compact => Column(
                  children: [
                    Expanded(child: pageStack),
                    _CompactBottomNav(
                      key: const ValueKey('nav_bottom'),
                      currentIndex: i,
                      onTap: selectTab,
                    ),
                  ],
                ),
              WindowSizeClass.medium => Row(
                  children: [
                    _NavigationRailChrome(
                      key: const ValueKey('nav_rail'),
                      currentIndex: i,
                      onTap: selectTab,
                    ),
                    Expanded(child: pageStack),
                  ],
                ),
              WindowSizeClass.expanded => Row(
                  children: [
                    _DesktopSidebarChrome(
                      key: const ValueKey('nav_sidebar'),
                      currentIndex: i,
                      collapsed: _sidebarCollapsed,
                      onToggleCollapse: () {
                        HapticFeedback.selectionClick();
                        setState(() => _sidebarCollapsed = !_sidebarCollapsed);
                      },
                      onTap: selectTab,
                      onAddTherapy: openAddTherapy,
                    ),
                    Expanded(child: pageStack),
                  ],
                ),
            },
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Extracted widgets
// ---------------------------------------------------------------------------

/// Lightweight state-preserving tab host: keeps [IndexedStack] offstage
/// efficiency while applying a subtle GPU-composited fade + 6px settle on switch.
class _SmoothTabStack extends StatelessWidget {
  const _SmoothTabStack({
    required this.index,
    required this.children,
  });

  final int index;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final isTestEnv =
        WidgetsBinding.instance.runtimeType.toString().contains('Test');
    final stack = IndexedStack(index: index, children: children);

    if (reduceMotion || isTestEnv) return stack;

    return TweenAnimationBuilder<double>(
      key: ValueKey(index),
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      child: stack,
      builder: (_, value, builtChild) => Opacity(
        opacity: 0.35 + (0.65 * value),
        child: Transform.translate(
          offset: Offset(0, (1.0 - value) * 6.0),
          child: builtChild,
        ),
      ),
    );
  }
}

Future<bool> _showExitDialog(BuildContext context) async {
  return await showDialog<bool>(
        context: context,
        builder: (_) => const _ExitDialog(),
      ) ??
      false;
}

class _ExitDialog extends StatelessWidget {
  const _ExitDialog();

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Container(
          padding: const EdgeInsets.fromLTRB(26, 28, 26, 24),
          decoration: BoxDecoration(
            color: C.deepCard,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: C.lavender.withValues(alpha: dark ? 0.28 : 0.20),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: (dark ? Colors.black : const Color(0xFF4A4468))
                    .withValues(alpha: dark ? 0.36 : 0.14),
                blurRadius: 28,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Soft Emblem
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: C.aurora.withValues(alpha: dark ? 0.20 : 0.12),
                  border: Border.all(
                    color: C.lavender.withValues(alpha: 0.35),
                    width: 1.1,
                  ),
                ),
                child: Center(
                  child: Icon(
                    LucideIcons.power,
                    color: C.aurora,
                    size: 24,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              // Title
              Text(
                tr('Exit {0}?', [appName]),
                textAlign: TextAlign.center,
                style: display(22, color: C.mist),
              ),
              const SizedBox(height: 10),
              // Subtitle
              Text(
                tr('Are you sure you want to exit the application?'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.45,
                  color: C.iconDefault,
                ),
              ),
              const SizedBox(height: 24),
              // Actions
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        backgroundColor: dark
                            ? C.nebula.withValues(alpha: 0.42)
                            : C.midnight,
                        side: BorderSide(color: C.border),
                      ),
                      child: Text(
                        tr('Cancel'),
                        style: TextStyle(
                          color: C.mist,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => Navigator.of(context).pop(true),
                      icon: const Icon(LucideIcons.logOut, size: 18),
                      label: Text(
                        tr('Exit'),
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: C.cloudWhite,
                        foregroundColor: C.obsidianInk,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactBottomNav extends StatelessWidget {
  const _CompactBottomNav({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final i = currentIndex;
    final tokens = context.lunera;
    final isDark = tokens.isDark;
    final animDur = context.animDuration(const Duration(milliseconds: 200));
    final slotIndex = _compactNavOrder
        .indexWhere((d) => d.tabIndex == i)
        .clamp(0, _compactNavOrder.length - 1);
    // Maps slot 0..4 onto Alignment.x in [-1.0, 1.0] for GPU-composited sliding pill.
    final pillAlignX = -1.0 + (slotIndex * 2.0 / (_compactNavOrder.length - 1));

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          context.screenWidth < 360 ? 10 : 16,
          4,
          context.screenWidth < 360 ? 10 : 16,
          8,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            boxShadow: [
              BoxShadow(
                color: isDark
                    ? Colors.black.withValues(alpha: 0.42)
                    : const Color(0xFF4A4468).withValues(alpha: 0.12),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
              BoxShadow(
                color: isDark
                    ? Colors.black.withValues(alpha: 0.20)
                    : const Color(0xFF4A4468).withValues(alpha: 0.05),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: CustomPaint(
              foregroundPainter: GlassRimBorderPainter(
                radius: 26,
                featured: true,
                strokeWidth: 1.1,
                accentColor: tokens.brandLavender,
                brightness: tokens.brightness,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: isDark
                        ? [
                            tokens.elevatedSurface.withValues(alpha: 0.90),
                            tokens.surface.withValues(alpha: 0.95),
                          ]
                        : [
                            Colors.white.withValues(alpha: 0.94),
                            tokens.sectionBackground.withValues(alpha: 0.90),
                          ],
                  ),
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              stops: const [0.0, 0.40, 1.0],
                              colors: [
                                Colors.white
                                    .withValues(alpha: isDark ? 0.07 : 0.65),
                                Colors.transparent,
                                tokens.brandLavender
                                    .withValues(alpha: isDark ? 0.06 : 0.08),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 0,
                      left: 24,
                      right: 24,
                      height: 1.1,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                tokens.glassHighlight.withValues(alpha: 0.0),
                                tokens.glassHighlight,
                                tokens.glassHighlight.withValues(alpha: 0.0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 6),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          // Single GPU-composited sliding liquid-glass active pill
                          Positioned.fill(
                            child: IgnorePointer(
                              child: AnimatedAlign(
                                duration: animDur,
                                curve: Curves.easeOutCubic,
                                alignment: Alignment(pillAlignX, 0),
                                child: FractionallySizedBox(
                                  widthFactor: 1 / _compactNavOrder.length,
                                  heightFactor: 1.0,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 2, vertical: 1),
                                    child: AnimatedContainer(
                                      duration: animDur,
                                      curve: Curves.easeOutCubic,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(18),
                                        color: C.cloudWhite,
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black
                                                .withValues(alpha: 0.28),
                                            blurRadius: 10,
                                            offset: const Offset(0, 3),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Row(
                            children: [
                              for (final dest in _compactNavOrder)
                                Expanded(
                                  child: _CompactNavTile(
                                    dest: dest,
                                    selected: i == dest.tabIndex,
                                    isCenterHome: dest.tabIndex == 2,
                                    duration: animDur,
                                    onTap: () => onTap(dest.tabIndex),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactNavTile extends StatelessWidget {
  const _CompactNavTile({
    required this.dest,
    required this.selected,
    required this.isCenterHome,
    required this.duration,
    required this.onTap,
  });

  final _NavDest dest;
  final bool selected;
  final bool isCenterHome;
  final Duration duration;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    final label = tr(dest.labelKey);
    const activeFg = C.obsidianInk;
    final inactiveFg = tokens.textSecondary;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          hoverColor: tokens.primary.withValues(alpha: 0.06),
          focusColor: tokens.primary.withValues(alpha: 0.14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 50),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 5),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedScale(
                    duration: duration,
                    curve: Curves.easeOutCubic,
                    scale: selected ? 1.06 : 1.0,
                    child: Icon(
                      dest.icon,
                      size: isCenterHome ? 21 : 20,
                      color: selected ? activeFg : inactiveFg,
                    ),
                  ),
                  const SizedBox(height: 3),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected ? activeFg : inactiveFg,
                        letterSpacing: 0.1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavigationRailChrome extends StatelessWidget {
  const _NavigationRailChrome({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    final isDark = tokens.isDark;
    final animDur = context.animDuration(const Duration(milliseconds: 200));

    return SafeArea(
      right: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 12, 4, 12),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: isDark
                    ? Colors.black.withValues(alpha: 0.34)
                    : const Color(0xFF4A4468).withValues(alpha: 0.10),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: CustomPaint(
              foregroundPainter: GlassRimBorderPainter(
                radius: 24,
                featured: true,
                strokeWidth: 1.0,
                accentColor: tokens.brandLavender,
                brightness: tokens.brightness,
              ),
              child: Container(
                width: 82,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: isDark
                        ? [
                            tokens.elevatedSurface.withValues(alpha: 0.88),
                            tokens.surface.withValues(alpha: 0.94),
                          ]
                        : [
                            Colors.white.withValues(alpha: 0.92),
                            tokens.sectionBackground.withValues(alpha: 0.88),
                          ],
                  ),
                ),
                padding:
                    const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
                child: Column(
                  children: [
                    const MoonLogo(size: 32),
                    const SizedBox(height: 18),
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          children: [
                            for (final dest in _wideNavOrder) ...[
                              _RailDestinationTile(
                                dest: dest,
                                selected: currentIndex == dest.tabIndex,
                                duration: animDur,
                                onTap: () => onTap(dest.tabIndex),
                              ),
                              const SizedBox(height: 8),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RailDestinationTile extends StatelessWidget {
  const _RailDestinationTile({
    required this.dest,
    required this.selected,
    required this.duration,
    required this.onTap,
  });

  final _NavDest dest;
  final bool selected;
  final Duration duration;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    final label = tr(dest.labelKey);
    const activeFg = C.obsidianInk;

    return Tooltip(
      message: '$label (${dest.shortcutHint})',
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            hoverColor: tokens.brandLavender.withValues(alpha: 0.08),
            focusColor: tokens.brandLavender.withValues(alpha: 0.16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 60, minHeight: 54),
              child: AnimatedContainer(
                duration: duration,
                curve: Curves.easeOutCubic,
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                decoration: BoxDecoration(
                  color: selected ? C.cloudWhite : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: selected
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.28),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ]
                      : null,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      dest.icon,
                      size: 20,
                      color: selected ? activeFg : tokens.textSecondary,
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          color: selected ? activeFg : tokens.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DesktopSidebarChrome extends StatelessWidget {
  const _DesktopSidebarChrome({
    super.key,
    required this.currentIndex,
    required this.collapsed,
    required this.onToggleCollapse,
    required this.onTap,
    required this.onAddTherapy,
  });

  final int currentIndex;
  final bool collapsed;
  final VoidCallback onToggleCollapse;
  final ValueChanged<int> onTap;
  final VoidCallback onAddTherapy;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    final isDark = tokens.isDark;
    final animDur = context.animDuration(const Duration(milliseconds: 220));
    final toggleLabel =
        collapsed ? tr('Expand sidebar') : tr('Collapse sidebar');

    return SafeArea(
      right: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            boxShadow: [
              BoxShadow(
                color: isDark
                    ? Colors.black.withValues(alpha: 0.36)
                    : const Color(0xFF4A4468).withValues(alpha: 0.10),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: CustomPaint(
              foregroundPainter: GlassRimBorderPainter(
                radius: 26,
                featured: true,
                strokeWidth: 1.1,
                accentColor: tokens.brandLavender,
                brightness: tokens.brightness,
              ),
              child: AnimatedContainer(
                duration: animDur,
                curve: Curves.easeOutCubic,
                width: collapsed ? 84 : 246,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: isDark
                        ? [
                            tokens.elevatedSurface.withValues(alpha: 0.88),
                            tokens.surface.withValues(alpha: 0.94),
                          ]
                        : [
                            Colors.white.withValues(alpha: 0.92),
                            tokens.sectionBackground.withValues(alpha: 0.88),
                          ],
                  ),
                ),
                padding: EdgeInsets.fromLTRB(
                  collapsed ? 10 : 16,
                  18,
                  collapsed ? 10 : 16,
                  16,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (collapsed)
                      Column(
                        children: [
                          const MoonLogo(size: 32),
                          const SizedBox(height: 10),
                          Tooltip(
                            message: toggleLabel,
                            child: Semantics(
                              button: true,
                              label: toggleLabel,
                              child: IconButton(
                                onPressed: onToggleCollapse,
                                icon: Icon(
                                  LucideIcons.panelLeftOpen,
                                  size: 18,
                                  color: tokens.textSecondary,
                                ),
                                constraints: const BoxConstraints(
                                  minWidth: 44,
                                  minHeight: 44,
                                ),
                              ),
                            ),
                          ),
                        ],
                      )
                    else
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const BrandLogo(height: 34),
                                  const SizedBox(height: 6),
                                  Text(
                                    tr(tagline),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: tokens.textSecondary,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Tooltip(
                            message: toggleLabel,
                            child: Semantics(
                              button: true,
                              label: toggleLabel,
                              child: IconButton(
                                onPressed: onToggleCollapse,
                                icon: Icon(
                                  LucideIcons.panelLeftClose,
                                  size: 18,
                                  color: tokens.textSecondary,
                                ),
                                constraints: const BoxConstraints(
                                  minWidth: 40,
                                  minHeight: 40,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: 18),
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final dest in _wideNavOrder) ...[
                              _SidebarDestinationTile(
                                dest: dest,
                                selected: currentIndex == dest.tabIndex,
                                collapsed: collapsed,
                                duration: animDur,
                                onTap: () => onTap(dest.tabIndex),
                              ),
                              const SizedBox(height: 6),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Divider(
                      color:
                          tokens.border.withValues(alpha: isDark ? 0.65 : 0.90),
                      height: 1,
                    ),
                    const SizedBox(height: 12),
                    if (collapsed)
                      Tooltip(
                        message: tr('Add therapy'),
                        child: Semantics(
                          button: true,
                          label: tr('Add therapy'),
                          child: IconButton.filledTonal(
                            onPressed: onAddTherapy,
                            icon: const Icon(LucideIcons.plus, size: 19),
                            style: IconButton.styleFrom(
                              backgroundColor: C.cloudWhite,
                              foregroundColor: C.obsidianInk,
                              minimumSize: const Size(48, 44),
                            ),
                          ),
                        ),
                      )
                    else
                      FilledButton.icon(
                        onPressed: onAddTherapy,
                        icon: const Icon(LucideIcons.plus, size: 18),
                        label: Text(
                          tr('Add therapy'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: C.cloudWhite,
                          foregroundColor: C.obsidianInk,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    if (!collapsed) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Alt+1–5',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          color: tokens.textSecondary.withValues(alpha: 0.65),
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SidebarDestinationTile extends StatelessWidget {
  const _SidebarDestinationTile({
    required this.dest,
    required this.selected,
    required this.collapsed,
    required this.duration,
    required this.onTap,
  });

  final _NavDest dest;
  final bool selected;
  final bool collapsed;
  final Duration duration;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    final label = tr(dest.labelKey);
    const activeFg = C.obsidianInk;

    final tile = Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          hoverColor: tokens.brandLavender.withValues(alpha: 0.08),
          focusColor: tokens.brandLavender.withValues(alpha: 0.16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: AnimatedContainer(
              duration: duration,
              curve: Curves.easeOutCubic,
              padding: EdgeInsets.symmetric(
                horizontal: collapsed ? 0 : 12,
                vertical: 10,
              ),
              decoration: BoxDecoration(
                color: selected ? C.cloudWhite : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.28),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ]
                    : null,
              ),
              child: collapsed
                  ? Center(
                      child: Icon(
                        dest.icon,
                        size: 20,
                        color: selected ? activeFg : tokens.textSecondary,
                      ),
                    )
                  : Row(
                      children: [
                        Icon(
                          dest.icon,
                          size: 20,
                          color: selected ? activeFg : tokens.textSecondary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight:
                                  selected ? FontWeight.w700 : FontWeight.w500,
                              color: selected ? activeFg : tokens.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );

    if (!collapsed) return tile;
    return Tooltip(
      message: '$label (${dest.shortcutHint})',
      child: tile,
    );
  }
}
