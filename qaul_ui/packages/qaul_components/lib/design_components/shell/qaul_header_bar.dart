import 'package:flutter/material.dart';

import '../../styles/chat_surface_shadows.dart';
import '../../styles/qaul_color_sheet.dart';
import '../../styles/qaul_spacing.dart';
import '../../styles/qaul_text_scaler.dart';
import '../../styles/qaul_typography.dart';
import 'qaul_header_glyphs.dart';

/// Toolbar height of every qaul header at the default zoom level.
const double kQaulHeaderHeight = 58.6;

/// Color of the header controls (back arrow, overflow menu, title icons).
const Color kQaulHeaderControlColor = Color(0xFF999999);

/// Gap between a leading visual (avatar or icon) and the title.
const double kQaulHeaderVisualTitleGap = 9;

const double _kControlTapTargetSize = 40;
const double _kControlIconSize = 20;

/// The back button's tap target starts outside the margin so that its glyph,
/// centred in the target, starts on it.
const double _kBackButtonStartInset =
    kQaulPageMargin - (_kControlTapTargetSize - _kControlIconSize) / 2;
final double _kTitleFontSize = QaulTypography.pageTitle.fontSize!;
final double _kSubtitleFontSize = QaulTypography.headerSubtitle.fontSize!;
final double _kLineHeight = QaulTypography.pageTitle.height!;
const double _kVerticalPadding = 12;

// Penpot chat header boards: title line at 6.7–30.7 and subtitle line from
// 36.8 inside the 58.6 toolbar, i.e. a 6.1 gap and the two-line block sitting
// 0.95 above centre.
const double _kTitleSubtitleGap = 6.1;
const double _kTwoLineBlockLift = 0.95;

/// Height of a qaul header toolbar for [textScaler].
///
/// Headers keep [kQaulHeaderHeight] until the qaul zoom setting makes the
/// title (and subtitle) taller than that, then grow with the text.
double qaulHeaderHeight(TextScaler textScaler, {bool hasSubtitle = false}) {
  if (textScaler is! QaulTextScaler) return kQaulHeaderHeight;
  final textHeight =
      textScaler.scale(_kTitleFontSize) * _kLineHeight +
      (hasSubtitle
          ? _kTitleSubtitleGap +
                textScaler.scale(_kSubtitleFontSize) * _kLineHeight
          : 0);
  return (textHeight + _kVerticalPadding).clamp(
    kQaulHeaderHeight,
    double.infinity,
  );
}

/// The title and optional subtitle of a qaul header.
class QaulHeaderTitle extends StatelessWidget {
  const QaulHeaderTitle({
    super.key,
    required this.title,
    this.subtitle,
    this.titleStyle = QaulTypography.pageTitle,
  });

  final String title;
  final String? subtitle;

  /// [QaulTypography.pageTitle] for page titles; chat headers pass
  /// [QaulTypography.headerName] for a person's or group's name. Must keep the
  /// page title's size and line height, which the toolbar height is built on.
  final TextStyle titleStyle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtitle = this.subtitle;
    final hasSubtitle = subtitle != null && subtitle.isNotEmpty;
    final column = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: titleStyle.copyWith(color: theme.colorScheme.onSurface),
        ),
        if (hasSubtitle) ...[
          const SizedBox(height: _kTitleSubtitleGap),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: QaulTypography.headerSubtitle.copyWith(
              color: theme.colorScheme.onSurface,
            ),
          ),
        ],
      ],
    );
    if (!hasSubtitle) return column;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2 * _kTwoLineBlockLift),
      child: column,
    );
  }
}

/// A header control (back arrow, overflow menu, …) in the shared 40 px tap
/// target with a 20 px glyph.
class QaulHeaderIconButton extends StatelessWidget {
  const QaulHeaderIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final Widget icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: _kControlTapTargetSize,
      child: IconButton(
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(
          width: _kControlTapTargetSize,
          height: _kControlTapTargetSize,
        ),
        iconSize: _kControlIconSize,
        color: kQaulHeaderControlColor,
        tooltip: tooltip,
        onPressed: onPressed,
        icon: icon,
      ),
    );
  }
}

/// A header overflow menu: a glyph in the shared 40 px tap target that opens
/// a popup menu with [items].
class QaulHeaderMenuButton<T> extends StatelessWidget {
  const QaulHeaderMenuButton({
    super.key,
    required this.glyph,
    required this.items,
    required this.onSelected,
    this.tooltip,
  });

