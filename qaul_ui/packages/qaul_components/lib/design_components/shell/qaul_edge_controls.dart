import 'package:flutter/material.dart';

import '../../styles/qaul_spacing.dart';

/// Ink insets of the glyphs whose ink is far from the Material live area
/// ([kQaulIconLiveAreaInset]), as a fraction of the icon size. Read off the
/// MaterialIcons outlines; only for glyphs placed on a page edge.
abstract final class QaulGlyphInk {
  /// `Icons.chevron_right`: a narrow stroke in the middle of the em box.
  static const double chevronRight = 8 / 24;

  /// `Icons.clear_rounded` and `Icons.close_rounded`.
  static const double crossRounded = 5.4 / 24;

  /// `Icons.add` and `Icons.close`.
  static const double addOrClose = 5 / 24;

  /// `Icons.search` and `Icons.check`.
  static const double searchOrCheck = 3 / 24;

  /// `Icons.arrow_back_rounded`: the arrow's rounded tip.
  static const double arrowBackRounded = 4.4 / 24;

  /// `Icons.bluetooth`: the rune starts well inside the em box.
  static const double bluetooth = 5 / 24;

  /// `Icons.wifi`: the arcs span nearly the whole em box.
  static const double wifi = 1 / 24;

  /// `Icons.sd_storage_outlined`.
  static const double sdStorageOutlined = 4 / 24;

  /// `Icons.file_upload_outlined`.
  static const double fileUploadOutlined = 4 / 24;

  /// `Icons.send`, at its pointed end.
  static const double sendEnd = 1 / 24;

  /// `Icons.person_remove_rounded`, at its end (the minus bar).
  static const double personRemoveRoundedEnd = 1 / 24;
}

/// Space between the layout box of a [Switch] or [CupertinoSwitch] and its
/// track: Material 3 lays its 52 px track out in 60 px, Cupertino its 51 px
/// track in 59 px. Neither value is public in Flutter.
const double kQaulSwitchTrackInset = 4;

/// Default glyph size of an [IconButton].
const double _kIconButtonIconSize = 24;

/// An [IconButton] with the same layout on every platform: a
/// [QaulIconButton.size] square tap target (the hover and press highlight
/// stays Material's 40 px circle), so that the space between its box and its
/// glyph's ink, [inkInset], is known when placing it on a page edge.
class QaulIconButton extends StatelessWidget {
  const QaulIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.iconSize = _kIconButtonIconSize,
    this.color,
  });

  /// Width and height of the button's layout box and tap target.
  static const double size = kMinInteractiveDimension;

  /// Space between the button's box and the ink of an [iconSize] glyph whose
  /// own ink starts [glyphInkInset] inside its box (a Material icon's live
  /// area by default).
  static double inkInset({
    double iconSize = _kIconButtonIconSize,
    double? glyphInkInset,
  }) => qaulCentredInkInset(
    slotWidth: size,
    inkWidth: iconSize,
    inkInset: glyphInkInset ?? qaulIconInkInset(iconSize),
  );

  final Widget icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double iconSize;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      iconSize: iconSize,
      color: color,
      icon: icon,
      style: IconButton.styleFrom(
        tapTargetSize: MaterialTapTargetSize.padded,
        visualDensity: VisualDensity.standard,
      ),
    );
  }
}

/// Horizontal padding a [TextButton] puts between its edge and its label in
/// [context] (Material 3 scales it with the text size).
double qaulTextButtonInset(BuildContext context, {ButtonStyle? style}) {
  final direction = Directionality.of(context);
  final padding =
      style?.padding?.resolve(const {}) ??
      TextButtonTheme.of(context).style?.padding?.resolve(const {}) ??
      const TextButton(
        onPressed: null,
        child: SizedBox(),
      ).defaultStyleOf(context).padding!.resolve(const {});
  return padding!.resolve(direction).horizontal / 2;
}

/// [style] (or the [TextButtonTheme]'s) for a [TextButton] at the end of a
/// row: the label is end-aligned in a box no narrower than the tap target, so
/// the label's end is always [qaulTextButtonInset] from the button's end,
/// however short it is ("OK").
ButtonStyle qaulTrailingTextButtonStyle(
  BuildContext context, {
  ButtonStyle? style,
}) {
  final base =
      style ?? TextButtonTheme.of(context).style ?? const ButtonStyle();
  return base.copyWith(
    // Material 3's button height, at least a tap target wide.
    minimumSize: const WidgetStatePropertyAll(
      Size(kMinInteractiveDimension, 40),
    ),
    alignment: AlignmentDirectional.centerEnd,
  );
}

/// Lays a decorative (non-interactive) glyph [width] wide out at the size of
/// its ink: its empty [start] and [end] margins fall outside the layout box,
/// so the ink lines up with whatever the box is aligned to.
///
/// Anything tappable keeps its full box and is placed with [qaulEdgePadding]
/// instead, so that its whole tap target stays inside its parents.
class QaulInkTrim extends StatelessWidget {
  const QaulInkTrim({
    super.key,
    required this.width,
    this.start = 0,
    this.end = 0,
    required this.child,
  }) : assert(width > start + end, 'The trims must leave some ink.');

  final double width;
  final double start;
  final double end;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (start + end == 0) return child;
    return Align(
      // Puts the child `start` before the box's start edge (and `end` past
      // its end edge) once the box is narrowed to the ink.
      alignment: AlignmentDirectional(2 * start / (start + end) - 1, 0),
      widthFactor: (width - start - end) / width,
      heightFactor: 1,
      child: child,
    );
  }
}

/// A decorative Material [Icon] trimmed to its ink on the start (and, with
/// [trimEnd], the end) side; see [QaulInkTrim]. The ink starts
/// [kQaulIconLiveAreaInset] (or [inkFraction]) of the size inside the em box.
class QaulIconInk extends StatelessWidget {
  const QaulIconInk(
    this.icon, {
    super.key,
    this.size,
    this.color,
    this.trimStart = true,
    this.trimEnd = false,
    this.inkFraction = kQaulIconLiveAreaInset,
  });

  final IconData icon;
  final double? size;
  final Color? color;
  final bool trimStart;
  final bool trimEnd;
  final double inkFraction;

  @override
  Widget build(BuildContext context) {
    final size = this.size ?? IconTheme.of(context).size ?? 24;
    final inset = qaulIconInkInset(size, fraction: inkFraction);
    return QaulInkTrim(
      width: size,
      start: trimStart ? inset : 0,
      end: trimEnd ? inset : 0,
      child: Icon(icon, size: size, color: color),
    );
  }
}
