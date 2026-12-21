import 'package:flutter/material.dart';

import '../../styles/qaul_spacing.dart';
import 'qaul_header_bar.dart';

const Color kQaulPageHeaderControlColor = kQaulHeaderControlColor;
const double kQaulPageHeaderHeight = kQaulHeaderHeight;
const double kQaulPageHeaderIconSize = 20;
const double kQaulPageHeaderLogoSize = 29;
const double kQaulPageHeaderLogoTitleGap = 19;

// Penpot (Chat overview): a title-first header starts its text box at 19 so
// Roboto's side bearing puts the ink on the 20 px grid, like the back arrow.
const double _kTitleFirstStartInset = 19;

/// The header of every non-chat page: an optional back button, an optional
/// icon, the title and trailing actions, on the shared [QaulHeaderBar] shell.
///
/// When used as a [Scaffold.appBar], pass [height] from [qaulHeaderHeight]
/// so the scaffold reserves room for the header at the current zoom level.
class QaulPageHeader extends StatelessWidget implements PreferredSizeWidget {
  const QaulPageHeader({
    super.key,
    required this.title,
    this.leadingVisual,
    this.subtitle,
    this.actions = const [],
    this.onBackPressed,
    this.backButtonTooltip,
    this.showBackButton = true,
    this.height,
    this.leadingVisualSize = kQaulPageHeaderIconSize,
    this.leadingVisualGap = kQaulHeaderVisualTitleGap,
    this.leadingVisualInkInset = 0,
    this.trailingGlyphWidth,
    this.showShadow = true,
    this.onSearchPressed,
    this.searchTooltip,
  });

  final String title;

  /// Shown before the title, scaled to fit a [leadingVisualSize] box.
  final Widget? leadingVisual;

  /// [kQaulPageHeaderIconSize] for icons; [kQaulPageHeaderLogoSize] for the qaul logo (Penpot
  /// "Public Chats" header).
  final double leadingVisualSize;

  /// Gap between [leadingVisual] and the title; the logo uses
  /// [kQaulPageHeaderLogoTitleGap].
  final double leadingVisualGap;

  /// Space between [leadingVisual]'s box and its ink on the start side (e.g.
  /// [qaulIconInkInset] for an icon): without a back button, the start
  /// padding gives way to it so that the ink is on the margin.
  final double leadingVisualInkInset;

  final String? subtitle;
  final List<Widget> actions;

  /// See [QaulHeaderBar.trailingGlyphWidth].
  final double? trailingGlyphWidth;
  final bool showShadow;
  final VoidCallback? onSearchPressed;
  final String? searchTooltip;
  final VoidCallback? onBackPressed;
  final String? backButtonTooltip;
  final bool showBackButton;
  final double? height;

  @override
  Size get preferredSize => Size.fromHeight(height ?? kQaulHeaderHeight);

  @override
  Widget build(BuildContext context) {
    final leadingVisual = this.leadingVisual;
    return QaulHeaderBar(
      showBackButton: showBackButton,
      onBackPressed: onBackPressed,
      backButtonTooltip: backButtonTooltip,
      hasSubtitle: subtitle != null && subtitle!.isNotEmpty,
      actions: [
        if (onSearchPressed != null)
          QaulHeaderIconButton(
            tooltip:
                searchTooltip ??
                MaterialLocalizations.of(context).searchFieldLabel,
            onPressed: onSearchPressed,
            icon: Image.asset(
              'assets/icons/simple_search.png',
              package: 'qaul_components',
              width: 20,
              height: 20,
            ),
          ),
        ...actions,
      ],
      showShadow: showShadow,
      height: height,
      trailingGlyphWidth:
          trailingGlyphWidth ??
          (onSearchPressed != null && actions.isEmpty ? 20 : null),
      startInset: leadingVisual == null
          ? _kTitleFirstStartInset
          : qaulEdgePadding(leadingVisualInkInset),
      child: Row(
        children: [
          if (leadingVisual != null)
            IconTheme.merge(
              data: IconThemeData(
                color: kQaulHeaderControlColor,
                size: leadingVisualSize,
              ),
              child: SizedBox.square(
                dimension: leadingVisualSize,
                child: FittedBox(child: leadingVisual),
              ),
            ),
          // The title keeps the visual gap after the back button too, as in
          // the Penpot page headers.
          if (leadingVisual != null)
            SizedBox(width: leadingVisualGap)
          else if (showBackButton)
            const SizedBox(width: kQaulHeaderVisualTitleGap),
          Expanded(
            child: QaulHeaderTitle(title: title, subtitle: subtitle),
          ),
        ],
      ),
    );
  }
}
