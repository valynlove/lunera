import 'dart:async';

import 'package:flutter/foundation.dart'
    show Uint8List, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../companion_chat.dart';
import '../../companion_chat_controller.dart';
import '../../l10n.dart';
import '../../lock.dart';
import '../../models.dart';
import '../../repo.dart';
import '../../theme.dart';
import '../companion_avatar.dart';
import '../loaders.dart';

/// Moonlight Chat: a calm, empathetic AI companion space for venting or casual discussion.
/// Powered by Gemini AI with offline-first local history, cross-device photo sync,
/// and discreet reply notifications when the user steps away.
class CompanionChatPage extends StatefulWidget {
  const CompanionChatPage({
    super.key,
    this.initialMode = ChatMode.listen,
    this.initialSessionId,
    this.service,
    this.controller,
    this.photoPicker,
    this.onSaveJournal,
  });

  final ChatMode initialMode;
  final String? initialSessionId;
  final CompanionChatService? service;
  final CompanionChatController? controller;
  final Future<Uint8List?> Function(ImageSource source)? photoPicker;
  final Future<void> Function(JournalEntry entry)? onSaveJournal;

  @override
  State<CompanionChatPage> createState() => _CompanionChatPageState();
}

class _CompanionChatPageState extends State<CompanionChatPage> {
  late final CompanionChatService _service;
  late final CompanionChatController _controller;
  final TextEditingController _inputCtrl = TextEditingController();
  late final FocusNode _inputFocus;
  final ScrollController _scrollCtrl = ScrollController();

  Repo? _repo;
  StreamSubscription<List<ChatSessionRecord>>? _remoteSub;
  StreamSubscription<CompanionProfile?>? _profileSub;

  List<ChatSessionRecord> _sessions = const [];
  late ChatSessionRecord _active;
  CompanionProfile _profile = const CompanionProfile();
  int _bondPats = 0;
  bool _loading = true;
  bool _privacyDismissed = false;
  bool _enterToSend = false;
  bool _preparingPhoto = false;
  ChatImageAttachment? _pendingPhoto;
  String? _lastSyncedCompletedId;

