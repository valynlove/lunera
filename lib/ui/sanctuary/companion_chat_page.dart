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
import '../../companion_context.dart';
import '../../journal_media.dart';
import '../../l10n.dart';
import '../../lock.dart';
import '../../models.dart';
import '../../repo.dart';
import '../../theme.dart';
import '../companion_avatar.dart';
import '../loaders.dart';
import '../lock_screen.dart';
import '../security_page.dart';

/// Chatroom: a calm, empathetic companion space for venting or casual discussion
/// with offline-first local history, cross-device multi-photo sync, optional
/// on-device Lunera context summaries, and discreet reply notifications.
class CompanionChatPage extends StatefulWidget {
  const CompanionChatPage({
    super.key,
    this.initialMode = ChatMode.listen,
    this.initialSessionId,
    this.service,
    this.controller,
    this.photoPicker,
    this.contextSnapshotLoader,
    this.onSaveJournal,
    this.lockedChatAuthenticator,
  });

  final ChatMode initialMode;
  final String? initialSessionId;
  final CompanionChatService? service;
  final CompanionChatController? controller;
  final Future<Uint8List?> Function(ImageSource source)? photoPicker;
  final Future<LuneraContextSnapshot> Function()? contextSnapshotLoader;
  final Future<void> Function(JournalEntry entry)? onSaveJournal;
  final Future<bool> Function()? lockedChatAuthenticator;

  @override
  State<CompanionChatPage> createState() => _CompanionChatPageState();
}

