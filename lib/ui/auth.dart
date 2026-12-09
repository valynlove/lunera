import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../companion_chat.dart';
import '../companion_chat_controller.dart';
import '../consultation_prep.dart';
import '../journal_media.dart';
import '../lock.dart';
import '../milestones.dart';
import '../moments.dart';
import '../notifications.dart';
import '../profile.dart';
import '../repo.dart';
import '../sanctuary_data.dart';
import '../theme.dart';
import '../voice_pitch.dart';
import '../widget_sync.dart';
import '../workout_coach.dart';
import '../l10n.dart';
import 'moments_page.dart';
import 'responsive.dart';
import 'sanctuary/workout_session_page.dart';

final _nameRe = RegExp(r'^[a-z0-9_.]{3,20}$');

String authError(Object e) {
  if (e is FormatException) return e.message;
  if (e is FirebaseAuthException) {
    return switch (e.code) {
      'invalid-credential' ||
      'wrong-password' ||
      'user-not-found' ||
      'invalid-login-credentials' =>
        tr('Wrong email or password.'),
      'email-already-in-use' =>
        tr('This email is already registered. Try logging in.'),
      'weak-password' => tr('Password is too weak (at least 6 characters).'),
      'invalid-email' => tr('Invalid email format.'),
      'network-request-failed' => tr('No internet connection.'),
      'too-many-requests' => tr('Too many attempts. Try again later.'),
      _ => e.message ?? e.code,
    };
  }
  if (e is FirebaseException) {
    return e.code == 'permission-denied'
        ? tr(
            'Firestore rules are out of date. Paste firestore.rules and publish.')
        : (e.message ?? e.code);
  }
  return tr('Something went wrong: {0}', [e]);
}

/// Keluar, batalkan semua pengingat, dan bersihkan seluruh cache/kunci lokal di perangkat ini.
/// Firebase Auth sign-out dijalankan lebih dulu agar gagal-aman (fail-closed) jika pembersihan terputus.
Future<void> signOutAll() async {
  String? uid;
  try {
    uid = FirebaseAuth.instance.currentUser?.uid;
  } catch (_) {}
  Lock.instance.sessionUnlocked = false;
  CompanionChatController.instance.resetForSignOut();
  clearMomentPhotoCache();
  AppNotifier.clearPendingState();
  WidgetSync.clearPendingState();

  // Sign out first so local lock removal can never leave an authenticated unlocked session.
  await FirebaseAuth.instance.signOut();

  await AppNotifier.instance.cancelAll();
  await AppNotifier.clearLocalReminderPrefs();
  await WidgetSync.clear();
  await Lock.instance.clearLocal(uid);
  await ProfileController.clearLocal(uid);
  await MilestoneStore.clearLocal(uid);
  await MomentsController.clearLocal(uid);
  await ConsultationController.clearLocal(uid);
  await VoiceStore.clearLocal(uid);
  await SanctuaryStore.clearLocal(uid);
  await WorkoutController.clearLocal(uid);
  await WorkoutSessionDraft.clear();
  await CompanionChatStore.clearLocal(uid);
  await CompanionChatMediaStore.clearLocal(uid);
  await CompanionProfileStore.clearLocal(uid);
  await JournalMediaStore.clearLocal(uid);

  try {
    final prefs = await SharedPreferences.getInstance();
    for (final k in const [
      'cmp_pats_count',
      'cmp_poke_streak',
      'cmp_talk_idx',
      'cmp_hydration_date',
      'cmp_hydration_cups',
      'ambient_companion_dismissed_date',
      'guides.read_ids',
    ]) {
      await prefs.remove(k);
    }
  } catch (_) {}

  try {
    await FirebaseFirestore.instance.terminate();
    await FirebaseFirestore.instance.clearPersistence();
  } catch (_) {}
}

/// Peringatkan pengguna (termasuk jika ada perubahan offline tertunda) sebelum keluar dan menghapus cache lokal.
Future<bool> confirmAndSignOut(BuildContext context) async {
  final sync = Repo.syncStateNotifier.value;
  final hasPending = sync.status == SyncStatus.queuedOffline || sync.pendingCount > 0;
  final message = hasPending
      ? tr(
          'You have {0} unsynced offline changes. Signing out will clear local data on this device and unsynced changes may be lost. Sign out anyway?',
          [sync.pendingCount > 0 ? sync.pendingCount : 1],
        )
      : tr(
          'Sign out of your account? Local cached data and device lock settings will be cleared from this device, while your cloud data remains safe.',
        );
  if (!await confirm(context, message, ok: tr('Sign out'))) {
    return false;
  }
  Lock.instance.signingOut = true;
  try {
    await signOutAll();
  } finally {
    Lock.instance.signingOut = false;
  }
  return true;
}

