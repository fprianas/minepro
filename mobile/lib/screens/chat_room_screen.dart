import 'dart:async';
import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/screens/profile_screen.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:minepro_app/services/chat_socket.dart';
import 'package:minepro_app/services/voice_cache_service.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:minepro_app/widgets/minepro_logo.dart';
import 'package:minepro_app/widgets/typing_indicator.dart';
import 'package:minepro_app/widgets/voice_message_bubble.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

class ChatRoomScreen extends StatefulWidget {
  /// Tracks which friend's chat room is currently open so foreground toasts stay quiet for it.
  static String? activeFriendId;

  final ApiClient api;
  final ChatSocketService? socket;
  final UserProfile currentUser;
  final UserProfile friend;

  const ChatRoomScreen({
    super.key,
    required this.api,
    this.socket,
    required this.currentUser,
    required this.friend,
  });

  @override
  State<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends State<ChatRoomScreen> {
  static const int _maxVoiceSeconds = 120;

  final _textController = TextEditingController();
  final _picker = ImagePicker();
  final _recorder = AudioRecorder();
  final List<ChatMessageItem> _messages = [];
  StreamSubscription<Map<String, dynamic>>? _wsSub;
  Timer? _recordTimer;
  Timer? _typingIdleTimer;
  Timer? _friendTypingClearTimer;
  DateTime? _lastTypingSentAt;
  DateTime? _recordStartedAt;
  int _recordSeconds = 0;
  bool _isRecording = false;
  bool _hasText = false;
  bool _sentTypingActive = false;
  bool _friendTyping = false;
  bool _friendOnline = false;
  bool _loading = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    ChatRoomScreen.activeFriendId = widget.friend.id;
    _friendOnline = (widget.socket?.isOnline(widget.friend.id) ?? false) ||
        widget.friend.isOnline;
    _textController.addListener(_onTextChanged);
    widget.socket?.onlineUserIds.addListener(_onPresenceChanged);
    _loadMessages();
    _wsSub = widget.socket?.events.listen(_handleSocketEvent);
  }

  void _onPresenceChanged() {
    final online = widget.socket?.isOnline(widget.friend.id) ?? false;
    if (online != _friendOnline && mounted) {
      setState(() {
        _friendOnline = online;
        if (!online) {
          _friendTyping = false;
          _friendTypingClearTimer?.cancel();
        }
      });
    }
  }

  void _sendTyping(bool isTyping) {
    widget.socket?.send({
      'type': 'typing',
      'friend_id': widget.friend.id,
      'is_typing': isTyping,
    });
    _sentTypingActive = isTyping;
    if (isTyping) {
      _lastTypingSentAt = DateTime.now();
    }
  }

  void _onTextChanged() {
    final nonEmpty = _textController.text.trim().isNotEmpty;
    if (nonEmpty != _hasText && mounted) {
      setState(() => _hasText = nonEmpty);
    }

    if (nonEmpty) {
      final now = DateTime.now();
      final shouldSendStart = !_sentTypingActive ||
          _lastTypingSentAt == null ||
          now.difference(_lastTypingSentAt!).inMilliseconds >= 2000;
      if (shouldSendStart) {
        _sendTyping(true);
      }
      _typingIdleTimer?.cancel();
      _typingIdleTimer = Timer(const Duration(seconds: 3), () {
        if (_sentTypingActive) _sendTyping(false);
      });
    } else if (_sentTypingActive) {
      _typingIdleTimer?.cancel();
      _sendTyping(false);
    }
  }

