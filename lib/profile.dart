import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'repo.dart';
import 'theme.dart';

/// Keadaan profil pengguna: nama panggilan dan foto profil.
class ProfileState {
  const ProfileState({this.nickname, this.photo, this.photoImage});

  factory ProfileState.withImage({String? nickname, Uint8List? photo}) =>
      ProfileState(
        nickname: nickname,
        photo: photo,
        photoImage: photo == null ? null : MemoryImage(photo),
      );

  final String? nickname;
  final Uint8List? photo;
  final MemoryImage? photoImage;

  MemoryImage? get effectiveImage =>
      photoImage ?? (photo == null ? null : MemoryImage(photo!));
}

/// Di-override di ProviderScope pada main.dart dengan instance SharedPreferences.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError(
      'sharedPreferencesProvider must be overridden in ProviderScope'),
);

/// Pengontrol profil (nickname & foto profil) yang disimpan secara lokal
/// dengan SharedPreferences dan disinkronkan secara aman ke Cloud Firestore.
class ProfileController extends Notifier<ProfileState> {
  static const _timeout = Duration(seconds: 15);

  /// Bersihkan data profil lokal (nama panggilan & foto) untuk [uid] saat keluar akun.
  static Future<void> clearLocal([String? uid, SharedPreferences? prefs]) async {
    final targetUid = uid;
    if (targetUid == null || targetUid.isEmpty) return;
    final p = prefs ?? await SharedPreferences.getInstance();
    await p.remove('nickname_$targetUid');
    await p.remove('photo_$targetUid');
    await p.remove('profile_updated_$targetUid');
  }

  String _nickKey(String uid) => 'nickname_$uid';
  String _photoKey(String uid) => 'photo_$uid';
  String _updatedKey(String uid) => 'profile_updated_$uid';

  @override
  ProfileState build() {
    final user = ref.watch(userProvider).value;
    if (user == null) return const ProfileState();

    final p = ref.watch(sharedPreferencesProvider);
    final b64 = p.getString(_photoKey(user.uid));

    // Sinkronkan dari awan di latar belakang jika ada data yang lebih baru
    Future.microtask(() => restoreFromCloud(user.uid));

    return ProfileState.withImage(
      nickname: p.getString(_nickKey(user.uid)),
      photo: b64 == null ? null : base64Decode(b64),
    );
  }

  String? get _uid => ref.read(userProvider).value?.uid;

  /// Perbarui nama panggilan (nickname)
  Future<void> setNickname(String value) async {
    final uid = _uid;
    if (uid == null) return;
    final p = ref.read(sharedPreferencesProvider);
    final nick = value.trim();
    if (nick.isEmpty) {
      await p.remove(_nickKey(uid));
    } else {
      await p.setString(_nickKey(uid), nick);
    }
    await p.setInt(_updatedKey(uid), DateTime.now().millisecondsSinceEpoch);
    state = ProfileState.withImage(
        nickname: nick.isEmpty ? null : nick, photo: state.photo);
    await uploadToCloud(uid);
  }

  /// Perbarui foto profil (null untuk menghapus)
  Future<void> setPhoto(Uint8List? bytes) async {
    final uid = _uid;
    if (uid == null) return;
    final p = ref.read(sharedPreferencesProvider);
    if (bytes == null) {
      await p.remove(_photoKey(uid));
    } else {
      await p.setString(_photoKey(uid), base64Encode(bytes));
    }
    await p.setInt(_updatedKey(uid), DateTime.now().millisecondsSinceEpoch);
    state = ProfileState.withImage(nickname: state.nickname, photo: bytes);
    await uploadToCloud(uid);
  }

  DocumentReference<Map<String, dynamic>> _doc(String uid) =>
      FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('meta')
          .doc('profile');