  final Widget glyph;
  final PopupMenuItemBuilder<T> items;
  final PopupMenuItemSelected<T> onSelected;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<T>(
      tooltip: tooltip ?? MaterialLocalizations.of(context).showMenuTooltip,
      onSelected: onSelected,
      itemBuilder: items,
      child: SizedBox.square(
        dimension: _kControlTapTargetSize,
        child: Center(child: glyph),
      ),
    );
  }
}

/// The shell shared by every qaul header: surface, divider, shadow, safe
/// area, height, insets, back button and trailing actions.
///
/// [child] is laid out between the back button and [actions]; it usually is a
/// [QaulHeaderTitle], optionally preceded by an avatar or icon.
///
/// Leading and trailing glyphs sit on [kQaulPageMargin]: the back arrow's ink
/// starts on it and, given [trailingGlyphWidth], so does the last action's.
class QaulHeaderBar extends StatelessWidget {
  const QaulHeaderBar({
    super.key,
    required this.child,
    this.hasSubtitle = false,
    this.showBackButton = false,
    this.onBackPressed,
    this.backButtonKey,
    this.backButtonTooltip,
    this.actions = const [],
    this.applyTopSafeArea = true,
    this.extraTopPadding = 0,
    this.height,
    this.surfaceKey,
    this.startInset,
    this.trailingGlyphWidth,
    this.showShadow = true,
  });

  final Widget child;

  /// Whether [child] shows a subtitle, which makes the header grow sooner
  /// when zoomed in.
  final bool hasSubtitle;
  final bool showBackButton;

  /// Defaults to popping the current route.
  final VoidCallback? onBackPressed;
  final Key? backButtonKey;
  final String? backButtonTooltip;
  final List<Widget> actions;
  final bool applyTopSafeArea;
  final double extraTopPadding;

  /// Overrides the toolbar height computed by [qaulHeaderHeight].
  final double? height;

  /// Key of the decorated surface, for tests that inspect its decoration.
  final Key? surfaceKey;

  /// Overrides the start inset used when there is no back button
  /// ([kQaulPageMargin]).
  final double? startInset;

  /// Width of the last action's glyph when that action is a header control
  /// ([QaulHeaderIconButton], [QaulHeaderMenuButton]), whose glyph is centred
  /// in the 40 px tap target: the end padding then gives way so that the
  /// glyph's ink, not the tap target, ends on the margin.
  final double? trailingGlyphWidth;
  final bool showShadow;

  @override
  Widget build(BuildContext context) {
    final trailingGlyphWidth = this.trailingGlyphWidth;
    final theme = Theme.of(context);
    final toolbarHeight =
        height ??
        qaulHeaderHeight(
          MediaQuery.textScalerOf(context),
          hasSubtitle: hasSubtitle,
        );

    final bar = SizedBox(
      height: toolbarHeight,
      child: Padding(
        padding: EdgeInsetsDirectional.only(
          start: showBackButton
              ? _kBackButtonStartInset
              : startInset ?? kQaulPageMargin,
          end: trailingGlyphWidth == null
              ? kQaulPageMargin
              : qaulEdgePadding(
                  qaulCentredInkInset(
                    slotWidth: _kControlTapTargetSize,
                    inkWidth: trailingGlyphWidth,
                  ),
                ),
        ),
        child: Row(
          children: [
            if (showBackButton)
              QaulHeaderIconButton(
                key: backButtonKey,
                tooltip:
                    backButtonTooltip ??
                    MaterialLocalizations.of(context).backButtonTooltip,
                onPressed: onBackPressed ?? () => Navigator.maybePop(context),
                icon: const QaulHeaderBackGlyph(),
              ),
            Expanded(child: child),
            ...actions,
          ],
        ),
      ),
    );

    return DecoratedBox(
      key: surfaceKey,
      decoration: BoxDecoration(
        color: QaulColorSheet(theme.brightness).background,
        border: Border(bottom: chatSurfaceStroke(theme.brightness)),
        boxShadow: showShadow
            ? chatSurfaceShadows(
                theme.brightness,
                direction: ChatSurfaceShadowDirection.below,
              )
            : const [],
      ),
      child: Material(
        color: Colors.transparent,
        child: Padding(
          padding: EdgeInsets.only(top: extraTopPadding),
          child: applyTopSafeArea ? SafeArea(bottom: false, child: bar) : bar,
        ),
      ),
    );
  }
}