class _CompanionChatPageState extends State<CompanionChatPage>
    with WidgetsBindingObserver {
  late final CompanionChatService _service;
  late final CompanionChatController _controller;
  final TextEditingController _inputCtrl = TextEditingController();
  final TextEditingController _editCtrl = TextEditingController();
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
  bool _showScrollToBottom = false;
  bool _restoringDraft = false;
  bool _lockedChatsUnlocked = false;
  Timer? _draftSaveTimer;
  String? _editingMessageId;
  List<ChatImageAttachment> _pendingPhotos = const [];
  Set<CompanionContextKind> _pendingContexts = <CompanionContextKind>{};
  LuneraContextSnapshot? _contextSnapshot;
  String? _lastSyncedCompletedId;

  int get _attachmentCount => _pendingPhotos.length + _pendingContexts.length;
  bool get _hasAttachments => _attachmentCount > 0;

  bool get _sending => _controller.isSending;
  bool get _sendingActive => _controller.isSendingFor(_active.id);
  String get _streamingText =>
      _sendingActive ? _controller.streamingText : '';
  String? get _errorBanner =>
      _controller.errorSessionId == _active.id ? _controller.errorBanner : null;
  String? get _retryPrompt =>
      _controller.errorSessionId == _active.id ? _controller.retryPrompt : null;
  List<ChatImageAttachment> get _retryImages =>
      _controller.errorSessionId == _active.id
          ? _controller.retryImages
          : const [];
  String? get _retryAttachedContext => _controller.errorSessionId == _active.id
      ? _controller.retryAttachedContext
      : null;
  List<String> get _retryContextTags =>
      _controller.errorSessionId == _active.id
          ? _controller.retryContextTags
          : const [];

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? CompanionChatService();
    _controller = widget.controller ?? CompanionChatController.instance;
    _inputFocus = FocusNode(onKeyEvent: _handleInputKeyEvent);
    _active = _createEmptySession(widget.initialMode);
    WidgetsBinding.instance.addObserver(this);
    _inputCtrl.addListener(_onInputChanged);
    _scrollCtrl.addListener(_onScrollChanged);
    _controller.attachChatPage();
    _controller.addListener(_onControllerChanged);
    _bootstrap();
  }

  String _draftKeyFor(ChatSessionRecord s) =>
      s.messages.isEmpty ? '__new__' : s.id;

  void _onInputChanged() {
    if (_restoringDraft || _loading) return;
    _draftSaveTimer?.cancel();
    final draftKey = _draftKeyFor(_active);
    final text = _inputCtrl.text;
    final uid = _repo?.uid;
    _draftSaveTimer = Timer(const Duration(milliseconds: 300), () {
      unawaited(CompanionChatStore.saveDraft(draftKey, text, uid: uid));
    });
  }

  void _flushDraftNow() {
    _draftSaveTimer?.cancel();
    _draftSaveTimer = null;
    if (_loading) return;
    unawaited(
      CompanionChatStore.saveDraft(
        _draftKeyFor(_active),
        _inputCtrl.text,
        uid: _repo?.uid,
      ),
    );
  }

  Future<void> _restoreDraftFor(
    ChatSessionRecord target, {
    bool onlyIfEmpty = false,
  }) async {
    final draftKey = _draftKeyFor(target);
    final saved = await CompanionChatStore.loadDraft(draftKey, uid: _repo?.uid);
    if (!mounted || _draftKeyFor(_active) != draftKey) return;
    if (onlyIfEmpty && _inputCtrl.text.isNotEmpty) return;
    _restoringDraft = true;
    _inputCtrl.value = TextEditingValue(
      text: saved,
      selection: TextSelection.collapsed(offset: saved.length),
    );
    _restoringDraft = false;
  }

  void _onScrollChanged() {
    if (!_scrollCtrl.hasClients) return;
    final pos = _scrollCtrl.position;
    final away = pos.maxScrollExtent - pos.pixels > 160;
    if (away != _showScrollToBottom) {
      setState(() => _showScrollToBottom = away);
    }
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
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.paused &&
        state != AppLifecycleState.hidden) {
      return;
    }
    if (Lock.instance.isAuthenticating || Lock.instance.isLockSuppressed) {
      return;
    }
    if (_lockedChatsUnlocked || _active.locked) {
      _relockLockedChats();
    }
  }

  void _relockLockedChats() {
    if (!mounted) return;
    _flushDraftNow();
    final fallback = _firstUnlockedSession(_sessions) ??
        _createEmptySession(widget.initialMode);
    setState(() {
      _lockedChatsUnlocked = false;
      if (_active.locked) {
        _active = fallback;
        _editingMessageId = null;
        _showScrollToBottom = false;
        _pendingPhotos = const [];
        _pendingContexts = <CompanionContextKind>{};
      }
    });
    if (!_active.locked) {
      unawaited(_restoreDraftFor(_active));
    }
  }

  ChatSessionRecord? _firstUnlockedSession(List<ChatSessionRecord> list) {
    for (final s in list) {
      if (!s.locked) return s;
    }
    return null;
  }

  Future<bool> _verifyLockedChatAccess({String? reason}) async {
    if (widget.lockedChatAuthenticator != null) {
      return widget.lockedChatAuthenticator!();
    }
    final lockState = Lock.instance.state.value;
    if (!lockState.enabled) {
      if (!mounted) return false;
      final openSec = await showDialog<bool>(
        context: context,
        builder: (dCtx) => AlertDialog(
          title: Text(tr('App PIN required')),
          content: Text(
            tr('Set up an App PIN in Security first to lock private conversations. Your locked chats use your existing PIN and biometrics.'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx, false),
              child: Text(tr('Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dCtx, true),
              child: Text(tr('Open Security')),
            ),
          ],
        ),
      );
      if (openSec == true && mounted) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const SecurityPage()),
        );
      }
      return false;
    }

    if (lockState.biometricEnabled && !Lock.instance.isLockedOut) {
      final bioOk = await Lock.instance.authBio(
        localizedReason: reason ?? tr('Unlock locked chats'),
      );
      if (bioOk) return true;
    }
    if (!mounted) return false;
    return askPin(context, title: reason ?? tr('Unlock locked chats'));
  }

  Future<bool> _toggleSessionLock(ChatSessionRecord target) async {
    if (_sending) return false;
    final nextLocked = !target.locked;
    if (nextLocked || !_lockedChatsUnlocked) {
      final ok = await _verifyLockedChatAccess(
        reason: nextLocked ? tr('Lock conversation') : tr('Unlock chat'),
      );
      if (!ok || !mounted) return false;
    }

    HapticFeedback.mediumImpact();
    final updated = target
        .copyWith(
          locked: nextLocked,
          updatedAt: DateTime.now(),
        )
        .sanitized();
    final nextList = await CompanionChatStore.upsertSession(
      updated,
      uid: _repo?.uid,
    );
    try {
      await _repo?.saveCompanionChat(updated);
    } catch (_) {}
    if (!mounted) return false;

    setState(() {
      _sessions = nextList;
      if (_active.id == updated.id) {
        if (nextLocked && !_lockedChatsUnlocked) {
          _active = _firstUnlockedSession(nextList) ??
              _createEmptySession(_active.mode);
          _editingMessageId = null;
          _showScrollToBottom = false;
          _pendingPhotos = const [];
          _pendingContexts = <CompanionContextKind>{};
        } else {
          _active = updated;
        }
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          nextLocked
              ? tr('Conversation moved to Locked chats.')
              : tr('Conversation unlocked.'),
        ),
      ),
    );
    return true;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _flushDraftNow();
    _controller.removeListener(_onControllerChanged);
    _controller.detachChatPage();
    _remoteSub?.cancel();
    _profileSub?.cancel();
    _inputCtrl.removeListener(_onInputChanged);
    _scrollCtrl.removeListener(_onScrollChanged);
    _inputCtrl.dispose();
    _editCtrl.dispose();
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
        _active = inFlight;
        _editingMessageId = null;
      }
      if (completed != null) {
        final key =
            '${completed.id}:${completed.messages.length}:${completed.updatedAt.microsecondsSinceEpoch}';
        if (_lastSyncedCompletedId != key) {
          _lastSyncedCompletedId = key;
          if (completed.id == _active.id) {
            _active = completed;
          }
          unawaited(_refreshLocalSessionsList());
        }
      }
    });

    if (!_showScrollToBottom &&
        (_sendingActive ||
            (completed != null && completed.id == _active.id))) {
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
    ChatSessionRecord target, {
    bool deleteAfterSave = true,
  }) async {
    final saved = await showSheet<bool>(
      context,
      _JournalSummaryPreviewSheet(
        session: target,
        service: _service,
        deleteAfterSave: deleteAfterSave,
        candidateChatImageIds: target.imageIds,
        uid: _repo?.uid,
        repo: _repo,
        onSave: (entry) async {
          await _saveJournalEntry(entry);
          if (deleteAfterSave) {
            await _deleteSession(target);
          }
        },
      ),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            deleteAfterSave
                ? tr('Saved summary to Journal and deleted conversation.')
                : tr('Saved summary to Journal.'),
          ),
        ),
      );
      return true;
    }
    return false;
  }

  Future<void> _openSaveMessageToJournalSheet(
    String messageText, {
    List<String> chatImageIds = const [],
  }) async {
    if (!_canSaveJournal) return;
    final clean = messageText.trim();
    if (clean.isEmpty && chatImageIds.isEmpty) return;
    HapticFeedback.selectionClick();
    final saved = await showSheet<bool>(
      context,
      _JournalSummaryPreviewSheet(
        session: _active,
        service: _service,
        deleteAfterSave: false,
        initialText: clean,
        candidateChatImageIds: chatImageIds,
        uid: _repo?.uid,
        repo: _repo,
        onSave: _saveJournalEntry,
      ),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Saved note to Journal.'))),
      );
    }
  }

  Future<void> _openRememberMessageDialog(String rawText) async {
    final compact = rawText.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (compact.isEmpty) return;
    if (_profile.memories.length >= CompanionProfile.maxMemories) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('Memory limit reached ({0}). Remove one in Companion Profile to add more.',
                [CompanionProfile.maxMemories]),
          ),
        ),
      );
      return;
    }
    HapticFeedback.selectionClick();
    final initial = compact.length > CompanionMemoryItem.maxChars
        ? '${compact.substring(0, CompanionMemoryItem.maxChars - 1)}…'
        : compact;
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _TextPromptDialog(
        title: tr('Remember this'),
        subtitle: tr(
          'Edit this note before saving it to Companion Memories so it stays concise and personal.',
        ),
        fieldKey: const ValueKey('remember_memory_field'),
        initialText: initial,
        hintText: tr('What should your companion remember?'),
        confirmLabel: tr('Save memory'),
        maxLength: CompanionMemoryItem.maxChars,
        minLines: 2,
        maxLines: 4,
      ),
    );
    if (!mounted || result == null || result.isEmpty) return;
    final norm = result.toLowerCase();
    final alreadyExists =
        _profile.memories.any((m) => m.text.trim().toLowerCase() == norm);
    if (alreadyExists) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Already saved in Companion Memories.'))),
      );
      return;
    }
    final item = CompanionMemoryItem(
      id: CompanionMemoryItem.generateId(),
      text: result,
      createdAt: DateTime.now(),
    ).sanitized();
    await _saveProfile(
      _profile.copyWith(memories: [item, ..._profile.memories]),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(tr('Saved to Companion Memories.'))),
    );
  }

  Future<void> _renameSession(ChatSessionRecord target, String newTitle) async {
    final clean = newTitle.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.isEmpty) return;
    final capped = clean.length > 60 ? clean.substring(0, 60) : clean;
    final updated = target.copyWith(title: capped).sanitized();
    final nextList = await CompanionChatStore.upsertSession(
      updated,
      uid: _repo?.uid,
    );
    try {
      await _repo?.saveCompanionChat(updated);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _sessions = nextList;
      if (_active.id == updated.id) {
        _active = updated;
      }
    });
  }

  Future<String?> _openRenameSessionDialog(
    BuildContext ctx,
    ChatSessionRecord target,
  ) {
    return showDialog<String>(
      context: ctx,
      builder: (_) => _TextPromptDialog(
        title: tr('Rename conversation'),
        fieldKey: const ValueKey('rename_session_field'),
        initialText: target.title,
        hintText: tr('Conversation title'),
        confirmLabel: tr('Save'),
        maxLength: 60,
        submitOnDone: true,
      ),
    );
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
        final unlockedFirst = _firstUnlockedSession(loaded);
        if (requestedId != null && requestedId.isNotEmpty) {
          if (inFlight != null &&
              inFlight.id == requestedId &&
              (!inFlight.locked || _lockedChatsUnlocked)) {
            _active = inFlight;
          } else {
            final match = loaded.where((s) => s.id == requestedId);
            if (match.isNotEmpty &&
                (!match.first.locked || _lockedChatsUnlocked)) {
              _active = match.first;
            } else if (unlockedFirst != null) {
              _active = unlockedFirst;
            }
          }
        } else if (inFlight != null &&
            (!inFlight.locked || _lockedChatsUnlocked)) {
          _active = inFlight;
        } else if (unlockedFirst != null && _active.messages.isEmpty) {
          _active = unlockedFirst;
        }
        _loading = false;
      }
    });
    unawaited(_restoreDraftFor(_active, onlyIfEmpty: true));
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
        final unlockedFirst = _firstUnlockedSession(merged);
        final matching = merged.where((s) => s.id == _active.id);
        if (matching.isNotEmpty && !_sendingActive) {
          final updated = matching.first;
          if (updated.locked && !_lockedChatsUnlocked) {
            _active = unlockedFirst ?? _createEmptySession(_active.mode);
            _editingMessageId = null;
          } else if (updated.updatedAt.isAfter(_active.updatedAt) ||
              updated.messages.length > _active.messages.length ||
              updated.locked != _active.locked) {
            _active = updated;
          }
        } else if (_active.messages.isEmpty && merged.isNotEmpty && !_sending) {
          final requestedId = widget.initialSessionId?.trim();
          final target = (requestedId != null && requestedId.isNotEmpty)
              ? merged
                  .where((s) =>
                      s.id == requestedId &&
                      (!s.locked || _lockedChatsUnlocked))
                  .firstOrNull
              : null;
          if (target != null) {
            _active = target;
          } else if (unlockedFirst != null) {
            _active = unlockedFirst;
          }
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
        final next = _lockedChatsUnlocked
            ? (remaining.isNotEmpty ? remaining.first : null)
            : _firstUnlockedSession(remaining);
        _active = next ?? _createEmptySession(_active.mode);
      }
    });
  }

  void _startNewChat([ChatMode? mode]) {
    if (_sending) return;
    HapticFeedback.selectionClick();
    _flushDraftNow();
    _controller.clearError();
    final fresh = _createEmptySession(mode ?? ChatMode.listen);
    setState(() {
      _active = fresh;
      _editingMessageId = null;
      _showScrollToBottom = false;
      _pendingPhotos = const [];
      _pendingContexts = <CompanionContextKind>{};
    });
    unawaited(_restoreDraftFor(fresh));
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

  Future<LuneraContextSnapshot> _loadContextSnapshot() async {
    final snap = widget.contextSnapshotLoader != null
        ? await widget.contextSnapshotLoader!()
        : await LuneraContextSnapshot.loadFromContext(
            context,
            uid: _repo?.uid,
          );
    _contextSnapshot = snap;
    return snap;
  }

  Future<void> _openAttachSheet({bool expandPhotos = false}) async {
    if (_sending || _preparingPhoto) return;
    HapticFeedback.selectionClick();
    final snapshot = await _loadContextSnapshot();
    if (!mounted) return;

    await showSheet<void>(
      context,
      _CompanionAttachSheet(
        snapshot: snapshot,
        initialPhotos: _pendingPhotos,
        initialContexts: _pendingContexts,
        initialPhotosExpanded: expandPhotos,
        supportsCamera: _supportsCamera,
        onPickPhotos: (source, currentCount) =>
            _pickAndCompressPhotos(source, currentCount: currentCount),
        onChanged: (photos, contexts) {
          if (!mounted) return;
          setState(() {
            _pendingPhotos = photos;
            _pendingContexts = contexts;
          });
        },
      ),
    );
  }

  Future<List<ChatImageAttachment>> _pickAndCompressPhotos(
    ImageSource source, {
    required int currentCount,
  }) async {
    final remaining = kMaxChatPhotosPerMessage - currentCount;
    if (remaining <= 0) return const [];

    final rawFiles = <(Uint8List bytes, String? name)>[];
    try {
      if (widget.photoPicker != null) {
        final raw = await widget.photoPicker!(source);
        if (raw != null && raw.isNotEmpty) {
          rawFiles.add((raw, 'photo.jpg'));
        }
      } else if (source == ImageSource.gallery) {
        final pickedList = await Lock.instance.suppressLockDuring(() async {
          final picker = ImagePicker();
          return picker.pickMultiImage(
            maxWidth: 1600,
            maxHeight: 1600,
            imageQuality: 90,
            limit: remaining,
          );
        });
        for (final picked in pickedList.take(remaining)) {
          final bytes = await picked.readAsBytes();
          if (bytes.isNotEmpty) rawFiles.add((bytes, picked.name));
        }
      } else {
        final picked = await Lock.instance.suppressLockDuring(() async {
          final picker = ImagePicker();
          return picker.pickImage(
            source: ImageSource.camera,
            maxWidth: 1600,
            maxHeight: 1600,
            imageQuality: 90,
          );
        });
        if (picked != null) {
          final bytes = await picked.readAsBytes();
          if (bytes.isNotEmpty) rawFiles.add((bytes, picked.name));
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('Could not open photo picker.'))),
        );
      }
      return const [];
    }

    if (rawFiles.isEmpty || !mounted) return const [];

    setState(() => _preparingPhoto = true);
    final compressed = <ChatImageAttachment>[];
    for (final (bytes, name) in rawFiles) {
      final item = await compressCompanionPhoto(bytes, fileName: name);
      if (item != null) compressed.add(item);
    }
    if (!mounted) return compressed;
    setState(() => _preparingPhoto = false);

    if (compressed.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              tr('Could not process that photo. Please try a different image.')),
        ),
      );
    }
    return compressed;
  }

  Future<void> _sendMessage([
    String? presetText,
    List<ChatImageAttachment>? presetImages,
    String? presetContext,
    List<String>? presetContextTags,
  ]) async {
    if (_sending || _preparingPhoto) return;
    final raw = (presetText ?? _inputCtrl.text).trim();
    final photos = presetImages ?? _pendingPhotos;
    final selectedKinds = presetContext == null ? _pendingContexts : const <CompanionContextKind>{};

    String? attachedContext = presetContext;
    List<String> contextTags = presetContextTags ?? const [];
    final prefs = maybePrefsFrom(context);
    if (attachedContext == null && selectedKinds.isNotEmpty) {
      final snap = _contextSnapshot ?? await _loadContextSnapshot();
      if (!mounted) return;
      final built = snap.buildAttachedBlock(selectedKinds, lang: L10n.code);
      if (built.isNotEmpty) {
        attachedContext = built;
        contextTags = [
          for (final k in CompanionContextKind.values)
            if (selectedKinds.contains(k)) k.key,
        ];
      }
    }

    if (raw.isEmpty && photos.isEmpty && (attachedContext ?? '').isEmpty) return;

    HapticFeedback.lightImpact();
    if (presetText == null) {
      _draftSaveTimer?.cancel();
      _draftSaveTimer = null;
      final clearKey = _draftKeyFor(_active);
      _restoringDraft = true;
      _inputCtrl.clear();
      _restoringDraft = false;
      unawaited(CompanionChatStore.clearDraft(clearKey, uid: _repo?.uid));
      if (clearKey != '__new__') {
        unawaited(CompanionChatStore.clearDraft('__new__', uid: _repo?.uid));
      }
    }
    if (presetImages == null &&
        (_pendingPhotos.isNotEmpty || _pendingContexts.isNotEmpty)) {
      setState(() {
        _pendingPhotos = const [];
        _pendingContexts = <CompanionContextKind>{};
        _editingMessageId = null;
      });
    } else if (_editingMessageId != null) {
      setState(() => _editingMessageId = null);
    }

    final bond = companionChatBondInfo(_bondPats);
    final completed = await _controller.sendMessage(
      service: _service,
      session: _active,
      text: raw,
      images: photos,
      attachedContext: attachedContext,
      contextTags: contextTags,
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
    final retryImgs = _retryImages;
    final retryCtx = _retryAttachedContext;
    final retryTags = _retryContextTags;
    if ((prompt == null && retryImgs.isEmpty && retryCtx == null) || _sending) {
      return;
    }
    // Remove the trailing unanswered user message before retrying so it isn't duplicated.
    if (_active.messages.isNotEmpty && _active.messages.last.isUser) {
      final removed = _active.messages.last;
      if (removed.hasImage) {
        final ids = removed.allImageIds;
        await CompanionChatMediaStore.deleteLocal(ids, uid: _repo?.uid);
        unawaited(
          _repo?.deleteCompanionChatMedia(ids).catchError((_) {}),
        );
      }
      final trimmed = _active.copyWith(
        messages: _active.messages.sublist(0, _active.messages.length - 1),
      );
      setState(() => _active = trimmed);
    }
    await _sendMessage(prompt ?? '', retryImgs, retryCtx, retryTags);
  }

  void _stopGenerating() {
    if (!_sending) return;
    HapticFeedback.selectionClick();
    _controller.stopGenerating();
  }

  Future<void> _regenerateLastReply() async {
    if (_sending || _preparingPhoto || _active.messages.isEmpty) return;
    HapticFeedback.lightImpact();
    if (_editingMessageId != null) {
      setState(() => _editingMessageId = null);
    }
    final prefs = maybePrefsFrom(context);
    final bond = companionChatBondInfo(_bondPats);
    final completed = await _controller.regenerateLastReply(
      service: _service,
      session: _active,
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

  void _beginEditMessage(ChatMessage msg) {
    if (_sending || _preparingPhoto) return;
    HapticFeedback.selectionClick();
    _editCtrl.text = msg.text;
    _editCtrl.selection = TextSelection.collapsed(offset: msg.text.length);
    setState(() => _editingMessageId = msg.id);
  }

  void _cancelEditMessage() {
    if (_editingMessageId == null) return;
    setState(() => _editingMessageId = null);
  }

  Future<void> _submitEditedMessage() async {
    if (_sending || _preparingPhoto || _editingMessageId == null) return;
    final editedText = _editCtrl.text.trim();
    final lastUserIdx = _active.messages.lastIndexWhere((m) => m.isUser);
    if (lastUserIdx < 0) return;
    final targetMsg = _active.messages[lastUserIdx];
    if (editedText.isEmpty && !targetMsg.hasImage) return;

    HapticFeedback.lightImpact();
    setState(() => _editingMessageId = null);

    final prefs = maybePrefsFrom(context);
    final bond = companionChatBondInfo(_bondPats);
    final completed = await _controller.editAndResendLastUserMessage(
      service: _service,
      session: _active,
      newText: editedText,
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

  void _openHistorySheet() {
    HapticFeedback.selectionClick();
    final tokens = context.lunera;
    var searchQuery = '';
    var viewingLocked = _lockedChatsUnlocked && _active.locked;
    showSheet<void>(
      context,
      StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final unlockedSessions =
              _sessions.where((s) => !s.locked).toList();
          final lockedSessions =
              _sessions.where((s) => s.locked).toList();
          if (viewingLocked && (!_lockedChatsUnlocked || lockedSessions.isEmpty)) {
            viewingLocked = false;
          }
          final pool = viewingLocked ? lockedSessions : unlockedSessions;
          final q = searchQuery.trim().toLowerCase();
          final visibleSessions = q.isEmpty
              ? pool
              : pool.where((s) {
                  if (s.title.toLowerCase().contains(q)) return true;
                  return s.messages.any((m) => m.text.toLowerCase().contains(q));
                }).toList();

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  if (viewingLocked)
                    IconButton(
                      tooltip: tr('Back'),
                      constraints:
                          const BoxConstraints.tightFor(width: 34, height: 34),
                      padding: EdgeInsets.zero,
                      onPressed: () => setSheetState(() {
                        viewingLocked = false;
                        searchQuery = '';
                      }),
                      icon: Icon(LucideIcons.arrowLeft,
                          size: 18, color: tokens.textPrimary),
                    )
                  else
                    Icon(LucideIcons.messagesSquare,
                        size: 18, color: tokens.brandLavender),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            viewingLocked
                                ? tr('Locked chats')
                                : tr('Conversations'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: display(20, color: tokens.textPrimary),
                          ),
                        ),
                        if (_sessions.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.surface,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: tokens.border),
                            ),
                            child: Text(
                              viewingLocked
                                  ? '${lockedSessions.length}'
                                  : '${_sessions.length}/${ChatSessionRecord.maxSessions}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: tokens.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (viewingLocked)
                    TextButton.icon(
                      onPressed: () {
                        _relockLockedChats();
                        setSheetState(() {
                          viewingLocked = false;
                          searchQuery = '';
                        });
                      },
                      icon: const Icon(LucideIcons.lock, size: 15),
                      label: Text(tr('Lock again')),
                    )
                  else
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
              if (!viewingLocked && lockedSessions.isNotEmpty) ...[
                Material(
                  key: const ValueKey('locked_chats_folder_tile'),
                  color: tokens.elevatedSurface.withValues(alpha: 0.72),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: tokens.brandLavender.withValues(alpha: 0.35),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 2,
                    ),
                    leading: Icon(
                      _lockedChatsUnlocked
                          ? LucideIcons.lockOpen
                          : LucideIcons.lock,
                      size: 17,
                      color: tokens.brandLavender,
                    ),
                    title: Text(
                      tr('Locked chats'),
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: tokens.textPrimary,
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.primary.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${lockedSessions.length}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: tokens.brandLavender,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(LucideIcons.chevronRight,
                            size: 16, color: tokens.textSecondary),
                      ],
                    ),
                    onTap: () async {
                      if (!_lockedChatsUnlocked) {
                        final ok = await _verifyLockedChatAccess();
                        if (!ok || !mounted || !sheetCtx.mounted) return;
                        setState(() => _lockedChatsUnlocked = true);
                      }
                      setSheetState(() {
                        viewingLocked = true;
                        searchQuery = '';
                      });
                    },
                  ),
                ),
                gap(8),
              ],
              if (pool.isNotEmpty) ...[
                TextField(
                  key: const ValueKey('history_search_field'),
                  onChanged: (v) => setSheetState(() => searchQuery = v),
                  style: TextStyle(fontSize: 13, color: tokens.textPrimary),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: viewingLocked
                        ? tr('Search locked chats...')
                        : tr('Search conversations...'),
                    prefixIcon: Icon(
                      LucideIcons.search,
                      size: 16,
                      color: tokens.textSecondary,
                    ),
                    prefixIconConstraints: const BoxConstraints(
                      minWidth: 38,
                      minHeight: 36,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                  ),
                ),
                gap(8),
              ],
              if (_sessions.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    tr('No saved conversations yet. Start talking whenever you feel ready.'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: tokens.textSecondary, fontSize: 13),
                  ),
                )
              else if (pool.isEmpty && !viewingLocked)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    tr('All saved conversations are currently locked.'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: tokens.textSecondary, fontSize: 13),
                  ),
                )
              else if (visibleSessions.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    tr('No matching conversations.'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: tokens.textSecondary, fontSize: 13),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 340),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: visibleSessions.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (ctx, i) {
                      final s = visibleSessions[i];
                      final isCurrent = s.id == _active.id;
                      final canSummarize =
                          s.messages.isNotEmpty && _canSaveJournal;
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
                          contentPadding:
                              const EdgeInsets.fromLTRB(12, 4, 4, 4),
                          onTap: () {
                            Navigator.pop(ctx);
                            if (_sending) return;
                            HapticFeedback.selectionClick();
                            _flushDraftNow();
                            _controller.clearError();
                            setState(() {
                              _active = s;
                              _editingMessageId = null;
                              _showScrollToBottom = false;
                              _pendingPhotos = const [];
                              _pendingContexts = <CompanionContextKind>{};
                            });
                            unawaited(_restoreDraftFor(s));
                            _scrollToBottom();
                          },
                          title: Text(
                            s.title.isEmpty
                                ? tr('Quiet conversation')
                                : s.title,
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
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: s.locked
                                    ? tr('Unlock chat')
                                    : tr('Lock chat'),
                                constraints: const BoxConstraints.tightFor(
                                  width: 30,
                                  height: 32,
                                ),
                                padding: EdgeInsets.zero,
                                icon: Icon(
                                  s.locked
                                      ? LucideIcons.lockOpen
                                      : LucideIcons.lock,
                                  size: 14.5,
                                  color: s.locked
                                      ? tokens.brandLavender
                                      : tokens.textSecondary,
                                ),
                                onPressed: () async {
                                  final changed = await _toggleSessionLock(s);
                                  if (changed && sheetCtx.mounted) {
                                    setSheetState(() {});
                                  }
                                },
                              ),
                              IconButton(
                                tooltip: tr('Rename conversation'),
                                constraints: const BoxConstraints.tightFor(
                                  width: 30,
                                  height: 32,
                                ),
                                padding: EdgeInsets.zero,
                                icon: Icon(LucideIcons.pencil,
                                    size: 14.5, color: tokens.textSecondary),
                                onPressed: () async {
                                  final renamed =
                                      await _openRenameSessionDialog(ctx, s);
                                  if (renamed != null && renamed.isNotEmpty) {
                                    await _renameSession(s, renamed);
                                    if (sheetCtx.mounted) {
                                      setSheetState(() {});
                                    }
                                  }
                                },
                              ),
                              if (canSummarize)
                                IconButton(
                                  tooltip: tr('Summarize to Journal'),
                                  constraints: const BoxConstraints.tightFor(
                                    width: 30,
                                    height: 32,
                                  ),
                                  padding: EdgeInsets.zero,
                                  icon: Icon(LucideIcons.bookHeart,
                                      size: 15, color: tokens.brandLavender),
                                  onPressed: () async {
                                    Navigator.pop(ctx);
                                    if (mounted) {
                                      await _openJournalSummaryPreviewSheet(
                                        s,
                                        deleteAfterSave: false,
                                      );
                                    }
                                  },
                                ),
                              IconButton(
                                tooltip: tr('Delete conversation'),
                                constraints: const BoxConstraints.tightFor(
                                  width: 30,
                                  height: 32,
                                ),
                                padding: EdgeInsets.zero,
                                icon: Icon(LucideIcons.trash2,
                                    size: 15, color: tokens.textSecondary),
                                onPressed: () async {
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
                                            canSummarize
                                                ? 'summarize'
                                                : 'delete',
                                          ),
                                          icon: Icon(
                                            canSummarize
                                                ? LucideIcons.bookHeart
                                                : LucideIcons.trash2,
                                            size: 16,
                                          ),
                                          label: Text(
                                            canSummarize
                                                ? tr(
                                                    'Summarize to Journal & Delete')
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
                                      await _openJournalSummaryPreviewSheet(
                                        s,
                                        deleteAfterSave: true,
                                      );
                                    }
                                  }
                                },
                              ),
                            ],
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
                    style:
                        TextStyle(fontSize: 11.5, color: tokens.textSecondary),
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
          );
        },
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
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    tr('Chatroom'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: display(16.5,
                                        weight: FontWeight.w700,
                                        color: tokens.textPrimary),
                                  ),
                                ),
                                if (_active.locked) ...[
                                  const SizedBox(width: 6),
                                  Tooltip(
                                    message: tr('Locked chat'),
                                    child: Icon(
                                      LucideIcons.lock,
                                      size: 13.5,
                                      color: accent,
                                    ),
                                  ),
                                ],
                              ],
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
                              tr('Messages and attached photos are processed privately online. Photo EXIF metadata is stripped automatically, and your logs are never shared unless you attach them.'),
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

                // Messages Area + Floating Scroll-to-Bottom Button
                Expanded(
                  child: _loading
                      ? const LuneraChatSkeleton()
                      : _active.messages.isEmpty && !_sendingActive
                          ? _buildWelcomeEmptyState(tokens, accent)
                          : Builder(
                              builder: (context) {
                                final lastUserIdx = _active.messages
                                    .lastIndexWhere((m) => m.isUser);
                                final lastIdx = _active.messages.length - 1;
                                return Stack(
                                  children: [
                                    ListView.builder(
                                      controller: _scrollCtrl,
                                      padding: const EdgeInsets.fromLTRB(
                                          16, 10, 16, 16),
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
                                        final isLastUser =
                                            msg.isUser && index == lastUserIdx;
                                        final isLastMsg = index == lastIdx;
                                        final canAct =
                                            !_sending && !_preparingPhoto;
                                        final canRegenerate = canAct &&
                                            isLastMsg &&
                                            (!msg.isUser || isLastUser);
                                        return _MessageBubble(
                                          text: msg.text,
                                          imageIds: msg.allImageIds,
                                          contextTags: msg.contextTags,
                                          isUser: msg.isUser,
                                          isStreaming: false,
                                          loadingLabel: loadingLabel,
                                          timestamp: msg.at,
                                          accent: accent,
                                          uid: _repo?.uid,
                                          repo: _repo,
                                          isEditing:
                                              _editingMessageId == msg.id,
                                          editController: _editCtrl,
                                          onEdit: canAct && isLastUser
                                              ? () => _beginEditMessage(msg)
                                              : null,
                                          onCancelEdit: _cancelEditMessage,
                                          onSubmitEdit: _submitEditedMessage,
                                          onRegenerate: canRegenerate
                                              ? _regenerateLastReply
                                              : null,
                                          onRemember: canAct &&
                                                  msg.text.trim().isNotEmpty
                                              ? () =>
                                                  _openRememberMessageDialog(
                                                      msg.text)
                                              : null,
                                          onSaveToJournal: canAct &&
                                                  _canSaveJournal &&
                                                  (msg.text.trim().isNotEmpty ||
                                                      msg.hasImage)
                                              ? () =>
                                                  _openSaveMessageToJournalSheet(
                                                    msg.text,
                                                    chatImageIds:
                                                        msg.allImageIds,
                                                  )
                                              : null,
                                        );
                                      },
                                    ),
                                    Positioned(
                                      right: 16,
                                      bottom: 10,
                                      child: IgnorePointer(
                                        ignoring: !_showScrollToBottom,
                                        child: AnimatedOpacity(
                                          duration: MediaQuery
                                                  .disableAnimationsOf(context)
                                              ? Duration.zero
                                              : const Duration(
                                                  milliseconds: 180),
                                          opacity:
                                              _showScrollToBottom ? 1.0 : 0.0,
                                          child: Material(
                                            color: tokens.elevatedSurface,
                                            elevation: 4,
                                            shadowColor: Colors.black
                                                .withValues(alpha: 0.4),
                                            shape: CircleBorder(
                                              side: BorderSide(
                                                color: accent.withValues(
                                                    alpha: 0.45),
                                              ),
                                            ),
                                            clipBehavior: Clip.antiAlias,
                                            child: IconButton(
                                              tooltip: tr('Scroll to bottom'),
                                              constraints:
                                                  const BoxConstraints.tightFor(
                                                width: 38,
                                                height: 38,
                                              ),
                                              padding: EdgeInsets.zero,
                                              onPressed: () =>
                                                  _scrollToBottom(),
                                              icon: Icon(
                                                LucideIcons.arrowDown,
                                                size: 18,
                                                color: accent,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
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
                            child: Text(
                              _errorBanner!,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.4,
                                color: tokens.textPrimary,
                              ),
                            ),
                          ),
                          if (_retryPrompt != null ||
                              _retryImages.isNotEmpty ||
                              _retryAttachedContext != null)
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
                    !_hasAttachments &&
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
                      else if (_hasAttachments)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: SizedBox(
                            height: 34,
                            child: ListView(
                              scrollDirection: Axis.horizontal,
                              children: [
                                if (_pendingPhotos.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: _StagingPill(
                                      icon: LucideIcons.image,
                                      label: tr(
                                        '{0} {0?photo|photos}',
                                        [_pendingPhotos.length],
                                      ),
                                      accent: tokens.brandLavender,
                                      onTap: _sending
                                          ? null
                                          : () => _openAttachSheet(
                                                expandPhotos: true,
                                              ),
                                      onRemove: _sending
                                          ? null
                                          : () => setState(
                                                () => _pendingPhotos = const [],
                                              ),
                                    ),
                                  ),
                                for (final kind in CompanionContextKind.values)
                                  if (_pendingContexts.contains(kind))
                                    Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: _StagingPill(
                                        label: kind.labelFor(L10n.code),
                                        accent: kind.isCareDetail
                                            ? tokens.warning
                                            : tokens.brandLavender,
                                        onTap: _sending
                                            ? null
                                            : () => _openAttachSheet(),
                                        onRemove: _sending
                                            ? null
                                            : () => setState(() {
                                                  _pendingContexts = {
                                                    ..._pendingContexts
                                                  }..remove(kind);
                                                }),
                                      ),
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
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Positioned.fill(
                                  child: IconButton(
                                    tooltip: tr('Attach'),
                                    style: IconButton.styleFrom(
                                      backgroundColor: _hasAttachments
                                          ? accent.withValues(alpha: 0.2)
                                          : tokens.surface,
                                      foregroundColor: _hasAttachments
                                          ? accent
                                          : tokens.textSecondary,
                                      side: BorderSide(
                                        color: _hasAttachments
                                            ? accent.withValues(alpha: 0.5)
                                            : tokens.border,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    onPressed: (_sending || _preparingPhoto)
                                        ? null
                                        : () => _openAttachSheet(),
                                    icon: const Icon(LucideIcons.plus, size: 19),
                                  ),
                                ),
                                if (_attachmentCount > 0)
                                  Positioned(
                                    top: -4,
                                    right: -4,
                                    child: IgnorePointer(
                                      child: Container(
                                        constraints: const BoxConstraints(
                                          minWidth: 18,
                                          minHeight: 18,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: tokens.primary,
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          border: Border.all(
                                            color: tokens.sectionBackground,
                                            width: 1.5,
                                          ),
                                        ),
                                        alignment: Alignment.center,
                                        child: Text(
                                          '$_attachmentCount',
                                          style: const TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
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
                                hintText: _hasAttachments
                                    ? tr('Add a message (optional)...')
                                    : tr('Write whatever is on your mind...'),
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 11),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Semantics(
                            button: true,
                            enabled: _sending || !_preparingPhoto,
                            label: _sending
                                ? tr('Stop generating')
                                : tr('Send message'),
                            child: Tooltip(
                              message: _sending
                                  ? tr('Stop generating')
                                  : tr('Send message'),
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
                                    ? accent.withValues(alpha: 0.65)
                                    : (_preparingPhoto
                                        ? tokens.border
                                        : Colors.transparent),
                              ),
                              boxShadow: _sending
                                  ? [
                                      BoxShadow(
                                        color: accent.withValues(alpha: 0.25),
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
                                onTap: _sending
                                    ? _stopGenerating
                                    : (_preparingPhoto
                                        ? null
                                        : () => _sendMessage()),
                                child: Center(
                                  child: AnimatedSwitcher(
                                    duration: MediaQuery.disableAnimationsOf(context)
                                        ? Duration.zero
                                        : const Duration(milliseconds: 180),
                                    child: _sending
                                        ? Container(
                                            key: const ValueKey('send_stop'),
                                            width: 14,
                                            height: 14,
                                            decoration: BoxDecoration(
                                              color: accent,
                                              borderRadius:
                                                  BorderRadius.circular(3.5),
                                            ),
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
                'Natural, fluent everyday flow with the ease of a close friend.'),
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

class _StagingPill extends StatelessWidget {
  const _StagingPill({
    this.icon,
    required this.label,
    required this.accent,
    this.onTap,
    this.onRemove,
  });

  final IconData? icon;
  final String label;
  final Color accent;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    return Material(
      color: tokens.elevatedSurface,
      shape: StadiumBorder(
        side: BorderSide(color: accent.withValues(alpha: 0.4)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 13.5, color: accent),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: tokens.textPrimary,
                ),
              ),
              const SizedBox(width: 2),
              InkResponse(
                onTap: onRemove,
                radius: 14,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    LucideIcons.x,
                    size: 12.5,
                    color: tokens.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompanionAttachSheet extends StatefulWidget {
  const _CompanionAttachSheet({
    required this.snapshot,
    required this.initialPhotos,
    required this.initialContexts,
    required this.initialPhotosExpanded,
    required this.supportsCamera,
    required this.onPickPhotos,
    required this.onChanged,
  });

  final LuneraContextSnapshot snapshot;
  final List<ChatImageAttachment> initialPhotos;
  final Set<CompanionContextKind> initialContexts;
  final bool initialPhotosExpanded;
  final bool supportsCamera;
  final Future<List<ChatImageAttachment>> Function(
    ImageSource source,
    int currentCount,
  ) onPickPhotos;
  final void Function(
    List<ChatImageAttachment> photos,
    Set<CompanionContextKind> contexts,
  ) onChanged;

  @override
  State<_CompanionAttachSheet> createState() => _CompanionAttachSheetState();
}

class _CompanionAttachSheetState extends State<_CompanionAttachSheet> {
  late List<ChatImageAttachment> _photos;
  late Set<CompanionContextKind> _selected;
  late bool _photosExpanded;
  bool _careExpanded = false;
  bool _previewExpanded = false;
  bool _picking = false;

  @override
  void initState() {
    super.initState();
    _photos = List<ChatImageAttachment>.from(widget.initialPhotos);
    _selected = Set<CompanionContextKind>.from(widget.initialContexts);
    _photosExpanded = widget.initialPhotosExpanded || _photos.isNotEmpty;
    _careExpanded = _selected.any((k) => k.isCareDetail);
  }

  void _emit() {
    widget.onChanged(
      List<ChatImageAttachment>.unmodifiable(_photos),
      Set<CompanionContextKind>.from(_selected),
    );
  }

  Future<void> _pick(ImageSource source) async {
    if (_picking || _photos.length >= kMaxChatPhotosPerMessage) return;
    setState(() => _picking = true);
    try {
      final added = await widget.onPickPhotos(source, _photos.length);
      if (!mounted || added.isEmpty) return;
      final remaining = kMaxChatPhotosPerMessage - _photos.length;
      setState(() {
        _photos = [..._photos, ...added.take(remaining)];
        _photosExpanded = true;
      });
      _emit();
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  IconData _iconFor(CompanionContextKind kind) => switch (kind) {
        CompanionContextKind.mood => LucideIcons.smile,
        CompanionContextKind.routine => LucideIcons.clock,
        CompanionContextKind.workout => LucideIcons.dumbbell,
        CompanionContextKind.voice => LucideIcons.audioLines,
        CompanionContextKind.journey => LucideIcons.sparkles,
        CompanionContextKind.regimen => LucideIcons.pill,
        CompanionContextKind.labs => LucideIcons.activity,
        CompanionContextKind.supplies => LucideIcons.package,
        CompanionContextKind.body => LucideIcons.ruler,
      };

  Widget _buildContextRow(
    LuneraColors tokens,
    CompanionContextItem item,
  ) {
    final isCare = item.kind.isCareDetail;
    final selected = _selected.contains(item.kind);
    final accent = isCare ? tokens.warning : tokens.brandLavender;
    final enabled = item.hasData;

    return InkWell(
      onTap: enabled
          ? () {
              HapticFeedback.selectionClick();
              setState(() {
                if (selected) {
                  _selected.remove(item.kind);
                } else {
                  _selected.add(item.kind);
                }
              });
              _emit();
            }
          : null,
      child: Container(
        constraints: const BoxConstraints(minHeight: 50),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.10) : Colors.transparent,
          border: Border(
            bottom: BorderSide(color: tokens.border.withValues(alpha: 0.6)),
          ),
        ),
        child: Opacity(
          opacity: enabled ? 1.0 : 0.55,
          child: Row(
            children: [
              Icon(
                _iconFor(item.kind),
                size: 17,
                color: selected ? accent : tokens.textSecondary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            item.title,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: tokens.textPrimary,
                            ),
                          ),
                        ),
                        if (isCare) ...[
                          const SizedBox(width: 6),
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: tokens.warning,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                      item.subtitle,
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
              const SizedBox(width: 10),
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: selected ? accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: selected ? accent : tokens.border,
                    width: 1.5,
                  ),
                ),
                child: selected
                    ? Icon(
                        LucideIcons.check,
                        size: 13,
                        color: tokens.sectionBackground,
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    final lang = L10n.code;
    final items = widget.snapshot.buildItems(lang: lang);
    final dailyItems = items.where((i) => !i.kind.isCareDetail).toList();
    final careItems = items.where((i) => i.kind.isCareDetail).toList();
    final careSelectedCount =
        careItems.where((i) => _selected.contains(i.kind)).length;
    final previewText = widget.snapshot.buildAttachedBlock(_selected, lang: lang);
    final total = _photos.length + _selected.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                tr('Attach to this message'),
                style: display(18, color: tokens.textPrimary),
              ),
            ),
            IconButton(
              tooltip: tr('Dismiss'),
              onPressed: () => Navigator.pop(context),
              icon: Icon(LucideIcons.x, size: 18, color: tokens.textSecondary),
            ),
          ],
        ),
        Divider(height: 1, color: tokens.border.withValues(alpha: 0.7)),

        // 1. Single Photo Row (expands inline strip on tap)
        InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => _photosExpanded = !_photosExpanded);
          },
          child: Container(
            constraints: const BoxConstraints(minHeight: 50),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
            decoration: BoxDecoration(
              color: _photos.isNotEmpty
                  ? tokens.brandLavender.withValues(alpha: 0.08)
                  : Colors.transparent,
              border: Border(
                bottom: BorderSide(color: tokens.border.withValues(alpha: 0.6)),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  LucideIcons.image,
                  size: 17,
                  color: _photos.isNotEmpty
                      ? tokens.brandLavender
                      : tokens.textSecondary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('Photos'),
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: tokens.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        _photos.isEmpty
                            ? tr('Add up to 4 photos')
                            : tr('{0} of 4 photos selected', [_photos.length]),
                        style: TextStyle(
                          fontSize: 11.5,
                          color: tokens.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  _photosExpanded
                      ? LucideIcons.chevronUp
                      : LucideIcons.chevronDown,
                  size: 16,
                  color: tokens.textSecondary,
                ),
              ],
            ),
          ),
        ),
        if (_photosExpanded)
          Container(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 12),
            decoration: BoxDecoration(
              color: tokens.background.withValues(alpha: 0.55),
              border: Border(
                bottom: BorderSide(color: tokens.border.withValues(alpha: 0.6)),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_photos.isNotEmpty) ...[
                  SizedBox(
                    height: 60,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _photos.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (_, i) {
                        final photo = _photos[i];
                        return Stack(
                          clipBehavior: Clip.none,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(11),
                              child: Image.memory(
                                photo.bytes,
                                width: 58,
                                height: 58,
                                fit: BoxFit.cover,
                              ),
                            ),
                            Positioned(
                              top: 2,
                              right: 2,
                              child: GestureDetector(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() {
                                    _photos = [..._photos]..removeAt(i);
                                  });
                                  _emit();
                                },
                                child: Container(
                                  width: 20,
                                  height: 20,
                                  decoration: BoxDecoration(
                                    color: tokens.sectionBackground
                                        .withValues(alpha: 0.85),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    LucideIcons.x,
                                    size: 12,
                                    color: tokens.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  gap(8),
                ],
                if (_photos.length < kMaxChatPhotosPerMessage)
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _picking
                            ? null
                            : () => _pick(ImageSource.gallery),
                        icon: const Icon(LucideIcons.imagePlus, size: 15),
                        label: Text(tr('Choose from gallery')),
                      ),
                      if (widget.supportsCamera)
                        OutlinedButton.icon(
                          onPressed: _picking
                              ? null
                              : () => _pick(ImageSource.camera),
                          icon: const Icon(LucideIcons.camera, size: 15),
                          label: Text(tr('Take a photo')),
                        ),
                    ],
                  ),
                const SizedBox(height: 5),
                Text(
                  tr('EXIF metadata is removed automatically.'),
                  style: TextStyle(
                    fontSize: 11,
                    color: tokens.textSecondary,
                  ),
                ),
              ],
            ),
          ),

        // 2. Five Everyday Lunera Context Rows
        for (final item in dailyItems) _buildContextRow(tokens, item),

        // 3. Progressive Disclosure Accordion for Care & Tracking
        InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => _careExpanded = !_careExpanded);
          },
          child: Container(
            constraints: const BoxConstraints(minHeight: 46),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
            decoration: BoxDecoration(
              color: tokens.background.withValues(alpha: 0.35),
              border: Border(
                bottom: BorderSide(color: tokens.border.withValues(alpha: 0.6)),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: tokens.warning,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    careSelectedCount > 0
                        ? '${tr('Care & tracking data ({0})', [careItems.length])} · $careSelectedCount'
                        : tr('Care & tracking data ({0})', [careItems.length]),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: careSelectedCount > 0
                          ? tokens.warning
                          : tokens.textSecondary,
                    ),
                  ),
                ),
                Icon(
                  _careExpanded
                      ? LucideIcons.chevronUp
                      : LucideIcons.chevronDown,
                  size: 16,
                  color: tokens.textSecondary,
                ),
              ],
            ),
          ),
        ),
        if (_careExpanded)
          for (final item in careItems) _buildContextRow(tokens, item),

        gap(10),

        // 4. Collapsible Verbatim Shared Summary Preview
        InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => _previewExpanded = !_previewExpanded);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _selected.isNotEmpty
                        ? tr('Preview shared summary ({0})', [_selected.length])
                        : tr('Preview shared summary'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: tokens.textSecondary,
                    ),
                  ),
                ),
                Text(
                  tr('On-device'),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: tokens.success,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  _previewExpanded
                      ? LucideIcons.chevronUp
                      : LucideIcons.chevronDown,
                  size: 15,
                  color: tokens.textSecondary,
                ),
              ],
            ),
          ),
        ),
        if (_previewExpanded) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: tokens.background,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: tokens.border),
            ),
            child: Text(
              previewText.isNotEmpty
                  ? previewText
                  : tr('No Lunera context selected. Normal chats stay completely separate from your logs.'),
              style: TextStyle(
                fontSize: 11.5,
                height: 1.5,
                fontStyle:
                    previewText.isEmpty ? FontStyle.italic : FontStyle.normal,
                color: previewText.isEmpty
                    ? tokens.textSecondary
                    : tokens.textPrimary,
              ),
            ),
          ),
        ],
        gap(12),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            total > 0 ? tr('Attach ({0})', [total]) : tr('Done'),
          ),
        ),
      ],
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.text,
    this.imageIds = const [],
    this.contextTags = const [],
    required this.isUser,
    required this.isStreaming,
    required this.loadingLabel,
    required this.timestamp,
    required this.accent,
    required this.uid,
    required this.repo,
    this.isEditing = false,
    this.editController,
    this.onEdit,
    this.onCancelEdit,
    this.onSubmitEdit,
    this.onRegenerate,
    this.onRemember,
    this.onSaveToJournal,
  });

  final String text;
  final List<String> imageIds;
  final List<String> contextTags;
  final bool isUser;
  final bool isStreaming;
  final String loadingLabel;
  final DateTime timestamp;
  final Color accent;
  final String? uid;
  final Repo? repo;
  final bool isEditing;
  final TextEditingController? editController;
  final VoidCallback? onEdit;
  final VoidCallback? onCancelEdit;
  final VoidCallback? onSubmitEdit;
  final VoidCallback? onRegenerate;
  final VoidCallback? onRemember;
  final VoidCallback? onSaveToJournal;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    final timeStr = DateFormat('HH:mm').format(timestamp);
    final imgs = imageIds;
    final tagLabels = [
      for (final raw in contextTags)
        if (CompanionContextKind.fromKey(raw) != null)
          CompanionContextKind.fromKey(raw)!.labelFor(L10n.code),
    ];

    final baseTextStyle = TextStyle(
      fontSize: 13.5,
      height: 1.48,
      color: isUser ? Colors.white : tokens.textPrimary,
    );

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
              if (imgs.length == 1) ...[
                _ChatPhotoPreview(
                  imageId: imgs.first,
                  uid: uid,
                  repo: repo,
                ),
                if (tagLabels.isNotEmpty || text.isNotEmpty || isEditing)
                  const SizedBox(height: 8),
              ] else if (imgs.length > 1) ...[
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 6,
                    mainAxisSpacing: 6,
                    childAspectRatio: 1.15,
                  ),
                  itemCount: imgs.length,
                  itemBuilder: (_, i) => _ChatPhotoPreview(
                    imageId: imgs[i],
                    uid: uid,
                    repo: repo,
                    compact: true,
                  ),
                ),
                if (tagLabels.isNotEmpty || text.isNotEmpty || isEditing)
                  const SizedBox(height: 8),
              ],
              if (tagLabels.isNotEmpty) ...[
                Text(
                  tagLabels.join(' · '),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: isUser
                        ? Colors.white.withValues(alpha: 0.88)
                        : tokens.brandLavender,
                  ),
                ),
                if (text.isNotEmpty || isEditing) const SizedBox(height: 5),
              ],
              if (isEditing && editController != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      key: const ValueKey('edit_message_field'),
                      controller: editController,
                      autofocus: true,
                      minLines: 1,
                      maxLines: 5,
                      maxLength: ChatSessionRecord.maxMessageChars,
                      style: const TextStyle(
                        fontSize: 13.5,
                        height: 1.45,
                        color: Colors.white,
                      ),
                      cursorColor: Colors.white,
                      decoration: InputDecoration(
                        counterText: '',
                        isDense: true,
                        filled: true,
                        fillColor:
                            tokens.sectionBackground.withValues(alpha: 0.35),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(
                            color: Colors.white.withValues(alpha: 0.3),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(
                            color: Colors.white.withValues(alpha: 0.3),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: Colors.white),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor:
                                Colors.white.withValues(alpha: 0.88),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: onCancelEdit,
                          child: Text(
                            tr('Cancel'),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        const SizedBox(width: 6),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: tokens.sectionBackground,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: onSubmitEdit,
                          child: Text(
                            tr('Save & Resend'),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                )
              else if (isStreaming && text.isEmpty)
                AiShimmerIndicator(
                  label: loadingLabel,
                  accent: accent,
                )
              else if (text.isNotEmpty)
                isUser
                    ? SelectableText(
                        text,
                        style: baseTextStyle,
                      )
                    : _MarkdownMessageText(
                        text: text,
                        style: baseTextStyle,
                        accent: accent,
                        tokens: tokens,
                      ),
              if (!isEditing) ...[
                const SizedBox(height: 5),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isUser) ...[
                      if (onEdit != null) ...[
                        _BubbleActionIcon(
                          icon: LucideIcons.pencil,
                          tooltip: tr('Edit message'),
                          color: Colors.white.withValues(alpha: 0.86),
                          onTap: onEdit!,
                        ),
                        const SizedBox(width: 4),
                      ],
                      if (onRegenerate != null) ...[
                        _BubbleActionIcon(
                          icon: LucideIcons.rotateCcw,
                          tooltip: tr('Regenerate'),
                          color: Colors.white.withValues(alpha: 0.86),
                          onTap: onRegenerate!,
                        ),
                        const SizedBox(width: 4),
                      ],
                      if (onRemember != null || onSaveToJournal != null) ...[
                        _BubbleSaveMenu(
                          color: Colors.white.withValues(alpha: 0.86),
                          onRemember: onRemember,
                          onSaveToJournal: onSaveToJournal,
                        ),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        timeStr,
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.white.withValues(alpha: 0.94),
                        ),
                      ),
                    ] else ...[
                      Text(
                        timeStr,
                        style: TextStyle(
                          fontSize: 11,
                          color: tokens.textSecondary,
                        ),
                      ),
                      if (!isStreaming && text.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        _CopyActionButton(
                          text: text,
                          color: tokens.textSecondary,
                          copiedColor: tokens.success,
                        ),
                        if (onRemember != null || onSaveToJournal != null) ...[
                          const SizedBox(width: 2),
                          _BubbleSaveMenu(
                            color: tokens.textSecondary,
                            onRemember: onRemember,
                            onSaveToJournal: onSaveToJournal,
                          ),
                        ],
                        if (onRegenerate != null) ...[
                          const SizedBox(width: 2),
                          _BubbleActionIcon(
                            icon: LucideIcons.rotateCcw,
                            tooltip: tr('Regenerate'),
                            color: tokens.textSecondary,
                            onTap: onRegenerate!,
                          ),
                        ],
                      ],
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _BubbleActionIcon extends StatelessWidget {
  const _BubbleActionIcon({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkResponse(
        onTap: onTap,
        radius: 16,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(icon, size: 13.5, color: color),
        ),
      ),
    );
  }
}

class _BubbleSaveMenu extends StatelessWidget {
  const _BubbleSaveMenu({
    required this.color,
    this.onRemember,
    this.onSaveToJournal,
  });

  final Color color;
  final VoidCallback? onRemember;
  final VoidCallback? onSaveToJournal;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    return PopupMenuButton<String>(
      tooltip: tr('Save message'),
      padding: EdgeInsets.zero,
      color: tokens.elevatedSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: tokens.border),
      ),
      onSelected: (value) {
        if (value == 'remember') {
          onRemember?.call();
        } else if (value == 'journal') {
          onSaveToJournal?.call();
        }
      },
      itemBuilder: (_) => [
        if (onRemember != null)
          PopupMenuItem<String>(
            value: 'remember',
            child: Row(
              children: [
                Icon(LucideIcons.sparkles,
                    size: 15, color: tokens.brandLavender),
                const SizedBox(width: 10),
                Text(
                  tr('Remember this'),
                  style: TextStyle(fontSize: 13, color: tokens.textPrimary),
                ),
              ],
            ),
          ),
        if (onSaveToJournal != null)
          PopupMenuItem<String>(
            value: 'journal',
            child: Row(
              children: [
                Icon(LucideIcons.bookHeart,
                    size: 15, color: tokens.brandLavender),
                const SizedBox(width: 10),
                Text(
                  tr('Save to Journal'),
                  style: TextStyle(fontSize: 13, color: tokens.textPrimary),
                ),
              ],
            ),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Icon(LucideIcons.bookmarkPlus, size: 13.5, color: color),
      ),
    );
  }
}

class _CopyActionButton extends StatefulWidget {
  const _CopyActionButton({
    required this.text,
    required this.color,
    required this.copiedColor,
  });

  final String text;
  final Color color;
  final Color copiedColor;

  @override
  State<_CopyActionButton> createState() => _CopyActionButtonState();
}

class _CopyActionButtonState extends State<_CopyActionButton> {
  bool _copied = false;
  Timer? _resetTimer;

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.text));
    HapticFeedback.selectionClick();
    if (!mounted) return;
    setState(() => _copied = true);
    _resetTimer?.cancel();
    _resetTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: _copied ? tr('Copied') : tr('Copy'),
      child: InkResponse(
        onTap: _copy,
        radius: 16,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(
            _copied ? LucideIcons.check : LucideIcons.copy,
            size: 13.5,
            color: _copied ? widget.copiedColor : widget.color,
          ),
        ),
      ),
    );
  }
}