/// Masuk menggunakan email dan kata sandi (tanpa lookup username publik demi privasi).
Future<void> signIn(String email, String pass) async {
  final mail = email.trim().toLowerCase();
  if (mail.isEmpty || pass.isEmpty) {
    throw FormatException(tr('Enter your email and password.'));
  }
  if (!mail.contains('@')) {
    throw FormatException(tr('Invalid email format.'));
  }
  await FirebaseAuth.instance
      .signInWithEmailAndPassword(email: mail, password: pass);
}

/// Kirim email atur ulang kata sandi. Hasilnya sengaja sama, ada atau tidaknya akun,
/// supaya tidak membocorkan siapa saja yang terdaftar.
Future<void> resetPassword(String email) async {
  final mail = email.trim().toLowerCase();
  if (mail.isEmpty) {
    throw FormatException(tr('Enter your email.'));
  }
  if (!mail.contains('@')) {
    throw FormatException(tr('Invalid email format.'));
  }
  try {
    await FirebaseAuth.instance.sendPasswordResetEmail(email: mail);
  } on FirebaseAuthException catch (e) {
    if (e.code != 'user-not-found') rethrow;
  }
}

Future<void> signUp(String username, String email, String pass) async {
  final name = username.trim().toLowerCase();
  final mail = email.trim().toLowerCase();
  if (!_nameRe.hasMatch(name)) {
    throw FormatException(tr(
        'Username must be 3 to 20 characters: lowercase letters, numbers, dots, or underscores.'));
  }
  if (!mail.contains('@')) throw FormatException(tr('Invalid email format.'));
  final cred = await FirebaseAuth.instance
      .createUserWithEmailAndPassword(email: mail, password: pass);
  try {
    await cred.user!.updateDisplayName(name);
  } catch (_) {}
}

void _toast(BuildContext c, String s) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(s)));

/// Halaman masuk/daftar selalu bertema malam, seperti layar pembuka.
class _AuthShell extends StatelessWidget {
  const _AuthShell(
      {required this.title,
      required this.subtitle,
      required this.children,
      this.back = false});
  final String title, subtitle;
  final List<Widget> children;
  final bool back;
  @override
  Widget build(BuildContext context) => Theme(
        data: buildTheme(Brightness.dark),
        child: Scaffold(
          body: AuthScene(
            darken: true,
            child: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(28, 8, 28, 120),
                      children: [
                        if (back)
                          Align(
                              alignment: Alignment.centerLeft,
                              child: IconButton(
                                  tooltip: tr('Back'),
                                  onPressed: () => Navigator.pop(context),
                                  icon: const Icon(LucideIcons.arrowLeft)))
                        else
                          gap(40),
                        const MoonLogo(size: 56),
                        gap(14),
                        Text(title, style: display(36, color: Colors.white)),
                        gap(8),
                        Text(subtitle,
                            style: TextStyle(
                                color: Colors.white.withValues(alpha: .8))),
                        gap(26),
                        ...children,
                      ]),
                ),
              ),
            ),
          ),
        ),
      );
}

/// Layar pembuka: bulan, nama, dan ajakan mulai.
class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key});
  @override
  Widget build(BuildContext context) {
    final shortHeight = MediaQuery.sizeOf(context).height < kCompactMaxHeight;
    return Theme(
      data: buildTheme(Brightness.dark),
      child: Scaffold(
        body: AuthScene(
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  32,
                  shortHeight ? 8 : 12,
                  32,
                  shortHeight ? 24 : 72,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: (constraints.maxHeight -
                            (shortHeight ? 32 : 84))
                        .clamp(0.0, double.infinity),
                  ),
                  child: AdaptivePageFrame(
                    maxWidth: 460,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Align(
                          alignment: Alignment.centerRight,
                          child: _LangToggle(),
                        ),
                        Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: shortHeight ? 16 : 32,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              MoonLogo(size: shortHeight ? 72 : 120),
                              gap(shortHeight ? 10 : 18),
                              Text(
                                appName,
                                style: wordmark(
                                  shortHeight ? 36 : 48,
                                  color: Colors.white,
                                ),
                              ),
                              gap(shortHeight ? 6 : 12),
                              Text(
                                tagline,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: .85),
                                  fontSize: shortHeight ? 15 : 17,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: double.infinity,
                              child: pillButton(
                                tr('Get started'),
                                () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => const SignUpPage(),
                                  ),
                                ),
                              ),
                            ),
                            gap(8),
                            Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  tr('Already have an account?'),
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: .85),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => const SignInPage(),
                                    ),
                                  ),
                                  child: Text(tr('Log in')),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PassField extends StatefulWidget {
  const _PassField({required this.controller, this.onSubmit});
  final TextEditingController controller;
  final VoidCallback? onSubmit;
  @override
  State<_PassField> createState() => _PassFieldState();
}

