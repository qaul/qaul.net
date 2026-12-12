import 'package:flutter/material.dart';

/// The thin cross from the Penpot "Close - Cross" shape.
class QaulCloseCross extends StatelessWidget {
  const QaulCloseCross({
    super.key,
    this.size = defaultSize,
    this.color = const Color(0xFF999999),
  });

  /// The cross's ink fills this box.
  static const Size defaultSize = Size(15, 15.24);

  final Size size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: size, painter: _CrossPainter(color));
  }
}

class _CrossPainter extends CustomPainter {
  const _CrossPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const inset = 0.4;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.square
      ..isAntiAlias = true;
    canvas
      ..drawLine(
        const Offset(inset, inset),
        Offset(size.width - inset, size.height - inset),
        paint,
      )
      ..drawLine(
        Offset(size.width - inset, inset),
        Offset(inset, size.height - inset),
        paint,
      );
  }

  @override
  bool shouldRepaint(_CrossPainter oldDelegate) => oldDelegate.color != color;
}