/// Lightweight, dependency-free Markdown renderer for companion replies.
/// Supports bold, italic, strikethrough, inline code, fenced code blocks,
/// headings, bullet/numbered lists, blockquotes, and horizontal rules while
/// remaining safe with incomplete syntax during streaming.
class _MarkdownMessageText extends StatelessWidget {
  const _MarkdownMessageText({
    required this.text,
    required this.style,
    required this.accent,
    required this.tokens,
  });

  final String text;
  final TextStyle style;
  final Color accent;
  final LuneraColors tokens;

  static final RegExp _inlinePattern = RegExp(
    r'`([^`\n]+)`'
    r'|\*\*\*([^*\n]+)\*\*\*'
    r'|\*\*([^*\n]+(?:\*(?!\*)[^*\n]*)*)\*\*'
    r'|__([^_\n]+)__'
    r'|~~([^~\n]+)~~'
    r'|\*([^*\n]+)\*'
    r'|(?<!\w)_([^_\n]+)_(?!\w)',
  );

  static final RegExp _headingPattern = RegExp(r'^(#{1,3})\s+(.+)$');
  static final RegExp _bulletPattern = RegExp(r'^\s*[-*•]\s+(.+)$');
  static final RegExp _numberedPattern = RegExp(r'^\s*(\d+\.)\s+(.+)$');
  static final RegExp _rulePattern = RegExp(r'^\s*(?:---+|\*\*\*+)\s*$');

