import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'firebase_options.dart';
import 'l10n.dart';
import 'lock.dart';
import 'notifications.dart';
import 'profile.dart';
import 'repo.dart';
import 'theme.dart';
import 'widget_sync.dart';
import 'ui/auth.dart';
import 'ui/lock_screen.dart';
import 'ui/shell.dart';
import 'ui/splash.dart';

const _kLuneraOverlayStyle = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.light,
  statusBarBrightness: Brightness.dark,
  systemNavigationBarColor: Colors.transparent,
  systemNavigationBarDividerColor: Colors.transparent,
  systemNavigationBarIconBrightness: Brightness.light,
  systemNavigationBarContrastEnforced: false,
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(_kLuneraOverlayStyle);
  await Future.wait([
    initializeDateFormatting('en'),
    initializeDateFormatting('id'),
    Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform),
  ]);
  try {
    await AppNotifier.instance.init();
  } catch (e) {
    debugPrint(tr('Notifications are off: {0}', [e]));
  }
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    try {
      await HomeWidget.registerInteractivityCallback(
        workoutWidgetBackgroundCallback,
      );
    } catch (_) {}
  }
  final startupResults = await Future.wait<Object?>([
    Lock.instance.load(),
    L10n.load(),
    SharedPreferences.getInstance(),
  ]);
  final prefs = startupResults[2]! as SharedPreferences;
  runApp(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
    ],
    child: const LuneraApp(),
  ));
}

class LuneraApp extends ConsumerWidget {
  const LuneraApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cloudLocale = ref.watch(prefsProvider.select((p) => p.value?.locale));
    if (cloudLocale != null &&
        (cloudLocale == 'en' || cloudLocale == 'id') &&
        cloudLocale != L10n.code) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (cloudLocale != L10n.code) {
          L10n.set(cloudLocale);
        }
      });
    }
    return ValueListenableBuilder<String>(
      valueListenable: L10n.notifier,
      builder: (context, code, _) => MaterialApp(
        title: appName,
        locale: Locale(code),
        supportedLocales: const [Locale('en'), Locale('id')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: _kLuneraOverlayStyle,
          child: appBackdrop(context, child),
        ),
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.dark),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: ThemeMode.dark,
        home: const AppRoot(),
      ),
    );
  }
}

/// Menampilkan layar pembuka sampai status masuk diketahui dan jeda minimalnya lewat.
class AppRoot extends ConsumerStatefulWidget {
  const AppRoot({super.key});
  @override
  ConsumerState<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends ConsumerState<AppRoot> {
  bool _splashFinished = false;
  bool _fallbackTimedOut = false;
  Timer? _fallbackTimer;

  @override
  void initState() {
    super.initState();
    _fallbackTimer = Timer(const Duration(milliseconds: 2400), () {
      if (mounted && !_fallbackTimedOut) {
        setState(() => _fallbackTimedOut = true);
      }
    });
  }

  void _onSplashFinish() {
    _fallbackTimer?.cancel();
    if (mounted && !_splashFinished) {
      setState(() => _splashFinished = true);
    }
  }

  @override
  void dispose() {
    _fallbackTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loading = ref.watch(userProvider.select((u) => u.isLoading));
    final showSplash = !_fallbackTimedOut && (loading || !_splashFinished);
    return AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 420),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: !showSplash
          ? const AuthGate(key: ValueKey('gate'))
          : SplashPage(
              key: const ValueKey('splash'),
              onFinish: _onSplashFinish,
            ),
    );
  }
}

class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref.watch(userProvider).when(
        data: (u) => u == null ? const WelcomePage() : LockGate(key: ValueKey(u.uid), uid: u.uid, child: const Shell()),
        loading: () => const SplashPage(),
        error: (e, _) => Scaffold(body: Center(child: Text('$e'))),
      );
}
