import 'dart:async';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/screens/profile_screen.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:minepro_app/services/chat_socket.dart';
import 'package:minepro_app/theme/minepro_theme.dart';

class ChatRoomScreen extends StatefulWidget {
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
  final _textController = TextEditingController();
  final _picker = ImagePicker();
  final List<ChatMessageItem> _messages = [];
  StreamSubscription<Map<String, dynamic>>? _wsSub;
  bool _loading = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadMessages();
    _wsSub = widget.socket?.events.listen(_handleSocketEvent);
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    _textController.dispose();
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
        setState(() => _messages.insert(0, msg));
      }
      if (msg.senderId == widget.friend.id) {
        widget.api.markChatRead(widget.friend.id);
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

  String _formatClock(DateTime dt) {
    final local = dt.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final friend = widget.friend;
    return Scaffold(
      backgroundColor: MineProColors.canvasDark,
      appBar: AppBar(
        titleSpacing: 0,
        title: InkWell(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ProfileScreen(
                api: widget.api,
                currentUser: widget.currentUser,
                username: friend.username,
              ),
            ),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: MineProColors.brandGold.withValues(alpha: 0.2),
                child: Text(
                  friend.fullName.isNotEmpty
                      ? friend.fullName[0].toUpperCase()
                      : 'M',
                  style: const TextStyle(
                    color: MineProColors.brandGold,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      friend.fullName,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      [
                        if (friend.jobTitle.isNotEmpty) friend.jobTitle,
                        if (friend.siteLocation.isNotEmpty) friend.siteLocation,
                        if (friend.jobTitle.isEmpty &&
                            friend.siteLocation.isEmpty)
                          '@${friend.username}',
                      ].join(' · '),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: MineProColors.textSecondary,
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
      body: Column(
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
                            style: const TextStyle(color: Colors.redAccent),
                          ),
                        ),
                      )
                    : _messages.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                'Mulai obrolan dengan ${friend.fullName}.\nPesan hanya terlihat oleh kalian berdua.',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: MineProColors.textSecondary,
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
                            itemCount: _messages.length,
                            itemBuilder: (_, index) {
                              final msg = _messages[index];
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
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
              color: MineProColors.surfaceDark,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: MineProColors.cardDark,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: MineProColors.borderSubtle),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          IconButton(
                            tooltip: 'Kirim foto',
                            onPressed: _sending ? null : _sendPhoto,
                            icon: const Icon(
                              Icons.photo_camera_outlined,
                              color: MineProColors.textSecondary,
                            ),
                          ),
                          Expanded(
                            child: TextField(
                              controller: _textController,
                              minLines: 1,
                              maxLines: 5,
                              textCapitalization: TextCapitalization.sentences,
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
                    onPressed: _sending ? null : _sendText,
                    child: _sending
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: MineProColors.canvasDark,
                            ),
                          )
                        : const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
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
    final bubbleColor =
        isMe ? const Color(0xFF005C4B) : MineProColors.cardDark;
    final align = isMe ? Alignment.centerRight : Alignment.centerLeft;

    return Align(
      alignment: align,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.fromLTRB(12, 8, 10, 6),
          decoration: BoxDecoration(
            color: bubbleColor,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(14),
              topRight: const Radius.circular(14),
              bottomLeft: Radius.circular(isMe ? 14 : 4),
              bottomRight: Radius.circular(isMe ? 4 : 14),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (message.mediaUrl.isNotEmpty) ...[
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
                    style: const TextStyle(
                      color: MineProColors.textPrimary,
                      fontSize: 14.5,
                      height: 1.35,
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
                      color: Colors.white.withValues(alpha: 0.65),
                      fontSize: 11,
                    ),
                  ),
                  if (isMe) ...[
                    const SizedBox(width: 4),
                    Icon(
                      Icons.done_all_rounded,
                      size: 15,
                      color: message.readAt != null
                          ? const Color(0xFF53BDEB)
                          : Colors.white.withValues(alpha: 0.65),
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
