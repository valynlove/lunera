import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../companion_chat.dart';
import '../../l10n.dart';
import '../../repo.dart';
import '../../theme.dart';
import '../companion_avatar.dart';

/// Moonlight Chat: a calm, empathetic AI companion space for venting or casual discussion.
/// Powered by Firebase AI Logic (Gemini Developer API) with offline-first local history
/// and automatic Cloud Firestore sync.
class CompanionChatPage extends StatefulWidget {
  const CompanionChatPage({
    super.key,
    this.initialMode = ChatMode.listen,
    this.service,
  });

  final ChatMode initialMode;
  final CompanionChatService? service;

  @override
  State<CompanionChatPage> createState() => _CompanionChatPageState();
}

class _CompanionChatPageState extends State<CompanionChatPage> {
  late final CompanionChatService _service;
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  Repo? _repo;
  StreamSubscription<List<ChatSessionRecord>>? _remoteSub;
  StreamSubscription<CompanionStreamChunk>? _replySub;

  List<ChatSessionRecord> _sessions = const [];
  late ChatSessionRecord _active;
  bool _loading = true;
  bool _sending = false;
  bool _privacyDismissed = false;
  String _streamingText = '';
  String? _errorBanner;
  String? _errorDetail;
  String? _retryPrompt;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? CompanionChatService();
    _active = _createEmptySession(widget.initialMode);
    _bootstrap();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final repo = maybeRepoFrom(context);
    if (identical(repo, _repo)) return;
    _repo = repo;
    _remoteSub?.cancel();
    _remoteSub = repo?.companionChats().listen(_onRemoteSessions);
    _loadLocalForUid(repo?.uid);
  }

  @override
  void dispose() {
    _remoteSub?.cancel();
    _replySub?.cancel();
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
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
    if (!mounted) return;
    setState(() => _privacyDismissed = dismissed);
    await _loadLocalForUid(_repo?.uid);
  }

  Future<void> _loadLocalForUid(String? uid) async {
    final loaded = await CompanionChatStore.loadSessions(uid: uid);
    if (!mounted) return;
    setState(() {
      _sessions = loaded;
      if (_loading) {
        if (loaded.isNotEmpty && _active.messages.isEmpty) {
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
        if (matching.isNotEmpty && !_sending) {
          final updated = matching.first;
          if (updated.updatedAt.isAfter(_active.updatedAt) ||
              updated.messages.length > _active.messages.length) {
            _active = updated;
          }
        } else if (_active.messages.isEmpty && merged.isNotEmpty && !_sending) {
          _active = merged.first;
        }
      });
    } catch (_) {
      // Keep local sessions when offline or transient error occurs.
    }
  }

  Future<void> _persistSession(ChatSessionRecord session) async {
    final clean = session.sanitized();
    final updatedList = await CompanionChatStore.upsertSession(
      clean,
      uid: _repo?.uid,
    );
    if (mounted) {
      setState(() {
        _active = clean;
        _sessions = updatedList;
      });
    }
    try {
      await _repo?.saveCompanionChat(clean);
    } catch (_) {
      // Saved locally; Firestore queues offline or reconciles next session.
    }
  }

  Future<void> _deleteSession(ChatSessionRecord target) async {
    HapticFeedback.mediumImpact();
    final remaining = await CompanionChatStore.deleteSession(
      target.id,
      uid: _repo?.uid,
    );
    try {
      await _repo?.deleteCompanionChat(target.id);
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
    setState(() {
      _active = _createEmptySession(mode ?? _active.mode);
      _errorBanner = null;
      _errorDetail = null;
      _retryPrompt = null;
    });
  }

  void _switchMode(ChatMode mode) {
    if (_active.mode == mode || _sending) return;
    HapticFeedback.selectionClick();
    final updated = _active.copyWith(mode: mode, updatedAt: DateTime.now());
    setState(() => _active = updated);
    if (updated.messages.isNotEmpty) {
      unawaited(_persistSession(updated));
    }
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

  Future<void> _sendMessage([String? presetText]) async {
    if (_sending) return;
    final raw = (presetText ?? _inputCtrl.text).trim();
    if (raw.isEmpty) return;

    HapticFeedback.lightImpact();
    if (presetText == null) {
      _inputCtrl.clear();
    }

    final now = DateTime.now();
    final historyBefore = List<ChatMessage>.from(_active.messages);
    final userMsg = ChatMessage(
      id: 'u_${now.microsecondsSinceEpoch}',
      role: 'user',
      text: raw.length > ChatSessionRecord.maxMessageChars
          ? raw.substring(0, ChatSessionRecord.maxMessageChars)
          : raw,
      at: now,
    );

    final withUser = _active.copyWith(
      title: _active.title.isEmpty
          ? ChatSessionRecord.deriveTitleFromMessages([userMsg])
          : _active.title,
      updatedAt: now,
      messages: [...historyBefore, userMsg],
    );

    setState(() {
      _active = withUser;
      _sending = true;
      _streamingText = '';
      _errorBanner = null;
      _errorDetail = null;
      _retryPrompt = null;
    });
    _scrollToBottom();
    await _persistSession(withUser);

    final buffer = StringBuffer();
    String? modelUsed;

    try {
      final stream = _service.sendMessageStream(
        mode: withUser.mode,
        history: historyBefore,
        userMessage: userMsg.text,
      );
      await for (final chunk in stream) {
        if (!mounted) return;
        buffer.write(chunk.delta);
        modelUsed = chunk.modelUsed;
        setState(() {
          _streamingText = buffer.toString();
        });
        _scrollToBottom(immediate: true);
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
      final completed = withUser.copyWith(
        updatedAt: replyTime,
        messages: [...withUser.messages, botMsg],
      );

      if (!mounted) return;
      setState(() {
        _sending = false;
        _streamingText = '';
      });
      await _persistSession(completed);
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      final rawDetail = e.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
      setState(() {
        _sending = false;
        _streamingText = '';
        _errorBanner = _friendlyError(e);
        _errorDetail = rawDetail.length > 180
            ? '${rawDetail.substring(0, 179)}…'
            : rawDetail;
        _retryPrompt = userMsg.text;
      });
    }
  }

  Future<void> _retryLastMessage() async {
    final prompt = _retryPrompt;
    if (prompt == null || _sending) return;
    // Remove the trailing unanswered user message before retrying so it isn't duplicated.
    if (_active.messages.isNotEmpty && _active.messages.last.isUser) {
      final trimmed = _active.copyWith(
        messages: _active.messages.sublist(0, _active.messages.length - 1),
      );
      setState(() => _active = trimmed);
    }
    await _sendMessage(prompt);
  }

  String _friendlyError(Object e) {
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
    if (s.contains('permission_denied') ||
        s.contains('api has not been used') ||
        s.contains('not enabled') ||
        s.contains('unauthenticated')) {
      return tr(
          'Firebase AI Logic is not enabled on this project yet. Enable Gemini Developer API in Firebase Console and try again.');
    }
    return tr('Could not reach your companion right now. Please try again.');
  }

  void _openHistorySheet() {
    HapticFeedback.selectionClick();
    final tokens = context.lunera;
    showSheet<void>(
      context,
      Column(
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
                  Navigator.pop(context);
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
              constraints: const BoxConstraints(maxHeight: 380),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: _sessions.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (ctx, i) {
                  final s = _sessions[i];
                  final isCurrent = s.id == _active.id;
                  final modeLabel = s.mode == ChatMode.listen
                      ? tr('Listen & Vent')
                      : tr('Casual Chat');
                  final dateLabel =
                      DateFormat('d MMM, HH:mm', L10n.code).format(s.updatedAt);
                  return Container(
                    decoration: BoxDecoration(
                      color: isCurrent
                          ? tokens.primary.withValues(alpha: 0.18)
                          : tokens.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isCurrent
                            ? tokens.brandLavender.withValues(alpha: 0.55)
                            : tokens.border,
                      ),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
                      onTap: () {
                        Navigator.pop(ctx);
                        if (_sending) return;
                        HapticFeedback.selectionClick();
                        setState(() {
                          _active = s;
                          _errorBanner = null;
                          _errorDetail = null;
                          _retryPrompt = null;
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
                        '$modeLabel • $dateLabel',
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
                          final ok = await showDialog<bool>(
                            context: ctx,
                            builder: (dCtx) => AlertDialog(
                              title: Text(tr('Delete conversation?')),
                              content: Text(tr(
                                  'This removes the conversation from your device and cloud sync.')),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(dCtx, false),
                                  child: Text(tr('Cancel')),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(dCtx, true),
                                  child: Text(tr('Delete')),
                                ),
                              ],
                            ),
                          );
                          if (ok == true) {
                            await _deleteSession(s);
                            if (ctx.mounted) Navigator.pop(ctx);
                          }
                        },
                      ),
                    ),
                  );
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
    );
  }

  List<String> _starterPrompts(ChatMode mode) {
    if (mode == ChatMode.listen) {
      return [
        tr('I feel heavy today and just want to vent'),
        tr('Help me untangle what is on my mind'),
        tr('I just need someone gentle to listen'),
      ];
    }
    return [
      tr('Let us chat about something light'),
      tr('Help me brainstorm a calm weekend idea'),
      tr('I want to talk through a small decision'),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    final isListen = _active.mode == ChatMode.listen;
    final accent = isListen ? tokens.brandLavender : tokens.powderBlue;
    final avatarMood = _sending
        ? CompanionMood.think
        : (isListen ? CompanionMood.calm : CompanionMood.happy);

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
                              tr('Moonlight Chat'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: display(16.5,
                                  weight: FontWeight.w700,
                                  color: tokens.textPrimary),
                            ),
                            Text(
                              _sending
                                  ? tr('Companion is thinking...')
                                  : (isListen
                                      ? tr('Listening softly')
                                      : tr('Ready to chat')),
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

                // Mode Switcher
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: tokens.sectionBackground,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: tokens.border),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _ModeTab(
                            icon: LucideIcons.heart,
                            label: tr('Listen & Vent'),
                            selected: isListen,
                            accent: tokens.brandLavender,
                            onTap: () => _switchMode(ChatMode.listen),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: _ModeTab(
                            icon: LucideIcons.sparkles,
                            label: tr('Casual Chat'),
                            selected: !isListen,
                            accent: tokens.powderBlue,
                            onTap: () => _switchMode(ChatMode.discuss),
                          ),
                        ),
                      ],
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
                              tr('Replies use Gemini AI (Free Tier). Avoid sharing sensitive medical details—your dose and lab logs are never auto-shared.'),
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
                                minWidth: 28, minHeight: 28),
                            icon: Icon(LucideIcons.x,
                                size: 15, color: tokens.textSecondary),
                            onPressed: _dismissPrivacyBanner,
                          ),
                        ],
                      ),
                    ),
                  ),

                // Messages Area
                Expanded(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator())
                      : _active.messages.isEmpty && !_sending
                          ? _buildWelcomeEmptyState(tokens, accent, isListen)
                          : ListView.builder(
                              controller: _scrollCtrl,
                              padding:
                                  const EdgeInsets.fromLTRB(16, 10, 16, 16),
                              itemCount:
                                  _active.messages.length + (_sending ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (index == _active.messages.length) {
                                  return _MessageBubble(
                                    text: _streamingText,
                                    isUser: false,
                                    isStreaming: true,
                                    timestamp: DateTime.now(),
                                    accent: accent,
                                  );
                                }
                                final msg = _active.messages[index];
                                return _MessageBubble(
                                  text: msg.text,
                                  isUser: msg.isUser,
                                  isStreaming: false,
                                  timestamp: msg.at,
                                  accent: accent,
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
                          if (_retryPrompt != null)
                            TextButton(
                              onPressed: _retryLastMessage,
                              child: Text(tr('Retry')),
                            ),
                        ],
                      ),
                    ),
                  ),

                // Quick Starter Chips (shown when chat is fresh)
                if (_active.messages.isEmpty && !_sending)
                  SizedBox(
                    height: 40,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _starterPrompts(_active.mode).length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (_, i) {
                        final prompt = _starterPrompts(_active.mode)[i];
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

                // Message Input Bar
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                  decoration: BoxDecoration(
                    color: tokens.sectionBackground.withValues(alpha: 0.88),
                    border: Border(
                      top: BorderSide(
                          color: tokens.border.withValues(alpha: 0.7)),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _inputCtrl,
                          enabled: !_sending,
                          minLines: 1,
                          maxLines: 4,
                          maxLength: ChatSessionRecord.maxMessageChars,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _sendMessage(),
                          decoration: InputDecoration(
                            counterText: '',
                            hintText: isListen
                                ? tr('Write whatever is on your mind...')
                                : tr('Ask or talk about anything...'),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 11),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 46,
                        height: 46,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            padding: EdgeInsets.zero,
                            backgroundColor: tokens.primary,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: _sending ? null : () => _sendMessage(),
                          child: _sending
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(LucideIcons.sendHorizontal,
                                  size: 19),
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
  }

  Widget _buildWelcomeEmptyState(
    LuneraColors tokens,
    Color accent,
    bool isListen,
  ) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 16),
      children: [
        Center(
          child: CompanionAvatar(
            mood: isListen ? CompanionMood.calm : CompanionMood.cheer,
            size: 86,
            glowColor: accent,
            showGlow: true,
            enablePulse: true,
          ),
        ),
        gap(14),
        Text(
          isListen
              ? tr('A quiet space to let it out')
              : tr('What would you like to talk about?'),
          textAlign: TextAlign.center,
          style: display(20, color: tokens.textPrimary),
        ),
        gap(6),
        Text(
          isListen
              ? tr(
                  'You do not have to explain everything neatly. Write in Indonesian or English—I am here to listen at your pace.')
              : tr(
                  'Bounce ideas, reflect on your day, or chat casually in Indonesian or English—no pressure, no judgment.'),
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

class _ModeTab extends StatelessWidget {
  const _ModeTab({
    required this.icon,
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: 0.22)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? accent.withValues(alpha: 0.45)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon,
                  size: 14,
                  color: selected ? accent : tokens.textSecondary),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected ? tokens.textPrimary : tokens.textSecondary,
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

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.text,
    required this.isUser,
    required this.isStreaming,
    required this.timestamp,
    required this.accent,
  });

  final String text;
  final bool isUser;
  final bool isStreaming;
  final DateTime timestamp;
  final Color accent;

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
              if (isStreaming && text.isEmpty)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      tr('Listening...'),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                )
              else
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
                  fontSize: 10.5,
                  color: isUser
                      ? Colors.white.withValues(alpha: 0.72)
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
