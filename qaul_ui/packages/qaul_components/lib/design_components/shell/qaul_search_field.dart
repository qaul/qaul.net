import 'package:flutter/material.dart';

import '../../styles/qaul_spacing.dart';
import 'qaul_edge_controls.dart';

/// The search field shared by the chat list, the user pickers and the
/// forward recipient selector.
///
/// It spans its slot and pads itself: the search glyph's ink, the underline
/// and the clear glyph's ink sit on [kQaulPageMargin]. The clear button keeps
/// its full tap target, which reaches into the margin.
class QaulSearchField extends StatelessWidget {
  const QaulSearchField({
    super.key,
    required this.hintText,
    required this.onChanged,
    required this.onClear,
    this.controller,
    this.focusNode,
    this.focusedBorderSide,
    this.iconSlotHeight = kMinInteractiveDimension,
  });

  final String hintText;
  final ValueChanged<String> onChanged;

  /// Called after [controller] (if any) is cleared.
  final VoidCallback onClear;
  final TextEditingController? controller;
  final FocusNode? focusNode;

  /// The underline while focused; the theme's by default.
  final BorderSide? focusedBorderSide;

  /// Minimum height of the search icon and clear button slots.
  final double iconSlotHeight;

  static const double _kIconSize = 24;

  /// Gap between the search glyph's box and the hint: Material centres the
  /// 24 px icon in a 48 px prefix slot, leaving 12 before the text.
  static const double _kIconTextGap = 12;

  @override
  Widget build(BuildContext context) {
    final searchInk = qaulIconInkInset(
      _kIconSize,
      fraction: QaulGlyphInk.searchOrCheck,
    );
    final clearInk = QaulIconButton.inkInset(
      glyphInkInset: qaulIconInkInset(
        _kIconSize,
        fraction: QaulGlyphInk.crossRounded,
      ),
    );
    final slot = BoxConstraints(minHeight: iconSlotHeight);
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: qaulEdgePadding(searchInk),
        end: qaulEdgePadding(clearInk),
      ),
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        decoration:
            qaulInsetUnderlineDecoration(
              context,
              start: searchInk,
              end: clearInk,
              focusedBorderSide: focusedBorderSide,
            ).copyWith(
              prefixIconConstraints: slot,
              prefixIcon: const Padding(
                padding: EdgeInsetsDirectional.only(end: _kIconTextGap),
                child: Icon(Icons.search, size: _kIconSize),
              ),
              hintText: hintText,
              suffixIconConstraints: slot,
              suffixIcon: QaulIconButton(
                icon: const Icon(Icons.clear_rounded),
                onPressed: () {
                  controller?.clear();
                  onClear();
                },
              ),
            ),
        onChanged: onChanged,
      ),
    );
  }
}

/// Underline borders (enabled, focused) drawn [start] and [end] inside a
/// field; see [QaulInsetUnderlineBorder].
InputDecoration qaulInsetUnderlineDecoration(
  BuildContext context, {
  double start = 0,
  double end = 0,
  BorderSide? focusedBorderSide,
}) {
  final theme = Theme.of(context);
  return InputDecoration(
    border: QaulInsetUnderlineBorder(start: start, end: end),
    enabledBorder: QaulInsetUnderlineBorder(
      start: start,
      end: end,
      borderSide:
          theme.inputDecorationTheme.enabledBorder?.borderSide ??
          BorderSide(color: theme.colorScheme.onSurfaceVariant),
    ),
    focusedBorder: QaulInsetUnderlineBorder(
      start: start,
      end: end,
      borderSide:
          focusedBorderSide ??
          theme.inputDecorationTheme.focusedBorder?.borderSide ??
          BorderSide(color: theme.colorScheme.primary, width: 2),
    ),
  );
}

/// An [UnderlineInputBorder] drawn [start] and [end] inside the field, for a
/// field that reaches past the margin to give its prefix or suffix controls
/// their full tap targets while its line stays on the margin.
class QaulInsetUnderlineBorder extends UnderlineInputBorder {
  const QaulInsetUnderlineBorder({
    super.borderSide,
    super.borderRadius,
    this.start = 0,
    this.end = 0,
  });

  final double start;
  final double end;

  Rect _inset(Rect rect, TextDirection? direction) {
    final rtl = direction == TextDirection.rtl;
    return Rect.fromLTRB(
      rect.left + (rtl ? end : start),
      rect.top,
      rect.right - (rtl ? start : end),
      rect.bottom,
    );
  }

  @override
  QaulInsetUnderlineBorder copyWith({
    BorderSide? borderSide,
    BorderRadius? borderRadius,
  }) {
    return QaulInsetUnderlineBorder(
      borderSide: borderSide ?? this.borderSide,
      borderRadius: borderRadius ?? this.borderRadius,
      start: start,
      end: end,
    );
  }

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) {
    if (a is UnderlineInputBorder) {
      return QaulInsetUnderlineBorder(
        borderSide: BorderSide.lerp(a.borderSide, borderSide, t),
        borderRadius: BorderRadius.lerp(a.borderRadius, borderRadius, t)!,
        start: start,
        end: end,
      );
    }
    return super.lerpFrom(a, t);
  }

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) {
    if (b is UnderlineInputBorder) {
      return QaulInsetUnderlineBorder(
        borderSide: BorderSide.lerp(borderSide, b.borderSide, t),
        borderRadius: BorderRadius.lerp(borderRadius, b.borderRadius, t)!,
        start: start,
        end: end,
      );
    }
    return super.lerpTo(b, t);
  }

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0.0,
    double gapPercentage = 0.0,
    TextDirection? textDirection,
  }) {
    super.paint(
      canvas,
      _inset(rect, textDirection),
      gapStart: gapStart,
      gapExtent: gapExtent,
      gapPercentage: gapPercentage,
      textDirection: textDirection,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is QaulInsetUnderlineBorder &&
      other.borderSide == borderSide &&
      other.borderRadius == borderRadius &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(borderSide, borderRadius, start, end);
}