class _PassFieldState extends State<_PassField> {
  bool hide = true;
  @override
  Widget build(BuildContext context) => TextField(
        controller: widget.controller,
        obscureText: hide,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => widget.onSubmit?.call(),
        decoration: InputDecoration(
          labelText: tr('Password'),
          suffixIcon: IconButton(
            tooltip: hide ? tr('Show password') : tr('Hide password'),
            onPressed: () => setState(() => hide = !hide),
            icon: Icon(
                hide ? LucideIcons.eye : LucideIcons.eyeOff),
          ),
        ),
      );
}

class SignInPage extends StatefulWidget {
  const SignInPage({super.key});
  @override
  State<SignInPage> createState() => _SignInState();
}

class _SignInState extends State<SignInPage> {
  final _id = TextEditingController(), _p = TextEditingController();
  bool _busy = false;

  Future<void> _go() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await signIn(_id.text, _p.text);
      // AuthGate sudah menampilkan beranda di bawah halaman ini; tutup halaman masuk.
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) _toast(context, authError(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _forgot() async {
    final c = TextEditingController(text: _id.text);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(tr('Reset password')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(tr('We\'ll send a reset link to your account email.')),
          gap(12),
          TextField(
              controller: c,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(labelText: tr('Email'))),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: Text(tr('Cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: Text(tr('Send link'))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await resetPassword(c.text);
      if (mounted) {
        _toast(context,
            tr('If the account exists, a reset link has been sent to its email. Check your spam folder too.'));
      }
    } catch (e) {
      if (mounted) _toast(context, authError(e));
    }
  }

  @override
  Widget build(BuildContext context) => _AuthShell(
        back: true,
        title: tr('Welcome back'),
        subtitle: tr('Log in to continue your therapy rhythm.'),
        children: [
          TextField(
            controller: _id,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(labelText: tr('Email')),
          ),
          gap(12),
          _PassField(controller: _p, onSubmit: _go),
          Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                  onPressed: _forgot, child: Text(tr('Forgot password?')))),
          gap(8),
          pillButton(_busy ? tr('Working...') : tr('Log in'), _go),
          gap(8),
          Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(tr('Don\'t have an account?')),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => Navigator.of(context).pushReplacement(
                      MaterialPageRoute(builder: (_) => const SignUpPage())),
              child: Text(tr('Sign up')),
            ),
          ]),
        ],
      );
}

class SignUpPage extends StatefulWidget {
  const SignUpPage({super.key});
  @override
  State<SignUpPage> createState() => _SignUpState();
}

class _SignUpState extends State<SignUpPage> {
  final _u = TextEditingController(),
      _e = TextEditingController(),
      _p = TextEditingController();
  bool _busy = false;

  Future<void> _go() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await signUp(_u.text, _e.text, _p.text);
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) _toast(context, authError(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => _AuthShell(
        back: true,
        title: tr('Create account'),
        subtitle: tr(
            'Your email is used for logging in and account recovery; your username is your profile display name.'),
        children: [
          TextField(
            controller: _u,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
                labelText: tr('Username'),
                prefixText: '@',
                helperText: tr(
                    'Lowercase letters, numbers, dots, underscores (3 to 20)')),
          ),
          gap(12),
          TextField(
            controller: _e,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(labelText: tr('Email')),
          ),
          gap(12),
          _PassField(controller: _p, onSubmit: _go),
          gap(20),
          pillButton(_busy ? tr('Working...') : tr('Sign up'), _go),
          gap(8),
          Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(tr('Already have an account?')),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => Navigator.of(context).pushReplacement(
                      MaterialPageRoute(builder: (_) => const SignInPage())),
              child: Text(tr('Log in')),
            ),
          ]),
        ],
      );
}

/// Pilihan bahasa di layar Mulai: EN | ID.
class _LangToggle extends StatelessWidget {
  const _LangToggle();
  @override
  Widget build(BuildContext context) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        for (final l in const [('en', 'EN'), ('id', 'ID')])
          TextButton(
            onPressed: () => L10n.set(l.$1),
            child: Text(
              l.$2,
              style: TextStyle(
                  color: Colors.white
                      .withValues(alpha: L10n.code == l.$1 ? 1 : .55),
                  fontWeight:
                      L10n.code == l.$1 ? FontWeight.w800 : FontWeight.w500),
            ),
          ),
      ]);
}
