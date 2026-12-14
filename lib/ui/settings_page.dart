import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../backup_crypto.dart';
import '../doctor_report.dart';
import '../history_export.dart';
import '../l10n.dart';
import '../lock.dart';
import '../models.dart';
import '../notifications.dart';
import '../repo.dart';
import '../theme.dart';
import '../update_checker.dart';
import '../widget_sync.dart';
import 'app_changelog.dart';
import 'about_sheet.dart';
import 'auth.dart';
import 'backup_dialogs.dart';
import 'data_page.dart';
import 'loaders.dart';
import 'responsive.dart';
import 'sanctuary/workout_page.dart';
import 'security_page.dart';
import 'site_map.dart';

/// Halaman Pengaturan lengkap (Settings Center) Lunera yang mengadopsi struktur terorganisir
/// berdasarkan skala prioritas: Terapi & Klinis, Pengingat & Notifikasi, Keamanan PIN/Biometrik,
/// Sinkronisasi Cloud, Backup JSON, Preferensi & Widget, Akun, Data Sampel, dan Informasi Aplikasi.
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  bool _busyCloud = false;
  bool _hydrationNotify = false;
  List<String> _hydrationTimes = List<String>.from(defaultHydrationTimes);
  bool _dailyCheckInNotify = false;
  String _dailyCheckInTime = defaultDailyCheckInTime;

  @override
  void initState() {
    super.initState();
    _loadHydrationNotify();
  }

  Future<void> _loadHydrationNotify() async {
    try {
      final enabled = await AppNotifier.instance.isHydrationReminderEnabled();
      final times = await AppNotifier.instance.getHydrationReminderTimes();
      final checkInOn =
          await AppNotifier.instance.isDailyCheckInReminderEnabled();
      final checkInTime =
          await AppNotifier.instance.getDailyCheckInReminderTime();
      if (mounted) {
        setState(() {
          _hydrationNotify = enabled;
          _hydrationTimes = times;
          _dailyCheckInNotify = checkInOn;
          _dailyCheckInTime = checkInTime;
        });
      }
    } catch (_) {}
  }

  TimeOfDay _parseTimeOfDay(String hhmm) {
    final parts = hhmm.split(':');
    final h = parts.length == 2 ? (int.tryParse(parts[0]) ?? 20).clamp(0, 23) : 20;
    final m = parts.length == 2 ? (int.tryParse(parts[1]) ?? 30).clamp(0, 59) : 30;
    return TimeOfDay(hour: h, minute: m);
  }

  String _formatTimeOfDay(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  void _save(Prefs p) => ref.read(repoProvider)?.setPrefs(p);

  Future<void> _exportFile() async {
    final repo = ref.read(repoProvider);
    if (repo == null) return;
    try {
      final text = await repo.exportJson();
      if (!mounted) return;
      final mode = await askExportMode(context);
      if (mode == null) return;
      final out =
          mode.encrypt ? await encryptBackup(text, mode.passphrase) : text;
      final stamp = DateFormat('yyyy-MM-dd_HH-mm').format(DateTime.now());
      final name = 'lunera_$stamp${mode.encrypt ? '.enc' : ''}.json';
      final f = XFile.fromData(Uint8List.fromList(utf8.encode(out)),
          mimeType: 'application/json', name: name);
      if (kIsWeb) {
        await f.saveTo(name);
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(tr('File downloaded.'))));
        }
      } else {
        await Share.shareXFiles([f], fileNameOverrides: [name]);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(tr('Failed: {0}', [e]))));
      }
    }
  }

  Future<void> _shareDoctorReport() async {
    final months = await showDialog<int>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(tr('Doctor visit summary')),
        content: Text(tr(
            'This summary contains personal health information. Only share it with people you trust.')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d), child: Text(tr('Cancel'))),
          TextButton(
              onPressed: () => Navigator.pop(d, 3),
              child: Text(tr('3 months'))),
          FilledButton(
              onPressed: () => Navigator.pop(d, 6),
              child: Text(tr('6 months'))),
        ],
      ),
    );
    if (months == null || !mounted) return;
    final format = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(tr('Export format')),
        content:
            Text(tr('Choose how you want to share your doctor visit summary.')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d), child: Text(tr('Cancel'))),
          TextButton(
              onPressed: () => Navigator.pop(d, 'md'),
              child: Text(tr('Text / Markdown'))),
          FilledButton(
              onPressed: () => Navigator.pop(d, 'pdf'),
              child: Text(tr('PDF Document'))),
        ],
      ),
    );
    if (format == null || !mounted) return;

    final ths = ref.read(therapiesProvider).value ?? const [];
    final logs = ref.read(logsProvider).value ?? const [];
    final labs = ref.read(labsProvider).value ?? const [];
    final targets = ref.read(targetsProvider).value ?? const {};
    final prefs = ref.read(prefsProvider).value ?? const Prefs();
    final journal = ref.read(journalProvider).value ?? const <JournalEntry>[];
    final now = DateTime.now();

    try {
      if (format == 'pdf') {
        final bytes = await buildDoctorReportPdf(
          therapies: ths,
          logs: logs,
          labs: labs,
          targets: targets,
          prefs: prefs,
          now: now,
          journal: journal,
          months: months,
        );
        final stamp = DateFormat('yyyy-MM-dd_HH-mm').format(now);
        final name = 'lunera_doctor_summary_$stamp.pdf';
        final f =
            XFile.fromData(bytes, mimeType: 'application/pdf', name: name);
        if (kIsWeb) {
          await f.saveTo(name);
          if (mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(tr('File downloaded.'))));
          }
        } else {
          await Lock.instance.suppressLockDuring(
            () => Share.shareXFiles([f],
                fileNameOverrides: [name],
                subject: tr('Lunera doctor visit summary')),
          );
        }
        return;
      }

      final text = buildDoctorReport(
        therapies: ths,
        logs: logs,
        labs: labs,
        targets: targets,
        prefs: prefs,
        now: now,
        journal: journal,
        months: months,
      );
      if (kIsWeb) {
        await Clipboard.setData(ClipboardData(text: text));
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(tr('Summary copied to clipboard.'))));
        }
      } else {
        await Lock.instance.suppressLockDuring(
          () => Share.share(text, subject: tr('Lunera doctor visit summary')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(tr('Failed: {0}', [e]))));
      }
    }
  }

  Future<void> _importFile() async {
    const group = XTypeGroup(label: 'JSON', extensions: ['json']);
    final onAndroid =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final f = await Lock.instance.suppressLockDuring(() =>
        openFile(acceptedTypeGroups: onAndroid ? const [] : const [group]));
    if (f == null) return;
    try {
      final bytes = await f.readAsBytes();
      if (bytes.length > Repo.maxImportBytes) {
        throw FormatException(tr('This file is too large to import.'));
      }
      var raw = jsonDecode(utf8.decode(bytes));
      if (isEncryptedBackup(raw)) {
        if (!mounted) return;
        final p = await askImportPassphrase(context);
        if (p == null) return;
        raw = jsonDecode(await decryptBackup(raw as Map, p));
      }
      final repo = ref.read(repoProvider);
      if (repo == null) return;
      final n = repo.validate(raw);
      if (!mounted) return;
      final mode = await showDialog<String>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text(tr('Import {0} {0?record|records}', [n])),
          content: Text(
            tr('Merge: records from the file are added or updated, and your current data stays.\n\n') +
                tr('Replace all: your current data is deleted first, then filled from the file.'),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(d), child: Text(tr('Cancel'))),
            TextButton(
                onPressed: () => Navigator.pop(d, 'merge'),
                child: Text(tr('Merge'))),
            FilledButton(
                onPressed: () => Navigator.pop(d, 'replace'),
                child: Text(tr('Replace all'))),
          ],
        ),
      );
      if (mode == null) return;
      await repo.importData(raw as Map, replace: mode == 'replace');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(tr('Restored {0} {0?record|records}.', [n]))));
      }
    } catch (e) {
      final msg = e is FormatException ? e.message : tr('Failed: {0}', [e]);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(msg)));
      }
    }
  }

  Future<void> _saveCloudBackup() async {
    final repo = ref.read(repoProvider);
    if (repo == null) return;
    HapticFeedback.lightImpact();
    setState(() => _busyCloud = true);
    try {
      await repo.saveBackup();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(tr('Backup saved to cloud.'))));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(tr('Failed: {0}', [e]))));
      }
    } finally {
      if (mounted) setState(() => _busyCloud = false);
    }
  }

  void _showAboutDialog(BuildContext context) {
    showAboutLuneraSheet(context);
  }

  void _showDisclaimerDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (d) => AlertDialog(
        title: Row(children: [
          const MoonLogoSmall(),
          const SizedBox(width: 12),
          Text(tr('Medical Disclaimer')),
        ]),
        content: Text(
          '$appName ${tr('is a tracking and reminder tool, not a substitute for medical advice. ')}'
          '${tr('Estimated levels use an average model and can differ from lab results. Dosing decisions always stay with your doctor.')}',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d), child: Text(tr('Close'))),
        ],
      ),
    );
  }

  Color _syncStatusColor(SyncStatus s) => switch (s) {
        SyncStatus.queuedOffline => C.amber,
        SyncStatus.error => Pastel.rose,
        SyncStatus.idle ||
        SyncStatus.syncing ||
        SyncStatus.synced =>
          Pastel.mint,
      };

  IconData _syncStatusIcon(SyncStatus s) => switch (s) {
        SyncStatus.syncing => LucideIcons.refreshCw,
        SyncStatus.queuedOffline => LucideIcons.cloudOff,
        SyncStatus.error => LucideIcons.circleAlert,
        SyncStatus.idle || SyncStatus.synced => LucideIcons.cloudCheck,
      };

  String _syncStatusBadge(SyncStatus s) => switch (s) {
        SyncStatus.syncing => tr('Syncing in progress...'),
        SyncStatus.queuedOffline => tr('Offline queued'),
        SyncStatus.error => tr('Sync error'),
        SyncStatus.idle || SyncStatus.synced => tr('Active'),
      };

  String _syncStatusSubtitle(SyncState s) => switch (s.status) {
        SyncStatus.queuedOffline => tr(
            '{0} pending changes will sync automatically when online.',
            [s.pendingCount]),
        SyncStatus.error => s.errorMessage?.isNotEmpty == true
            ? s.errorMessage!
            : tr('Some changes could not be synced.'),
        SyncStatus.idle ||
        SyncStatus.syncing ||
        SyncStatus.synced =>
          tr('Automatic background sync keeps your data safe across devices.'),
      };

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(prefsProvider).value ?? const Prefs();
    User? user;
    try {
      user = ref.watch(userProvider).valueOrNull ??
          FirebaseAuth.instance.currentUser;
    } catch (_) {
      user = null;
    }
    final ds = TimeOfDay(hour: p.dayStart ~/ 60, minute: p.dayStart % 60);
    final updateInfo = ref.watch(availableUpdateProvider);
    final syncState = ref.watch(syncStateProvider);

    final theme = Theme.of(context);
    final tokens = context.lunera;
    final muted = tokens.textSecondary;

    final notifSummary = !AppNotifier.instance.supported
        ? tr('Mobile only')
        : !p.notify
            ? tr('Off')
            : switch (p.discreetNotify) {
                'wellness' => tr('Wellness'),
                'minimal' => tr('Minimal'),
                _ => tr('Standard'),
              };

    final syncCard = AppCard(
      highlight: user != null && syncState.status == SyncStatus.error,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      onTap: () {
        HapticFeedback.selectionClick();
        if (user == null) {
          Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const WelcomePage()),
          );
        } else {
          _showAccountSyncSheet(context, user);
        }
      },
      child: Row(
        children: [
          iconBadge(
            user == null ? LucideIcons.cloudOff : _syncStatusIcon(syncState.status),
            user == null ? Pastel.lilac : _syncStatusColor(syncState.status),
            size: 40,
            iconSize: 20,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      user == null
                          ? tr('Guest Mode (Offline)')
                          : tr('Real-Time Cloud Sync'),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: tokens.textPrimary,
                      ),
                    ),
                    if (user != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: _syncStatusColor(syncState.status)
                              .withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: _syncStatusColor(syncState.status)
                                .withValues(alpha: 0.35),
                            width: 0.8,
                          ),
                        ),
                        child: Text(
                          _syncStatusBadge(syncState.status),
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: _syncStatusColor(syncState.status),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  user == null
                      ? tr('Stored locally. Sign in to enable cloud sync.')
                      : _syncStatusSubtitle(syncState),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: muted,
                    fontSize: 12,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(LucideIcons.chevronRight, size: 18, color: C.iconDefault),
        ],
      ),
    );

    final therapyGroup = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: tr('Therapy & Reminders')),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _SettingsNavRow(
                icon: LucideIcons.slidersHorizontal,
                accent: Pastel.lilac,
                title: tr('Units & Schedule'),
                subtitle: tr('Hormone units, day start & HRT counter'),
                trailingLabel:
                    '${p.unitOf('estradiol')} · ${ds.format(context)}',
                onTap: () => _showUnitsScheduleSheet(context),
              ),
              const Divider(height: 1, indent: 64),
              _SettingsNavRow(
                icon: LucideIcons.accessibility,
                accent: Pastel.rose,
                title: tr('Injection Site Rotation & Health'),
                subtitle: tr('Rest countdowns & rotation zones'),
                onTap: () => showSheet(context, const SiteRotationSheet()),
              ),
              const Divider(height: 1, indent: 64),
              _SettingsNavRow(
                icon: LucideIcons.bell,
                accent: Pastel.butter,
                title: tr('Notifications'),
                subtitle: tr('Dose alarms, lockscreen privacy & hydration'),
                trailingLabel: notifSummary,
                onTap: () => _showNotificationsSheet(context),
              ),
            ],
          ),
        ),
      ],
    );

    final privacyDataGroup = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: tr('Privacy & Data')),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              ValueListenableBuilder<AppLockState>(
                valueListenable: Lock.instance.state,
                builder: (context, lockState, _) => _SettingsNavRow(
                  icon: LucideIcons.lock,
                  accent: lockState.enabled ? Pastel.mint : Pastel.lilac,
                  title: tr('App PIN & Biometrics'),
                  subtitle: lockState.enabled
                      ? (lockState.bio
                          ? tr('PIN + Biometrics active')
                          : tr('6-digit PIN active'))
                      : tr('6-digit PIN, biometrics & decoy calculator'),
                  trailingLabel: lockState.enabled ? tr('On') : tr('Off'),
                  trailingColor: lockState.enabled ? Pastel.mint : null,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                        builder: (_) => const SecurityPage()),
                  ),
                ),
              ),
              const Divider(height: 1, indent: 64),
              _SettingsNavRow(
                icon: LucideIcons.databaseBackup,
                accent: Pastel.sky,
                title: tr('Backup & Restore'),
                subtitle: tr('Encrypted JSON, CSV history & cloud snapshots'),
                onTap: () => _showBackupSheet(context),
              ),
              const Divider(height: 1, indent: 64),
              _SettingsNavRow(
                icon: LucideIcons.stethoscope,
                accent: Pastel.lilac,
                title: tr('Doctor visit summary'),
                subtitle: tr('Share PDF or text summary of labs & doses'),
                onTap: _shareDoctorReport,
              ),
            ],
          ),
        ),
      ],
    );

    final appGroup = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: tr('App & Widgets')),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    iconBadge(LucideIcons.globe, Pastel.sky),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        tr('Language'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _CompactLangSwitch(
                      value: L10n.code,
                      onChanged: (c) {
                        HapticFeedback.selectionClick();
                        L10n.set(c);
                        _save(p.copy(locale: c));
                      },
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, indent: 64),
              _SettingsNavRow(
                icon: LucideIcons.layoutGrid,
                accent: Pastel.lilac,
                title: tr('Widgets & Coach'),
                subtitle: tr('Pin 5 home widgets, privacy mask & coach'),
                onTap: () => _showWidgetsCoachSheet(context),
              ),
            ],
          ),
        ),
      ],
    );

    final aboutGroup = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: tr('About')),
        AppCard(
          padding: EdgeInsets.zero,
          child: _SettingsNavRow(
            icon: updateInfo != null ? LucideIcons.download : LucideIcons.info,
            accent: updateInfo != null ? C.coral : Pastel.rose,
            title: 'Lunera v${UpdateCheckerService.currentVersion}',
            subtitle: updateInfo != null
                ? 'v${UpdateCheckerService.currentVersion} ➔ v${updateInfo.latestVersion} (${tr('Update Available!')})'
                : tr('Updates, changelog, disclaimer & sample data'),
            trailingLabel: updateInfo != null ? tr('NEW') : null,
            trailingColor: updateInfo != null ? C.coral : null,
            onTap: () => _showAboutToolsSheet(context, updateInfo),
          ),
        ),
      ],
    );

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: context.pagePadding(top: 16, bottom: 48),
          children: [
            AdaptivePageFrame(
              maxWidth: 920,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AdaptivePageHeader(
                    title: tr('Settings'),
                    onBack: () => Navigator.pop(context),
                  ),
                  gap(14),
                  syncCard,
                  AdaptiveSplitView(
                    primaryFlex: 1,
                    secondaryFlex: 1,
                    primary: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [therapyGroup, privacyDataGroup],
                    ),
                    secondary: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [appGroup, aboutGroup],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showAccountSyncSheet(BuildContext context, User user) {
    showSheet<void>(
      context,
      Consumer(
        builder: (sheetCtx, sheetRef, _) {
          final syncState = sheetRef.watch(syncStateProvider);
          final muted = sheetCtx.lunera.textSecondary;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tr('Real-Time Cloud Sync'),
                style: Theme.of(sheetCtx)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              gap(4),
              Text(
                user.email ?? user.displayName ?? tr('Signed in'),
                style: TextStyle(fontSize: 13, color: muted),
              ),
              gap(14),
              AppCard(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    iconBadge(_syncStatusIcon(syncState.status),
                        _syncStatusColor(syncState.status)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _syncStatusBadge(syncState.status),
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: _syncStatusColor(syncState.status),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _syncStatusSubtitle(syncState),
                            style: TextStyle(fontSize: 12, color: muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              gap(14),
              FilledButton.icon(
                onPressed: _busyCloud
                    ? null
                    : () async {
                        Navigator.pop(sheetCtx);
                        await _saveCloudBackup();
                      },
                icon: _busyCloud
                    ? const LuneraProgressRing(size: 16, strokeWidth: 2)
                    : const Icon(LucideIcons.cloudUpload, size: 18),
                label: Text(tr('Save Cloud Backup Now')),
              ),
              gap(8),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(sheetCtx);
                  Navigator.push(
                    context,
                    MaterialPageRoute<void>(builder: (_) => const DataPage()),
                  );
                },
                icon: const Icon(LucideIcons.clock, size: 18),
                label: Text(tr('Manage Cloud Backups')),
              ),
              gap(8),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: C.amber),
                onPressed: () async {
                  Navigator.pop(sheetCtx);
                  final signedOut = await confirmAndSignOut(context);
                  if (signedOut && context.mounted) {
                    Navigator.pop(context);
                  }
                },
                icon: const Icon(LucideIcons.logOut, size: 18),
                label: Text(tr('Sign out')),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showUnitsScheduleSheet(BuildContext context) {
    showSheet<void>(
      context,
      Consumer(
        builder: (sheetCtx, sheetRef, _) {
          final p = sheetRef.watch(prefsProvider).value ?? const Prefs();
          final ds = TimeOfDay(hour: p.dayStart ~/ 60, minute: p.dayStart % 60);
          final theme = Theme.of(sheetCtx);
          final muted = sheetCtx.lunera.textSecondary;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tr('Units & Schedule'),
                style: theme.textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              gap(14),
              Text(tr('Hormone Level Units'),
                  style: theme.textTheme.labelLarge),
              gap(10),
              for (final h in presets) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text(
                        h.name,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: muted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      flex: 2,
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final u in h.units.keys)
                            ChoiceChip(
                              label: Text(u,
                                  style: const TextStyle(fontSize: 12)),
                              selected: p.unitOf(h.id) == u,
                              visualDensity: VisualDensity.compact,
                              onSelected: (_) {
                                HapticFeedback.selectionClick();
                                _save(p.copy(units: {...p.units, h.id: u}));
                              },
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                gap(8),
              ],
              const Divider(height: 20),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('Day starts at')),
                subtitle: Text(
                    tr('Doses past midnight are counted toward yesterday.')),
                trailing: Text(
                  ds.format(sheetCtx),
                  style: tabular(const TextStyle(fontWeight: FontWeight.w700)),
                ),
                onTap: () async {
                  HapticFeedback.selectionClick();
                  final t = await showTimePicker(
                      context: sheetCtx, initialTime: ds);
                  if (t != null) {
                    _save(p.copy(dayStart: t.hour * 60 + t.minute));
                  }
                },
              ),
              const Divider(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('Count HRT therapy duration')),
                subtitle: Text(tr('Show on History tab.')),
                value: p.hrtCounter,
                onChanged: (v) {
                  HapticFeedback.selectionClick();
                  _save(p.copy(hrtCounter: v));
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('HRT start date')),
                subtitle: Text(
                  p.hrtStartDate != null
                      ? DateFormat('d MMM y', L10n.code)
                          .format(p.hrtStartDate!)
                      : tr('Automatic (earliest dose or regimen)'),
                ),
                trailing: p.hrtStartDate == null
                    ? Icon(LucideIcons.calendar, size: 18, color: muted)
                    : IconButton(
                        tooltip: tr('Reset to automatic'),
                        icon: Icon(LucideIcons.x, size: 18, color: muted),
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          _save(p.copy(clearHrtStartDate: true));
                        },
                      ),
                onTap: () async {
                  HapticFeedback.selectionClick();
                  final now = DateTime.now();
                  final initial = p.hrtStartDate != null &&
                          !p.hrtStartDate!.isAfter(now)
                      ? p.hrtStartDate!
                      : now;
                  final picked = await showDatePicker(
                    context: sheetCtx,
                    initialDate: initial,
                    firstDate: DateTime(1900),
                    lastDate: now,
                  );
                  if (picked != null) {
                    _save(p.copy(
                      hrtStartDate:
                          DateTime(picked.year, picked.month, picked.day),
                    ));
                  }
                },
              ),
            ],
          );
        },
      ),
    );
  }

  void _showNotificationsSheet(BuildContext context) {
    showSheet<void>(
      context,
      StatefulBuilder(
        builder: (sheetCtx, setSheetState) => Consumer(
          builder: (ctx, sheetRef, _) {
            final p = sheetRef.watch(prefsProvider).value ?? const Prefs();
            final muted = ctx.lunera.textSecondary;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  tr('Notifications'),
                  style: Theme.of(ctx)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                gap(10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr('Dose reminders'),
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    AppNotifier.instance.supported
                        ? tr('Notifications appear at scheduled times, even offline.')
                        : tr('Only available on Android and iOS apps.'),
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                  value: p.notify,
                  onChanged: !AppNotifier.instance.supported
                      ? null
                      : (v) async {
                          HapticFeedback.selectionClick();
                          if (v &&
                              !await AppNotifier.instance.requestPermission()) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(tr(
                                      'Notification permission was denied. Enable it in system settings.')),
                                ),
                              );
                            }
                            return;
                          }
                          _save(p.copy(notify: v));
                        },
                ),
                if (AppNotifier.instance.supported && p.notify) ...[
                  const Divider(height: 16),
                  Text(
                    tr('Notification Privacy (Lockscreen Masking)'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  gap(4),
                  Text(
                    tr('Disguise notification text to protect your privacy when received in public or around family.'),
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                  gap(10),
                  PillTabs<String>(
                    items: [
                      ('off', tr('Standard')),
                      ('wellness', tr('Wellness & Routine')),
                      ('minimal', tr('Minimal')),
                    ],
                    value: p.discreetNotify,
                    onChanged: (mode) {
                      HapticFeedback.selectionClick();
                      _save(p.copy(discreetNotify: mode));
                    },
                  ),
                  gap(12),
                  OutlinedButton.icon(
                    onPressed: () async {
                      HapticFeedback.lightImpact();
                      try {
                        await AppNotifier.instance.test(p);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(tr('Test notification sent.')),
                            ),
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(tr(
                                'Failed to send test notification: {0}',
                                [e],
                              )),
                            ),
                          );
                        }
                      }
                    },
                    icon: const Icon(LucideIcons.bellRing, size: 18),
                    label: Text(tr('Send test notification')),
                  ),
                ],
                if (AppNotifier.instance.supported) ...[
                  const Divider(height: 20),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(tr('Hydration reminders'),
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      tr('Gentle daily water reminders at {0}.', [
                        _hydrationTimes.join(', '),
                      ]),
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                    value: _hydrationNotify,
                    onChanged: (v) async {
                      HapticFeedback.selectionClick();
                      if (v &&
                          !await AppNotifier.instance.requestPermission()) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(tr(
                                  'Notification permission was denied. Enable it in system settings.')),
                            ),
                          );
                        }
                        return;
                      }
                      setState(() => _hydrationNotify = v);
                      setSheetState(() {});
                      await AppNotifier.instance
                          .setHydrationReminderEnabled(v, p);
                    },
                  ),
                  if (_hydrationNotify) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final slot in _hydrationTimes)
                            InputChip(
                              label: Text(slot, style: tabular(const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                              onPressed: () async {
                                final picked = await showTimePicker(
                                  context: sheetCtx,
                                  initialTime: _parseTimeOfDay(slot),
                                );
                                if (picked == null) return;
                                final updated = normalizeHydrationTimes([
                                  for (final item in _hydrationTimes)
                                    item == slot ? _formatTimeOfDay(picked) : item,
                                ]);
                                setState(() => _hydrationTimes = updated);
                                setSheetState(() {});
                                await AppNotifier.instance
                                    .setHydrationReminderTimes(updated, p);
                              },
                              onDeleted: _hydrationTimes.length > 1
                                  ? () async {
                                      HapticFeedback.selectionClick();
                                      final updated = normalizeHydrationTimes([
                                        for (final item in _hydrationTimes)
                                          if (item != slot) item,
                                      ]);
                                      setState(() => _hydrationTimes = updated);
                                      setSheetState(() {});
                                      await AppNotifier.instance
                                          .setHydrationReminderTimes(updated, p);
                                    }
                                  : null,
                            ),
                          if (_hydrationTimes.length < 8)
                            ActionChip(
                              avatar: const Icon(LucideIcons.plus, size: 14),
                              label: Text(tr('Add time')),
                              onPressed: () async {
                                final picked = await showTimePicker(
                                  context: sheetCtx,
                                  initialTime: const TimeOfDay(hour: 12, minute: 0),
                                );
                                if (picked == null) return;
                                final updated = normalizeHydrationTimes([
                                  ..._hydrationTimes,
                                  _formatTimeOfDay(picked),
                                ]);
                                setState(() => _hydrationTimes = updated);
                                setSheetState(() {});
                                await AppNotifier.instance
                                    .setHydrationReminderTimes(updated, p);
                              },
                            ),
                          if (_hydrationTimes.join(',') !=
                              defaultHydrationTimes.join(','))
                            ActionChip(
                              label: Text(tr('Reset')),
                              onPressed: () async {
                                HapticFeedback.selectionClick();
                                final reset =
                                    List<String>.from(defaultHydrationTimes);
                                setState(() => _hydrationTimes = reset);
                                setSheetState(() {});
                                await AppNotifier.instance
                                    .setHydrationReminderTimes(reset, p);
                              },
                            ),
                        ],
                      ),
                    ),
                  ],
                  const Divider(height: 20),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(tr('Daily check-in reminder'),
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      tr('Gentle evening check-in at {0} for mood & reflection.',
                          [_dailyCheckInTime]),
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                    value: _dailyCheckInNotify,
                    onChanged: (v) async {
                      HapticFeedback.selectionClick();
                      if (v &&
                          !await AppNotifier.instance.requestPermission()) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(tr(
                                  'Notification permission was denied. Enable it in system settings.')),
                            ),
                          );
                        }
                        return;
                      }
                      setState(() => _dailyCheckInNotify = v);
                      setSheetState(() {});
                      await AppNotifier.instance
                          .setDailyCheckInReminderEnabled(v, p);
                    },
                  ),
                  if (_dailyCheckInNotify)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: ActionChip(
                          avatar: const Icon(LucideIcons.clock, size: 14),
                          label: Text(
                            tr('Reminder time: {0}', [_dailyCheckInTime]),
                            style: tabular(const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w600)),
                          ),
                          onPressed: () async {
                            final picked = await showTimePicker(
                              context: sheetCtx,
                              initialTime: _parseTimeOfDay(_dailyCheckInTime),
                            );
                            if (picked == null) return;
                            final next = _formatTimeOfDay(picked);
                            setState(() => _dailyCheckInTime = next);
                            setSheetState(() {});
                            await AppNotifier.instance
                                .setDailyCheckInReminderTime(next, p);
                          },
                        ),
                      ),
                    ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  void _showBackupSheet(BuildContext context) {
    showSheet<void>(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('Backup & Restore'),
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          gap(10),
          _SettingsNavRow(
            icon: LucideIcons.upload,
            accent: Pastel.mint,
            title: tr('Export backup file (JSON)'),
            subtitle: tr('Save or share a copy of all your therapy data.'),
            onTap: () {
              Navigator.pop(context);
              _exportFile();
            },
          ),
          const Divider(height: 1),
          _SettingsNavRow(
            icon: LucideIcons.download,
            accent: Pastel.sky,
            title: tr('Import backup file (JSON)'),
            subtitle: tr('Merges or restores a backup file into this device.'),
            onTap: () {
              Navigator.pop(context);
              _importFile();
            },
          ),
          const Divider(height: 1),
          _SettingsNavRow(
            icon: LucideIcons.history,
            accent: Pastel.butter,
            title: tr('Export dose history (CSV / JSON)'),
            subtitle: tr('Export your injection and dose log history only.'),
            onTap: () {
              Navigator.pop(context);
              showHistoryExportSheet(
                context,
                ref.read(logsProvider).value ?? const [],
                ref.read(therapiesProvider).value ?? const [],
              );
            },
          ),
          const Divider(height: 1),
          _SettingsNavRow(
            icon: LucideIcons.fileUp,
            accent: Pastel.lilac,
            title: tr('Import dose history (CSV / JSON)'),
            subtitle: tr(
                'Merge injection and dose logs from a CSV or JSON history file.'),
            onTap: () {
              Navigator.pop(context);
              importDoseHistoryFile(context, ref);
            },
          ),
          const Divider(height: 1),
          _SettingsNavRow(
            icon: LucideIcons.clock,
            accent: Pastel.lilac,
            title: tr('Manage cloud backups & history'),
            subtitle: tr('View and restore past cloud snapshots'),
            onTap: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const DataPage()),
              );
            },
          ),
        ],
      ),
    );
  }

  void _showWidgetsCoachSheet(BuildContext context) {
    showSheet<void>(
      context,
      Consumer(
        builder: (sheetCtx, sheetRef, _) {
          final p = sheetRef.watch(prefsProvider).value ?? const Prefs();
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tr('Widgets & Coach'),
                style: Theme.of(sheetCtx)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              gap(10),
              _SettingsNavRow(
                icon: LucideIcons.layoutGrid,
                accent: Pastel.lilac,
                title: tr('Browse & Pin Widgets'),
                subtitle: tr(
                    'Preview all 5 Lunera widgets and pin them to your home screen.'),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _showWidgetsGallerySheet(context);
                },
              ),
              const Divider(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('Hide details on widgets')),
                subtitle: Text(tr(
                    'Widgets only display the app name. Useful if your home screen is seen by others.')),
                value: p.widgetHide,
                onChanged: (v) {
                  HapticFeedback.selectionClick();
                  _save(p.copy(widgetHide: v));
                },
              ),
              const Divider(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('Show shortcut card on Home')),
                subtitle: Text(
                    tr('Adds a calm Movement Coach card to your Home tab.')),
                value: p.showWorkoutHomeCard,
                onChanged: (v) {
                  HapticFeedback.selectionClick();
                  _save(p.copy(showWorkoutHomeCard: v));
                },
              ),
              const Divider(height: 12),
              _SettingsNavRow(
                icon: LucideIcons.dumbbell,
                accent: Pastel.mint,
                title: tr('Movement Coach'),
                subtitle: tr(
                    'Configure HRT workout focus, baseline pace & gentle reminders.'),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                        builder: (_) => const WorkoutCoachPage()),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }

  void _showAboutToolsSheet(BuildContext context, AppUpdateInfo? updateInfo) {
    final muted = context.lunera.textSecondary;
    showSheet<void>(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('About & Support'),
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          gap(10),
          _SettingsNavRow(
            icon: LucideIcons.download,
            accent: updateInfo != null ? C.coral : Pastel.sky,
            title: tr('Check for Updates'),
            subtitle: updateInfo != null
                ? 'v${UpdateCheckerService.currentVersion} ➔ v${updateInfo.latestVersion} (${tr('Update Available!')})'
                : 'Lunera v${UpdateCheckerService.currentVersion}${kDebugMode ? ' (Dev)' : ''} • ${kDebugMode ? 'Debug Build' : 'Latest Release'}',
            trailingLabel: updateInfo != null ? tr('NEW') : null,
            trailingColor: updateInfo != null ? C.coral : null,
            onTap: () {
              Navigator.pop(context);
              if (updateInfo != null) {
                UpdateCheckerService.showUpdateDialog(context, updateInfo);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(tr('Checking for updates...')),
                    duration: const Duration(seconds: 1),
                  ),
                );
                UpdateCheckerService.checkAndPromptUpdate(context,
                    ref: ref, silentIfUpToDate: false);
              }
            },
          ),
          const Divider(height: 1),
          _SettingsNavRow(
            icon: LucideIcons.bookOpen,
            accent: Pastel.rose,
            title: tr('Version Changelog'),
            subtitle: tr(
              "See what's new in v{version} and past releases",
              {'version': UpdateCheckerService.currentVersion},
            ),
            onTap: () {
              Navigator.pop(context);
              showAppChangelogSheet(context);
            },
          ),
          const Divider(height: 1),
          _SettingsNavRow(
            icon: LucideIcons.info,
            accent: Pastel.lilac,
            title: tr('About {0}', [appName]),
            subtitle: tr('Personal health & therapy tracking application'),
            onTap: () {
              Navigator.pop(context);
              _showAboutDialog(context);
            },
          ),
          const Divider(height: 1),
          _SettingsNavRow(
            icon: LucideIcons.code,
            accent: Pastel.mint,
            title: tr('GitHub Repository'),
            subtitle: tr('View source code, release notes, and issue tracker.'),
            onTap: () {
              Navigator.pop(context);
              UpdateCheckerService.openUrl(
                  'https://github.com/valynlove/lunera');
            },
          ),
          const Divider(height: 1),
          _SettingsNavRow(
            icon: LucideIcons.shieldCheck,
            accent: C.amber,
            title: tr('Medical Disclaimer'),
            subtitle: tr(
                'Lunera is a personal tracking tool and not a substitute for professional medical advice.'),
            onTap: () {
              Navigator.pop(context);
              _showDisclaimerDialog(context);
            },
          ),
          const Divider(height: 20),
          Text(
            tr('Sample Data'),
            style: Theme.of(context).textTheme.labelLarge,
          ),
          gap(4),
          Text(
            tr('Populate your account with sample therapies, logs, lab results, and stock to test the app. All marked as "(sample)" and can be safely deleted.'),
            style: TextStyle(fontSize: 12, color: muted),
          ),
          gap(10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: () async {
                  HapticFeedback.selectionClick();
                  if (!await confirm(
                      context, tr('Add sample data to your account?'),
                      ok: tr('Add'))) {
                    return;
                  }
                  HapticFeedback.lightImpact();
                  ref.read(repoProvider)?.addDemo();
                },
                child: Text(tr('Add')),
              ),
              OutlinedButton(
                onPressed: () async {
                  HapticFeedback.selectionClick();
                  if (!await confirm(context, tr('Delete all sample data?'),
                      ok: tr('Delete'))) {
                    return;
                  }
                  HapticFeedback.mediumImpact();
                  ref.read(repoProvider)?.clearDemo();
                },
                child: Text(tr('Delete')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showWidgetsGallerySheet(BuildContext context) {
    showSheet(context, const _WidgetsGallerySheet());
  }
}

class _SettingsNavRow extends StatelessWidget {
  const _SettingsNavRow({
    required this.icon,
    required this.accent,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailingLabel,
    this.trailingColor,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final String? trailingLabel;
  final Color? trailingColor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            iconBadge(icon, accent),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: tokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: tokens.textSecondary,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (trailingLabel != null) ...[
              const SizedBox(width: 8),
              Flexible(
                flex: 0,
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 112),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: (trailingColor ?? tokens.brandLavender)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: (trailingColor ?? tokens.brandLavender)
                          .withValues(alpha: 0.30),
                      width: 0.8,
                    ),
                  ),
                  child: Text(
                    trailingLabel!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tabular(TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: trailingColor ?? tokens.textSecondary,
                    )),
                  ),
                ),
              ),
            ],
            const SizedBox(width: 6),
            Icon(LucideIcons.chevronRight, size: 18, color: C.iconDefault),
          ],
        ),
      ),
    );
  }
}