  bool get _sending => _controller.isSending;
  bool get _sendingActive => _controller.isSendingFor(_active.id);
  String get _streamingText =>
      _sendingActive ? _controller.streamingText : '';
  String? get _errorBanner =>
      _controller.errorSessionId == _active.id ? _controller.errorBanner : null;
  String? get _errorDetail =>
      _controller.errorSessionId == _active.id ? _controller.errorDetail : null;
  String? get _retryPrompt =>
      _controller.errorSessionId == _active.id ? _controller.retryPrompt : null;
  ChatImageAttachment? get _retryImage =>
      _controller.errorSessionId == _active.id ? _controller.retryImage : null;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? CompanionChatService();
    _controller = widget.controller ?? CompanionChatController.instance;
    _inputFocus = FocusNode(onKeyEvent: _handleInputKeyEvent);
    _active = _createEmptySession(widget.initialMode);
    _controller.attachChatPage();
    _controller.addListener(_onControllerChanged);
    _bootstrap();
  }

  KeyEventResult _handleInputKeyEvent(FocusNode node, KeyEvent event) {
    if (!_enterToSend) return KeyEventResult.ignored;
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final isEnter = key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter;
    if (!isEnter) return KeyEventResult.ignored;
    if (HardwareKeyboard.instance.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    if (!_sending && !_preparingPhoto) {
      unawaited(_sendMessage());
    }
    return KeyEventResult.handled;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final repo = maybeRepoFrom(context);
    if (identical(repo, _repo)) return;
    _repo = repo;
    _remoteSub?.cancel();
    _remoteSub = repo?.companionChats().listen(_onRemoteSessions);
    _profileSub?.cancel();
    _profileSub = repo?.companionProfile().listen(_onRemoteProfile);
    _loadLocalForUid(repo?.uid);
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _controller.detachChatPage();
    _remoteSub?.cancel();
    _profileSub?.cancel();
    _inputCtrl.dispose();
    _inputFocus.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final inFlight = _controller.inFlightSession;
    final completed = _controller.lastCompletedSession;

    setState(() {
      if (inFlight != null && inFlight.id == _active.id) {
        if (inFlight.messages.length >= _active.messages.length) {
          _active = inFlight;
        }
      }
      if (completed != null) {
        final key = '${completed.id}:${completed.messages.length}';
        if (completed.id == _active.id &&
            completed.messages.length >= _active.messages.length) {
          _active = completed;
        }
        if (_lastSyncedCompletedId != key) {
          _lastSyncedCompletedId = key;
          unawaited(_refreshLocalSessionsList());
        }
      }
    });

    if (_sendingActive ||
        (completed != null && completed.id == _active.id)) {
      _scrollToBottom(immediate: _streamingText.isNotEmpty);
    }
  }

  Future<void> _refreshLocalSessionsList() async {
    final loaded = await CompanionChatStore.loadSessions(uid: _repo?.uid);
    final pats = await CompanionProfileStore.loadBondPats();
    if (!mounted) return;
    setState(() {
      _sessions = loaded;
      _bondPats = pats;
    });
  }

  ChatSessionRecord _createEmptySession(ChatMode mode) {
    final now = DateTime.now();
    return ChatSessionRecord(
      id: ChatSessionRecord.generateSessionId(),
      title: '',
      mode: mode,
      createdAt: now,
      updatedAt: now,
      messages: const [],
    );
  }

  Future<void> _bootstrap() async {
    final dismissed = await CompanionChatStore.isPrivacyNoticeDismissed();
    final enterToSend = await CompanionChatStore.isEnterToSendEnabled();
    final pats = await CompanionProfileStore.loadBondPats();
    if (!mounted) return;
    setState(() {
      _privacyDismissed = dismissed;
      _enterToSend = enterToSend;
      _bondPats = pats;
    });
    await _loadLocalForUid(_repo?.uid);
  }

  Future<void> _setEnterToSend(bool enabled) async {
    HapticFeedback.selectionClick();
    setState(() => _enterToSend = enabled);
    await CompanionChatStore.setEnterToSendEnabled(enabled);
  }

  bool get _canSaveJournal => _repo != null || widget.onSaveJournal != null;

  Future<void> _saveJournalEntry(JournalEntry entry) async {
    if (widget.onSaveJournal != null) {
      await widget.onSaveJournal!(entry);
      return;
    }
    await _repo?.addJournal(entry);
  }

  Future<bool> _openJournalSummaryPreviewSheet(
    ChatSessionRecord target,
  ) async {
    final saved = await showSheet<bool>(
      context,
      _JournalSummaryPreviewSheet(
        session: target,
        service: _service,
        onSaveAndDelete: (entry) async {
          await _saveJournalEntry(entry);
          await _deleteSession(target);
        },
      ),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('Saved summary to Journal and deleted conversation.')),
        ),
      );
      return true;
    }
    return false;
  }

  Future<void> _loadLocalForUid(String? uid) async {
    final loaded = await CompanionChatStore.loadSessions(uid: uid);
    final profile = await CompanionProfileStore.loadProfile(uid: uid);
    if (!mounted) return;
    setState(() {
      _sessions = loaded;
      _profile = profile;
      if (_loading) {
        final requestedId = widget.initialSessionId?.trim();
        final inFlight = _controller.inFlightSession;
        if (requestedId != null && requestedId.isNotEmpty) {
          if (inFlight != null && inFlight.id == requestedId) {
            _active = inFlight;
          } else {
            final match = loaded.where((s) => s.id == requestedId);
            if (match.isNotEmpty) {
              _active = match.first;
            } else if (loaded.isNotEmpty) {
              _active = loaded.first;
            }
          }
        } else if (inFlight != null) {
          _active = inFlight;
        } else if (loaded.isNotEmpty && _active.messages.isEmpty) {
          _active = loaded.first;
        }
        _loading = false;
      }
    });
    _scrollToBottom();
  }

  Future<void> _onRemoteSessions(List<ChatSessionRecord> remote) async {
    final repo = _repo;
    if (repo == null) return;
    try {
      final merged = await CompanionChatStore.reconcileWithRemote(
        remote,
        uid: repo.uid,
        uploadMissing: repo.saveCompanionChat,
      );
      if (!mounted) return;
      setState(() {
        _sessions = merged;
        final matching = merged.where((s) => s.id == _active.id);
        if (matching.isNotEmpty && !_sendingActive) {
          final updated = matching.first;
          if (updated.updatedAt.isAfter(_active.updatedAt) ||
              updated.messages.length > _active.messages.length) {
            _active = updated;
          }
        } else if (_active.messages.isEmpty && merged.isNotEmpty && !_sending) {
          final requestedId = widget.initialSessionId?.trim();
          final target = (requestedId != null && requestedId.isNotEmpty)
              ? merged.where((s) => s.id == requestedId).firstOrNull
              : null;
          _active = target ?? merged.first;
        }
      });
    } catch (_) {
      // Keep local sessions when offline or transient error occurs.
    }
  }

  Future<void> _onRemoteProfile(CompanionProfile? remote) async {
    final repo = _repo;
    if (repo == null) return;
    try {
      final merged = await CompanionProfileStore.reconcileWithRemote(
        remote,
        uid: repo.uid,
        uploadLocal: repo.saveCompanionProfile,
      );
      if (!mounted) return;
      setState(() => _profile = merged);
    } catch (_) {}
  }

  Future<void> _saveProfile(CompanionProfile updated) async {
    final clean = await CompanionProfileStore.saveProfile(
      updated.copyWith(updatedAt: DateTime.now()),
      uid: _repo?.uid,
    );
    if (mounted) {
      setState(() => _profile = clean);
    }
    try {
      await _repo?.saveCompanionProfile(clean);
    } catch (_) {}
  }

  Future<void> _openProfileSheet({bool autoSuggest = false}) async {
    HapticFeedback.selectionClick();
    await showSheet<void>(
      context,
      _CompanionProfileSheet(
        profile: _profile,
        bond: companionChatBondInfo(_bondPats),
        activeSession: _active,
        service: _service,
        autoSuggest: autoSuggest,
        onSave: _saveProfile,
      ),
    );
  }

  Future<void> _deleteSession(ChatSessionRecord target) async {
    HapticFeedback.mediumImpact();
    final imageIds = target.imageIds;
    final remaining = await CompanionChatStore.deleteSession(
      target.id,
      uid: _repo?.uid,
    );
    await CompanionChatMediaStore.deleteLocal(imageIds, uid: _repo?.uid);
    try {
      await _repo?.deleteCompanionChat(target.id);
      await _repo?.deleteCompanionChatMedia(imageIds);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _sessions = remaining;
      if (_active.id == target.id) {
        _active = remaining.isNotEmpty
            ? remaining.first
            : _createEmptySession(_active.mode);
      }
    });
  }

  void _startNewChat([ChatMode? mode]) {
    if (_sending) return;
    HapticFeedback.selectionClick();
    _controller.clearError();
    setState(() {
      _active = _createEmptySession(mode ?? ChatMode.listen);
      _pendingPhoto = null;
    });
  }

  void _dismissPrivacyBanner() {
    HapticFeedback.selectionClick();
    setState(() => _privacyDismissed = true);
    unawaited(CompanionChatStore.setPrivacyNoticeDismissed(true));
  }

  void _scrollToBottom({bool immediate = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollCtrl.hasClients) return;
      final target = _scrollCtrl.position.maxScrollExtent;
      if (immediate) {
        _scrollCtrl.jumpTo(target);
      } else {
        _scrollCtrl.animateTo(
          target,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  bool get _supportsCamera =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> _openPhotoSourceSheet() async {
    if (_sending || _preparingPhoto) return;
    HapticFeedback.selectionClick();
    if (!_supportsCamera) {
      await _pickAndCompressPhoto(ImageSource.gallery);
      return;
    }

    final tokens = context.lunera;
    final source = await showSheet<ImageSource>(
      context,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(LucideIcons.imagePlus,
                  size: 18, color: tokens.brandLavender),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tr('Attach a photo'),
                  style: display(19, color: tokens.textPrimary),
                ),
              ),
            ],
          ),
          gap(6),
          Text(
            tr('EXIF metadata (like GPS) is stripped automatically. Photos sync privately to your account and are deleted if you delete this chat.'),
            style: TextStyle(
              fontSize: 12,
              height: 1.45,
              color: tokens.textSecondary,
            ),
          ),
          gap(14),
          ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: tokens.border),
            ),
            tileColor: tokens.surface,
            leading: Icon(LucideIcons.camera, color: tokens.brandLavender),
            title: Text(tr('Take a photo')),
            subtitle: Text(
              tr('Share a selfie or moment from your camera'),
              style: TextStyle(fontSize: 12, color: tokens.textSecondary),
            ),
            onTap: () => Navigator.pop(context, ImageSource.camera),
          ),
          gap(8),
          ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: tokens.border),
            ),
            tileColor: tokens.surface,
            leading: Icon(LucideIcons.image, color: tokens.powderBlue),
            title: Text(tr('Choose from gallery')),
            subtitle: Text(
              tr('Pick a photo from your device'),
              style: TextStyle(fontSize: 12, color: tokens.textSecondary),
            ),
            onTap: () => Navigator.pop(context, ImageSource.gallery),
          ),
        ],
      ),
    );
    if (source == null || !mounted) return;
    await _pickAndCompressPhoto(source);
  }

  Future<void> _pickAndCompressPhoto(ImageSource source) async {
    Uint8List? rawBytes;
    String? fileName;

    try {
      if (widget.photoPicker != null) {
        rawBytes = await widget.photoPicker!(source);
        fileName = 'photo.jpg';
      } else {
        final picked = await Lock.instance.suppressLockDuring(() async {
          final picker = ImagePicker();
          return picker.pickImage(
            source: source,
            maxWidth: 1600,
            maxHeight: 1600,
            imageQuality: 90,
          );
        });
        if (picked == null) return;
        fileName = picked.name;
        rawBytes = await picked.readAsBytes();
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Could not open photo picker.'))),
      );
      return;
    }

    if (rawBytes == null || rawBytes.isEmpty || !mounted) return;

    setState(() => _preparingPhoto = true);
    final compressed = await compressCompanionPhoto(
      rawBytes,
      fileName: fileName,
    );
    if (!mounted) return;
    setState(() {
      _preparingPhoto = false;
      if (compressed != null) {
        _pendingPhoto = compressed;
      }
    });

    if (compressed == null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              tr('Could not process that photo. Please try a different image.')),
        ),
      );
    }
  }

  Future<void> _sendMessage([
    String? presetText,
    ChatImageAttachment? presetImage,
  ]) async {
    if (_sending || _preparingPhoto) return;
    final raw = (presetText ?? _inputCtrl.text).trim();
    final photo = presetImage ?? _pendingPhoto;
    if (raw.isEmpty && photo == null) return;

    HapticFeedback.lightImpact();
    if (presetText == null) {
      _inputCtrl.clear();
    }
    if (presetImage == null && _pendingPhoto != null) {
      setState(() => _pendingPhoto = null);
    }

    final prefs = maybePrefsFrom(context);
    final bond = companionChatBondInfo(_bondPats);
    final completed = await _controller.sendMessage(
      service: _service,
      session: _active,
      text: raw,
      image: photo,
      profile: _profile,
      bondLevel: bond.level,
      repo: _repo,
      prefs: prefs,
    );
    if (!mounted) return;
    if (completed != null) {
      final loaded = await CompanionChatStore.loadSessions(uid: _repo?.uid);
      final nextPats = await CompanionProfileStore.loadBondPats();
      if (!mounted) return;
      setState(() {
        _active = completed;
        _sessions = loaded;
        _bondPats = nextPats;
      });
      _scrollToBottom();
    }
  }

  Future<void> _retryLastMessage() async {
    final prompt = _retryPrompt;
    final retryImg = _retryImage;
    if ((prompt == null && retryImg == null) || _sending) return;
    // Remove the trailing unanswered user message before retrying so it isn't duplicated.
    if (_active.messages.isNotEmpty && _active.messages.last.isUser) {
      final removed = _active.messages.last;
      if (removed.hasImage) {
        await CompanionChatMediaStore.deleteLocal([removed.imageId!],
            uid: _repo?.uid);
        unawaited(
          _repo
              ?.deleteCompanionChatMedia([removed.imageId!])
              .catchError((_) {}),
        );
      }
      final trimmed = _active.copyWith(
        messages: _active.messages.sublist(0, _active.messages.length - 1),
      );
      setState(() => _active = trimmed);
    }
    await _sendMessage(prompt ?? '', retryImg);
  }

  void _openHistorySheet() {
    HapticFeedback.selectionClick();
    final tokens = context.lunera;
    showSheet<void>(
      context,
      StatefulBuilder(
        builder: (sheetCtx, setSheetState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(LucideIcons.messagesSquare,
                    size: 18, color: tokens.brandLavender),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tr('Conversations'),
                    style: display(20, color: tokens.textPrimary),
                  ),
                ),
                TextButton.icon(
                  onPressed: () {
                    Navigator.pop(sheetCtx);
                    _startNewChat();
                  },
                  icon: const Icon(LucideIcons.plus, size: 16),
                  label: Text(tr('New chat')),
                ),
              ],
            ),
            gap(8),
            if (_sessions.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  tr('No saved conversations yet. Start talking whenever you feel ready.'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: tokens.textSecondary, fontSize: 13),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 340),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _sessions.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (ctx, i) {
                    final s = _sessions[i];
                    final isCurrent = s.id == _active.id;
                    final dateLabel = DateFormat('d MMM, HH:mm', L10n.code)
                        .format(s.updatedAt);
                    final countLabel = tr(
                      '{0} {0?message|messages}',
                      [s.messages.length],
                    );
                    return Material(
                      color: isCurrent
                          ? tokens.primary.withValues(alpha: 0.18)
                          : tokens.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(
                          color: isCurrent
                              ? tokens.brandLavender.withValues(alpha: 0.55)
                              : tokens.border,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        contentPadding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
                        onTap: () {
                          Navigator.pop(ctx);
                          if (_sending) return;
                          HapticFeedback.selectionClick();
                          _controller.clearError();
                          setState(() {
                            _active = s;
                            _pendingPhoto = null;
                          });
                          _scrollToBottom();
                        },
                        title: Text(
                          s.title.isEmpty ? tr('Quiet conversation') : s.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: tokens.textPrimary,
                          ),
                        ),
                        subtitle: Text(
                          '$dateLabel • $countLabel',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: tokens.textSecondary,
                          ),
                        ),
                        trailing: IconButton(
                          tooltip: tr('Delete conversation'),
                          icon: Icon(LucideIcons.trash2,
                              size: 16, color: tokens.textSecondary),
                          onPressed: () async {
                            final canSummarize =
                                s.messages.isNotEmpty && _canSaveJournal;
                            final action = await showDialog<String>(
                              context: ctx,
                              builder: (dCtx) => AlertDialog(
                                title: Text(tr('Delete conversation?')),
                                content: Text(
                                  canSummarize
                                      ? tr('You can summarize this chat into a Journal entry first, or delete it right away. Deleting removes the conversation and its photos from your device and cloud sync.')
                                      : tr('This removes the conversation and its photos from your device and cloud sync.'),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.pop(dCtx, 'cancel'),
                                    child: Text(tr('Cancel')),
                                  ),
                                  if (canSummarize)
                                    TextButton(
                                      style: TextButton.styleFrom(
                                        foregroundColor: tokens.error,
                                      ),
                                      onPressed: () =>
                                          Navigator.pop(dCtx, 'delete'),
                                      child: Text(tr('Delete only')),
                                    ),
                                  FilledButton.icon(
                                    onPressed: () => Navigator.pop(
                                      dCtx,
                                      canSummarize ? 'summarize' : 'delete',
                                    ),
                                    icon: Icon(
                                      canSummarize
                                          ? LucideIcons.bookHeart
                                          : LucideIcons.trash2,
                                      size: 16,
                                    ),
                                    label: Text(
                                      canSummarize
                                          ? tr('Summarize to Journal & Delete')
                                          : tr('Delete'),
                                    ),
                                  ),
                                ],
                              ),
                            );
                            if (action == 'delete') {
                              await _deleteSession(s);
                              if (ctx.mounted) Navigator.pop(ctx);
                            } else if (action == 'summarize') {
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (mounted) {
                                await _openJournalSummaryPreviewSheet(s);
                              }
                            }
                          },
                        ),
                      ),
                    );
                  },
                ),
              ),
            gap(10),
            Material(
              color: tokens.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: tokens.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: SwitchListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                title: Text(
                  tr('Press Enter to send'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: tokens.textPrimary,
                  ),
                ),
                subtitle: Text(
                  tr('When off, Enter adds a new line so you do not send by accident.'),
                  style: TextStyle(fontSize: 11.5, color: tokens.textSecondary),
                ),
                value: _enterToSend,
                onChanged: (v) async {
                  await _setEnterToSend(v);
                  setSheetState(() {});
                },
              ),
            ),
            gap(10),
            Text(
              _repo != null
                  ? tr('Saved locally for offline reading and synced to your private account.')
                  : tr('Saved locally on this device.'),
              style: TextStyle(fontSize: 11.5, color: tokens.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  List<String> _starterPrompts() {
    return [
      tr('I feel heavy today and just want to talk'),
      tr('Let us chat about something light'),
      tr('I have something I want to ask or think through'),
    ];
  }

  String _toneLabel(CompanionTone tone) => switch (tone) {
        CompanionTone.casual => tr('Casual & Friendly'),
        CompanionTone.warm => tr('Warm & Gentle'),
        CompanionTone.playful => tr('Playful & Witty'),
        CompanionTone.thoughtful => tr('Thoughtful & Deep'),
        CompanionTone.calm => tr('Calm & Direct'),
      };

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    final accent = tokens.brandLavender;
    final bond = companionChatBondInfo(_bondPats);
    final avatarMood = _sendingActive ? CompanionMood.think : CompanionMood.calm;
    final loadingLabel = _controller.sendingHasImage
        ? tr('Looking at your photo...')
        : tr('Thinking...');

    final contextSummary = _profile.hasPersonalization
        ? [
            if (_profile.nickname.trim().isNotEmpty) _profile.nickname.trim(),
            _toneLabel(_profile.tone),
            if (_profile.memories.isNotEmpty)
              tr('{0} {0?memory|memories}', [_profile.memories.length]),
          ].join(' · ')
        : tr('Personalize companion style & memories');

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              children: [
                // Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: tr('Back'),
                        style: IconButton.styleFrom(
                          backgroundColor: tokens.surface,
                          side: BorderSide(color: tokens.border),
                          foregroundColor: tokens.textPrimary,
                        ),
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(LucideIcons.arrowLeft, size: 18),
                      ),
                      const SizedBox(width: 10),
                      CompanionAvatar(
                        mood: avatarMood,
                        size: 40,
                        glowColor: accent,
                        showGlow: true,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr('Chatroom'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: display(16.5,
                                  weight: FontWeight.w700,
                                  color: tokens.textPrimary),
                            ),
                            Text(
                              _sendingActive
                                  ? (_controller.sendingHasImage
                                      ? tr('Looking at your photo...')
                                      : tr('Companion is thinking...'))
                                  : '${tr(bond.titleKey)} · Lv. ${bond.level}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: tokens.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: tr('Companion Profile & Personality'),
                        style: IconButton.styleFrom(
                          backgroundColor: tokens.surface,
                          side: BorderSide(
                            color: _profile.hasPersonalization
                                ? accent.withValues(alpha: 0.45)
                                : tokens.border,
                          ),
                          foregroundColor: _profile.hasPersonalization
                              ? accent
                              : tokens.textPrimary,
                        ),
                        onPressed: () => _openProfileSheet(),
                        icon: const Icon(LucideIcons.slidersHorizontal,
                            size: 17),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: tr('Conversations'),
                        style: IconButton.styleFrom(
                          backgroundColor: tokens.surface,
                          side: BorderSide(color: tokens.border),
                          foregroundColor: tokens.textPrimary,
                        ),
                        onPressed: _openHistorySheet,
                        icon: const Icon(LucideIcons.history, size: 18),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: tr('New chat'),
                        style: IconButton.styleFrom(
                          backgroundColor: tokens.surface,
                          side: BorderSide(color: tokens.border),
                          foregroundColor: tokens.textPrimary,
                        ),
                        onPressed: _sending ? null : () => _startNewChat(),
                        icon: const Icon(LucideIcons.squarePen, size: 18),
                      ),
                    ],
                  ),
                ),

                // Compact Persona & Memory Context Strip
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                  child: Material(
                    color: tokens.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                      side: BorderSide(color: tokens.border),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => _openProfileSheet(),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        child: Row(
                          children: [
                            Icon(LucideIcons.sparkles,
                                size: 13.5, color: accent),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                contextSummary,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: _profile.hasPersonalization
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  color: _profile.hasPersonalization
                                      ? tokens.textPrimary
                                      : tokens.textSecondary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              tr('Edit'),
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: accent,
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(LucideIcons.chevronRight,
                                size: 14, color: accent),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // One-time Privacy Notice Banner
                if (!_privacyDismissed)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
                      decoration: BoxDecoration(
                        color: tokens.elevatedSurface.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: tokens.brandLavender.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: Icon(
                              LucideIcons.shield,
                              size: 16,
                              color: tokens.brandLavender,
                            ),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              tr('Replies and attached photos use Gemini AI (Free Tier). EXIF data is removed automatically, and your dose/lab logs are never auto-shared.'),
                              style: TextStyle(
                                fontSize: 11.5,
                                height: 1.4,
                                color: tokens.textSecondary,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: tr('Dismiss'),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                                minWidth: 48, minHeight: 48),
                            icon: Icon(LucideIcons.x,
                                size: 16, color: tokens.textSecondary),
                            onPressed: _dismissPrivacyBanner,
                          ),
                        ],
                      ),
                    ),
                  ),

                // Messages Area
                Expanded(
                  child: _loading
                      ? const LuneraChatSkeleton()
                      : _active.messages.isEmpty && !_sendingActive
                          ? _buildWelcomeEmptyState(tokens, accent)
                          : ListView.builder(
                              controller: _scrollCtrl,
                              padding:
                                  const EdgeInsets.fromLTRB(16, 10, 16, 16),
                              itemCount: _active.messages.length +
                                  (_sendingActive ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (index == _active.messages.length) {
                                  return _MessageBubble(
                                    text: _streamingText,
                                    isUser: false,
                                    isStreaming: true,
                                    loadingLabel: loadingLabel,
                                    timestamp: DateTime.now(),
                                    accent: accent,
                                    uid: _repo?.uid,
                                    repo: _repo,
                                  );
                                }
                                final msg = _active.messages[index];
                                return _MessageBubble(
                                  text: msg.text,
                                  imageId: msg.imageId,
                                  isUser: msg.isUser,
                                  isStreaming: false,
                                  loadingLabel: loadingLabel,
                                  timestamp: msg.at,
                                  accent: accent,
                                  uid: _repo?.uid,
                                  repo: _repo,
                                );
                              },
                            ),
                ),

                // Inline Error + Retry Banner
                if (_errorBanner != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(
                        color: tokens.warning.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: tokens.warning.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(LucideIcons.cloudOff,
                              size: 16, color: tokens.warning),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _errorBanner!,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: tokens.textPrimary,
                                  ),
                                ),
                                if (_errorDetail != null &&
                                    _errorDetail!.isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    _errorDetail!,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: tokens.textSecondary,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (_retryPrompt != null || _retryImage != null)
                            TextButton(
                              onPressed: _retryLastMessage,
                              child: Text(tr('Retry')),
                            ),
                        ],
                      ),
                    ),
                  ),

                // Quick Starter Chips (shown when chat is fresh)
                if (_active.messages.isEmpty &&
                    !_sendingActive &&
                    _pendingPhoto == null &&
                    !_preparingPhoto)
                  SizedBox(
                    height: 40,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _starterPrompts().length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (_, i) {
                        final prompt = _starterPrompts()[i];
                        return ActionChip(
                          backgroundColor:
                              tokens.primary.withValues(alpha: 0.14),
                          side: BorderSide(
                            color: accent.withValues(alpha: 0.32),
                          ),
                          shape: const StadiumBorder(),
                          label: Text(
                            prompt,
                            style: TextStyle(
                              fontSize: 12,
                              color: tokens.textPrimary,
                            ),
                          ),
                          onPressed: () => _sendMessage(prompt),
                        );
                      },
                    ),
                  ),

                // Message Input Bar + Photo Attachment Preview
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                  decoration: BoxDecoration(
                    color: tokens.sectionBackground.withValues(alpha: 0.88),
                    border: Border(
                      top: BorderSide(
                          color: tokens.border.withValues(alpha: 0.7)),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_preparingPhoto)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: tokens.surface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: tokens.brandLavender
                                    .withValues(alpha: 0.32),
                              ),
                            ),
                            child: LuneraProgressBar(
                              label: tr('Preparing photo & removing EXIF...'),
                              color: accent,
                            ),
                          ),
                        )
                      else if (_pendingPhoto != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(8, 8, 6, 8),
                            decoration: BoxDecoration(
                              color: tokens.surface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: accent.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(9),
                                  child: Image.memory(
                                    _pendingPhoto!.bytes,
                                    width: 44,
                                    height: 44,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        tr('Photo ready to share'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: tokens.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        tr('{0} KB • EXIF removed', [
                                          (_pendingPhoto!.byteLength / 1024)
                                              .ceil()
                                        ]),
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: tokens.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: tr('Remove photo'),
                                  onPressed: _sending
                                      ? null
                                      : () =>
                                          setState(() => _pendingPhoto = null),
                                  icon: Icon(LucideIcons.x,
                                      size: 16, color: tokens.textSecondary),
                                ),
                              ],
                            ),
                          ),
                        ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          SizedBox(
                            width: 44,
                            height: 46,
                            child: IconButton(
                              tooltip: tr('Attach a photo'),
                              style: IconButton.styleFrom(
                                backgroundColor: _pendingPhoto != null
                                    ? accent.withValues(alpha: 0.2)
                                    : tokens.surface,
                                foregroundColor: _pendingPhoto != null
                                    ? accent
                                    : tokens.textSecondary,
                                side: BorderSide(
                                  color: _pendingPhoto != null
                                      ? accent.withValues(alpha: 0.5)
                                      : tokens.border,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: (_sending || _preparingPhoto)
                                  ? null
                                  : _openPhotoSourceSheet,
                              icon: const Icon(LucideIcons.imagePlus, size: 19),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _inputCtrl,
                              focusNode: _inputFocus,
                              enabled: !_sending,
                              minLines: 1,
                              maxLines: 4,
                              maxLength: ChatSessionRecord.maxMessageChars,
                              keyboardType: _enterToSend
                                  ? TextInputType.text
                                  : TextInputType.multiline,
                              textInputAction: _enterToSend
                                  ? TextInputAction.send
                                  : TextInputAction.newline,
                              onSubmitted:
                                  _enterToSend ? (_) => _sendMessage() : null,
                              decoration: InputDecoration(
                                counterText: '',
                                hintText: _pendingPhoto != null
                                    ? tr('Add a note about this photo (optional)...')
                                    : tr('Write whatever is on your mind...'),
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 11),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Semantics(
                            button: true,
                            enabled: !(_sending || _preparingPhoto),
                            label: _sending
                                ? tr('Sending message')
                                : tr('Send message'),
                            child: Tooltip(
                              message: tr('Send message'),
                              child: AnimatedContainer(
                                duration: MediaQuery.disableAnimationsOf(context)
                                    ? Duration.zero
                                    : const Duration(milliseconds: 200),
                            curve: Curves.easeOutCubic,
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              color: _sending
                                  ? tokens.elevatedSurface
                                  : (_preparingPhoto
                                      ? tokens.surface
                                      : tokens.primary),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: _sending
                                    ? accent.withValues(alpha: 0.55)
                                    : (_preparingPhoto
                                        ? tokens.border
                                        : Colors.transparent),
                              ),
                              boxShadow: _sending
                                  ? [
                                      BoxShadow(
                                        color: accent.withValues(alpha: 0.22),
                                        blurRadius: 12,
                                        spreadRadius: -2,
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: (_sending || _preparingPhoto)
                                    ? null
                                    : () => _sendMessage(),
                                child: Center(
                                  child: AnimatedSwitcher(
                                    duration: MediaQuery.disableAnimationsOf(context)
                                        ? Duration.zero
                                        : const Duration(milliseconds: 180),
                                    child: _sending
                                        ? LuneraTypingDots(
                                            key: const ValueKey('send_loading'),
                                            dotSize: 5.0,
                                            spacing: 3.5,
                                            bounceHeight: 3.5,
                                            color: tokens.textPrimary,
                                            accent: accent,
                                          )
                                        : Icon(
                                            LucideIcons.sendHorizontal,
                                            key: const ValueKey('send_ready'),
                                            size: 19,
                                            color: _preparingPhoto
                                                ? tokens.textSecondary
                                                : Colors.white,
                                          ),
                                  ),
                                ),
                              ),
                            ),
                          ),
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
    );
  }

  Widget _buildWelcomeEmptyState(
    LuneraColors tokens,
    Color accent,
  ) {
    final greetingTitle = _profile.nickname.trim().isNotEmpty
        ? tr('Hi {0}, I am here whenever you want to talk',
            [_profile.nickname.trim()])
        : tr('A quiet space to talk or unwind');
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 16),
      children: [
        Center(
          child: CompanionAvatar(
            mood: CompanionMood.calm,
            size: 86,
            glowColor: accent,
            showGlow: true,
            enablePulse: true,
          ),
        ),
        gap(14),
        Text(
          greetingTitle,
          textAlign: TextAlign.center,
          style: display(20, color: tokens.textPrimary),
        ),
        gap(6),
        Text(
          tr('Vent freely, ask questions, or chat casually in Indonesian or English—I adapt naturally to your pace.'),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            height: 1.5,
            color: tokens.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _CompanionProfileSheet extends StatefulWidget {
  const _CompanionProfileSheet({
    required this.profile,
    required this.bond,
    required this.activeSession,
    required this.service,
    required this.onSave,
    this.autoSuggest = false,
  });

  final CompanionProfile profile;
  final CompanionBondInfo bond;
  final ChatSessionRecord activeSession;
  final CompanionChatService service;
  final Future<void> Function(CompanionProfile updated) onSave;
  final bool autoSuggest;

  @override
  State<_CompanionProfileSheet> createState() => _CompanionProfileSheetState();
}

class _CompanionProfileSheetState extends State<_CompanionProfileSheet> {
  late final TextEditingController _nickCtrl;
  late final TextEditingController _noteCtrl;
  final TextEditingController _newMemCtrl = TextEditingController();

  late CompanionTone _tone;
  late List<CompanionMemoryItem> _memories;
  final Set<String> _freshMemoryIds = <String>{};
  bool _extracting = false;
  bool _extractSavedSuccess = false;
  String? _extractMessage;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nickCtrl = TextEditingController(text: widget.profile.nickname);
    _noteCtrl = TextEditingController(text: widget.profile.customNote);
    _tone = widget.profile.tone;
    _memories = List<CompanionMemoryItem>.from(widget.profile.memories);
    if (widget.autoSuggest) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _suggestFromChat());
    }
  }

  @override
  void dispose() {
    _nickCtrl.dispose();
    _noteCtrl.dispose();
    _newMemCtrl.dispose();
    super.dispose();
  }

  Future<void> _persistNow() async {
    final updated = CompanionProfile(
      nickname: _nickCtrl.text,
      tone: _tone,
      customNote: _noteCtrl.text,
      memories: _memories,
      updatedAt: DateTime.now(),
    );
    await widget.onSave(updated);
  }

  Future<void> _saveAndClose() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await _persistNow();
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _addMemoryText(String raw) async {
    final clean = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.isEmpty) return;
    if (_memories.length >= CompanionProfile.maxMemories) {
      setState(() {
        _extractSavedSuccess = false;
        _extractMessage = tr('Memory limit reached (20). Remove one first.');
      });
      return;
    }
    final exists = _memories.any(
      (m) => m.text.toLowerCase() == clean.toLowerCase(),
    );
    if (exists) return;
    HapticFeedback.selectionClick();
    final item = CompanionMemoryItem(
      id: CompanionMemoryItem.generateId(),
      text: clean,
      createdAt: DateTime.now(),
    ).sanitized();
    setState(() {
      _memories = [item, ..._memories];
      _freshMemoryIds.add(item.id);
      _extractSavedSuccess = false;
      _extractMessage = null;
    });
    await _persistNow();
  }

  Future<void> _removeMemory(String id) async {
    HapticFeedback.selectionClick();
    setState(() {
      _memories = _memories.where((m) => m.id != id).toList();
      _freshMemoryIds.remove(id);
    });
    await _persistNow();
  }

  Future<void> _suggestFromChat() async {
    if (_extracting) return;
    if (widget.activeSession.messages.isEmpty) {
      setState(() {
        _extractSavedSuccess = false;
        _extractMessage =
            tr('Send a few messages first so I can scan for memories.');
      });
      return;
    }
    final remaining = CompanionProfile.maxMemories - _memories.length;
    if (remaining <= 0) {
      setState(() {
        _extractSavedSuccess = false;
        _extractMessage = tr('Memory limit reached (20). Remove one first.');
      });
      return;
    }
    HapticFeedback.selectionClick();
    setState(() {
      _extracting = true;
      _extractSavedSuccess = false;
      _extractMessage = null;
    });
    try {
      final found = await widget.service.suggestMemoriesFromSession(
        widget.activeSession,
        existingMemories: [for (final m in _memories) m.text],
      );
      if (!mounted) return;
      final existingKeys = {
        for (final m in _memories) m.text.toLowerCase(),
      };
      final added = <CompanionMemoryItem>[];
      final now = DateTime.now();
      for (var i = 0; i < found.length; i++) {
        if (added.length >= remaining) break;
        final clean = found[i].replaceAll(RegExp(r'\s+'), ' ').trim();
        if (clean.isEmpty || !existingKeys.add(clean.toLowerCase())) continue;
        added.add(
          CompanionMemoryItem(
            id: '${CompanionMemoryItem.generateId()}_$i',
            text: clean,
            createdAt: now,
          ).sanitized(),
        );
      }
      if (added.isEmpty) {
        setState(() {
          _extracting = false;
          _extractSavedSuccess = false;
          _extractMessage = tr('No new durable memories found in this chat.');
        });
        return;
      }
      setState(() {
        _extracting = false;
        _memories = [...added, ..._memories];
        for (final item in added) {
          _freshMemoryIds.add(item.id);
        }
        _extractSavedSuccess = true;
        _extractMessage = tr(
          'Saved {0} new {0?memory|memories} directly. Tap × on any you want to remove.',
          [added.length],
        );
      });
      await _persistNow();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _extracting = false;
        _extractSavedSuccess = false;
        _extractMessage = tr('Could not scan this chat right now. Try again.');
      });
    }
  }

  ({String name, String desc, String sample, bool isDefault}) _personaMeta(
    CompanionTone tone,
  ) =>
      switch (tone) {
        CompanionTone.casual => (
            name: tr('Casual & Friendly'),
            desc: tr(
                'Natural, fluent Gemini-like flow with the ease of a close everyday friend.'),
            sample: tr(
                'Oof, rough one huh? Step away from the screen for a bit if you can. Do you want to vent about what drained you today, or talk about something totally random to reset?'),
            isDefault: true,
          ),
        CompanionTone.warm => (
            name: tr('Warm & Gentle'),
            desc: tr(
                'Supportive and reassuring, still grounded and human—never scripted.'),
            sample: tr(
                'That sounds like a genuinely draining day. You do not have to hold it all together right now—take a breather. I am here if you want to unpack it or just keep things quiet.'),
            isDefault: false,
          ),
        CompanionTone.playful => (
            name: tr('Playful & Witty'),
            desc: tr(
                'Expressive, upbeat, light banter & humor, still perceptive when it matters.'),
            sample: tr(
                'Official diagnosis: your brain is running on 2% battery and needs a reboot immediately. Grab some water—was it nonstop work chaos today or a plot twist I need to hear about?'),
            isDefault: false,
          ),
        CompanionTone.thoughtful => (
            name: tr('Thoughtful & Deep'),
            desc: tr(
                'Great for open-ended discussions, brainstorming, and late-night talks.'),
            sample: tr(
                'Mental fatigue hits differently than physical tiredness—especially when you have been context-switching all day. What part of today felt like it took the most out of you?'),
            isDefault: false,
          ),
        CompanionTone.calm => (
            name: tr('Calm & Direct'),
            desc: tr(
                'Clear, concise, and grounded with zero fluff while staying kind.'),
            sample: tr(
                'Sounds like a good moment to step back and unplug. Want to talk through what happened, or would a quick distraction help more?'),
            isDefault: false,
          ),
      };

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    final bond = widget.bond;
    final activeMeta = _personaMeta(_tone);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(LucideIcons.slidersHorizontal,
                size: 18, color: tokens.brandLavender),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                tr('Companion Profile & Personality'),
                style: display(19, color: tokens.textPrimary),
              ),
            ),
            IconButton(
              tooltip: tr('Dismiss'),
              onPressed: () => Navigator.pop(context),
              icon: Icon(LucideIcons.x, size: 18, color: tokens.textSecondary),
            ),
          ],
        ),
        gap(10),

        // 1. Closeness / Bond Level
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: tokens.background,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: tokens.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tr('Closeness').toUpperCase(),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ),
                  Text(
                    'Lv. ${bond.level} · ${tr(bond.titleKey)}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: tokens.brandLavender,
                    ),
                  ),
                ],
              ),
              gap(8),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: bond.progress.clamp(0.0, 1.0),
                  minHeight: 6,
                  backgroundColor: tokens.elevatedSurface,
                  valueColor:
                      AlwaysStoppedAnimation<Color>(tokens.brandLavender),
                ),
              ),
              gap(7),
              Text(
                bond.nextAt != null
                    ? tr('Grows naturally through your chats & check-ins ({0}/{1}).',
                        [bond.pats, bond.nextAt!])
                    : tr('Highest closeness reached—your companion speaks with steady, familiar warmth.'),
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.4,
                  color: tokens.textSecondary,
                ),
              ),
            ],
          ),
        ),
        gap(10),

        // 2. Personality & Chat Style
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: tokens.background,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: tokens.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Personality & chat style').toUpperCase(),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: tokens.textSecondary,
                ),
              ),
              gap(10),
              for (final toneVal in CompanionTone.values) ...[
                Builder(
                  builder: (context) {
                    final meta = _personaMeta(toneVal);
                    final selected = _tone == toneVal;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: Material(
                        color: selected
                            ? tokens.primary.withValues(alpha: 0.16)
                            : tokens.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                          side: BorderSide(
                            color: selected
                                ? tokens.brandLavender
                                : tokens.border,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _tone = toneVal);
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 10,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 16,
                                  height: 16,
                                  margin: const EdgeInsets.only(top: 2),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: selected
                                        ? tokens.brandLavender
                                        : Colors.transparent,
                                    border: Border.all(
                                      color: selected
                                          ? tokens.brandLavender
                                          : tokens.textSecondary,
                                      width: 1.5,
                                    ),
                                  ),
                                  child: selected
                                      ? Center(
                                          child: Container(
                                            width: 6,
                                            height: 6,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: tokens.sectionBackground,
                                            ),
                                          ),
                                        )
                                      : null,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              meta.name,
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                                color: tokens.textPrimary,
                                              ),
                                            ),
                                          ),
                                          if (meta.isDefault) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 1.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: tokens.secondary
                                                    .withValues(alpha: 0.14),
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                                border: Border.all(
                                                  color: tokens.secondary
                                                      .withValues(alpha: 0.30),
                                                ),
                                              ),
                                              child: Text(
                                                tr('Default'),
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w700,
                                                  color: tokens.secondary,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        meta.desc,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          height: 1.38,
                                          color: tokens.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
              gap(4),
              // Live Sample Reply Preview
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: tokens.elevatedSurface.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: tokens.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Sample reply vibe').toUpperCase(),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: tokens.brandLavender,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      tr('You: "Today was exhausting, my brain is completely fried."'),
                      style: TextStyle(
                        fontSize: 11,
                        fontStyle: FontStyle.italic,
                        color: tokens.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      activeMeta.sample,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.45,
                        color: tokens.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              gap(12),
              TextField(
                controller: _nickCtrl,
                maxLength: CompanionProfile.maxNicknameChars,
                decoration: InputDecoration(
                  counterText: '',
                  labelText: tr('Nickname (optional)'),
                  hintText: tr('What should I call you?'),
                ),
              ),
              gap(10),
              TextField(
                controller: _noteCtrl,
                minLines: 2,
                maxLines: 4,
                maxLength: CompanionProfile.maxCustomNoteChars,
                decoration: InputDecoration(
                  labelText: tr('Custom personality instructions (optional)'),
                  hintText: tr(
                      'e.g. Talk like a close friend, light humor is welcome, skip overly poetic phrasing, loves indie music'),
                ),
              ),
            ],
          ),
        ),
        gap(10),

        // 3. Saved Memories (Direct Auto-Save on Scan)
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: tokens.background,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: tokens.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${tr('Saved memories').toUpperCase()} (${_memories.length}/${CompanionProfile.maxMemories})',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _extracting ? null : _suggestFromChat,
                    style: TextButton.styleFrom(
                      backgroundColor: tokens.primary.withValues(alpha: 0.14),
                      foregroundColor: tokens.brandLavender,
                      side: BorderSide(
                        color: tokens.brandLavender.withValues(alpha: 0.35),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(LucideIcons.sparkles, size: 13.5),
                    label: Text(
                      tr('Scan & save'),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              if (_extracting) ...[
                gap(8),
                AiShimmerIndicator(
                  label: tr('Finding durable memories...'),
                  accent: tokens.brandLavender,
                ),
              ],
              if (_extractMessage != null) ...[
                gap(8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: _extractSavedSuccess
                        ? tokens.success.withValues(alpha: 0.11)
                        : tokens.brandLavender.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _extractSavedSuccess
                          ? tokens.success.withValues(alpha: 0.32)
                          : tokens.brandLavender.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Text(
                    _extractMessage!,
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.4,
                      color: _extractSavedSuccess
                          ? tokens.success
                          : tokens.textSecondary,
                    ),
                  ),
                ),
              ],
              if (_memories.isNotEmpty) ...[
                gap(8),
                for (final m in _memories) ...[
                  Builder(
                    builder: (context) {
                      final isFresh = _freshMemoryIds.contains(m.id);
                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
                        decoration: BoxDecoration(
                          color: isFresh
                              ? tokens.primary.withValues(alpha: 0.12)
                              : tokens.surface,
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: isFresh
                                ? tokens.brandLavender.withValues(alpha: 0.55)
                                : tokens.border,
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                m.text,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: tokens.textPrimary,
                                ),
                              ),
                            ),
                            if (isFresh) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: tokens.brandLavender
                                      .withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  tr('New'),
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: tokens.brandLavender,
                                  ),
                                ),
                              ),
                            ],
                            IconButton(
                              tooltip: tr('Delete'),
                              constraints: const BoxConstraints(
                                  minWidth: 48, minHeight: 48),
                              padding: EdgeInsets.zero,
                              icon: Icon(LucideIcons.x,
                                  size: 15, color: tokens.textSecondary),
                              onPressed: () => _removeMemory(m.id),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ],
              gap(6),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _newMemCtrl,
                      maxLength: CompanionMemoryItem.maxChars,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (v) async {
                        _newMemCtrl.clear();
                        await _addMemoryText(v);
                      },
                      decoration: InputDecoration(
                        counterText: '',
                        isDense: true,
                        hintText: tr('Add a memory yourself...'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () async {
                      final text = _newMemCtrl.text;
                      _newMemCtrl.clear();
                      await _addMemoryText(text);
                    },
                    child: Text(tr('Add')),
                  ),
                ],
              ),
              gap(6),
              Text(
                tr('Saved directly to your account & removable anytime. Medical logs are never added automatically.'),
                style: TextStyle(fontSize: 11, color: tokens.textSecondary),
              ),
            ],
          ),
        ),
        gap(14),
        FilledButton(
          onPressed: _saving ? null : _saveAndClose,
          child: Text(tr('Save profile')),
        ),
      ],
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.text,
    this.imageId,
    required this.isUser,
    required this.isStreaming,
    required this.loadingLabel,
    required this.timestamp,
    required this.accent,
    required this.uid,
    required this.repo,
  });

  final String text;
  final String? imageId;
  final bool isUser;
  final bool isStreaming;
  final String loadingLabel;
  final DateTime timestamp;
  final Color accent;
  final String? uid;
  final Repo? repo;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    final timeStr = DateFormat('HH:mm').format(timestamp);

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.82,
        ),
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.fromLTRB(14, 11, 14, 9),
          decoration: BoxDecoration(
            color: isUser ? tokens.primary : tokens.surface,
            gradient: isUser
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      tokens.primary,
                      tokens.primary.withValues(alpha: 0.82),
                    ],
                  )
                : LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      tokens.glassTop,
                      tokens.glassBottom,
                    ],
                  ),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(isUser ? 18 : 6),
              bottomRight: Radius.circular(isUser ? 6 : 18),
            ),
            border: Border.all(
              color: isUser
                  ? tokens.glassHighlight
                  : accent.withValues(alpha: 0.24),
            ),
          ),
          child: Column(
            crossAxisAlignment:
                isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              if (imageId != null && imageId!.isNotEmpty) ...[
                _ChatPhotoPreview(
                  imageId: imageId!,
                  uid: uid,
                  repo: repo,
                ),
                if (text.isNotEmpty) const SizedBox(height: 8),
              ],
              if (isStreaming && text.isEmpty)
                AiShimmerIndicator(
                  label: loadingLabel,
                  accent: accent,
                )
              else if (text.isNotEmpty)
                SelectableText(
                  text,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.48,
                    color: isUser ? Colors.white : tokens.textPrimary,
                  ),
                ),
              const SizedBox(height: 5),
              Text(
                timeStr,
                style: TextStyle(
                  fontSize: 11,
                  color: isUser
                      ? Colors.white.withValues(alpha: 0.94)
                      : tokens.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChatPhotoPreview extends StatefulWidget {
  const _ChatPhotoPreview({
    required this.imageId,
    required this.uid,
    required this.repo,
  });

  final String imageId;
  final String? uid;
  final Repo? repo;

  @override
  State<_ChatPhotoPreview> createState() => _ChatPhotoPreviewState();
}

class _ChatPhotoPreviewState extends State<_ChatPhotoPreview> {
  Uint8List? _bytes;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _ChatPhotoPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageId != widget.imageId || oldWidget.uid != widget.uid) {
      _load();
    }
  }

  Future<void> _load() async {
    final cached = CompanionChatMediaStore.getCachedBytes(
      widget.imageId,
      uid: widget.uid,
    );
    if (cached != null) {
      if (mounted) {
        setState(() {
          _bytes = cached;
          _loading = false;
        });
      }
      return;
    }
    if (mounted) setState(() => _loading = true);
    final loaded = await CompanionChatMediaStore.loadBytes(
      widget.imageId,
      uid: widget.uid,
      remoteLoader: widget.repo?.loadCompanionChatMedia,
    );
    if (!mounted) return;
    setState(() {
      _bytes = loaded;
      _loading = false;
    });
  }

  void _openLightbox(BuildContext context, Uint8List bytes) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.88),
      builder: (dCtx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          alignment: Alignment.center,
          children: [
            InteractiveViewer(
              minScale: 0.8,
              maxScale: 4.0,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: Image.memory(bytes, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: 4,
              right: 4,
              child: IconButton.filled(
                tooltip: tr('Close'),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black.withValues(alpha: 0.6),
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.pop(dCtx),
                icon: const Icon(LucideIcons.x, size: 18),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    if (_loading) {
      return const LuneraSkeletonBox(width: 210, height: 150, radius: 13);
    }
    final bytes = _bytes;
    if (bytes == null) {
      return Container(
        width: 200,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.22),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.imageOff, size: 16, color: Colors.white70),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                tr('Photo unavailable offline'),
                style: TextStyle(
                  fontSize: 12,
                  color: tokens.textPrimary.withValues(alpha: 0.88),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return GestureDetector(
      onTap: () => _openLightbox(context, bytes),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: 230,
            maxHeight: 240,
          ),
          child: Image.memory(
            bytes,
            fit: BoxFit.cover,
          ),
        ),
      ),
    );
  }
}

class _JournalSummaryPreviewSheet extends StatefulWidget {
  const _JournalSummaryPreviewSheet({
    required this.session,
    required this.service,
    required this.onSaveAndDelete,
  });

  final ChatSessionRecord session;
  final CompanionChatService service;
  final Future<void> Function(JournalEntry entry) onSaveAndDelete;

  @override
  State<_JournalSummaryPreviewSheet> createState() =>
      _JournalSummaryPreviewSheetState();
}

class _JournalSummaryPreviewSheetState
    extends State<_JournalSummaryPreviewSheet> {
  final TextEditingController _textCtrl = TextEditingController();
  bool _summarizing = true;
  bool _saving = false;
  bool _usedFallback = false;
  String? _mood;

  static const _moodOptions = <(String, String)>[
    ('happy', 'Happy'),
    ('calm', 'Calm'),
    ('neutral', 'Neutral'),
    ('low', 'Low'),
    ('anxious', 'Anxious'),
  ];

  @override
  void initState() {
    super.initState();
    _generate();
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    final result = await widget.service.summarizeForJournal(widget.session);
    if (!mounted) return;
    setState(() {
      _summarizing = false;
      _usedFallback = result.usedFallback;
      _mood = result.mood;
      _textCtrl.text = result.text;
    });
  }

  Future<void> _saveAndDelete() async {
    if (_saving) return;
    final cleanText = _textCtrl.text.trim();
    if (cleanText.isEmpty && _mood == null) return;
    setState(() => _saving = true);
    try {
      final entry = JournalEntry(
        id: '',
        at: DateTime.now(),
        mood: _mood,
        text: cleanText.isEmpty ? null : cleanText,
      );
      await widget.onSaveAndDelete(entry);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Could not save journal entry: {0}', [e]))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(LucideIcons.bookHeart, size: 19, color: tokens.brandLavender),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                tr('Journal Summary Preview'),
                style: display(19, color: tokens.textPrimary),
              ),
            ),
          ],
        ),
        gap(6),
        Text(
          tr('Review or edit your reflection before saving it to Journal and deleting this conversation.'),
          style: TextStyle(fontSize: 12, color: tokens.textSecondary),
        ),
        gap(14),
        if (_summarizing)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: tokens.brandLavender.withValues(alpha: 0.3),
              ),
            ),
            child: Center(
              child: AiShimmerIndicator(
                label: tr('Summarizing conversation for your journal...'),
              ),
            ),
          )
        else ...[
          if (_usedFallback) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: tokens.warning.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: tokens.warning.withValues(alpha: 0.32),
                ),
              ),
              child: Text(
                tr('Created an offline summary locally—feel free to edit it before saving.'),
                style: TextStyle(fontSize: 11.5, color: tokens.textSecondary),
              ),
            ),
            gap(10),
          ],
          Text(
            tr('Mood'),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: tokens.textSecondary,
            ),
          ),
          gap(6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (key, label) in _moodOptions)
                ChoiceChip(
                  label: Text(tr(label)),
                  selected: _mood == key,
                  onSelected: _saving
                      ? null
                      : (selected) =>
                          setState(() => _mood = selected ? key : null),
                ),
            ],
          ),
          gap(12),
          TextField(
            controller: _textCtrl,
            enabled: !_saving,
            minLines: 4,
            maxLines: 7,
            decoration: InputDecoration(
              labelText: tr('Journal reflection'),
              alignLabelWithHint: true,
            ),
          ),
          gap(16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _saving ? null : () => Navigator.pop(context, false),
                  child: Text(tr('Cancel')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _saveAndDelete,
                  icon: _saving
                      ? const LuneraProgressRing(size: 16, strokeWidth: 2)
                      : const Icon(LucideIcons.check, size: 17),
                  label: Text(tr('Save to Journal & Delete')),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
