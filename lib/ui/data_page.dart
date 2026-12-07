import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'dart:async';
import 'dart:convert';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import '../backup_crypto.dart';
import '../repo.dart';
import '../theme.dart';
import '../l10n.dart';
import '../lock.dart';
import 'backup_dialogs.dart';
import 'loaders.dart';
import 'responsive.dart';

class DataPage extends ConsumerStatefulWidget {
  const DataPage({super.key});
  @override
  ConsumerState<DataPage> createState() => _DataPageState();
}

class _DataPageState extends ConsumerState<DataPage> {
  bool busy = false;

  void _toast(String s) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
  }

  Future<void> _run(Future<void> Function() f) async {
    setState(() => busy = true);
    try {
      await f();
    } on FormatException catch (e) {
      _toast(e.message);
    } on TimeoutException {
      _toast(tr('You\'re offline. Changes will sync when you\'re back online.'));
    } catch (e) {
      _toast(tr('Failed: {0}', [e]));
    }
    if (mounted) setState(() => busy = false);
  }

  Future<String?> _ask(int n) => showDialog<String>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text(tr('Import {0} {0?record|records}', [n])),
          content: Text(tr('Merge: records from the file are added or updated, and your current data stays.\n\n') + tr('Replace all: your current data is deleted first, then filled from the file.')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('Cancel'))),
            TextButton(onPressed: () => Navigator.pop(d, 'merge'), child: Text(tr('Merge'))),
            FilledButton(onPressed: () => Navigator.pop(d, 'replace'), child: Text(tr('Replace all'))),
          ],
        ),
      );

  Future<void> _importRaw(dynamic raw) async {
    final repo = ref.read(repoProvider);
    if (repo == null) return;
    final n = repo.validate(raw);
    final mode = await _ask(n);
    if (mode == null) return;
    await repo.importData(raw as Map, replace: mode == 'replace');
    _toast(tr('Restored {0} {0?record|records}.', [n]));
  }

  Future<void> _exportFile() => _run(() async {
        final text = await ref.read(repoProvider)!.exportJson();
        if (!mounted) return;
        final mode = await askExportMode(context);
        if (mode == null) return;
        final out = mode.encrypt
            ? await encryptBackup(text, mode.passphrase)
            : text;
        final stamp = DateFormat('yyyy-MM-dd_HH-mm').format(DateTime.now());
        final name = 'lunera_$stamp${mode.encrypt ? '.enc' : ''}.json';
        final f = XFile.fromData(Uint8List.fromList(utf8.encode(out)),
            mimeType: 'application/json', name: name);
        if (kIsWeb) {
          await f.saveTo(name);
          _toast(tr('File downloaded.'));
        } else {
          await Share.shareXFiles([f], fileNameOverrides: [name]);
        }
      });

  Future<void> _importFile() => _run(() async {
        const group = XTypeGroup(label: 'JSON', extensions: ['json']);
        final onAndroid =
            !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
        final f = await Lock.instance.suppressLockDuring(() =>
            openFile(acceptedTypeGroups: onAndroid ? const [] : const [group]));
        if (f == null) return;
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
        if (!mounted) return;
        await _importRaw(raw);
      });

  @override
  Widget build(BuildContext context) {
    final backups = ref.watch(backupsProvider).value ?? [];
    final syncState = ref.watch(syncStateProvider);
    final fg = Theme.of(context).colorScheme.onSurface;
    final fmtDate = DateFormat('d MMM y, HH:mm', L10n.code);
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: context.pagePadding(top: 16, bottom: 32), children: [
          AdaptivePageFrame(
            reading: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
          Row(children: [
            IconButton(
                tooltip: tr('Back'),
                onPressed: () => Navigator.pop(context),
                icon: const Icon(LucideIcons.arrowLeft)),
            Expanded(child: Text(tr('Data'), style: display(32))),
          ]),
          if (busy) ...[
            gap(10),
            LuneraProgressBar(
              label: tr('Processing backup...'),
              color: C.lavender,
            ),
          ],
          gap(12),
          _Panel(
            icon: LucideIcons.wifiOff,
            tag: tr('Offline'),
            title: tr('File on this device'),
            body: tr('Save all your data to a single JSON file, or restore from a file. No internet needed.'),
            actions: [
              pillButton(tr('Export'), busy ? () {} : _exportFile, icon: LucideIcons.upload),
              OutlinedButton.icon(onPressed: busy ? null : _importFile, icon: const Icon(LucideIcons.download), label: Text(tr('Import'))),
            ],
          ),
          gap(14),
          _Panel(
            icon: LucideIcons.cloudCheck,
            tag: tr('Online'),
            title: tr('Cloud backup'),
            body: tr('Keep a copy of your data in your Firebase account. Useful for going back to an earlier state.'),
            footer: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  if (syncState.status == SyncStatus.syncing) ...[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              LuneraProgressRing(size: 14, strokeWidth: 2, color: C.lagoon),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  tr('Syncing in background...'),
                                  style: TextStyle(fontSize: 12, color: C.lagoon, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          LuneraProgressBar(height: 4, color: C.lagoon),
                        ],
                      ),
                    ),
                  ] else if (syncState.status == SyncStatus.queuedOffline) ...[
                    Icon(LucideIcons.cloudOff, size: 15, color: C.amber),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        tr('Queued offline ({0} pending)', [syncState.pendingCount]),
                        style: TextStyle(fontSize: 12, color: C.amber, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ] else if (syncState.status == SyncStatus.error) ...[
                    Icon(LucideIcons.circleAlert, size: 15, color: Pastel.rose),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        syncState.errorMessage?.isNotEmpty == true
                            ? tr('Sync failed: {0}', [syncState.errorMessage!])
                            : tr('Sync failed'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: Pastel.rose, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ] else if (syncState.status == SyncStatus.synced && syncState.lastSynced != null) ...[
                    Icon(LucideIcons.circleCheck, size: 15, color: C.lagoon),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        tr('All changes synced ({0})', [DateFormat('HH:mm').format(syncState.lastSynced!)]),
                        style: TextStyle(fontSize: 12, color: C.lagoon, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ] else ...[
                    Icon(LucideIcons.cloud, size: 15, color: fg.withValues(alpha: 0.5)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        tr('Auto-sync ready'),
                        style: TextStyle(fontSize: 12, color: fg.withValues(alpha: 0.5)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              pillButton(tr('Back up now'), busy ? () {} : () => _run(() async {
                    await ref.read(repoProvider)!.saveBackup();
                    _toast(tr('Backup saved.'));
                  }), icon: LucideIcons.cloudUpload, color: C.lagoon),
            ],
          ),
          gap(8),
          for (final b in backups)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              title: Text(fmtDate.format(b.at), style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(tr('{0} {0?record|records}, {1} KB', [b.count, (b.bytes / 1024).ceil()])),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                  tooltip: tr('Restore'),
                  onPressed: busy ? null : () => _run(() async => _importRaw(await ref.read(repoProvider)!.backupJson(b.id))),
                  icon: const Icon(LucideIcons.refreshCw),
                ),
                IconButton(
                  tooltip: tr('Delete'),
                  onPressed: busy ? null : () => _run(() => ref.read(repoProvider)!.deleteBackup(b.id)),
                  icon: const Icon(LucideIcons.trash2),
                ),
              ]),
            ),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.icon,
    required this.tag,
    required this.title,
    required this.body,
    required this.actions,
    this.footer,
  });
  final IconData icon;
  final String tag, title, body;
  final List<Widget> actions;
  final Widget? footer;
  @override
  Widget build(BuildContext context) {
    final fg = Theme.of(context).colorScheme.onSurface;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(32)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(title, style: display(24))),
          Chip(avatar: Icon(icon, size: 16), label: Text(tag), side: BorderSide.none, backgroundColor: fg.withValues(alpha: .07)),
        ]),
        gap(10),
        Text(body),
        if (footer != null) footer!,
        gap(16),
        Wrap(spacing: 10, runSpacing: 8, children: actions),
      ]),
    );
  }
}
