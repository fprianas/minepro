import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:minepro_app/widgets/minepro_logo.dart';

/// Displays a Mine Pro mining-radio style top notification banner for incoming
/// messages, guaranteed to auto-dismiss in at most 5 seconds.
class MineProMessageToastController {
  static const _soundChannel = MethodChannel('id.minepro.minepro_app/sound');
  OverlayEntry? _entry;

  void dismiss() {
    _entry?.remove();
    _entry = null;
  }

  void _playChime() {
    _soundChannel.invokeMethod<void>('playMessageChime').catchError((_) {});
  }

  void show({
    required BuildContext context,
    required String senderName,
    required String senderAvatarUrl,
    required String previewText,
    String subtitleTag = '',
    Duration duration = const Duration(seconds: 5),
    VoidCallback? onTap,
  }) {
    final safeDuration = duration > const Duration(seconds: 5)
        ? const Duration(seconds: 5)
        : duration;

    dismiss();
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    HapticFeedback.mediumImpact();
    _playChime();

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (ctx) => _MineProDispatchBanner(
        senderName: senderName,
        senderAvatarUrl: senderAvatarUrl,
        previewText: previewText,
        subtitleTag: subtitleTag,
        duration: safeDuration,
        onDismissed: () {
          if (_entry == entry) {
            dismiss();
          }
        },
        onTap: () {
          dismiss();
          onTap?.call();
        },
      ),
    );

    _entry = entry;
    overlay.insert(entry);
  }

  void dispose() => dismiss();
}

class _MineProDispatchBanner extends StatefulWidget {
  final String senderName;
  final String senderAvatarUrl;
  final String previewText;
  final String subtitleTag;
  final Duration duration;
  final VoidCallback onDismissed;
  final VoidCallback onTap;

  const _MineProDispatchBanner({
    required this.senderName,
    required this.senderAvatarUrl,
    required this.previewText,
    required this.subtitleTag,
    required this.duration,
    required this.onDismissed,
    required this.onTap,
  });

  @override
  State<_MineProDispatchBanner> createState() => _MineProDispatchBannerState();
}

