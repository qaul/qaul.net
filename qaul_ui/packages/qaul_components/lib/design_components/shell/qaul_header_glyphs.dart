import 'package:flutter/material.dart';

/// The back arrow from the Penpot header boards: a 20 × 20 sharp arrow whose
/// ink fills the whole box (unlike a font icon, which has built-in padding).
class QaulHeaderBackGlyph extends StatelessWidget {
  const QaulHeaderBackGlyph({super.key, this.color});

  /// Defaults to the ambient [IconTheme] color.
  final Color? color;

  static const Size size = Size(20, 20);

  @override
  Widget build(BuildContext context) {
    final arrow = CustomPaint(
      size: size,
      painter: _BackArrowPainter(color ?? IconTheme.of(context).color!),
    );
    // Points to the start edge, like Icons.arrow_back in RTL.
    if (Directionality.maybeOf(context) != TextDirection.rtl) return arrow;
    return Transform.flip(flipX: true, child: arrow);
  }
}

/// The overflow menu dots from the Penpot header boards: three 5 px dots on a
/// 7.5 px pitch, 5 × 20 in total.
class QaulHeaderMoreGlyph extends StatelessWidget {
  const QaulHeaderMoreGlyph({super.key, this.color});

  /// Defaults to the ambient [IconTheme] color.
  final Color? color;

  static const Size size = Size(5, 20);

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: size,
      painter: _MoreDotsPainter(color ?? IconTheme.of(context).color!),
    );
  }
}

class _BackArrowPainter extends CustomPainter {
  const _BackArrowPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 20;
    final sy = size.height / 20;
    final path = Path()
      ..moveTo(20 * sx, 8.75 * sy)
      ..lineTo(4.7875 * sx, 8.75 * sy)
      ..lineTo(11.7687 * sx, 1.7687 * sy)
      ..lineTo(10 * sx, 0)
      ..lineTo(0, 10 * sy)
      ..lineTo(10 * sx, 20 * sy)
      ..lineTo(11.7687 * sx, 18.2312 * sy)
      ..lineTo(4.7875 * sx, 11.25 * sy)
      ..lineTo(20 * sx, 11.25 * sy)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_BackArrowPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _MoreDotsPainter extends CustomPainter {
  const _MoreDotsPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.width / 2;
    final paint = Paint()..color = color;
    for (final y in const [2.5, 10.0, 17.5]) {
      canvas.drawCircle(Offset(radius, y * size.height / 20), radius, paint);
    }
  }

  @override
  bool shouldRepaint(_MoreDotsPainter oldDelegate) =>
      oldDelegate.color != color;
}