class _CompactLangSwitch extends StatelessWidget {
  const _CompactLangSwitch({
    required this.value,
    required this.onChanged,
  });

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    Widget item(String code, String label) {
      final selected = value == code;
      return InkWell(
        onTap: () => onChanged(code),
        borderRadius: BorderRadius.circular(8),
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 160),
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? C.cloudWhite : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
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

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: tokens.sectionBackground.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: tokens.glassHighlight.withValues(alpha: 0.40),
          width: 0.9,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          item('en', 'EN'),
          const SizedBox(width: 2),
          item('id', 'ID'),
        ],
      ),
    );
  }
}

class _WidgetsGallerySheet extends StatelessWidget {
  const _WidgetsGallerySheet();

  static const _channel = MethodChannel('com.example.ritme/app_utils');

  static List<
      ({
        String className,
        String title,
        String desc,
        String size,
        IconData icon,
        Color color,
      })> get _items => [
    (
      className: 'CompanionWidget',
      title: 'Lunera: Companion',
      desc: 'Interactive mascot with pokes, headpats, chats & ♥ counter',
      size: '2×2',
      icon: LucideIcons.sparkles,
      color: Pastel.lilac,
    ),
    (
      className: 'WorkoutWidget',
      title: 'Lunera: Movement Coach',
      desc: 'Daily HRT-aware movement plan with quick Start & Rest',
      size: '2×2',
      icon: LucideIcons.dumbbell,
      color: Pastel.mint,
    ),
    (
      className: 'ScheduleWidget',
      title: 'Lunera: Schedule',
      desc: 'Next 3 upcoming doses with site rotation hints',
      size: '4×2',
      icon: LucideIcons.calendarClock,
      color: Pastel.sky,
    ),
    (
      className: 'HrtWidget',
      title: 'Lunera: Time on Therapy',
      desc: 'Tracks your total duration and logged doses',
      size: '2×2',
      icon: LucideIcons.clock,
      color: Pastel.butter,
    ),
    (
      className: 'LevelWidget',
      title: 'Lunera: Levels',
      desc: 'Estimated hormone curve and recent lab window',
      size: '4×2',
      icon: LucideIcons.activity,
      color: Pastel.rose,
    ),
  ];

