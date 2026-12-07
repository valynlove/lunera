import 'dart:async';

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

    final buffer = StringBuffer();
    String? modelUsed;

    try {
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
      await for (final chunk in stream) {
        if (epoch != _sessionEpoch) return null;
        buffer.write(chunk.delta);
        modelUsed = chunk.modelUsed;
        _streamingText = buffer.toString();
        notifyListeners();
      }
      if (epoch != _sessionEpoch) return null;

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
      final rawDetail = e.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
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
        s.contains('connection')) {
      return tr(
          'You seem to be offline. Past chats stay readable, and you can retry once back online.');
    }
    if (s.contains('429') ||
        s.contains('quota') ||
        s.contains('resource_exhausted')) {
      return tr(
          'The companion is catching its breath (free-tier limit reached). Please try again in a moment.');
    }
    if (s.contains('413') || s.contains('payload too large')) {
      return tr(
          'That photo was slightly too large for the chat proxy. Try another photo or update the proxy.');
    }
    if (s.contains('permission_denied') ||
        s.contains('api has not been used') ||
        s.contains('not enabled') ||
        s.contains('unauthenticated')) {
      return tr(
          'Chatroom service is not enabled on this project yet. Please check your cloud configuration and try again.');
    }
    return tr('Could not reach your companion right now. Please try again.');
  }

  /// Clears all in-memory conversation state and invalidates any in-flight stream on sign-out.
  void resetForSignOut() {
    _sessionEpoch++;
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