  List<InlineSpan> _buildInlineSpans(String input, TextStyle base) {
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final m in _inlinePattern.allMatches(input)) {
      if (m.start > cursor) {
        spans.add(TextSpan(text: input.substring(cursor, m.start)));
      }
      if (m.group(1) != null) {
        spans.add(
          TextSpan(
            text: ' ${m.group(1)!} ',
            style: base.copyWith(
              fontFamily: 'monospace',
              fontSize: (base.fontSize ?? 13.5) - 1.0,
              color: accent,
              backgroundColor:
                  tokens.sectionBackground.withValues(alpha: 0.72),
            ),
          ),
        );
      } else if (m.group(2) != null) {
        spans.add(
          TextSpan(
            text: m.group(2)!,
            style: base.copyWith(
              fontWeight: FontWeight.w700,
              fontStyle: FontStyle.italic,
            ),
          ),
        );
      } else if (m.group(3) != null || m.group(4) != null) {
        spans.add(
          TextSpan(
            text: m.group(3) ?? m.group(4)!,
            style: base.copyWith(fontWeight: FontWeight.w700),
          ),
        );
      } else if (m.group(5) != null) {
        spans.add(
          TextSpan(
            text: m.group(5)!,
            style: base.copyWith(decoration: TextDecoration.lineThrough),
          ),
        );
      } else if (m.group(6) != null || m.group(7) != null) {
        spans.add(
          TextSpan(
            text: m.group(6) ?? m.group(7)!,
            style: base.copyWith(fontStyle: FontStyle.italic),
          ),
        );
      }
      cursor = m.end;
    }
    if (cursor < input.length) {
      spans.add(TextSpan(text: input.substring(cursor)));
    }
    if (spans.isEmpty) {
      spans.add(TextSpan(text: input));
    }
    return spans;
  }

  Widget _richLine(String content, {TextStyle? overrideStyle}) {
    final effective = overrideStyle ?? style;
    return SelectableText.rich(
      TextSpan(
        style: effective,
        children: _buildInlineSpans(content, effective),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final normalized = text.replaceAll('\r\n', '\n');
    final lines = normalized.split('\n');
    final blocks = <Widget>[];
    final paraBuf = <String>[];

    void flushParagraph() {
      if (paraBuf.isEmpty) return;
      blocks.add(_richLine(paraBuf.join('\n')));
      paraBuf.clear();
    }

    var i = 0;
    while (i < lines.length) {
      final line = lines[i];
      final trimmed = line.trim();

      if (trimmed.isEmpty) {
        flushParagraph();
        i++;
        continue;
      }

      // Fenced code block
      if (trimmed.startsWith('```')) {
        flushParagraph();
        final lang = trimmed.substring(3).trim();
        final codeLines = <String>[];
        i++;
        while (i < lines.length && !lines[i].trim().startsWith('```')) {
          codeLines.add(lines[i]);
          i++;
        }
        if (i < lines.length) i++;
        final codeText = codeLines.join('\n');
        blocks.add(
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            decoration: BoxDecoration(
              color: tokens.sectionBackground.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tokens.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (lang.isNotEmpty || codeText.isNotEmpty)
                  Row(
                    children: [
                      if (lang.isNotEmpty)
                        Expanded(
                          child: Text(
                            lang,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: tokens.textSecondary,
                            ),
                          ),
                        )
                      else
                        const Spacer(),
                      if (codeText.isNotEmpty)
                        _CopyActionButton(
                          text: codeText,
                          color: tokens.textSecondary,
                          copiedColor: tokens.success,
                        ),
                    ],
                  ),
                if (codeText.isNotEmpty)
                  SelectableText(
                    codeText,
                    style: style.copyWith(
                      fontFamily: 'monospace',
                      fontSize: 12.2,
                      height: 1.45,
                      color: tokens.textPrimary,
                    ),
                  ),
              ],
            ),
          ),
        );
        continue;
      }

      // Horizontal rule
      if (_rulePattern.hasMatch(trimmed)) {
        flushParagraph();
        blocks.add(
          Divider(
            height: 10,
            thickness: 1,
            color: tokens.border.withValues(alpha: 0.8),
          ),
        );
        i++;
        continue;
      }

      // Heading
      final headingMatch = _headingPattern.firstMatch(trimmed);
      if (headingMatch != null) {
        flushParagraph();
        final level = headingMatch.group(1)!.length;
        final headingSize = level == 1 ? 15.5 : (level == 2 ? 14.5 : 14.0);
        blocks.add(
          _richLine(
            headingMatch.group(2)!,
            overrideStyle: style.copyWith(
              fontSize: headingSize,
              fontWeight: FontWeight.w700,
              height: 1.35,
            ),
          ),
        );
        i++;
        continue;
      }

      // Blockquote (group consecutive '>' lines)
      if (trimmed.startsWith('>')) {
        flushParagraph();
        final quoteLines = <String>[];
        while (i < lines.length && lines[i].trim().startsWith('>')) {
          final q = lines[i].trim().substring(1).trimLeft();
          quoteLines.add(q);
          i++;
        }
        blocks.add(
          Container(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.08),
              borderRadius: const BorderRadius.only(
                topRight: Radius.circular(8),
                bottomRight: Radius.circular(8),
              ),
              border: Border(
                left: BorderSide(
                  color: accent.withValues(alpha: 0.78),
                  width: 2.5,
                ),
              ),
            ),
            child: _richLine(
              quoteLines.join('\n'),
              overrideStyle: style.copyWith(
                fontSize: 13,
                color: tokens.textPrimary.withValues(alpha: 0.92),
              ),
            ),
          ),
        );
        continue;
      }

      // Bullet list item
      final bulletMatch = _bulletPattern.firstMatch(line);
      if (bulletMatch != null) {
        flushParagraph();
        blocks.add(
          Padding(
            padding: const EdgeInsets.only(left: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 7, top: 1),
                  child: Text(
                    '•',
                    style: style.copyWith(
                      color: accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Expanded(child: _richLine(bulletMatch.group(1)!)),
              ],
            ),
          ),
        );
        i++;
        continue;
      }

      // Numbered list item
      final numMatch = _numberedPattern.firstMatch(line);
      if (numMatch != null) {
        flushParagraph();
        blocks.add(
          Padding(
            padding: const EdgeInsets.only(left: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    numMatch.group(1)!,
                    style: style.copyWith(
                      color: accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Expanded(child: _richLine(numMatch.group(2)!)),
              ],
            ),
          ),
        );
        i++;
        continue;
      }

      paraBuf.add(line);
      i++;
    }
    flushParagraph();

    if (blocks.isEmpty) {
      return SelectableText(text, style: style);
    }
    if (blocks.length == 1) {
      return blocks.first;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var idx = 0; idx < blocks.length; idx++) ...[
          if (idx > 0) const SizedBox(height: 6),
          blocks[idx],
        ],
      ],
    );
  }
}