  @override
  void dispose() {
    if (ChatRoomScreen.activeFriendId == widget.friend.id) {
      ChatRoomScreen.activeFriendId = null;
    }
    if (_sentTypingActive) {
      _sendTyping(false);
    }
    _typingIdleTimer?.cancel();
    _friendTypingClearTimer?.cancel();
    _recordTimer?.cancel();
    _wsSub?.cancel();
    widget.socket?.onlineUserIds.removeListener(_onPresenceChanged);
    _textController.removeListener(_onTextChanged);
    _textController.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _loadMessages() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final msgs = await widget.api.fetchChatMessages(widget.friend.id);
      if (!mounted) return;
      setState(() {
        _messages
          ..clear()
          ..addAll(msgs);
        _loading = false;
      });
      await widget.api.markChatRead(widget.friend.id);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _handleSocketEvent(Map<String, dynamic> event) {
    final type = event['type'];
    if (type == 'new_message' && event['message'] is Map<String, dynamic>) {
      final msg = ChatMessageItem.fromJson(
        event['message'] as Map<String, dynamic>,
      );
      final isThisChat =
          (msg.senderId == widget.friend.id &&
              msg.recipientId == widget.currentUser.id) ||
          (msg.senderId == widget.currentUser.id &&
              msg.recipientId == widget.friend.id);
      if (!isThisChat) return;

      final alreadyExists = _messages.any((m) => m.id == msg.id);
      if (!alreadyExists && mounted) {
        setState(() {
          _messages.insert(0, msg);
          if (msg.senderId == widget.friend.id) {
            _friendTyping = false;
            _friendTypingClearTimer?.cancel();
          }
        });
      }
      if (msg.senderId == widget.friend.id) {
        widget.api.markChatRead(widget.friend.id);
      }
    } else if (type == 'typing' && event['user_id'] == widget.friend.id) {
      final isTyping = event['is_typing'] == true;
      _friendTypingClearTimer?.cancel();
      if (mounted && isTyping != _friendTyping) {
        setState(() => _friendTyping = isTyping);
      }
      if (isTyping) {
        _friendTypingClearTimer = Timer(const Duration(seconds: 5), () {
          if (mounted && _friendTyping) {
            setState(() => _friendTyping = false);
          }
        });
      }
    } else if (type == 'messages_read' &&
        event['by_user_id'] == widget.friend.id) {
      final readAt = DateTime.tryParse((event['read_at'] ?? '').toString()) ??
          DateTime.now();
      if (!mounted) return;
      setState(() {
        for (var i = 0; i < _messages.length; i++) {
          final m = _messages[i];
          if (m.senderId == widget.currentUser.id && m.readAt == null) {
            _messages[i] = m.copyWith(readAt: readAt);
          }
        }
      });
    }
  }

  Future<void> _sendText() async {
    final text = _textController.text.trim();
    if (text.isEmpty || _sending) return;

    _typingIdleTimer?.cancel();
    if (_sentTypingActive) _sendTyping(false);
    _textController.clear();
    setState(() => _sending = true);
    try {
      final sent = await widget.api.sendChatMessage(
        widget.friend.id,
        body: text,
      );
      if (!mounted) return;
      if (!_messages.any((m) => m.id == sent.id)) {
        setState(() => _messages.insert(0, sent));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengirim pesan: $e')),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _sendPhoto() async {
    if (_sending) return;
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (picked == null) return;

    setState(() => _sending = true);
    try {
      final url = await widget.api.uploadMedia(picked);
      final sent = await widget.api.sendChatMessage(
        widget.friend.id,
        body: _textController.text.trim(),
        mediaUrl: url,
      );
      _textController.clear();
      if (!mounted) return;
      if (!_messages.any((m) => m.id == sent.id)) {
        setState(() => _messages.insert(0, sent));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengirim foto: $e')),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _startVoiceRecording() async {
    if (_sending || _isRecording) return;
    try {
      final allowed = await _recorder.hasPermission();
      if (!allowed) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Izin mikrofon ditolak. Aktifkan izin mikrofon di pengaturan.'),
          ),
        );
        return;
      }

      final tempDir = await getTemporaryDirectory();
      final outPath =
          '${tempDir.path}/minepro_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';

      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 32000,
          sampleRate: 22050,
          numChannels: 1,
        ),
        path: outPath,
      );

      if (!mounted) {
        await _recorder.cancel();
        return;
      }

      setState(() {
        _isRecording = true;
        _recordStartedAt = DateTime.now();
        _recordSeconds = 0;
      });

      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted || !_isRecording) {
          timer.cancel();
          return;
        }
        final elapsed = DateTime.now().difference(_recordStartedAt!).inSeconds;
        if (elapsed >= _maxVoiceSeconds) {
          timer.cancel();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Batas maksimal 2 menit tercapai, mengirim pesan suara...'),
            ),
          );
          _stopAndSendVoice();
          return;
        }
        setState(() => _recordSeconds = elapsed);
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memulai rekaman suara: $e')),
      );
    }
  }

  Future<void> _cancelVoiceRecording() async {
    _recordTimer?.cancel();
    if (!_isRecording) return;
    setState(() {
      _isRecording = false;
      _recordSeconds = 0;
      _recordStartedAt = null;
    });
    try {
      await _recorder.cancel();
    } catch (_) {}
  }

  Future<void> _stopAndSendVoice() async {
    _recordTimer?.cancel();
    if (!_isRecording || _sending) return;

    final startedAt = _recordStartedAt;
    final durationMs = startedAt != null
        ? DateTime.now().difference(startedAt).inMilliseconds.clamp(500, _maxVoiceSeconds * 1000)
        : (_recordSeconds * 1000).clamp(500, _maxVoiceSeconds * 1000);

    setState(() {
      _isRecording = false;
      _recordSeconds = 0;
      _recordStartedAt = null;
      _sending = true;
    });

    String? recordedPath;
    try {
      recordedPath = await _recorder.stop();
      if (recordedPath == null || recordedPath.isEmpty) {
        if (mounted) setState(() => _sending = false);
        return;
      }

      final file = File(recordedPath);
      if (!await file.exists() || await file.length() == 0) {
        if (mounted) setState(() => _sending = false);
        return;
      }

      final uploaded = await widget.api.uploadMediaWithMeta(
        XFile(recordedPath, name: 'voice_note.m4a', mimeType: 'audio/mp4'),
      );
      final sent = await widget.api.sendChatMessage(
        widget.friend.id,
        mediaUrl: uploaded.url,
        mediaType: 'audio',
        mediaObjectKey: uploaded.objectKey,
        mediaDurationMs: durationMs,
      );

      // Save locally right away so the sender plays immediately without re-downloading.
      try {
        await VoiceCacheService.instance.saveLocalRecording(sent.id, recordedPath);
      } catch (_) {}

      if (!mounted) return;
      if (!_messages.any((m) => m.id == sent.id)) {
        setState(() => _messages.insert(0, sent));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengirim pesan suara: $e')),
      );
    } finally {
      if (recordedPath != null) {
        try {
          final tmp = File(recordedPath);
          if (await tmp.exists()) await tmp.delete();
        } catch (_) {}
      }
      if (mounted) setState(() => _sending = false);
    }
  }

  String _formatRecordTimer(int seconds) {
    final s = seconds.clamp(0, _maxVoiceSeconds);
    final mm = s ~/ 60;
    final ss = (s % 60).toString().padLeft(2, '0');
    return '$mm:$ss';
  }

  String _formatClock(DateTime dt) {
    final local = dt.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    final friend = widget.friend;
    return Scaffold(
      backgroundColor: p.canvas,
      appBar: AppBar(
        titleSpacing: 0,
        title: InkWell(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ProfileScreen(
                api: widget.api,
                chatSocket: widget.socket,
                currentUser: widget.currentUser,
                username: friend.username,
              ),
            ),
          ),
          child: Row(
            children: [
              MineProAvatar(
                fullName: friend.fullName,
                avatarUrl: friend.avatarUrl,
                radius: 19,
                showBorder: friend.isVerified,
                isOnline: _friendOnline,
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
                            friend.fullName,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (friend.isVerified) ...[
                          const SizedBox(width: 4),
                          Icon(
                            Icons.verified_rounded,
                            size: 15,
                            color: p.accent,
                          ),
                        ],
                      ],
                    ),
                    if (_friendTyping)
                      const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Sedang mengetik',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: MineProAvatar.onlineGreen,
                              fontWeight: FontWeight.w600,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                          SizedBox(width: 5),
                          Padding(
                            padding: EdgeInsets.only(top: 1),
                            child: TypingDots(
                              color: MineProAvatar.onlineGreen,
                              dotSize: 4,
                              spacing: 2.5,
                            ),
                          ),
                        ],
                      )
                    else
                      Text(
                        _friendOnline
                            ? 'Online'
                            : [
                                if (friend.jobTitle.isNotEmpty) friend.jobTitle,
                                if (friend.siteLocation.isNotEmpty)
                                  friend.siteLocation,
                                if (friend.jobTitle.isEmpty &&
                                    friend.siteLocation.isEmpty)
                                  '@${friend.username}',
                              ].join(' · '),
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: _friendOnline
                              ? MineProAvatar.onlineGreen
                              : p.textSecondary,
                          fontWeight: _friendOnline
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: _loadMessages,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _ChatWallpaperPainter(
                patternColor: p.chatWallpaperPattern,
              ),
            ),
          ),
          Column(
            children: [
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: TextStyle(color: p.danger),
                              ),
                            ),
                          )
                        : _messages.isEmpty && !_friendTyping
                            ? Center(
                                child: Container(
                                  margin: const EdgeInsets.all(24),
                                  padding: const EdgeInsets.all(18),
                                  decoration: BoxDecoration(
                                    color: p.surface.withValues(alpha: 0.94),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: p.border,
                                    ),
                                  ),
                                  child: Text(
                                    'Mulai obrolan dengan ${friend.fullName}.\nPesan hanya terlihat oleh kalian berdua.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: p.textSecondary,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                              )
                            : ListView.builder(
                                reverse: true,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 12,
                                ),
                                itemCount:
                                    _messages.length + (_friendTyping ? 1 : 0),
                                itemBuilder: (_, index) {
                                  if (_friendTyping && index == 0) {
                                    return const TypingIndicatorBubble();
                                  }
                                  final msgIndex =
                                      _friendTyping ? index - 1 : index;
                                  final msg = _messages[msgIndex];
                                  final isMe =
                                      msg.senderId == widget.currentUser.id;
                                  return _WhatsAppBubble(
                                    message: msg,
                                    isMe: isMe,
                                    timeText: _formatClock(msg.createdAt),
                                  );
                                },
                              ),
              ),
              SafeArea(
                top: false,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                  decoration: BoxDecoration(
                    color: p.surface,
                    border: Border(
                      top: BorderSide(color: p.border),
                    ),
                  ),
                  child: _isRecording
                      ? Row(
                          children: [
                            IconButton(
                              tooltip: 'Batalkan rekaman',
                              onPressed: _cancelVoiceRecording,
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                color: p.danger,
                              ),
                            ),
                            Expanded(
                              child: Container(
                                height: 46,
                                padding: const EdgeInsets.symmetric(horizontal: 14),
                                decoration: BoxDecoration(
                                  color: p.cardElevated,
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(
                                    color: p.danger.withValues(alpha: 0.45),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.fiber_manual_record_rounded,
                                      color: p.danger,
                                      size: 16,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Merekam ${_formatRecordTimer(_recordSeconds)} / 2:00',
                                      style: TextStyle(
                                        color: p.textPrimary,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      'AAC',
                                      style: TextStyle(
                                        color: p.textSecondary,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FloatingActionButton.small(
                              heroTag: 'send_voice_btn',
                              onPressed: _stopAndSendVoice,
                              child: const Icon(Icons.send_rounded),
                            ),
                          ],
                        )
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Container(
                                decoration: BoxDecoration(
                                  color: p.cardElevated,
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(color: p.border),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    IconButton(
                                      tooltip: 'Kirim foto',
                                      onPressed: _sending ? null : _sendPhoto,
                                      icon: Icon(
                                        Icons.photo_camera_outlined,
                                        color: p.textSecondary,
                                      ),
                                    ),
                                    Expanded(
                                      child: TextField(
                                        controller: _textController,
                                        minLines: 1,
                                        maxLines: 5,
                                        textCapitalization:
                                            TextCapitalization.sentences,
                                        decoration: const InputDecoration(
                                          hintText: 'Ketik pesan...',
                                          border: InputBorder.none,
                                          enabledBorder: InputBorder.none,
                                          focusedBorder: InputBorder.none,
                                          filled: false,
                                          contentPadding: EdgeInsets.symmetric(
                                            vertical: 12,
                                            horizontal: 4,
                                          ),
                                        ),
                                        onSubmitted: (_) => _sendText(),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FloatingActionButton.small(
                              heroTag: 'send_chat_btn',
                              tooltip: _hasText ? 'Kirim pesan' : 'Rekam pesan suara',
                              onPressed: _sending
                                  ? null
                                  : (_hasText ? _sendText : _startVoiceRecording),
                              child: _sending
                                  ? SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: p.onAccent,
                                      ),
                                    )
                                  : Icon(
                                      _hasText
                                          ? Icons.send_rounded
                                          : Icons.mic_rounded,
                                    ),
                            ),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WhatsAppBubble extends StatelessWidget {
  final ChatMessageItem message;
  final bool isMe;
  final String timeText;

  const _WhatsAppBubble({
    required this.message,
    required this.isMe,
    required this.timeText,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    final bubbleColor = isMe ? p.chatOutgoing : p.chatIncoming;
    final textColor = isMe ? p.chatOutgoingText : p.textPrimary;
    final metaColor = isMe ? p.chatOutgoingMeta : p.textSecondary;
    final align = isMe ? Alignment.centerRight : Alignment.centerLeft;

    return Align(
      alignment: align,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 3.5),
          padding: const EdgeInsets.fromLTRB(12, 8, 10, 6),
          decoration: BoxDecoration(
            color: bubbleColor,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(isMe ? 16 : 4),
              bottomRight: Radius.circular(isMe ? 4 : 16),
            ),
            border: isMe
                ? null
                : Border.all(
                    color: p.border.withValues(alpha: 0.9),
                  ),
            boxShadow: [
              BoxShadow(
                color: p.cardShadow,
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (message.isAudio) ...[
                VoiceMessageBubble(
                  message: message,
                  isMe: isMe,
                ),
                if (message.body.isNotEmpty) const SizedBox(height: 6),
              ] else if (message.mediaUrl.isNotEmpty) ...[
                GestureDetector(
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (ctx) => Dialog(
                      backgroundColor: Colors.black,
                      child: InteractiveViewer(
                        child: Image.network(message.mediaUrl),
                      ),
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(
                      message.mediaUrl,
                      width: 220,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                if (message.body.isNotEmpty) const SizedBox(height: 6),
              ],
              if (message.body.isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    message.body,
                    style: TextStyle(
                      color: textColor,
                      fontSize: 14.5,
                      height: 1.38,
                    ),
                  ),
                ),
              const SizedBox(height: 3),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    timeText,
                    style: TextStyle(
                      color: metaColor,
                      fontSize: 11,
                    ),
                  ),
                  if (isMe) ...[
                    const SizedBox(width: 4),
                    Icon(
                      Icons.done_all_rounded,
                      size: 15,
                      color: message.readAt != null
                          ? MineProColors.readBlue
                          : metaColor,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Subtle WhatsApp-inspired geometric wallpaper pattern for the chat background.
class _ChatWallpaperPainter extends CustomPainter {
  final Color patternColor;

  const _ChatWallpaperPainter({required this.patternColor});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = patternColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;

    const step = 44.0;
    for (double y = 0; y < size.height + step; y += step) {
      for (double x = 0; x < size.width + step; x += step) {
        final offsetX = ((y ~/ step).isOdd) ? x + step / 2 : x;
        canvas.drawCircle(Offset(offsetX, y), 6, paint);
        canvas.drawRect(
          Rect.fromCenter(center: Offset(offsetX + 18, y + 18), width: 9, height: 9),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ChatWallpaperPainter oldDelegate) =>
      oldDelegate.patternColor != patternColor;
}
