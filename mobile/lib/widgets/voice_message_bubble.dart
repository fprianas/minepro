import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/services/voice_cache_service.dart';
import 'package:minepro_app/theme/minepro_theme.dart';

/// Shared playback coordinator so starting a voice message pauses any previously playing one.
class _VoicePlaybackCoordinator {
  static String? activeMessageId;
  static VoidCallback? _stopActive;

  static void claim(String messageId, VoidCallback stopCallback) {
    if (activeMessageId != null && activeMessageId != messageId) {
      _stopActive?.call();
    }
    activeMessageId = messageId;
    _stopActive = stopCallback;
  }

  static void release(String messageId) {
    if (activeMessageId == messageId) {
      activeMessageId = null;
      _stopActive = null;
    }
  }
}

class VoiceMessageBubble extends StatefulWidget {
  final ChatMessageItem message;
  final bool isMe;

  const VoiceMessageBubble({
    super.key,
    required this.message,
    required this.isMe,
  });

  @override
  State<VoiceMessageBubble> createState() => _VoiceMessageBubbleState();
}

class _VoiceMessageBubbleState extends State<VoiceMessageBubble> {
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;
  StreamSubscription<PlayerState>? _stateSub;

  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  PlayerState _playerState = PlayerState.stopped;
  File? _cachedFile;
  bool _checkingCache = true;
  bool _downloading = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    if (widget.message.mediaDurationMs > 0) {
      _duration = Duration(milliseconds: widget.message.mediaDurationMs);
    }
    _checkCache();
    _posSub = _player.onPositionChanged.listen((pos) {
      if (mounted) setState(() => _position = pos);
    });
    _durSub = _player.onDurationChanged.listen((dur) {
      if (mounted && dur > Duration.zero) setState(() => _duration = dur);
    });
    _stateSub = _player.onPlayerStateChanged.listen((state) {
      if (!mounted) return;
      setState(() {
        _playerState = state;
        if (state == PlayerState.completed) {
          _position = Duration.zero;
          _VoicePlaybackCoordinator.release(widget.message.id);
        }
      });
    });
  }

  @override
  void didUpdateWidget(covariant VoiceMessageBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message.id != widget.message.id) {
      _cachedFile = null;
      _checkingCache = true;
      _errorText = null;
      _position = Duration.zero;
      _duration = widget.message.mediaDurationMs > 0
          ? Duration(milliseconds: widget.message.mediaDurationMs)
          : Duration.zero;
      _checkCache();
    }
  }

  @override
  void dispose() {
    _VoicePlaybackCoordinator.release(widget.message.id);
    _posSub?.cancel();
    _durSub?.cancel();
    _stateSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _checkCache() async {
    try {
      final cached = await VoiceCacheService.instance.getCachedFile(
        widget.message.id,
        mediaUrl: widget.message.mediaUrl,
      );
      if (!mounted) return;
      setState(() {
        _cachedFile = cached;
        _checkingCache = false;
      });
    } catch (_) {
      if (mounted) setState(() => _checkingCache = false);
    }
  }

  Future<void> _stopFromCoordinator() async {
    try {
      await _player.pause();
    } catch (_) {}
    if (mounted) {
      setState(() => _playerState = PlayerState.paused);
    }
  }

  Future<void> _togglePlay() async {
    if (_downloading) return;

    if (_playerState == PlayerState.playing) {
      await _player.pause();
      _VoicePlaybackCoordinator.release(widget.message.id);
      return;
    }

    setState(() => _errorText = null);

    try {
      File? file = _cachedFile;
      file ??= await VoiceCacheService.instance.getCachedFile(
        widget.message.id,
        mediaUrl: widget.message.mediaUrl,
      );

      if (file == null) {
        if (widget.message.isMediaExpired || widget.message.mediaUrl.isEmpty) {
          setState(() => _errorText = 'Pesan suara kedaluwarsa');
          return;
        }
        setState(() => _downloading = true);
        file = await VoiceCacheService.instance.downloadAndCache(
          widget.message.id,
          widget.message.mediaUrl,
        );
        if (!mounted) return;
        setState(() {
          _cachedFile = file;
          _downloading = false;
        });
      }

      _VoicePlaybackCoordinator.claim(widget.message.id, _stopFromCoordinator);

      if (_playerState == PlayerState.paused && _position > Duration.zero) {
        await _player.resume();
      } else {
        await _player.play(DeviceFileSource(file.path));
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _errorText = 'Gagal memutar, ketuk untuk coba lagi';
      });
    }
  }

  String _formatDuration(Duration d) {
    final totalSecs = d.inSeconds.clamp(0, 3600);
    final mm = totalSecs ~/ 60;
    final ss = (totalSecs % 60).toString().padLeft(2, '0');
    return '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    final primaryColor = widget.isMe ? p.chatOutgoingText : p.textPrimary;
    final metaColor = widget.isMe ? p.chatOutgoingMeta : p.textSecondary;
    final accentColor = widget.isMe ? p.chatOutgoingText : p.accentText;

    final isExpiredAndUnavailable =
        !_checkingCache &&
        _cachedFile == null &&
        (widget.message.isMediaExpired || widget.message.mediaUrl.isEmpty);

    if (isExpiredAndUnavailable) {
      return SizedBox(
        width: 224,
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: metaColor.withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.mic_off_rounded,
                size: 20,
                color: metaColor,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Pesan suara kedaluwarsa',
                    style: TextStyle(
                      color: metaColor,
                      fontSize: 12.5,
                      fontStyle: FontStyle.italic,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (widget.message.mediaDurationMs > 0)
                    Text(
                      widget.message.formattedDuration,
                      style: TextStyle(color: metaColor, fontSize: 11),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final maxMs = _duration.inMilliseconds > 0
        ? _duration.inMilliseconds.toDouble()
        : 1.0;
    final posMs = _position.inMilliseconds.toDouble().clamp(0.0, maxMs);
    final isPlaying = _playerState == PlayerState.playing;
    final shownDuration = isPlaying || _position > Duration.zero
        ? _position
        : _duration;

    return SizedBox(
      width: 232,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              InkWell(
                onTap: _togglePlay,
                borderRadius: BorderRadius.circular(22),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                  ),
                  child: _downloading
                      ? Padding(
                          padding: const EdgeInsets.all(10),
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: accentColor,
                          ),
                        )
                      : Icon(
                          isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: accentColor,
                          size: 26,
                        ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 5.5,
                        ),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 12,
                        ),
                        activeTrackColor: accentColor,
                        inactiveTrackColor: metaColor.withValues(alpha: 0.35),
                        thumbColor: accentColor,
                      ),
                      child: Slider(
                        value: posMs,
                        min: 0,
                        max: maxMs,
                        onChanged: (_cachedFile != null && _duration > Duration.zero)
                            ? (v) async {
                                final target = Duration(milliseconds: v.round());
                                await _player.seek(target);
                                if (mounted) setState(() => _position = target);
                              }
                            : null,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Row(
                        children: [
                          Icon(
                            Icons.mic_rounded,
                            size: 12.5,
                            color: metaColor,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            _formatDuration(shownDuration),
                            style: TextStyle(
                              color: primaryColor.withValues(alpha: 0.85),
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          if (_cachedFile != null &&
                              widget.message.isMediaExpired) ...[
                            const Spacer(),
                            Icon(
                              Icons.offline_pin_rounded,
                              size: 12.5,
                              color: metaColor,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_errorText != null)
            Padding(
              padding: const EdgeInsets.only(left: 46, top: 2),
              child: Text(
                _errorText!,
                style: TextStyle(
                  color: p.danger,
                  fontSize: 11,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