class _ChatPhotoPreview extends StatefulWidget {
  const _ChatPhotoPreview({
    required this.imageId,
    required this.uid,
    required this.repo,
    this.compact = false,
  });

  final String imageId;
  final String? uid;
  final Repo? repo;
  final bool compact;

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
      return widget.compact
          ? const LuneraSkeletonBox(
              width: double.infinity,
              height: double.infinity,
              radius: 11,
            )
          : const LuneraSkeletonBox(width: 210, height: 150, radius: 13);
    }
    final bytes = _bytes;
    if (bytes == null) {
      return Container(
        width: widget.compact ? double.infinity : 200,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.22),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.imageOff, size: 15, color: Colors.white70),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                tr('Photo unavailable offline'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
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
        borderRadius: BorderRadius.circular(widget.compact ? 11 : 13),
        child: widget.compact
            ? Image.memory(
                bytes,
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity,
              )
            : ConstrainedBox(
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

class _TextPromptDialog extends StatefulWidget {
  const _TextPromptDialog({
    required this.title,
    this.subtitle,
    required this.fieldKey,
    required this.initialText,
    required this.hintText,
    required this.confirmLabel,
    required this.maxLength,
    this.minLines = 1,
    this.maxLines = 1,
    this.submitOnDone = false,
  });

  final String title;
  final String? subtitle;
  final Key fieldKey;
  final String initialText;
  final String hintText;
  final String confirmLabel;
  final int maxLength;
  final int minLines;
  final int maxLines;
  final bool submitOnDone;

  @override
  State<_TextPromptDialog> createState() => _TextPromptDialogState();
}

class _TextPromptDialogState extends State<_TextPromptDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.subtitle != null) ...[
            Text(
              widget.subtitle!,
              style: TextStyle(fontSize: 12, color: tokens.textSecondary),
            ),
            const SizedBox(height: 10),
          ],
          TextField(
            key: widget.fieldKey,
            controller: _ctrl,
            autofocus: true,
            minLines: widget.minLines,
            maxLines: widget.maxLines,
            maxLength: widget.maxLength,
            textInputAction: widget.submitOnDone
                ? TextInputAction.done
                : TextInputAction.newline,
            onSubmitted: widget.submitOnDone
                ? (v) => Navigator.pop(context, v.trim())
                : null,
            decoration: InputDecoration(hintText: widget.hintText),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _ctrl.text.trim()),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

class _JournalSummaryPreviewSheet extends StatefulWidget {
  const _JournalSummaryPreviewSheet({
    required this.session,
    required this.service,
    required this.onSave,
    this.deleteAfterSave = true,
    this.initialText,
    this.candidateChatImageIds = const [],
    this.uid,
    this.repo,
  });

  final ChatSessionRecord session;
  final CompanionChatService service;
  final Future<void> Function(JournalEntry entry) onSave;
  final bool deleteAfterSave;
  final String? initialText;
  final List<String> candidateChatImageIds;
  final String? uid;
  final Repo? repo;

  @override
  State<_JournalSummaryPreviewSheet> createState() =>
      _JournalSummaryPreviewSheetState();
}

class _JournalSummaryPreviewSheetState
    extends State<_JournalSummaryPreviewSheet> {
  final TextEditingController _textCtrl = TextEditingController();
  late final List<String> _availableChatImageIds;
  late final List<String> _selectedChatImageIds;
  bool _summarizing = true;
  bool _saving = false;
  bool _usedFallback = false;
  String? _mood;

  bool get _isDirectQuote => widget.initialText != null;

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
    final seen = <String>{};
    _availableChatImageIds = [
      for (final raw in widget.candidateChatImageIds)
        if (raw.trim().isNotEmpty && seen.add(raw.trim())) raw.trim(),
    ];
    // Pre-select up to the latest 4 photos so 1-tap saving carries moments into Journal.
    _selectedChatImageIds = _availableChatImageIds.length >
            JournalEntry.maxPhotos
        ? _availableChatImageIds
            .sublist(_availableChatImageIds.length - JournalEntry.maxPhotos)
        : List<String>.from(_availableChatImageIds);

    if (_isDirectQuote) {
      _summarizing = false;
      _textCtrl.text = widget.initialText!;
    } else {
      _generate();
    }
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  void _toggleChatPhoto(String imageId) {
    if (_saving) return;
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedChatImageIds.contains(imageId)) {
        _selectedChatImageIds.remove(imageId);
      } else if (_selectedChatImageIds.length < JournalEntry.maxPhotos) {
        _selectedChatImageIds.add(imageId);
      }
    });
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

  Future<void> _submit() async {
    if (_saving) return;
    final cleanText = _textCtrl.text.trim();
    if (cleanText.isEmpty && _mood == null && _selectedChatImageIds.isEmpty) {
      return;
    }
    setState(() => _saving = true);
    try {
      // Copy selected chat photos into independent JournalMediaStore records BEFORE
      // onSave() potentially deletes the chat session and its companionChatMedia.
      final copiedPhotoIds = _selectedChatImageIds.isEmpty
          ? const <String>[]
          : await JournalMediaStore.copyFromChatMedia(
              _selectedChatImageIds,
              uid: widget.uid,
              remoteChatLoader: widget.repo?.loadCompanionChatMedia,
              remoteJournalSaver: widget.repo != null
                  ? (id, b64) => widget.repo!.saveJournalMedia(id, b64)
                  : null,
            );
      final entry = JournalEntry(
        id: '',
        at: DateTime.now(),
        mood: _mood,
        text: cleanText.isEmpty ? null : cleanText,
        photoIds: copiedPhotoIds,
      );
      await widget.onSave(entry);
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
    final headingText = _isDirectQuote
        ? tr('Save Note to Journal')
        : tr('Journal Summary Preview');
    final subtitleText = _isDirectQuote
        ? tr('Edit this excerpt and pick a mood before saving it to your Journal.')
        : (widget.deleteAfterSave
            ? tr('Review or edit your reflection before saving it to Journal and deleting this conversation.')
            : tr('Review or edit your reflection before saving it to Journal. Your conversation will be kept.'));
    final primaryButtonLabel = widget.deleteAfterSave
        ? tr('Save to Journal & Delete')
        : tr('Save to Journal');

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
                headingText,
                style: display(19, color: tokens.textPrimary),
              ),
            ),
          ],
        ),
        gap(6),
        Text(
          subtitleText,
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
          if (_availableChatImageIds.isNotEmpty) ...[
            gap(12),
            Row(
              children: [
                Icon(LucideIcons.image,
                    size: 14, color: tokens.brandLavender),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    tr('Include photos from chat'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: tokens.textSecondary,
                    ),
                  ),
                ),
                Text(
                  '${_selectedChatImageIds.length}/${JournalEntry.maxPhotos}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: tokens.textSecondary,
                  ),
                ),
              ],
            ),
            gap(8),
            SizedBox(
              height: 74,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _availableChatImageIds.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, idx) {
                  final id = _availableChatImageIds[idx];
                  final selected = _selectedChatImageIds.contains(id);
                  return _SelectableChatPhotoTile(
                    key: ValueKey('journal_bridge_photo_$id'),
                    imageId: id,
                    uid: widget.uid,
                    repo: widget.repo,
                    selected: selected,
                    onTap: () => _toggleChatPhoto(id),
                  );
                },
              ),
            ),
          ],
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
                  onPressed: _saving ? null : _submit,
                  icon: _saving
                      ? const LuneraProgressRing(size: 16, strokeWidth: 2)
                      : const Icon(LucideIcons.check, size: 17),
                  label: Text(primaryButtonLabel),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _SelectableChatPhotoTile extends StatefulWidget {
  const _SelectableChatPhotoTile({
    super.key,
    required this.imageId,
    required this.uid,
    required this.repo,
    required this.selected,
    required this.onTap,
  });

  final String imageId;
  final String? uid;
  final Repo? repo;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_SelectableChatPhotoTile> createState() =>
      _SelectableChatPhotoTileState();
}

