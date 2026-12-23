import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/theme/minepro_theme.dart';

/// Smooth staggered 3-dot wave animation used inside typing bubbles and chat subtitles.
class TypingDots extends StatefulWidget {
  final Color? color;
  final double dotSize;
  final double spacing;

  const TypingDots({
    super.key,
    this.color,
    this.dotSize = 6.5,
    this.spacing = 4,
  });

  @override
  State<TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dotColor = widget.color ?? context.minePro.textSecondary;
    return AnimatedBuilder(
      animation: _controller,
      builder: (_, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: List.generate(3, (i) {
            final phase = (_controller.value * 2 * math.pi) - (i * 0.85);
            final wave = (math.sin(phase) + 1) / 2; // 0..1
            final offsetY = -3.8 * wave;
            final opacity = 0.38 + (0.62 * wave);
            final scale = 0.82 + (0.24 * wave);

            return Container(
              margin: EdgeInsets.only(right: i == 2 ? 0 : widget.spacing),
              child: Transform.translate(
                offset: Offset(0, offsetY),
                child: Transform.scale(
                  scale: scale,
                  child: Opacity(
                    opacity: opacity,
                    child: Container(
                      width: widget.dotSize,
                      height: widget.dotSize,
                      decoration: BoxDecoration(
                        color: dotColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

/// Modern WhatsApp/iMessage-style incoming chat bubble showing animated typing dots.
class TypingIndicatorBubble extends StatelessWidget {
  final String label;

  const TypingIndicatorBubble({
    super.key,
    this.label = 'Sedang mengetik',
  });

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: p.chatIncoming,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(16),
            topRight: Radius.circular(16),
            bottomLeft: Radius.circular(4),
            bottomRight: Radius.circular(16),
          ),
          border: Border.all(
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
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12,
                fontStyle: FontStyle.italic,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: 8),
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: TypingDots(
                color: Color(0xFF22C55E),
                dotSize: 5.5,
                spacing: 3.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
