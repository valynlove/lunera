import 'dart:io' show File;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../l10n.dart';
import '../lock.dart';
import '../models.dart';
import '../profile.dart';
import '../repo.dart';
import '../schedule.dart';
import '../theme.dart';
import 'care_card_sheet.dart';
import 'data_page.dart';
import 'loaders.dart';
import 'responsive.dart';
import 'security_page.dart';

/// Halaman manajemen profil: Foto profil, nama panggilan (nickname), serta info akun.
class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key, this.enableHero = true});

  final bool enableHero;

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  late final TextEditingController _nicknameController;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nicknameController = TextEditingController(
      text: ref.read(profileProvider).nickname ?? '',
    );
  }

  @override
  void dispose() {
    _nicknameController.dispose();
    super.dispose();
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _deleteTempPickerFile(String path) async {
    if (kIsWeb || path.trim().isEmpty) return;
    try {
      final f = File(path);
      if (await f.exists()) {
        await f.delete();
      }
    } catch (_) {}
  }

  Future<void> _pickPhoto(ImageSource source) async {
    Uint8List? pickedBytes;
    String? pickError;
    await Lock.instance.suppressLockDuring(() async {
      try {
        final picker = ImagePicker();
        final picked = await picker.pickImage(
          source: source,
          maxWidth: 1600,
          maxHeight: 1600,
          imageQuality: 90,
        );
        if (picked == null) return;
        try {
          pickedBytes = await picked.readAsBytes();
        } finally {
          await _deleteTempPickerFile(picked.path);
        }
      } catch (_) {
        // Fallback untuk platform desktop / file selector
        try {
          const typeGroup = XTypeGroup(
              label: 'images', extensions: ['jpg', 'png', 'jpeg', 'webp']);
          final file = await openFile(acceptedTypeGroups: [typeGroup]);
          if (file == null) return;
          pickedBytes = await file.readAsBytes();
        } catch (e) {
          pickError = '$e';
        }
      }
    });
    if (!mounted) return;
    if (pickError != null) {
      _toast(tr('Could not pick a photo: {0}', [pickError!]));
      return;
    }
    if (pickedBytes != null) {
      await _startCrop(pickedBytes!);
    }
  }

  Future<void> _startCrop(Uint8List bytes) async {
    final cropped = await Navigator.of(context).push<Uint8List>(
      MaterialPageRoute(
        builder: (_) => ProfilePhotoCropPage(imageBytes: bytes),
      ),
    );
    if (cropped == null) return;
    await ref.read(profileProvider.notifier).setPhoto(cropped);
    if (mounted) {
      HapticFeedback.mediumImpact();
      _toast(tr('Profile photo updated.'));
    }
  }

  void _viewPhoto() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const ProfilePhotoViewPage(),
      ),
    );
  }

  Future<void> _confirmRemovePhoto() async {
    final confirmed = await confirm(context, tr('Remove profile photo?'));
    if (!confirmed || !mounted) return;
    await ref.read(profileProvider.notifier).setPhoto(null);
    if (!mounted) return;
    HapticFeedback.lightImpact();
    _toast(tr('Profile photo removed.'));
  }

  void _showPhotoBottomSheet(BuildContext context) {
    final hasPhoto = ref.read(profileProvider).photo != null;
    final theme = Theme.of(context);

    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        tr('Profile Photo'),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (hasPhoto)
                      IconButton(
                        icon: const Icon(
                          LucideIcons.trash2,
                          color: Colors.redAccent,
                        ),
                        tooltip: tr('Remove photo'),
                        onPressed: () {
                          Navigator.of(sheetCtx).pop();
                          _confirmRemovePhoto();
                        },
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _PhotoActionItem(
                      icon: LucideIcons.camera,
                      label: tr('Camera'),
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        _pickPhoto(ImageSource.camera);
                      },
                    ),
                    _PhotoActionItem(
                      icon: LucideIcons.image,
                      label: tr('Gallery'),
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        _pickPhoto(ImageSource.gallery);
                      },
                    ),
                    if (hasPhoto)
                      _PhotoActionItem(
                        icon: LucideIcons.eye,
                        label: tr('View Photo'),
                        onTap: () {
                          Navigator.of(sheetCtx).pop();
                          _viewPhoto();
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ref
          .read(profileProvider.notifier)
          .setNickname(_nicknameController.text);
      if (!mounted) return;
      HapticFeedback.lightImpact();
      _toast(tr('Profile saved.'));
      Navigator.pop(context);
    } catch (e) {
      if (mounted) _toast(tr('Failed to save profile: {0}', [e]));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    final user = ref.watch(userProvider).value;
    final username = user?.displayName;
    final displayName = ref.watch(displayNameProvider);
    final hasPhoto = ref.watch(profileProvider.select((s) => s.photo != null));
    final therapies = ref.watch(therapiesProvider).valueOrNull ?? <Therapy>[];
    final prefs = ref.watch(prefsProvider).valueOrNull ?? const Prefs();
    final logs = ref.watch(logsProvider).valueOrNull ?? <DoseLog>[];
    final theme = Theme.of(context);
    final fg = theme.colorScheme.onSurface;

    final takenLogs = logs.where((l) => !l.skipped).toList();
    final starts = [
      ...takenLogs.map((l) => l.at),
      ...therapies.map((t) => t.start),
    ]..sort();
    final journeyLabel = starts.isEmpty
        ? '-'
        : '${daysBetween(starts.first, DateTime.now()).clamp(0, 99999)}d';
    final since30 = DateTime.now().subtract(const Duration(days: 30));
    final scheduledIds = {
      for (final t in therapies)
        if (!t.asNeeded) t.id,
    };
    final taken30 = takenLogs
        .where(
            (l) => l.at.isAfter(since30) && scheduledIds.contains(l.therapyId))
        .length;
    final skipped30 =
        logs.where((l) => l.skipped && l.at.isAfter(since30)).length;
    final missed30 = buildSlots(therapies, logs, prefs, back: 30, ahead: 0)
        .where((s) => s.status == 'overdue')
        .length;
    final total30 = taken30 + skipped30 + missed30;
    final adherenceLabel =
        total30 == 0 ? '-' : '${(taken30 * 100 / total30).round()}%';

    Widget statCell(String value, String label) {
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tabular(TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: tokens.textPrimary,
                )),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w500,
                  color: tokens.textSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final identityColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassHeroCard(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          radius: R.modal,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: tokens.brandLavender.withValues(alpha: 0.28),
                            blurRadius: 28,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                      child: UserAvatar(
                        size: 108,
                        heroTag:
                            widget.enableHero ? 'profile_photo_hero' : null,
                        onTap: () {
                          if (hasPhoto) {
                            _viewPhoto();
                          } else {
                            _showPhotoBottomSheet(context);
                          }
                        },
                      ),
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Material(
                        color: C.peony,
                        shape: const CircleBorder(),
                        elevation: 3,
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => _showPhotoBottomSheet(context),
                          child: Padding(
                            padding: const EdgeInsets.all(9),
                            child: Icon(
                              LucideIcons.camera,
                              size: 19,
                              color: C.mist,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                displayName ?? appName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: display(20, color: tokens.textPrimary),
              ),
              const SizedBox(height: 3),
              Text(
                username != null
                    ? '@$username'
                    : (user?.email ?? tr('Local Account')),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  color: tokens.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: (user != null ? tokens.success : tokens.textSecondary)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(R.pill),
                  border: Border.all(
                    color:
                        (user != null ? tokens.success : tokens.textSecondary)
                            .withValues(alpha: 0.34),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: user != null
                            ? tokens.success
                            : tokens.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      user != null ? tr('Cloud Synced') : tr('Local Account'),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: user != null
                            ? tokens.success
                            : tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  TextButton.icon(
                    onPressed: () => _showPhotoBottomSheet(context),
                    icon: const Icon(LucideIcons.image, size: 17),
                    label: Text(tr('Change photo')),
                  ),
                  if (hasPhoto)
                    TextButton.icon(
                      onPressed: _viewPhoto,
                      icon: const Icon(LucideIcons.eye, size: 17),
                      label: Text(tr('View Photo')),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Divider(color: tokens.border, height: 1),
              const SizedBox(height: 14),
              Row(
                children: [
                  statCell(journeyLabel, tr('Journey')),
                  Container(width: 1, height: 22, color: tokens.border),
                  statCell('${therapies.length}', tr('Therapies')),
                  Container(width: 1, height: 22, color: tokens.border),
                  statCell('${takenLogs.length}', tr('Doses')),
                  Container(width: 1, height: 22, color: tokens.border),
                  statCell(adherenceLabel, tr('Adherence')),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: () {
            HapticFeedback.selectionClick();
            showSheet(context, const CareCardSheet());
          },
          icon: Icon(LucideIcons.heartPulse, size: 18, color: C.rose),
          label: Text(tr('Quick Clinic Care Card')),
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white,
            side: BorderSide(color: C.lavender.withValues(alpha: 0.28)),
            shape: const StadiumBorder(),
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          ),
        ),
      ],
    );

    final detailsColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Identity & Account').toUpperCase(),
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9,
                  color: tokens.textSecondary,
                ),
              ),
              gap(14),
              TextField(
                controller: _nicknameController,
                textCapitalization: TextCapitalization.words,
                maxLength: 30,
                decoration: InputDecoration(
                  labelText: tr('Nickname'),
                  hintText: tr('e.g. Lunaria'),
                  helperText: tr(
                      'Shown in greetings on the Home screen and profile card.'),
                  prefixIcon: const Icon(LucideIcons.badge),
                ),
              ),
              gap(16),
              if (username != null && username.isNotEmpty)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(LucideIcons.atSign, color: C.peony),
                  title: Text('@$username',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(tr('Account username')),
                ),
              if (user?.email != null)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(LucideIcons.mail, color: C.peony),
                  title: Text(user!.email!,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(tr('Registered email')),
                ),
              gap(8),
              Text(
                tr('Your email is used for login authentication and cannot be changed.'),
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: fg.withValues(alpha: 0.6)),
              ),
              gap(18),
              SizedBox(
                width: double.infinity,
                child: pillButton(
                  _saving ? '...' : tr('Save Profile'),
                  _saving ? () {} : _save,
                  icon: LucideIcons.circleCheck,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        AppCard(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Account Privacy & Backup').toUpperCase(),
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9,
                  color: tokens.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              ValueListenableBuilder<AppLockState>(
                valueListenable: Lock.instance.state,
                builder: (context, lockState, _) {
                  final active = lockState.enabled;
                  final accent =
                      active ? tokens.brandLavender : tokens.textSecondary;
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(LucideIcons.shieldCheck, color: accent),
                    title: Text(
                      tr('PIN & Biometric Lock'),
                      style: const TextStyle(
                          fontSize: 13.5, fontWeight: FontWeight.w600),
                    ),
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(R.pill),
                        border:
                            Border.all(color: accent.withValues(alpha: 0.34)),
                      ),
                      child: Text(
                        active ? tr('Active') : tr('Manage'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                            builder: (_) => const SecurityPage()),
                      );
                    },
                  );
                },
              ),
              Divider(color: tokens.border.withValues(alpha: 0.65), height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(LucideIcons.cloud, color: tokens.powderBlue),
                title: Text(
                  tr('Backup & Data Export'),
                  style: const TextStyle(
                      fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
                trailing: Icon(
                  LucideIcons.chevronRight,
                  size: 16,
                  color: tokens.textSecondary,
                ),
                onTap: () {
                  HapticFeedback.selectionClick();
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const DataPage()),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );

    return Scaffold(
      appBar: glassAppBar(
        context,
        title: Text(tr('Profile'), style: display(22)),
        centerTitle: true,
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: context.pagePadding(top: 18, bottom: 32),
        children: [
          AdaptivePageFrame(
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth >= kSplitMinWidth) {
                  return AdaptiveSplitView(
                    primaryFlex: 5,
                    secondaryFlex: 7,
                    primary: CalmReveal(delayMs: 0, child: identityColumn),
                    secondary: CalmReveal(delayMs: 30, child: detailsColumn),
                  );
                }
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        CalmReveal(delayMs: 0, child: identityColumn),
                        const SizedBox(height: 16),
                        CalmReveal(delayMs: 30, child: detailsColumn),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
      ),
    );
  }
}

/// Item aksi foto bergaya bundar.
class _PhotoActionItem extends StatelessWidget {
  const _PhotoActionItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.2),
                ),
              ),
              child: Icon(icon, color: C.peony, size: 26),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Halaman sesi Crop / Potong Foto Profil interaktif.
/// Memungkinkan pengguna menggeser, memperbesar (zoom), dan memutar foto dalam lingkaran viewfinder.
class ProfilePhotoCropPage extends StatefulWidget {
  const ProfilePhotoCropPage({super.key, required this.imageBytes});

  final Uint8List imageBytes;

  @override
  State<ProfilePhotoCropPage> createState() => _ProfilePhotoCropPageState();
}

class _ProfilePhotoCropPageState extends State<ProfilePhotoCropPage> {
  final TransformationController _transformController =
      TransformationController();
  ui.Image? _rawImage;
  bool _isLoading = true;
  bool _isSaving = false;
  int _quarterTurns = 0;

  @override
  void initState() {
    super.initState();
    _loadImage();
  }

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  Future<void> _loadImage() async {
    try {
      final codec = await ui.instantiateImageCodec(widget.imageBytes);
      final frame = await codec.getNextFrame();
      if (mounted) {
        setState(() {
          _rawImage = frame.image;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) Navigator.of(context).pop();
    }
  }

  void _rotate() {
    HapticFeedback.lightImpact();
    setState(() {
      _quarterTurns = (_quarterTurns + 1) % 4;
      _transformController.value = Matrix4.identity();
    });
  }

  void _reset() {
    HapticFeedback.lightImpact();
    setState(() {
      _quarterTurns = 0;
      _transformController.value = Matrix4.identity();
    });
  }

  Future<void> _cropAndSave(double cropSize) async {
    if (_rawImage == null || _isSaving) return;
    setState(() => _isSaving = true);

    try {
      const targetSize = 512.0;
      final recorder = ui.PictureRecorder();
      final canvas =
          Canvas(recorder, const Rect.fromLTWH(0, 0, targetSize, targetSize));

      final scaleFactor = targetSize / cropSize;
      canvas.scale(scaleFactor, scaleFactor);
      canvas.transform(_transformController.value.storage);

      final rawW = _rawImage!.width.toDouble();
      final rawH = _rawImage!.height.toDouble();
      final isRotated = _quarterTurns % 2 == 1;
      final effW = isRotated ? rawH : rawW;
      final effH = isRotated ? rawW : rawH;

      final fitScale = min(cropSize / effW, cropSize / effH);
      final drawW = effW * fitScale;
      final drawH = effH * fitScale;
      final dx = (cropSize - drawW) / 2;
      final dy = (cropSize - drawH) / 2;

      canvas.save();
      canvas.translate(dx + drawW / 2, dy + drawH / 2);
      canvas.rotate(_quarterTurns * pi / 2);
      canvas.translate(-rawW * fitScale / 2, -rawH * fitScale / 2);
      canvas.drawImageRect(
        _rawImage!,
        Rect.fromLTWH(0, 0, rawW, rawH),
        Rect.fromLTWH(0, 0, rawW * fitScale, rawH * fitScale),
        Paint()..filterQuality = FilterQuality.high,
      );
      canvas.restore();

      final picture = recorder.endRecording();
      final croppedImg =
          await picture.toImage(targetSize.toInt(), targetSize.toInt());
      final byteData =
          await croppedImg.toByteData(format: ui.ImageByteFormat.png);

      if (byteData != null && mounted) {
        Navigator.of(context).pop(byteData.buffer.asUint8List());
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('Could not pick a photo: {0}', [e]))),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: BackButton(
          color: Colors.white,
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          tr('Crop Photo'),
          style:
              TextStyle(color: C.mist, fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: Icon(LucideIcons.refreshCw, color: C.mist),
            tooltip: tr('Reset'),
            onPressed: _reset,
          ),
          IconButton(
            icon: Icon(LucideIcons.rotateCw, color: C.mist),
            tooltip: tr('Rotate'),
            onPressed: _rotate,
          ),
        ],
      ),
      body: _isLoading
          ? Center(
              child: LuneraShapeMorph(
                label: tr('Preparing your photo...'),
              ),
            )
          : LayoutBuilder(
              builder: (context, constraints) {
                final maxDim =
                    min(constraints.maxWidth - 32, constraints.maxHeight - 120);
                final cropSize = maxDim.clamp(240.0, 360.0);

                final rawW = _rawImage!.width.toDouble();
                final rawH = _rawImage!.height.toDouble();
                final isRotated = _quarterTurns % 2 == 1;
                final effW = isRotated ? rawH : rawW;
                final effH = isRotated ? rawW : rawH;

                final fitScale = min(cropSize / effW, cropSize / effH);
                final drawW = effW * fitScale;
                final drawH = effH * fitScale;

                return Column(
                  children: [
                    Expanded(
                      child: Center(
                        child: SizedBox(
                          width: cropSize,
                          height: cropSize,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              ClipRect(
                                child: InteractiveViewer(
                                  transformationController:
                                      _transformController,
                                  minScale: 0.8,
                                  maxScale: 4.0,
                                  boundaryMargin:
                                      EdgeInsets.all(cropSize * 0.8),
                                  child: SizedBox(
                                    width: cropSize,
                                    height: cropSize,
                                    child: Center(
                                      child: RotatedBox(
                                        quarterTurns: _quarterTurns,
                                        child: SizedBox(
                                          width: isRotated ? drawH : drawW,
                                          height: isRotated ? drawW : drawH,
                                          child: Image.memory(
                                            widget.imageBytes,
                                            fit: BoxFit.fill,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              IgnorePointer(
                                child: CustomPaint(
                                  size: Size(cropSize, cropSize),
                                  painter: const _WhatsAppCropOverlayPainter(),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                        child: Row(
                          children: [
                            Flexible(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white70,
                                  side: const BorderSide(color: Colors.white24),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 12),
                                ),
                                onPressed: () => Navigator.of(context).pop(),
                                child: Text(
                                  tr('Cancel'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              icon: Icon(LucideIcons.rotateCw,
                                  color: C.mist),
                              tooltip: tr('Rotate'),
                              onPressed: _rotate,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: C.cloudWhite,
                                  foregroundColor: C.obsidianInk,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 12),
                                ),
                                onPressed: _isSaving
                                    ? null
                                    : () => _cropAndSave(cropSize),
                                icon: _isSaving
                                    ? LuneraProgressRing(
                                        size: 16,
                                        strokeWidth: 2,
                                        color: C.mist,
                                      )
                                    : const Icon(LucideIcons.check, size: 18),
                                label: Text(
                                  tr('Done'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }
}

/// Overlay masker pemotong lingkaran bergaya WhatsApp.
class _WhatsAppCropOverlayPainter extends CustomPainter {
  const _WhatsAppCropOverlayPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final radius = size.width / 2;
    final center = Offset(size.width / 2, size.height / 2);

    // 1. Lapisan gelap di luar lingkaran
    final overlayPath = Path()
      ..addRect(rect)
      ..addOval(Rect.fromCircle(center: center, radius: radius))
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(
      overlayPath,
      Paint()..color = Colors.black.withValues(alpha: 0.65),
    );

    // 2. Garis lingkaran putih
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = C.mist.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    // 3. Garis pandu grid rule-of-thirds di dalam lingkaran
    canvas.save();
    canvas.clipPath(
        Path()..addOval(Rect.fromCircle(center: center, radius: radius)));
    final gridPaint = Paint()
      ..color = C.mist.withValues(alpha: 0.22)
      ..strokeWidth = 0.8
      ..style = PaintingStyle.stroke;
    final step = size.width / 3;
    canvas.drawLine(Offset(step, 0), Offset(step, size.height), gridPaint);
    canvas.drawLine(
        Offset(step * 2, 0), Offset(step * 2, size.height), gridPaint);
    canvas.drawLine(Offset(0, step), Offset(size.width, step), gridPaint);
    canvas.drawLine(
        Offset(0, step * 2), Offset(size.width, step * 2), gridPaint);
    canvas.restore();

    // 4. Bracket sudut bingkai foto (gaya WhatsApp)
    final cornerPaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 3.0
      ..style = PaintingStyle.stroke;
    const cornerLen = 18.0;

    // Kiri-atas
    canvas.drawPath(
      Path()
        ..moveTo(0, cornerLen)
        ..lineTo(0, 0)
        ..lineTo(cornerLen, 0),
      cornerPaint,
    );
    // Kanan-atas
    canvas.drawPath(
      Path()
        ..moveTo(size.width - cornerLen, 0)
        ..lineTo(size.width, 0)
        ..lineTo(size.width, cornerLen),
      cornerPaint,
    );
    // Kiri-bawah
    canvas.drawPath(
      Path()
        ..moveTo(0, size.height - cornerLen)
        ..lineTo(0, size.height)
        ..lineTo(cornerLen, size.height),
      cornerPaint,
    );
    // Kanan-bawah
    canvas.drawPath(
      Path()
        ..moveTo(size.width - cornerLen, size.height)
        ..lineTo(size.width, size.height)
        ..lineTo(size.width, size.height - cornerLen),
      cornerPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Halaman penampil foto profil layar penuh dengan zoom & pan interaktif.
class ProfilePhotoViewPage extends ConsumerWidget {
  const ProfilePhotoViewPage({super.key});

  Future<void> _pickAndCrop(
      BuildContext context, WidgetRef ref, ImageSource source) async {
    Uint8List? pickedBytes;
    String? pickError;
    await Lock.instance.suppressLockDuring(() async {
      try {
        final picker = ImagePicker();
        final picked = await picker.pickImage(
          source: source,
          maxWidth: 1600,
          maxHeight: 1600,
          imageQuality: 90,
        );
        if (picked == null) return;
        try {
          pickedBytes = await picked.readAsBytes();
        } finally {
          if (!kIsWeb && picked.path.trim().isNotEmpty) {
            try {
              final f = File(picked.path);
              if (await f.exists()) await f.delete();
            } catch (_) {}
          }
        }
      } catch (_) {
        try {
          const typeGroup = XTypeGroup(
              label: 'images', extensions: ['jpg', 'png', 'jpeg', 'webp']);
          final file = await openFile(acceptedTypeGroups: [typeGroup]);
          if (file == null) return;
          pickedBytes = await file.readAsBytes();
        } catch (e) {
          pickError = '$e';
        }
      }
    });
    if (!context.mounted) return;
    if (pickError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Could not pick a photo: {0}', [pickError!]))),
      );
      return;
    }
    if (pickedBytes == null) return;

    final cropped = await Navigator.of(context).push<Uint8List>(
      MaterialPageRoute(
        builder: (_) => ProfilePhotoCropPage(imageBytes: pickedBytes!),
      ),
    );
    if (cropped == null) return;
    await ref.read(profileProvider.notifier).setPhoto(cropped);
    if (context.mounted) {
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Profile photo updated.'))),
      );
    }
  }

  Future<void> _confirmRemove(BuildContext context, WidgetRef ref) async {
    final confirmed = await confirm(context, tr('Remove profile photo?'));
    if (!confirmed || !context.mounted) return;
    await ref.read(profileProvider.notifier).setPhoto(null);
    if (!context.mounted) return;
    HapticFeedback.lightImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(tr('Profile photo removed.'))),
    );
  }

  void _showPicker(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        final sheetTheme = Theme.of(sheetCtx);
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color:
                      sheetTheme.colorScheme.onSurface.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        tr('Change photo'),
                        style: sheetTheme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _PhotoActionItem(
                      icon: LucideIcons.camera,
                      label: tr('Camera'),
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        _pickAndCrop(context, ref, ImageSource.camera);
                      },
                    ),
                    _PhotoActionItem(
                      icon: LucideIcons.image,
                      label: tr('Gallery'),
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        _pickAndCrop(context, ref, ImageSource.gallery);
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    final photo = profile.photo;
    final name = ref.watch(displayNameProvider) ?? tr('Profile Photo');

    // Jika foto dihapus saat di viewer, otomatis kembali.
    if (photo == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted && Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
      });
      return const Scaffold(backgroundColor: Colors.black);
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: BackButton(
          color: Colors.white,
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          name,
          style:
              TextStyle(color: C.mist, fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: Icon(LucideIcons.pencil, color: C.mist),
            tooltip: tr('Change photo'),
            onPressed: () => _showPicker(context, ref),
          ),
          IconButton(
            icon: Icon(LucideIcons.trash2, color: C.mist),
            tooltip: tr('Remove photo'),
            onPressed: () => _confirmRemove(context, ref),
          ),
        ],
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 0.5,
          maxScale: 4.0,
          clipBehavior: Clip.none,
          child: Hero(
            tag: 'profile_photo_hero',
            child: Image.memory(
              photo,
              fit: BoxFit.contain,
            ),
          ),
        ),
      ),
    );
  }
}
