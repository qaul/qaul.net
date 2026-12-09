import 'package:flutter/material.dart';

/// How a selected chat bubble is outlined, per the Penpot chat designs.
///
/// Dark mode uses a plain white outline. Light mode uses a softer outline
/// (black at 30% on incoming bubbles, a darker blue on outgoing ones) plus a
/// drop shadow, so the selection stays visible on the white chat background.
@immutable
class ChatBubbleSelectionStyle {
  const ChatBubbleSelectionStyle({
    required this.outlineColor,
    required this.outlineWidth,
    this.shadow,
  });

  factory ChatBubbleSelectionStyle.resolve(
    Brightness brightness, {
    required bool isOutgoing,
  }) {
    if (brightness == Brightness.dark) return _dark;
    return isOutgoing ? _lightOutgoing : _lightIncoming;
  }

  static const _shadow = BoxShadow(
    color: Color(0x4D000000),
    offset: Offset(2, 2),
    blurRadius: 5,
  );

  static const _dark = ChatBubbleSelectionStyle(
    outlineColor: Colors.white,
    outlineWidth: 2,
  );

  static const _lightIncoming = ChatBubbleSelectionStyle(
    outlineColor: Color(0x4D000000),
    outlineWidth: 2,
    shadow: _shadow,
  );

  static const _lightOutgoing = ChatBubbleSelectionStyle(
    outlineColor: Color(0xFF005DAD),
    outlineWidth: 3,
    shadow: _shadow,
  );

  final Color outlineColor;
  final double outlineWidth;
  final BoxShadow? shadow;

  /// The outline at [opacity], or null when it is fully transparent.
  Border? border(double opacity) {
    if (opacity <= 0) return null;
    return Border.all(
      color: outlineColor.withValues(alpha: outlineColor.a * opacity),
      width: outlineWidth,
    );
  }

  /// The drop shadow at [opacity], or null when there is none to draw.
  BoxShadow? shadowAt(double opacity) {
    final shadow = this.shadow;
    if (shadow == null || opacity <= 0) return null;
    return shadow.copyWith(
      color: shadow.color.withValues(alpha: shadow.color.a * opacity),
    );
  }
}