  Future<void> _pinWidget(BuildContext context, String className) async {
    HapticFeedback.selectionClick();
    var ok = false;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        ok = await _channel.invokeMethod<bool>(
              'requestPinWidget',
              {'widgetName': className},
            ) ??
            false;
      } catch (_) {
        ok = false;
      }
    }
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr(
              'Long-press your home screen, choose Widgets, then pick Lunera.')),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.72);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(tr('Home Screen Widgets'), style: display(24)),
        gap(4),
        Text(
          tr('Pin any Lunera widget directly to your Android home screen, or add them manually from your launcher.'),
          style: theme.textTheme.bodySmall?.copyWith(color: muted),
        ),
        gap(14),
        for (final w in _items) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: C.deepCard.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: C.mist.withValues(alpha: 0.1),
              ),
            ),
            child: Row(
              children: [
                iconBadge(w.icon, w.color),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              tr(w.title),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: w.color.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              w.size,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: w.color,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        tr(w.desc),
                        style: theme.textTheme.bodySmall?.copyWith(color: muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  onPressed: () => _pinWidget(context, w.className),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    minimumSize: const Size(0, 34),
                  ),
                  child: Text(tr('Pin')),
                ),
              ],
            ),
          ),
          gap(8),
        ],
        gap(4),
        OutlinedButton.icon(
          onPressed: () async {
            HapticFeedback.selectionClick();
            await WidgetSync.refreshAll();
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(tr('All home screen widgets refreshed.'))),
              );
            }
          },
          icon: const Icon(LucideIcons.refreshCw, size: 16),
          label: Text(tr('Refresh Widgets')),
        ),
      ],
    );
  }
}
