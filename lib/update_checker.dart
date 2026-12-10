import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'l10n.dart';
import 'theme.dart';

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.releaseName,
    required this.releaseNotes,
    required this.downloadUrl,
    required this.releasePageUrl,
    required this.hasUpdate,
  });

  final String currentVersion;
  final String latestVersion;
  final String releaseName;
  final String releaseNotes;
  final String downloadUrl;
  final String releasePageUrl;
  final bool hasUpdate;
}

class AvailableUpdateNotifier extends Notifier<AppUpdateInfo?> {
  @override
  AppUpdateInfo? build() => null;

  void setUpdate(AppUpdateInfo? info) => state = info;
  void dismiss() => state = null;
}

/// Reactive provider for application updates across screens.
final availableUpdateProvider =
    NotifierProvider<AvailableUpdateNotifier, AppUpdateInfo?>(
  AvailableUpdateNotifier.new,
);

class UpdateCheckerService {
  /// Versi aplikasi saat ini. Selalu disinkronkan dengan pubspec.yaml.
  static const currentVersion = '3.0.20';

  static const MethodChannel _channel =
      MethodChannel('com.example.ritme/app_utils');

  static const String _primaryApi =
      'https://api.github.com/repos/valynlove/lunera/releases/latest';

  static const String _directDownloadUrl =
      'https://github.com/valynlove/lunera/releases/latest/download/Lunera.apk';

  static String? _promptedVersion;
  static bool _isShowingDialog = false;

  static final RegExp _unsafeUrlChars = RegExp(r'''[\s\x00-\x1F&|^%<>;`"']''');

