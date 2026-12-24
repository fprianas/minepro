import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/services/chat_image_cache_service.dart';
import 'package:minepro_app/theme/minepro_theme.dart';

/// Displays a chat image backed by persistent local cache so viewed/sent photos
/// stay accessible even after 30-day server media expiry.
class ChatImageBubble extends StatefulWidget {
  final ChatMessageItem message;
  final bool isMe;

  const ChatImageBubble({
    super.key,
    required this.message,
    required this.isMe,
  });

  @override
  State<ChatImageBubble> createState() => _ChatImageBubbleState();
}

class _ChatImageBubbleState extends State<ChatImageBubble> {
  File? _file;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _resolveImage();
  }

  @override
  void didUpdateWidget(covariant ChatImageBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message.id != widget.message.id ||
        oldWidget.message.mediaUrl != widget.message.mediaUrl) {
      _file = null;
      _loading = true;
      _failed = false;
      _resolveImage();
    }
  }

  Future<void> _resolveImage() async {
    if (kIsWeb) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    try {
      final cached = await ChatImageCacheService.instance.getCachedFile(
        widget.message.id,
        mediaUrl: widget.message.mediaUrl,
      );
      if (cached != null) {
        if (!mounted) return;
        setState(() {
          _file = cached;
          _loading = false;
          _failed = false;
        });
        return;
      }

      if (widget.message.isMediaExpired || widget.message.mediaUrl.isEmpty) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _failed = false;
        });
        return;
      }

      final downloaded = await ChatImageCacheService.instance.downloadAndCache(
        widget.message.id,
        widget.message.mediaUrl,
      );
      if (!mounted) return;
      setState(() {
        _file = downloaded;
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _openFullscreen(ImageProvider provider) {
    showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Colors.black,
        child: InteractiveViewer(
          child: Image(image: provider),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    final metaColor = widget.isMe ? p.chatOutgoingMeta : p.textSecondary;

    if (kIsWeb && widget.message.mediaUrl.isNotEmpty) {
      return GestureDetector(
        onTap: () => _openFullscreen(NetworkImage(widget.message.mediaUrl)),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.network(
            widget.message.mediaUrl,
            width: 220,
            fit: BoxFit.cover,
          ),
        ),
      );
    }

    if (_file != null) {
      final provider = FileImage(_file!);
      return GestureDetector(
        onTap: () => _openFullscreen(provider),
        child: Stack(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.file(
                _file!,
                width: 220,
                fit: BoxFit.cover,
              ),
            ),
            if (widget.message.isMediaExpired)
              Positioned(
                right: 6,
                bottom: 6,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.offline_pin_rounded,
                    size: 14,
                    color: Colors.white,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    if (_loading) {
      return Container(
        width: 220,
        height: 150,
        decoration: BoxDecoration(
          color: metaColor.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2.2),
          ),
        ),
      );
    }

    if (_failed) {
      return InkWell(
        onTap: () {
          setState(() {
            _loading = true;
            _failed = false;
          });
          _resolveImage();
        },
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 220,
          height: 110,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: metaColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.refresh_rounded, color: metaColor),
              const SizedBox(height: 6),
              Text(
                'Gagal memuat foto.\nKetuk untuk coba lagi.',
                textAlign: TextAlign.center,
                style: TextStyle(color: metaColor, fontSize: 12),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      width: 220,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      decoration: BoxDecoration(
        color: metaColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(Icons.hide_image_outlined, size: 22, color: metaColor),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Foto kedaluwarsa',
              style: TextStyle(
                color: metaColor,
                fontSize: 12.5,
                fontStyle: FontStyle.italic,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