class _MineProDispatchBannerState extends State<_MineProDispatchBanner>
    with TickerProviderStateMixin {
  late final AnimationController _enterCtrl;
  late final AnimationController _countdownCtrl;
  late final AnimationController _pulseCtrl;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _enterCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    )..forward();

    _countdownCtrl = AnimationController(
      vsync: this,
      duration: widget.duration,
    )
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && !_closing) {
          _closeGracefully();
        }
      })
      ..forward();

    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  Future<void> _closeGracefully() async {
    if (_closing || !mounted) return;
    _closing = true;
    await _enterCtrl.reverse();
    widget.onDismissed();
  }

  @override
  void dispose() {
    _enterCtrl.dispose();
    _countdownCtrl.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;

    return Positioned(
      top: topPad + 8,
      left: 12,
      right: 12,
      child: Material(
        color: Colors.transparent,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, -1.2),
            end: Offset.zero,
          ).animate(
            CurvedAnimation(parent: _enterCtrl, curve: Curves.easeOutCubic),
          ),
          child: FadeTransition(
            opacity: _enterCtrl,
            child: Dismissible(
              key: UniqueKey(),
              direction: DismissDirection.up,
              onDismissed: (_) => widget.onDismissed(),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onTap,
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        context.minePro.toastBgStart,
                        context.minePro.toastBgEnd,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: context.minePro.toastBorder,
                      width: 1.3,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: MineProColors.brandGold.withValues(alpha: 0.22),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                      BoxShadow(
                        color: context.minePro.cardShadow,
                        blurRadius: 16,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Safety hazard diagonal amber/obsidian stripe
                            SizedBox(
                              width: 7,
                              child: CustomPaint(
                                painter: _HazardStripePainter(
                                  stripeBg: context.minePro.isDark
                                      ? const Color(0xFF091116)
                                      : const Color(0xFF1E293B),
                                ),
                              ),
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(12, 11, 12, 10),
                                child: Row(
                                  children: [
                                    // Pulsing safety beacon around sender avatar
                                    AnimatedBuilder(
                                      animation: _pulseCtrl,
                                      builder: (_, child) => Container(
                                        padding: const EdgeInsets.all(2.5),
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: MineProColors.brandGold
                                                .withValues(
                                                  alpha:
                                                      0.35 +
                                                      0.6 * _pulseCtrl.value,
                                                ),
                                            width: 2,
                                          ),
                                        ),
                                        child: child,
                                      ),
                                      child: Stack(
                                        clipBehavior: Clip.none,
                                        children: [
                                          MineProAvatar(
                                            fullName: widget.senderName,
                                            avatarUrl: widget.senderAvatarUrl,
                                            radius: 21,
                                          ),
                                          Positioned(
                                            right: -3,
                                            bottom: -2,
                                            child: Container(
                                              padding: const EdgeInsets.all(3),
                                              decoration: const BoxDecoration(
                                                color: MineProColors.brandRed,
                                                shape: BoxShape.circle,
                                              ),
                                              child: const Icon(
                                                Icons.podcasts_rounded,
                                                size: 10,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 11),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Flexible(
                                                flex: 0,
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 6,
                                                        vertical: 2,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: MineProColors
                                                        .brandGold
                                                        .withValues(
                                                          alpha: 0.18,
                                                        ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          6,
                                                        ),
                                                  ),
                                                  child: Text(
                                                    'PESAN MASUK',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      color: context
                                                          .minePro
                                                          .accentText,
                                                      fontSize: 9.5,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      letterSpacing: 0.6,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              if (widget
                                                  .subtitleTag
                                                  .isNotEmpty) ...[
                                                const SizedBox(width: 6),
                                                Expanded(
                                                  child: Text(
                                                    widget.subtitleTag,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      color: context
                                                          .minePro
                                                          .textSecondary,
                                                      fontSize: 10.5,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            widget.senderName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color:
                                                  context.minePro.textPrimary,
                                              fontWeight: FontWeight.w800,
                                              fontSize: 14,
                                            ),
                                          ),
                                          const SizedBox(height: 1),
                                          Text(
                                            widget.previewText,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color:
                                                  context.minePro.textSecondary,
                                              fontSize: 12.5,
                                              height: 1.25,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        AnimatedBuilder(
                                          animation: _countdownCtrl,
                                          builder: (_, _) {
                                            final remainingMs =
                                                ((1.0 - _countdownCtrl.value) *
                                                        widget
                                                            .duration
                                                            .inMilliseconds)
                                                    .ceil();
                                            final secs = (remainingMs / 1000)
                                                .ceil()
                                                .clamp(1, 5);
                                            return Text(
                                              '${secs}d',
                                              style: TextStyle(
                                                color: secs <= 1
                                                    ? MineProColors.brandRed
                                                    : context
                                                        .minePro
                                                        .textSecondary,
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            );
                                          },
                                        ),
                                        const SizedBox(height: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: MineProColors.brandGold,
                                            borderRadius:
                                                BorderRadius.circular(20),
                                          ),
                                          child: Text(
                                            'Balas',
                                            style: TextStyle(
                                              color: context.minePro.onAccent,
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Max 5-second visual countdown bar
                      AnimatedBuilder(
                        animation: _countdownCtrl,
                        builder: (_, _) {
                          final progress =
                              (1.0 - _countdownCtrl.value).clamp(0.0, 1.0);
                          return SizedBox(
                            height: 3,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: FractionallySizedBox(
                                widthFactor: progress,
                                child: Container(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: progress < 0.25
                                          ? const [
                                              MineProColors.brandRed,
                                              MineProColors.brandGold,
                                            ]
                                          : const [
                                              MineProColors.brandGold,
                                              MineProColors.brandGoldSoft,
                                            ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HazardStripePainter extends CustomPainter {
  final Color stripeBg;

  const _HazardStripePainter({required this.stripeBg});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height),
      Paint()..color = stripeBg,
    );
    final stripePaint = Paint()..color = MineProColors.brandGold;
    const step = 12.0;
    for (double y = -size.width; y < size.height + step; y += step) {
      final path = Path()
        ..moveTo(0, y)
        ..lineTo(size.width, y + size.width)
        ..lineTo(size.width, y + size.width + 6)
        ..lineTo(0, y + 6)
        ..close();
      canvas.drawPath(path, stripePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _HazardStripePainter oldDelegate) =>
      oldDelegate.stripeBg != stripeBg;
}