  /// Memastikan URL eksternal menggunakan HTTPS, bebas metakarakter shell,
  /// dan berasal khusus dari repositori resmi Lunera di GitHub.
  static bool isTrustedExternalUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty || _unsafeUrlChars.hasMatch(trimmed)) {
      return false;
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        uri.scheme.toLowerCase() != 'https' ||
        !uri.hasAuthority) {
      return false;
    }
    final host = uri.host.toLowerCase();
    final path = uri.path.toLowerCase();
    if (host == 'github.com') {
      return path == '/valynlove/lunera' ||
          path.startsWith('/valynlove/lunera/');
    }
    return host == 'objects.githubusercontent.com' ||
        host == 'release-assets.githubusercontent.com';
  }

  /// Membuka URL di browser atau installer eksternal tanpa melalui shell interpreter.
  static Future<void> openUrl(String url) async {
    if (kIsWeb) return;
    final clean = url.trim();
    if (!isTrustedExternalUrl(clean)) {
      debugPrint('Blocked untrusted external URL: $clean');
      return;
    }
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        await _channel.invokeMethod('openUrl', {'url': clean});
      } else if (defaultTargetPlatform == TargetPlatform.windows) {
        await Process.run('rundll32', ['url.dll,FileProtocolHandler', clean]);
      }
    } catch (e) {
      debugPrint('Failed to open URL via native: $e');
    }
  }

  /// Memeriksa pembaruan dan otomatis memicu notifikasi serta memperbarui provider reaktif.
  static Future<AppUpdateInfo?> checkAndNotify(
    WidgetRef ref, {
    BuildContext? context,
  }) async {
    final info = await checkForUpdate();
    if (info != null && info.hasUpdate) {
      ref.read(availableUpdateProvider.notifier).setUpdate(info);

      if (context != null &&
          _promptedVersion != info.latestVersion &&
          !_isShowingDialog) {
        if (context.mounted) {
          _promptedVersion = info.latestVersion;
          showUpdateDialog(context, info);
        }
      }
    }
    return info;
  }

  /// Memeriksa apakah ada pembaruan rilis terbaru di GitHub.
  static Future<AppUpdateInfo?> checkForUpdate() async {
    if (kIsWeb) return null;
    try {
      final data = await _fetchReleaseData(_primaryApi);
      if (data == null) return null;

      final rawTag = (data['tag_name'] as String? ?? '').trim();
      final cleanTag = rawTag.startsWith('v') ? rawTag.substring(1) : rawTag;
      final releaseName = (data['name'] as String? ?? 'Lunera $rawTag').trim();
      final releaseNotes = (data['body'] as String? ?? '').trim();
      final releasePageUrl = (data['html_url'] as String? ?? '').trim();

      var downloadUrl = _directDownloadUrl;
      final assets = data['assets'] as List<dynamic>?;
      if (assets != null) {
        String? arm64Url;
        String? fallbackUrl;
        for (final a in assets) {
          final assetName = (a['name'] as String? ?? '').toLowerCase();
          final url = a['browser_download_url'] as String?;
          if (url == null) continue;
          if (assetName == 'lunera.apk' || assetName == 'app-release.apk') {
            downloadUrl = url;
            arm64Url = null;
            fallbackUrl = null;
            break;
          } else if (arm64Url == null && assetName.endsWith('_arm64-v8a.apk')) {
            arm64Url = url;
          } else if (fallbackUrl == null && assetName.endsWith('.apk')) {
            fallbackUrl = url;
          }
        }
        downloadUrl = arm64Url ?? fallbackUrl ?? downloadUrl;
      }

      final hasUpdate = _isVersionGreater(cleanTag, currentVersion);

      return AppUpdateInfo(
        currentVersion: currentVersion,
        latestVersion: cleanTag,
        releaseName: releaseName,
        releaseNotes: releaseNotes,
        downloadUrl: downloadUrl,
        releasePageUrl: releasePageUrl,
        hasUpdate: hasUpdate,
      );
    } catch (e) {
      debugPrint('Error checking for updates: $e');
      return null;
    }
  }

  static Future<Map<String, dynamic>?> _fetchReleaseData(String apiUrl) async {
    try {
      final client = HttpClient();
      client.connectionTimeout = const Duration(seconds: 8);
      final request = await client.getUrl(Uri.parse(apiUrl));
      request.headers.set('User-Agent', 'Lunera-Android/$currentVersion');
      request.headers.set('Accept', 'application/vnd.github.v3+json');

      final response = await request.close();
      if (response.statusCode != 200) {
        client.close();
        return null;
      }

      final body = await response.transform(utf8.decoder).join();
      client.close();

      return jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  /// Membandingkan dua nomor versi SemVer (misal "1.0.1" > "1.0.0").
  static bool _isVersionGreater(String remote, String current) {
    if (remote.isEmpty) return false;
    final rParts = remote.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    final cParts = current.split('.').map((p) => int.tryParse(p) ?? 0).toList();

    while (rParts.length < 3) {
      rParts.add(0);
    }
    while (cParts.length < 3) {
      cParts.add(0);
    }

    for (var i = 0; i < 3; i++) {
      if (rParts[i] > cParts[i]) return true;
      if (rParts[i] < cParts[i]) return false;
    }
    return false;
  }

  /// Memeriksa update dan langsung memunculkan dialog/snackbar.
  static Future<void> checkAndPromptUpdate(
    BuildContext context, {
    WidgetRef? ref,
    bool silentIfUpToDate = false,
  }) async {
    final info = await checkForUpdate();
    if (ref != null && info != null && info.hasUpdate) {
      ref.read(availableUpdateProvider.notifier).setUpdate(info);
    }
    if (!context.mounted) return;

    if (info != null && info.hasUpdate) {
      showUpdateDialog(context, info);
    } else if (!silentIfUpToDate) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('You are using the latest version of Lunera (v{0}). ✨',
                [currentVersion]),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  /// Extracts up to [maxItems] concise, human-readable highlights from raw
  /// Markdown GitHub release notes (stripping headings, formatting, and
  /// parenthetical source file paths).
  static ({List<String> items, int hiddenCount}) summarizeReleaseNotes(
    String raw, {
    int maxItems = 3,
  }) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return (items: const [], hiddenCount: 0);

    final extracted = <String>[];
    final fallback = <String>[];

    String cleanLine(String s) {
      var out = s
          .replaceAll(RegExp(r'^[-*•]\s+'), '')
          .replaceAll(RegExp(r'\[([^\]]+)\]\([^)]+\)'), r'$1')
          .replaceAll('**', '')
          .replaceAll('__', '')
          .replaceAll('`', '')
          .trim();
      // Remove parenthetical file path lists like "(lib/theme.dart, docs/style.css)"
      out = out.replaceAll(
        RegExp(r'\s*\([^)]*(?:/|\.dart|\.css|\.html|\.js|\.kt|\.xml|\.pro)[^)]*\)'),
        '',
      );
      // Prefer concise bold title before ":" when present
      final colonIdx = out.indexOf(':');
      if (colonIdx > 4 && colonIdx <= 84) {
        out = out.substring(0, colonIdx).trim();
      }
      out = out.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (out.length > 96) {
        out = '${out.substring(0, 93).trimRight()}…';
      }
      return out;
    }

    for (final rawLine in trimmed.split(RegExp(r'\r?\n'))) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('#') ||
          line.startsWith('---') ||
          line.startsWith('```') ||
          line.startsWith('>')) {
        continue;
      }
      if (RegExp(r'^[-*•]\s+').hasMatch(line)) {
        final cleaned = cleanLine(line);
        if (cleaned.isNotEmpty) extracted.add(cleaned);
      } else {
        final cleaned = cleanLine(line);
        if (cleaned.isNotEmpty) fallback.add(cleaned);
      }
    }

    final pool = extracted.isNotEmpty ? extracted : fallback;
    if (pool.length <= maxItems) {
      return (items: pool, hiddenCount: 0);
    }
    return (
      items: pool.sublist(0, maxItems),
      hiddenCount: pool.length - maxItems,
    );
  }

  /// Menampilkan dialog pembaruan aplikasi bergaya Obsidian Smoked Glass
  /// dengan rangkuman catatan rilis singkat dan aksi Cloud White.
  static void showUpdateDialog(BuildContext context, AppUpdateInfo info) {
    _isShowingDialog = true;
    final summary = summarizeReleaseNotes(info.releaseNotes);
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        final tokens = ctx.lunera;
        final borderRadius = BorderRadius.circular(26);
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 400,
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.88,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: borderRadius,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.54),
                    blurRadius: 36,
                    offset: const Offset(0, 14),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: borderRadius,
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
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
                        borderRadius: borderRadius,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            tokens.glassFeaturedTop,
                            tokens.glassFeaturedBottom,
                          ],
                        ),
                      ),
                      child: Material(
                        type: MaterialType.transparency,
                        child: Stack(
                          children: [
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
                                        tokens.glassHighlight
                                            .withValues(alpha: 0.0),
                                        tokens.glassHighlight,
                                        tokens.glassHighlight
                                            .withValues(alpha: 0.0),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            SingleChildScrollView(
                              padding:
                                  const EdgeInsets.fromLTRB(22, 22, 22, 20),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      Container(
                                        width: 44,
                                        height: 44,
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          gradient: LinearGradient(
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                            colors: [
                                              tokens.brandLavender
                                                  .withValues(alpha: 0.22),
                                              tokens.secondary
                                                  .withValues(alpha: 0.10),
                                            ],
                                          ),
                                          border: Border.all(
                                            color: tokens.glassHighlight
                                                .withValues(alpha: 0.45),
                                            width: 0.9,
                                          ),
                                        ),
                                        child: Icon(
                                          LucideIcons.download,
                                          color: tokens.brandLavender,
                                          size: 20,
                                        ),
                                      ),
                                      const SizedBox(width: 13),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              tr('Update Available!'),
                                              style: display(
                                                19,
                                                color: tokens.textPrimary,
                                              ),
                                            ),
                                            const SizedBox(height: 5),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 9,
                                                      vertical: 3),
                                              decoration: BoxDecoration(
                                                color: tokens.sectionBackground
                                                    .withValues(alpha: 0.60),
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                                border: Border.all(
                                                  color: tokens.glassHighlight
                                                      .withValues(alpha: 0.34),
                                                  width: 0.8,
                                                ),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    'v${info.currentVersion}',
                                                    style: tabular(TextStyle(
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color:
                                                          tokens.textSecondary,
                                                    )),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Icon(
                                                    LucideIcons.arrowRight,
                                                    size: 11,
                                                    color: tokens.brandLavender,
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Text(
                                                    'v${info.latestVersion}',
                                                    style: tabular(TextStyle(
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: tokens.success,
                                                    )),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                  Text(
                                    tr('A new version of Lunera is ready with the latest improvements:'),
                                    style: TextStyle(
                                      fontSize: 13,
                                      height: 1.48,
                                      color: tokens.textSecondary,
                                    ),
                                  ),
                                  if (summary.items.isNotEmpty) ...[
                                    const SizedBox(height: 10),
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 14, vertical: 12),
                                      decoration: BoxDecoration(
                                        color: tokens.sectionBackground
                                            .withValues(alpha: 0.62),
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: tokens.glassHighlight
                                              .withValues(alpha: 0.24),
                                          width: 0.9,
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          for (var i = 0;
                                              i < summary.items.length;
                                              i++) ...[
                                            if (i > 0)
                                              const SizedBox(height: 7),
                                            Row(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Container(
                                                  width: 5,
                                                  height: 5,
                                                  margin: const EdgeInsets.only(
                                                      top: 6),
                                                  decoration: BoxDecoration(
                                                    color: tokens.brandLavender,
                                                    shape: BoxShape.circle,
                                                  ),
                                                ),
                                                const SizedBox(width: 9),
                                                Expanded(
                                                  child: Text(
                                                    summary.items[i],
                                                    style: TextStyle(
                                                      fontSize: 12.5,
                                                      height: 1.45,
                                                      color: tokens.textPrimary,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                          if (summary.hiddenCount > 0 &&
                                              info.releasePageUrl
                                                  .isNotEmpty) ...[
                                            const SizedBox(height: 8),
                                            InkWell(
                                              onTap: () => openUrl(
                                                  info.releasePageUrl),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        vertical: 2),
                                                child: Text(
                                                  tr('+{0} more · Full release notes ↗',
                                                      [summary.hiddenCount]),
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w600,
                                                    color: tokens.brandLavender,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 10),
                                  Text(
                                    tr('Tap "Update Now" to download and install the new APK.'),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      height: 1.45,
                                      color: tokens.textSecondary
                                          .withValues(alpha: 0.78),
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: () =>
                                              Navigator.of(ctx).pop(),
                                          style: OutlinedButton.styleFrom(
                                            minimumSize:
                                                const Size.fromHeight(44),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                            ),
                                            backgroundColor: Colors.white
                                                .withValues(alpha: 0.05),
                                            side: BorderSide(
                                              color: tokens.glassHighlight
                                                  .withValues(alpha: 0.34),
                                              width: 0.9,
                                            ),
                                          ),
                                          child: Text(
                                            tr('Later'),
                                            style: TextStyle(
                                              color: tokens.textPrimary,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        flex: 2,
                                        child: FilledButton.icon(
                                          icon: const Icon(
                                            LucideIcons.download,
                                            size: 16,
                                          ),
                                          label: Text(
                                            tr('Update Now'),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          style: FilledButton.styleFrom(
                                            minimumSize:
                                                const Size.fromHeight(44),
                                            backgroundColor: C.cloudWhite,
                                            foregroundColor: C.obsidianInk,
                                            elevation: 0,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                            ),
                                          ),
                                          onPressed: () {
                                            Navigator.of(ctx).pop();
                                            openUrl(info.downloadUrl);
                                          },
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
            ),
          ),
        );
      },
    ).whenComplete(() {
      _isShowingDialog = false;
    });
  }
}
