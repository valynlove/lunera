import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';

import 'companion_chat.dart';
import 'l10n.dart';
import 'models.dart';
import 'notifications.dart';
import 'repo.dart';

/// Notice emitted when Moonlight Chat finishes replying while the user is
/// elsewhere inside the app so [Shell] can surface a tap-to-open banner.
class CompanionReplyNotice {
  const CompanionReplyNotice({
    required this.sessionId,
    required this.at,
  });

  final String sessionId;
  final DateTime at;
}

typedef CompanionReplyNotifyFn = Future<void> Function({
  required String sessionId,
  required Prefs prefs,
});

/// App-level controller that owns active Moonlight Chat streaming requests so
/// replies finish and persist cleanly even if the user navigates away from
/// [CompanionChatPage] or minimizes the app, and dispatches discreet
/// notifications when the user is away.
class CompanionChatController extends ChangeNotifier
    with WidgetsBindingObserver {
  CompanionChatController({
    CompanionReplyNotifyFn? notifyReply,
    bool observeLifecycle = true,
  }) : _notifyReply = notifyReply ??
            (({required String sessionId, required Prefs prefs}) => AppNotifier
                .instance
                .showCompanionReplyNotification(
                    sessionId: sessionId, prefs: prefs)) {
    if (observeLifecycle) {
      try {
        WidgetsBinding.instance.addObserver(this);
      } catch (_) {}
    }
  }

  static final CompanionChatController instance = CompanionChatController();

  final CompanionReplyNotifyFn _notifyReply;

  int _visiblePageCount = 0;
  bool _appInForeground = true;
  int _sessionEpoch = 0;

  StreamSubscription<CompanionStreamChunk>? _activeSub;
  Completer<void>? _streamDone;
  bool _stopRequested = false;

  String? _sendingSessionId;
  bool _sendingHasImage = false;
  String _streamingText = '';
  ChatSessionRecord? _inFlightSession;
  ChatSessionRecord? _lastCompletedSession;
  String? _errorSessionId;
  String? _errorBanner;
  String? _errorDetail;
  String? _retryPrompt;
  List<ChatImageAttachment> _retryImages = const [];
  String? _retryAttachedContext;
  List<String> _retryContextTags = const [];
  CompanionReplyNotice? _unreadReplyNotice;

  bool get isChatPageVisible => _visiblePageCount > 0;
  bool get isAppInForeground => _appInForeground;
  bool get isSending => _sendingSessionId != null;
  String? get sendingSessionId => _sendingSessionId;
  bool get sendingHasImage => _sendingHasImage;
  String get streamingText => _streamingText;
  ChatSessionRecord? get inFlightSession => _inFlightSession;
  ChatSessionRecord? get lastCompletedSession => _lastCompletedSession;
  String? get errorSessionId => _errorSessionId;
  String? get errorBanner => _errorBanner;
  String? get errorDetail => _errorDetail;
  String? get retryPrompt => _retryPrompt;
  ChatImageAttachment? get retryImage =>
      _retryImages.isNotEmpty ? _retryImages.first : null;
  List<ChatImageAttachment> get retryImages => _retryImages;
  String? get retryAttachedContext => _retryAttachedContext;
  List<String> get retryContextTags => _retryContextTags;
  CompanionReplyNotice? get unreadReplyNotice => _unreadReplyNotice;

  bool isSendingFor(String sessionId) =>
      _sendingSessionId != null && _sendingSessionId == sessionId;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appInForeground = state == AppLifecycleState.resumed;
  }

  @visibleForTesting
  void setAppInForegroundForTest(bool value) {
    _appInForeground = value;
  }

  void attachChatPage() {
    _visiblePageCount++;
    if (_unreadReplyNotice != null) {
      _unreadReplyNotice = null;
      notifyListeners();
    }
  }

  void detachChatPage() {
    if (_visiblePageCount > 0) {
      _visiblePageCount--;
    }
  }

  void consumeUnreadReplyNotice() {
    if (_unreadReplyNotice == null) return;
    _unreadReplyNotice = null;
    notifyListeners();
  }

  void clearError() {
    if (_errorBanner == null &&
        _errorDetail == null &&
        _retryPrompt == null &&
        _retryImages.isEmpty &&
        _retryAttachedContext == null) {
      return;
    }
    _errorSessionId = null;
    _errorBanner = null;
    _errorDetail = null;
    _retryPrompt = null;
    _retryImages = const [];
    _retryAttachedContext = null;
    _retryContextTags = const [];
    notifyListeners();
  }

  /// Sends [text], [images] (up to 4), and/or ephemeral [attachedContext] on [session],
  /// persisting locally + to cloud and surviving navigation away from the chat page.
  Future<ChatSessionRecord?> sendMessage({
    required CompanionChatService service,
    required ChatSessionRecord session,
    required String text,
    ChatImageAttachment? image,
    List<ChatImageAttachment> images = const [],
    String? attachedContext,
    List<String> contextTags = const [],
    CompanionProfile? profile,
    int bondLevel = 1,
    Repo? repo,
    Prefs prefs = const Prefs(),
  }) async {
    if (isSending) return null;
    final epoch = _sessionEpoch;
    final raw = text.trim();
    final cleanContext = (attachedContext ?? '').trim();
    final allImages = (images.isNotEmpty
            ? images
            : (image != null ? [image] : const <ChatImageAttachment>[]))
        .take(kMaxChatPhotosPerMessage)
        .toList();
    if (raw.isEmpty && allImages.isEmpty && cleanContext.isEmpty) return null;

    final now = DateTime.now();
    final historyBefore = List<ChatMessage>.from(session.messages);

    final savedImageIds = <String>[];
    for (var i = 0; i < allImages.length; i++) {
      final imgAttachment = allImages[i];
      final id = '${ChatSessionRecord.generateImageId()}_$i';
      savedImageIds.add(id);
      await CompanionChatMediaStore.saveLocal(
        id,
        imgAttachment.base64Data,
        uid: repo?.uid,
        predecodedBytes: imgAttachment.bytes,
      );
      if (repo != null) {
        unawaited(
          repo
              .saveCompanionChatMedia(
                id,
                imgAttachment.base64Data,
                sessionId: session.id,
              )
              .catchError((_) {}),
        );
      }
    }

    final cappedText = raw.length > ChatSessionRecord.maxMessageChars
        ? raw.substring(0, ChatSessionRecord.maxMessageChars)
        : raw;

    final userMsg = ChatMessage(
      id: 'u_${now.microsecondsSinceEpoch}',
      role: 'user',
      text: cappedText,
      at: now,
      imageId: savedImageIds.isEmpty ? null : savedImageIds.first,
      imageIds: savedImageIds,
      contextTags: List<String>.unmodifiable(contextTags),
    );

    final withUser = session.copyWith(
      title: session.title.isEmpty
          ? ChatSessionRecord.deriveTitleFromMessages([userMsg])
          : session.title,
      updatedAt: now,
      messages: [...historyBefore, userMsg],
    );

    return _streamForPreparedTurn(
      epoch: epoch,
      service: service,
      withUser: withUser,
      historyBefore: historyBefore,
      userMsg: userMsg,
      allImages: allImages,
      cleanContext: cleanContext,
      contextTags: contextTags,
      profile: profile,
      bondLevel: bondLevel,
      repo: repo,
      prefs: prefs,
    );
  }

  /// Stops an active streaming response early, keeping any partial text generated so far.
  void stopGenerating() {
    if (!isSending) return;
    _stopRequested = true;
    final sub = _activeSub;
    _activeSub = null;
    if (sub != null) {
      unawaited(sub.cancel().catchError((_) {}));
    }
    final done = _streamDone;
    if (done != null && !done.isCompleted) {
      done.complete();
    }
  }

  /// Drops the latest model reply (if any) and generates a fresh response for the last user turn.
  Future<ChatSessionRecord?> regenerateLastReply({
    required CompanionChatService service,
    required ChatSessionRecord session,
    CompanionProfile? profile,
    int bondLevel = 1,
    Repo? repo,
    Prefs prefs = const Prefs(),
  }) async {
    if (isSending || session.messages.isEmpty) return null;
    final epoch = _sessionEpoch;
    final msgs = List<ChatMessage>.from(session.messages);
    while (msgs.isNotEmpty && !msgs.last.isUser) {
      msgs.removeLast();
    }
    if (msgs.isEmpty) return null;

    final userMsg = msgs.last;
    final historyBefore = msgs.sublist(0, msgs.length - 1);
    final images = await _reloadMessageImages(userMsg, repo: repo);
    if (epoch != _sessionEpoch) return null;
    if (userMsg.text.trim().isEmpty && images.isEmpty) return null;

    final withUser = session.copyWith(
      updatedAt: DateTime.now(),
      messages: msgs,
    );

    return _streamForPreparedTurn(
      epoch: epoch,
      service: service,
      withUser: withUser,
      historyBefore: historyBefore,
      userMsg: userMsg,
      allImages: images,
      cleanContext: '',
      contextTags: userMsg.contextTags,
      profile: profile,
      bondLevel: bondLevel,
      repo: repo,
      prefs: prefs,
    );
  }

  /// Updates the last user message's text, trims any reply after it, and sends it again.
  Future<ChatSessionRecord?> editAndResendLastUserMessage({
    required CompanionChatService service,
    required ChatSessionRecord session,
    required String newText,
    CompanionProfile? profile,
    int bondLevel = 1,
    Repo? repo,
    Prefs prefs = const Prefs(),
  }) async {
    if (isSending || session.messages.isEmpty) return null;
    final epoch = _sessionEpoch;
    final lastUserIdx = session.messages.lastIndexWhere((m) => m.isUser);
    if (lastUserIdx < 0) return null;

    final original = session.messages[lastUserIdx];
    final raw = newText.trim();
    final images = await _reloadMessageImages(original, repo: repo);
    if (epoch != _sessionEpoch) return null;
    if (raw.isEmpty && images.isEmpty) return null;

    final cappedText = raw.length > ChatSessionRecord.maxMessageChars
        ? raw.substring(0, ChatSessionRecord.maxMessageChars)
        : raw;
    final now = DateTime.now();
    final editedUserMsg = ChatMessage(
      id: original.id,
      role: 'user',
      text: cappedText,
      at: now,
      imageId: original.imageId,
      imageIds: original.imageIds,
      contextTags: original.contextTags,
    );

    final historyBefore = session.messages.sublist(0, lastUserIdx);
    final nextMessages = [...historyBefore, editedUserMsg];
    final nextTitle = lastUserIdx == 0
        ? ChatSessionRecord.deriveTitleFromMessages([editedUserMsg])
        : session.title;
    final withUser = session.copyWith(
      title: nextTitle,
      updatedAt: now,
      messages: nextMessages,
    );

    return _streamForPreparedTurn(
      epoch: epoch,
      service: service,
      withUser: withUser,
      historyBefore: historyBefore,
      userMsg: editedUserMsg,
      allImages: images,
      cleanContext: '',
      contextTags: editedUserMsg.contextTags,
      profile: profile,
      bondLevel: bondLevel,
      repo: repo,
      prefs: prefs,
    );
  }

  Future<List<ChatImageAttachment>> _reloadMessageImages(
    ChatMessage msg, {
    Repo? repo,
  }) async {
    if (!msg.hasImage) return const [];
    final result = <ChatImageAttachment>[];
    for (final id in msg.allImageIds.take(kMaxChatPhotosPerMessage)) {
      final bytes = await CompanionChatMediaStore.loadBytes(
        id,
        uid: repo?.uid,
        remoteLoader: repo?.loadCompanionChatMedia,
      );
      if (bytes != null && bytes.isNotEmpty) {
        result.add(
          ChatImageAttachment(
            bytes: bytes,
            base64Data: base64Encode(bytes),
          ),
        );
      }
    }
    return result;
  }

  Future<ChatSessionRecord?> _streamForPreparedTurn({
    required int epoch,
    required CompanionChatService service,
    required ChatSessionRecord withUser,
    required List<ChatMessage> historyBefore,
    required ChatMessage userMsg,
    required List<ChatImageAttachment> allImages,
    required String cleanContext,
    required List<String> contextTags,
    CompanionProfile? profile,
    int bondLevel = 1,
    Repo? repo,
    Prefs prefs = const Prefs(),
  }) async {
    _stopRequested = false;
    _sendingSessionId = withUser.id;
    _sendingHasImage = allImages.isNotEmpty;
    _streamingText = '';
    _inFlightSession = withUser;
    _errorSessionId = null;
    _errorBanner = null;
    _errorDetail = null;
    _retryPrompt = null;
    _retryImages = const [];
    _retryAttachedContext = null;
    _retryContextTags = const [];
    notifyListeners();

    await _persistSession(withUser, repo: repo);
    if (epoch != _sessionEpoch) return null;

    final buffer = StringBuffer();
    String? modelUsed;

    try {
      if (!_stopRequested) {
        Object? streamError;
        final done = Completer<void>();
        _streamDone = done;

        final stream = service.sendMessageStream(
          mode: withUser.mode,
          history: historyBefore,
          userMessage: userMsg.text,
          image: allImages.isNotEmpty ? allImages.first : null,
          images: allImages,
          attachedContext: cleanContext.isEmpty ? null : cleanContext,
          profile: profile,
          bondLevel: bondLevel,
          appLanguage: L10n.code,
        );
        _activeSub = stream.listen(
          (chunk) {
            if (epoch != _sessionEpoch || _stopRequested) return;
            buffer.write(chunk.delta);
            modelUsed = chunk.modelUsed;
            _streamingText = buffer.toString();
            notifyListeners();
          },
          onError: (Object err, StackTrace _) {
            if (epoch != _sessionEpoch || _stopRequested) return;
            streamError = err;
            if (!done.isCompleted) done.complete();
          },
          onDone: () {
            if (!done.isCompleted) done.complete();
          },
          cancelOnError: true,
        );

        await done.future;
        final sub = _activeSub;
        _activeSub = null;
        _streamDone = null;
        if (sub != null) {
          unawaited(sub.cancel().catchError((_) {}));
        }
        if (epoch != _sessionEpoch) return null;
        if (!_stopRequested && streamError != null) {
          throw streamError!;
        }
      }

      if (_stopRequested) {
        final partial = buffer.toString().trim();
        final stopTime = DateTime.now();
        final stoppedSession = partial.isNotEmpty
            ? withUser
                .copyWith(
                  updatedAt: stopTime,
                  messages: [
                    ...withUser.messages,
                    ChatMessage(
                      id: 'm_${stopTime.microsecondsSinceEpoch}',
                      role: 'model',
                      text: partial,
                      at: stopTime,
                      modelUsed: modelUsed,
                    ),
                  ],
                )
                .sanitized()
            : withUser.copyWith(updatedAt: stopTime).sanitized();

        _stopRequested = false;
        _sendingSessionId = null;
        _sendingHasImage = false;
        _streamingText = '';
        _inFlightSession = null;
        _lastCompletedSession = stoppedSession;

        await _persistSession(stoppedSession, repo: repo);
        if (epoch != _sessionEpoch) return null;
        notifyListeners();
        return stoppedSession;
      }

      final replyText = buffer.toString().trim();
      if (replyText.isEmpty) {
        throw StateError('Empty reply');
      }

      final replyTime = DateTime.now();
      final botMsg = ChatMessage(
        id: 'm_${replyTime.microsecondsSinceEpoch}',
        role: 'model',
        text: replyText,
        at: replyTime,
        modelUsed: modelUsed,
      );
      final completed = withUser
          .copyWith(
            updatedAt: replyTime,
            messages: [...withUser.messages, botMsg],
          )
          .sanitized();

      if (epoch != _sessionEpoch) return null;
      _sendingSessionId = null;
      _sendingHasImage = false;
      _streamingText = '';
      _inFlightSession = null;
      _lastCompletedSession = completed;

      await _persistSession(completed, repo: repo);
      if (epoch != _sessionEpoch) return null;
      unawaited(CompanionProfileStore.incrementBondPatsFromChat());

      final userIsAwayFromChat = !isChatPageVisible || !isAppInForeground;
      if (userIsAwayFromChat) {
        if (isAppInForeground && !isChatPageVisible) {
          _unreadReplyNotice = CompanionReplyNotice(
            sessionId: completed.id,
            at: replyTime,
          );
        }
        unawaited(
          _notifyReply(sessionId: completed.id, prefs: prefs)
              .catchError((_) {}),
        );
      }

      notifyListeners();
      return completed;
    } catch (e) {
      if (epoch != _sessionEpoch) return null;
      final sub = _activeSub;
      _activeSub = null;
      _streamDone = null;
      _stopRequested = false;
      if (sub != null) {
        unawaited(sub.cancel().catchError((_) {}));
      }
      final rawDetail = e.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
      debugPrint('Chatroom request error: $rawDetail');
      _sendingSessionId = null;
      _sendingHasImage = false;
      _streamingText = '';
      _inFlightSession = null;
      _errorSessionId = withUser.id;
      _errorBanner = friendlyErrorMessage(e);
      _errorDetail = rawDetail.length > 180
          ? '${rawDetail.substring(0, 179)}…'
          : rawDetail;
      _retryPrompt = userMsg.text;
      _retryImages = allImages;
      _retryAttachedContext = cleanContext.isEmpty ? null : cleanContext;
      _retryContextTags = List<String>.unmodifiable(contextTags);
      notifyListeners();
      return null;
    }
  }

  Future<void> _persistSession(ChatSessionRecord session, {Repo? repo}) async {
    final clean = session.sanitized();
    await CompanionChatStore.upsertSession(clean, uid: repo?.uid);
    try {
      await repo?.saveCompanionChat(clean);
    } catch (_) {
      // Saved locally; Firestore queues offline or reconciles next session.
    }
  }

  static String friendlyErrorMessage(Object e) {
    final s = e.toString().toLowerCase();
    if (s.contains('socket') ||
        s.contains('failed host lookup') ||
        s.contains('network') ||
        s.contains('offline') ||
        s.contains('connection') ||
        s.contains('clientexception')) {
      return tr(
          "Looks like the connection dropped for a moment. Your past chats are still here—try again whenever you're back online.");
    }
    if (e is TimeoutException ||
        s.contains('timeout') ||
        s.contains('timed out') ||
        s.contains('deadline') ||
        s.contains('high demand') ||
        s.contains('overloaded') ||
        s.contains('unavailable') ||
        s.contains('429') ||
        s.contains('quota') ||
        s.contains('resource_exhausted') ||
        s.contains('502') ||
        s.contains('503') ||
        s.contains('504') ||
        s.contains('gateway')) {
      return tr(
          'Things are a little busy right now and the reply took too long. Give it a moment and try again.');
    }
    if (s.contains('413') || s.contains('payload too large')) {
      return tr(
          'That photo is a bit too heavy to send right now. Try picking a slightly smaller one.');
    }
    return tr(
        "Couldn't connect right now. Take a breath and try again in a moment.");
  }

  void _cancelActiveStream() {
    _stopRequested = false;
    final sub = _activeSub;
    _activeSub = null;
    if (sub != null) {
      unawaited(sub.cancel().catchError((_) {}));
    }
    final done = _streamDone;
    _streamDone = null;
    if (done != null && !done.isCompleted) {
      done.complete();
    }
  }

  /// Clears all in-memory conversation state and invalidates any in-flight stream on sign-out.
  void resetForSignOut() {
    _sessionEpoch++;
    _cancelActiveStream();
    _sendingSessionId = null;
    _sendingHasImage = false;
    _streamingText = '';
    _inFlightSession = null;
    _lastCompletedSession = null;
    _errorSessionId = null;
    _errorBanner = null;
    _errorDetail = null;
    _retryPrompt = null;
    _retryImages = const [];
    _retryAttachedContext = null;
    _retryContextTags = const [];
    _unreadReplyNotice = null;
    notifyListeners();
  }

  @visibleForTesting
  void resetForTest() {
    _sessionEpoch++;
    _cancelActiveStream();
    _visiblePageCount = 0;
    _appInForeground = true;
    _sendingSessionId = null;
    _sendingHasImage = false;
    _streamingText = '';
    _inFlightSession = null;
    _lastCompletedSession = null;
    _errorSessionId = null;
    _errorBanner = null;
    _errorDetail = null;
    _retryPrompt = null;
    _retryImages = const [];
    _retryAttachedContext = null;
    _retryContextTags = const [];
    _unreadReplyNotice = null;
  }
}
