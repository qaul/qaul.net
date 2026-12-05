import 'package:flutter/material.dart';

import 'qaul_color_sheet.dart';

/// Colors for content drawn inside a chat bubble, such as attachment names,
/// file sizes and audio controls.
///
/// Every foreground element uses the bubble's text color, and secondary
/// details use the timestamp style, so attachments stay readable on the light
/// incoming bubble as well as on the blue outgoing and dark incoming ones.
@immutable
class ChatBubbleContentColors {
  const ChatBubbleContentColors({
    required this.foreground,
    required this.secondary,
    required this.controlFill,
    required this.inactiveTrack,
  });

  factory ChatBubbleContentColors.resolve(
    Brightness brightness, {
    required bool isOutgoing,
  }) {
    if (isOutgoing) return _outgoing;
    if (brightness == Brightness.dark) return _incomingDark;
    final sheet = QaulColorSheet(brightness);
    return ChatBubbleContentColors(
      foreground: sheet.incomingChatBubbleText,
      secondary: sheet.incomingChatBubbleTimestamp,
      controlFill: Colors.black.withValues(alpha: 0.08),
      inactiveTrack: Colors.black.withValues(alpha: 0.25),
    );
  }

  static const _outgoing = ChatBubbleContentColors(
    foreground: Colors.white,
    secondary: Color(0xCCFFFFFF),
    controlFill: Color(0x2EFFFFFF),
    inactiveTrack: Color(0x59FFFFFF),
  );

  static const _incomingDark = ChatBubbleContentColors(
    foreground: Colors.white,
    secondary: Color(0xCCFFFFFF),
    controlFill: Color(0x26FFFFFF),
    inactiveTrack: Color(0x59FFFFFF),
  );

  /// Padding around attachment content inside a bubble, above the timestamp.
  static const contentPadding = EdgeInsetsDirectional.fromSTEB(10, 8, 10, 0);

  /// Side of the square icon or thumbnail tile next to an attachment's name.
  static const tileSize = 40.0;

  /// Corner radius of [tileSize] tiles.
  static const tileRadius = BorderRadius.all(Radius.circular(8));

  /// Gap between a tile and the text or controls beside it.
  static const tileGap = 10.0;

  /// Names, icons and the active part of controls.
  final Color foreground;

  /// File sizes, durations and other details that sit next to [foreground].
  final Color secondary;

  /// Background of icon tiles and round controls.
  final Color controlFill;

  /// The unplayed part of a progress track.
  final Color inactiveTrack;
}

/// Returns [color] with its lightness shifted until it reaches [minContrast]
/// against [background], keeping its hue and saturation.
///
/// Used for per-user sender name colors, which are picked without regard to
/// the bubble they are drawn on.
Color readableOn(Color color, Color background, {double minContrast = 4.5}) {
  if (_contrast(color, background) >= minContrast) return color;
  final darken = background.computeLuminance() > 0.5;
  final hsl = HSLColor.fromColor(color);
  var lightness = hsl.lightness;
  var candidate = color;
  while (_contrast(candidate, background) < minContrast) {
    lightness += darken ? -0.01 : 0.01;
    if (lightness <= 0 || lightness >= 1) {
      return darken ? Colors.black : Colors.white;
    }
    candidate = hsl.withLightness(lightness).toColor();
  }
  return candidate;
}

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}