class _SelectableChatPhotoTileState extends State<_SelectableChatPhotoTile> {
  Uint8List? _bytes;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _bytes =
        CompanionChatMediaStore.getCachedBytes(widget.imageId, uid: widget.uid);
    if (_bytes != null) {
      _loading = false;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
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

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    return GestureDetector(
      onTap: widget.onTap,
      child: Stack(
        children: [
          AnimatedOpacity(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 150),
            opacity: widget.selected ? 1.0 : 0.45,
            child: Container(
              width: 74,
              height: 74,
              decoration: BoxDecoration(
                color: tokens.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: widget.selected ? tokens.brandLavender : tokens.border,
                  width: widget.selected ? 2 : 1,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: _bytes != null
                  ? Image.memory(_bytes!, fit: BoxFit.cover)
                  : Center(
                      child: _loading
                          ? const LuneraProgressRing(size: 16, strokeWidth: 2)
                          : Icon(LucideIcons.imageOff,
                              size: 16, color: tokens.textSecondary),
                    ),
            ),
          ),
          Positioned(
            top: 4,
            right: 4,
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: widget.selected
                    ? tokens.primary
                    : Colors.black.withValues(alpha: 0.65),
                shape: BoxShape.circle,
                border: Border.all(
                  color: widget.selected
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.55),
                  width: 1.5,
                ),
              ),
              alignment: Alignment.center,
              child: widget.selected
                  ? const Icon(LucideIcons.check, size: 11, color: Colors.white)
                  : null,
            ),
          ),
        ],
      ),
    );
  }
}
