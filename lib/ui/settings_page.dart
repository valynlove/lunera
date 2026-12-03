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
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _loadHydrationNotify();
  }

  Future<void> _loadHydrationNotify() async {
    try {
      final enabled = await AppNotifier.instance.isHydrationReminderEnabled();
      if (mounted) {
        setState(() => _hydrationNotify = enabled);
      }
    } catch (_) {}
  }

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
      var raw = jsonDecode(utf8.decode(await f.readAsBytes()));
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
    final muted = Pastel.mist.withValues(alpha: 0.85);

    final therapySection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: tr('Therapy & Clinical')),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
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
                              label:
                                  Text(u, style: const TextStyle(fontSize: 12)),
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
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Pastel.lilac.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(LucideIcons.accessibility,
                      size: 20, color: Pastel.lilac),
                ),
                title: Text(tr('Injection Site Rotation & Health'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 14)),
                subtitle: Text(
                    tr('Inspect zone health, rest countdowns, and rotation history.'),
                    style: TextStyle(fontSize: 12, color: muted)),
                trailing: Icon(LucideIcons.chevronRight,
                    size: 18, color: C.iconDefault),
                onTap: () {
                  HapticFeedback.selectionClick();
                  showSheet(context, const SiteRotationSheet());
                },
              ),
              const Divider(height: 20),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('Day starts at')),
                subtitle: Text(
                    tr('Doses past midnight are counted toward yesterday.')),
                trailing: Text(ds.format(context),
                    style:
                        tabular(const TextStyle(fontWeight: FontWeight.w700))),
                onTap: () async {
                  HapticFeedback.selectionClick();
                  final t =
                      await showTimePicker(context: context, initialTime: ds);
                  if (t != null) {
                    _save(p.copy(dayStart: t.hour * 60 + t.minute));
                  }
                },
              ),
              const Divider(height: 16),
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
            ],
          ),
        ),
      ],
    );

    final privacySection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: tr('Reminders & Privacy')),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              SwitchListTile(
                secondary: iconBadge(LucideIcons.alarmClock, Pastel.butter),
                title: Text(
                  tr('Dose reminders'),
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: Text(
                  AppNotifier.instance.supported
                      ? tr(
                          'Notifications appear at scheduled times, even offline.')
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
                                      'Notification permission was denied. Enable it in system settings.'))),
                            );
                          }
                          return;
                        }
                        _save(p.copy(notify: v));
                      },
              ),
              if (AppNotifier.instance.supported && p.notify) ...[
                const Divider(height: 1, indent: 68),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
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
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          AppNotifier.instance.test(p);
                        },
                        icon: const Icon(LucideIcons.bellRing, size: 18),
                        label: Text(tr('Send test notification')),
                      ),
                    ],
                  ),
                ),
              ],
              if (AppNotifier.instance.supported) ...[
                const Divider(height: 1, indent: 68),
                SwitchListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  secondary: iconBadge(LucideIcons.droplet, Pastel.sky),
                  title: Text(
                    tr('Hydration reminders'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                  subtitle: Text(
                    tr('Gentle daily water reminders at 10:00, 14:00, 18:00 & 21:00.'),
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
                                  'Notification permission was denied. Enable it in system settings.'))),
                        );
                      }
                      return;
                    }
                    setState(() => _hydrationNotify = v);
                    await AppNotifier.instance
                        .setHydrationReminderEnabled(v, p);
                  },
                ),
              ],
            ],
          ),
        ),
        SectionHeader(title: tr('Security & Privacy')),
        ValueListenableBuilder<AppLockState>(
          valueListenable: Lock.instance.state,
          builder: (context, lockState, _) {
            final timeoutLabel = switch (lockState.delayMin) {
              0 => tr('Immediately'),
              5 => tr('5 minutes'),
              _ => tr('1 minute'),
            };
            return AppCard(
              padding: EdgeInsets.zero,
              child: ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                leading: iconBadge(
                  LucideIcons.lock,
                  lockState.enabled ? Pastel.mint : Pastel.lilac,
                ),
                title: Text(
                  tr('App PIN & Biometrics'),
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: Text(
                  lockState.enabled
                      ? (lockState.bio
                          ? tr('Active (PIN + Biometrics) • Timeout: {0}',
                              [timeoutLabel])
                          : tr('Active (PIN) • Timeout: {0}', [timeoutLabel]))
                      : tr(
                          'Protect your therapy logs with a 6-digit PIN and biometrics.'),
                  style: TextStyle(fontSize: 12, color: muted),
                ),
                trailing: Icon(LucideIcons.chevronRight,
                    size: 18, color: C.iconDefault),
                onTap: () {
                  HapticFeedback.selectionClick();
                  Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                        builder: (_) => const SecurityPage()),
                  );
                },
              ),
            );
          },
        ),
      ],
    );

    final dataSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: tr('Cloud Sync & Storage')),
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (user == null) ...[
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Pastel.lilac.withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        LucideIcons.cloudOff,
                        color: Pastel.lilac,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('Guest Mode (Offline)'),
                            style: theme.textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            tr('Your records are stored locally on this device. Sign in to back up and sync across devices.'),
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(LucideIcons.logIn, size: 18),
                    label: Text(tr('Sign In / Create Account')),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => const WelcomePage()),
                    ),
                  ),
                ),
              ] else ...[
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: _syncStatusColor(syncState.status)
                            .withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _syncStatusIcon(syncState.status),
                        color: _syncStatusColor(syncState.status),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  tr('Real-Time Cloud Sync'),
                                  style: theme.textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: _syncStatusColor(syncState.status)
                                      .withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  _syncStatusBadge(syncState.status),
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: _syncStatusColor(syncState.status),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _syncStatusSubtitle(syncState),
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 10),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        icon: _busyCloud
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(LucideIcons.cloudUpload, size: 16),
                        label: Text(tr('Save Cloud Backup Now')),
                        onPressed: _busyCloud ? null : _saveCloudBackup,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 10),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        icon: const Icon(LucideIcons.clock, size: 16),
                        label: Text(tr('Manage Cloud Backups')),
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                                builder: (_) => const DataPage()),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        SectionHeader(title: tr('Manual Backup & Export')),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                leading: iconBadge(LucideIcons.upload, Pastel.mint),
                title: Text(
                  tr('Export backup file (JSON)'),
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: Text(
                  tr('Save or share a copy of all your therapy data.'),
                  style: TextStyle(fontSize: 12, color: muted),
                ),
                trailing: Icon(LucideIcons.chevronRight,
                    size: 18, color: C.iconDefault),
                onTap: () {
                  HapticFeedback.lightImpact();
                  _exportFile();
                },
              ),
              const Divider(height: 1, indent: 68),
              ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                leading: iconBadge(LucideIcons.stethoscope, Pastel.lilac),
                title: Text(
                  tr('Doctor visit summary'),
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: Text(
                  tr('Share a text summary of therapies, adherence and lab results'),
                  style: TextStyle(fontSize: 12, color: muted),
                ),
                trailing: Icon(LucideIcons.chevronRight,
                    size: 18, color: C.iconDefault),
                onTap: () {
                  HapticFeedback.lightImpact();
                  _shareDoctorReport();
                },
              ),
              const Divider(height: 1, indent: 68),
              ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                leading: iconBadge(LucideIcons.history, Pastel.butter),
                title: Text(
                  tr('Export dose history (CSV / JSON)'),
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: Text(
                  tr('Export your injection and dose log history only.'),
                  style: TextStyle(fontSize: 12, color: muted),
                ),
                trailing: Icon(LucideIcons.chevronRight,
                    size: 18, color: C.iconDefault),
                onTap: () {
                  HapticFeedback.lightImpact();
                  showHistoryExportSheet(
                    context,
                    ref.read(logsProvider).value ?? const [],
                    ref.read(therapiesProvider).value ?? const [],
                  );
                },
              ),
              const Divider(height: 1, indent: 68),
              ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                leading: iconBadge(LucideIcons.download, Pastel.lilac),
                title: Text(
                  tr('Import dose history (CSV / JSON)'),
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: Text(
                  tr('Merge injection and dose logs from a CSV or JSON history file.'),
                  style: TextStyle(fontSize: 12, color: muted),
                ),
                trailing: Icon(LucideIcons.chevronRight,
                    size: 18, color: C.iconDefault),
                onTap: () {
                  HapticFeedback.lightImpact();
                  importDoseHistoryFile(context, ref);
                },
              ),
              const Divider(height: 1, indent: 68),
              ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                leading: iconBadge(LucideIcons.download, Pastel.sky),
                title: Text(
                  tr('Import backup file (JSON)'),
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: Text(
                  tr('Merges or restores a backup file into this device.'),
                  style: TextStyle(fontSize: 12, color: muted),
                ),
                trailing: Icon(LucideIcons.chevronRight,
                    size: 18, color: C.iconDefault),
                onTap: () {
                  HapticFeedback.lightImpact();
                  _importFile();
                },
              ),
              const Divider(height: 1, indent: 68),
              ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                leading: iconBadge(LucideIcons.clock, Pastel.lilac),
                title: Text(
                  tr('Manage cloud backups & history'),
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: Text(
                  tr('View and restore past cloud snapshots'),
                  style: TextStyle(fontSize: 12, color: muted),
                ),
                trailing: Icon(LucideIcons.chevronRight,
                    size: 18, color: C.iconDefault),
                onTap: () {
                  HapticFeedback.selectionClick();
                  Navigator.push(
                    context,
                    MaterialPageRoute<void>(builder: (_) => const DataPage()),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );

    final generalSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: tr('Preferences')),
        AppCard(
          solid: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('Language'), style: theme.textTheme.labelLarge),
              const SizedBox(height: 10),
              PillTabs<String>(
                items: const [('en', 'English'), ('id', 'Bahasa Indonesia')],
                value: L10n.code,
                onChanged: (c) {
                  HapticFeedback.selectionClick();
                  L10n.set(c);
                  _save(p.copy(locale: c));
                },
              ),
              const Divider(height: 24),
              Text(tr('Home Screen Widgets'),
                  style: theme.textTheme.labelLarge),
              gap(4),
              Text(
                tr('Long-press home screen, choose Widgets, then find Lunera: available Companion, Movement Coach, HRT counter, schedule, and level chart widgets.'),
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: iconBadge(LucideIcons.layoutGrid, Pastel.lilac),
                title: Text(tr('Browse & Pin Widgets')),
                subtitle: Text(tr(
                    'Preview all 5 Lunera widgets and pin them to your home screen.')),
                trailing: Icon(LucideIcons.chevronRight,
                    size: 18, color: C.iconDefault),
                onTap: () {
                  HapticFeedback.selectionClick();
                  _showWidgetsGallerySheet(context);
                },
              ),
              const Divider(height: 16),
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
              const Divider(height: 16),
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
              const Divider(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: iconBadge(LucideIcons.dumbbell, Pastel.mint),
                title: Text(tr('Movement Coach')),
                subtitle: Text(tr(
                    'Configure HRT workout focus, baseline pace & gentle reminders.')),
                trailing: Icon(LucideIcons.chevronRight,
                    size: 18, color: C.iconDefault),
                onTap: () {
                  HapticFeedback.selectionClick();
                  Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                        builder: (_) => const WorkoutCoachPage()),
                  );
                },
              ),
            ],
          ),
        ),
        SectionHeader(title: tr('Account')),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                leading: iconBadge(LucideIcons.logOut, C.amber),
                title: Text(
                  tr('Sign out'),
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: Text(
                  user?.email ?? user?.displayName ?? tr('Guest'),
                  style: TextStyle(fontSize: 12, color: muted),
                ),
                onTap: () async {
                  HapticFeedback.selectionClick();
                  final signedOut = await confirmAndSignOut(context);
                  if (signedOut && context.mounted) {
                    Navigator.pop(context);
                  }
                },
              ),
            ],
          ),
        ),
        SectionHeader(title: tr('Sample Data')),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Populate your account with sample therapies, logs, lab results, and stock to test the app. All marked as "(sample)" and can be safely deleted.'),
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
              gap(10),
              Wrap(
                spacing: 8,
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
        ),
        SectionHeader(title: tr('About & Support')),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                leading: iconBadge(LucideIcons.info, Pastel.lilac),
                title: Text(
                  tr('About {0}', [appName]),
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: Text(
                  tr('Personal health & therapy tracking application'),
                  style: TextStyle(fontSize: 12, color: muted),
                ),
                trailing: Icon(LucideIcons.chevronRight,
                    size: 18, color: C.iconDefault),
                onTap: () {
                  HapticFeedback.selectionClick();
                  _showAboutDialog(context);
                },
              ),
              const Divider(height: 1, indent: 68),
              ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                leading: iconBadge(
                  LucideIcons.download,
                  updateInfo != null ? C.coral : Pastel.sky,
                ),
                title: Row(
                  children: [
                    Flexible(child: Text(tr('Check for Updates'))),
                    if (updateInfo != null) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: C.coral,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          tr('NEW'),
                          style: TextStyle(
                            color: C.mist,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                subtitle: Text(
                  updateInfo != null
                      ? 'v${UpdateCheckerService.currentVersion} ➔ v${updateInfo.latestVersion} (${tr('Update Available!')})'
                      : 'Lunera v${UpdateCheckerService.currentVersion}${kDebugMode ? ' (Dev)' : ''} • ${kDebugMode ? 'Debug Build' : 'Latest Release'}',
                  style: TextStyle(
                    fontSize: 12,
                    color: updateInfo != null ? C.coral : muted,
                    fontWeight: updateInfo != null ? FontWeight.w700 : null,
                  ),
                ),
                trailing: Icon(LucideIcons.chevronRight,
                    size: 18, color: C.iconDefault),
                onTap: () {
                  HapticFeedback.selectionClick();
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
              const Divider(height: 1, indent: 68),
              ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                leading: iconBadge(LucideIcons.bookOpen, Pastel.rose),
                title: Text(
                  tr('Version Changelog'),
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: Text(
                  tr(
                    "See what's new in v{version} and past releases",
                    {'version': UpdateCheckerService.currentVersion},
                  ),
                  style: TextStyle(fontSize: 12, color: muted),
                ),
                trailing: Icon(LucideIcons.chevronRight,
                    size: 18, color: C.iconDefault),
                onTap: () {
                  HapticFeedback.selectionClick();
                  showAppChangelogSheet(context);
                },
              ),
              const Divider(height: 1, indent: 68),
              ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                leading: iconBadge(LucideIcons.code, Pastel.mint),
                title: Text(
                  tr('GitHub Repository'),
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: Text(
                  tr('View source code, release notes, and issue tracker.'),
                  style: TextStyle(fontSize: 12, color: muted),
                ),
                trailing: const Icon(LucideIcons.externalLink, size: 18),
                onTap: () {
                  HapticFeedback.selectionClick();
                  UpdateCheckerService.openUrl(
                      'https://github.com/valynlove/lunera');
                },
              ),
              const Divider(height: 1, indent: 68),
              ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                leading: iconBadge(LucideIcons.shieldCheck, C.amber),
                title: Text(
                  tr('Medical Disclaimer'),
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: Text(
                  tr('Lunera is a personal tracking tool and not a substitute for professional medical advice.'),
                  style: TextStyle(fontSize: 12, color: muted),
                ),
                trailing: const Icon(LucideIcons.info, size: 18),
                onTap: () {
                  HapticFeedback.selectionClick();
                  _showDisclaimerDialog(context);
                },
              ),
            ],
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
              maxWidth: _tab == 0 ? 1080 : 760,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AdaptivePageHeader(
                    title: tr('Settings'),
                    onBack: () => Navigator.pop(context),
                  ),
                  gap(12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: PillTabs<int>(
                        items: [
                          (0, tr('All')),
                          (1, tr('General')),
                          (2, tr('Clinical')),
                          (3, tr('Privacy')),
                          (4, tr('Data')),
                        ],
                        value: _tab,
                        onChanged: (v) {
                          HapticFeedback.selectionClick();
                          setState(() => _tab = v);
                        },
                      ),
                    ),
                  ),
                  gap(16),
                  if (_tab == 0)
                    AdaptiveSplitView(
                      primaryFlex: 1,
                      secondaryFlex: 1,
                      primary: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [therapySection, privacySection],
                      ),
                      secondary: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [dataSection, generalSection],
                      ),
                    )
                  else if (_tab == 1)
                    generalSection
                  else if (_tab == 2)
                    therapySection
                  else if (_tab == 3)
                    privacySection
                  else
                    dataSection,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showWidgetsGallerySheet(BuildContext context) {
    showSheet(context, const _WidgetsGallerySheet());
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
