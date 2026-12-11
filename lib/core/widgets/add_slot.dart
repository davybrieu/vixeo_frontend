import 'package:material_ui/material_ui.dart';

import '../device/layout.dart';
import '../design.dart';
import '../theme.dart';
import 'focusable.dart';

/// An empty place to fill (developer's request, 11/12/2026: « Mes J’aime », « Mes avis », « Mes
/// titres vus », « Mes listes » without anything): a rounded dashed frame with a « + » in the middle,
/// in place of a sentence; a press opens the page to add something. [label] is read by screen
/// readers (« Ajouter des titres à vos J’aime »).
class VxAddSlot extends StatelessWidget {
  const VxAddSlot({
    super.key,
    required this.label,
    required this.onPressed,
    required this.width,
    required this.height,
    this.autofocus = false,
  });

  /// The size of a poster of a row (2:3): [posterWidth], as the home rows' cards.
  static double posterWidth(Layout layout) => layout.isLarge ? layout.tv(220) : (layout.isPhone ? 116.0 : 140.0);

  /// A frame of a poster's size.
  factory VxAddSlot.poster(
    BuildContext context, {
    required String label,
    required VoidCallback onPressed,
    bool autofocus = false,
  }) {
    final width = posterWidth(Layout.of(context));
    return VxAddSlot(label: label, onPressed: onPressed, width: width, height: width * 1.5, autofocus: autofocus);
  }

  final String label;
  final VoidCallback onPressed;
  final double width;
  final double height;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final radius = layout.size(14, tv: 22);
    return VxFocusable(
      autofocus: autofocus,
      borderRadius: radius,
      semanticLabel: label,
      onPressed: onPressed,
      child: CustomPaint(
        painter: _DashedFrame(radius: radius, color: VxColors.textSecondary.withValues(alpha: 0.45)),
        child: SizedBox(
          width: width,
          height: height,
          child: Center(
            child: Icon(Icons.add_rounded, size: layout.size(30, tv: 48), color: VxColors.textSecondary),
          ),
        ),
      ),
    );
  }
}

class _DashedFrame extends CustomPainter {
  const _DashedFrame({required this.radius, required this.color});

  final double radius;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final frame = Path()
      ..addRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(0.6), Radius.circular(radius)));
    const dash = 5.0;
    const gap = 4.0;
    for (final metric in frame.computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += dash + gap) {
        canvas.drawPath(metric.extractPath(at, at + dash), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedFrame old) => old.radius != radius || old.color != color;
}