  /// Unggah profil ke cloud Firestore
  Future<void> uploadToCloud(String uid) async {
    final doc = _doc(uid);
    final p = ref.read(sharedPreferencesProvider);
    final payload = {
      'nickname': p.getString(_nickKey(uid)),
      'photo': p.getString(_photoKey(uid)),
      'updatedAt': p.getInt(_updatedKey(uid)) ?? 0,
    };
    await Repo.trackWrite(
      () => doc.set(payload),
      verifyQueued: () => Repo.hasPendingWritesForDocs([doc]),
      timeout: _timeout,
    );
  }

  /// Pulihkan profil dari cloud jika ada versi yang lebih baru
  Future<void> restoreFromCloud(String uid) async {
    try {
      final snap = await _doc(uid).get().timeout(_timeout);
      final data = snap.data();
      if (data == null) return;
      final p = ref.read(sharedPreferencesProvider);
      final remoteAt = (data['updatedAt'] as num?)?.toInt() ?? 0;
      final localAt = p.getInt(_updatedKey(uid)) ?? 0;
      if (remoteAt <= localAt) return;

      final nick = data['nickname'] as String?;
      final photo = data['photo'] as String?;
      if (nick == null) {
        await p.remove(_nickKey(uid));
      } else {
        await p.setString(_nickKey(uid), nick);
      }
      if (photo == null) {
        await p.remove(_photoKey(uid));
      } else {
        await p.setString(_photoKey(uid), photo);
      }
      await p.setInt(_updatedKey(uid), remoteAt);
      state = ProfileState.withImage(
        nickname: nick,
        photo: photo == null ? null : base64Decode(photo),
      );
    } catch (_) {}
  }
}

final profileProvider =
    NotifierProvider<ProfileController, ProfileState>(ProfileController.new);

/// Nama tampilan utama: Nickname jika ada, lalu Username, lalu awalan email.
final displayNameProvider = Provider<String?>((ref) {
  final nick = ref.watch(profileProvider).nickname?.trim();
  if (nick != null && nick.isNotEmpty) return nick;
  final user = ref.watch(userProvider).value;
  final name = user?.displayName?.trim();
  if (name != null && name.isNotEmpty) return name;
  final email = user?.email ?? '';
  final local = email.split('@').first;
  if (local.isEmpty) return null;
  return local[0].toUpperCase() + local.substring(1);
});

/// User avatar widget with Gentle Living lavender-blue soft ring and photo or initial fallback.
class UserAvatar extends ConsumerWidget {
  const UserAvatar({
    super.key,
    this.size = 48,
    this.onTap,
    this.heroTag,
    this.showFrame = true,
  });

  final double size;
  final VoidCallback? onTap;
  final String? heroTag;
  final bool showFrame;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.lunera;
    final photoImage =
        ref.watch(profileProvider.select((s) => s.effectiveImage));
    final name = ref.watch(displayNameProvider) ?? appName;
    final initial = (name.isEmpty
            ? appName.substring(0, 1)
            : String.fromCharCode(name.runes.first))
        .toUpperCase();

    Widget avatar = CircleAvatar(
      radius: size / 2,
      backgroundColor: tokens.primary,
      backgroundImage: photoImage,
      child: photoImage == null
          ? Text(
              initial,
              style: display(size * 0.42,
                  color: Colors.white, weight: FontWeight.w700),
            )
          : null,
    );

    if (showFrame) {
      avatar = Container(
        width: size + 6,
        height: size + 6,
        padding: const EdgeInsets.all(2.5),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [tokens.brandLavender, tokens.powderBlue],
          ),
          boxShadow: [
            BoxShadow(
              color: tokens.primary.withValues(alpha: tokens.isDark ? 0.24 : 0.16),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Container(
          padding: const EdgeInsets.all(1.5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: tokens.surface,
          ),
          child: avatar,
        ),
      );
    }

    if (heroTag != null) {
      avatar = Hero(tag: heroTag!, child: avatar);
    }

    if (onTap == null) return avatar;
    return Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      clipBehavior: Clip.none,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () {
          HapticFeedback.lightImpact();
          onTap!();
        },
        child: avatar,
      ),
    );
  }
}
