import 'package:flutter/material.dart';

import '../../styles/qaul_spacing.dart';
import 'qaul_edge_controls.dart';

/// An [AlertDialog] whose title, content and action labels sit
/// [kQaulPageMargin] inside the dialog surface, at any text scale (an
/// [AlertDialog] scales its own horizontal padding with the text size).
///
/// [actions] are expected to be [TextButton]s, as in every Material dialog:
/// their labels are end-aligned in their boxes, and the actions row is moved
/// outwards by the buttons' label padding so that the last label, not its
/// padded box, ends on the margin.
class QaulAlertDialog extends StatelessWidget {
  const QaulAlertDialog({
    super.key,
    this.title,
    this.content,
    this.actions,
    this.scrollable = false,
    this.titleEndPadding = kQaulPageMargin,
    this.contentHorizontalPadding = kQaulPageMargin,
  });

  final Widget? title;
  final Widget? content;
  final List<Widget>? actions;
  final bool scrollable;

  /// Space after [title]; less than the margin when the title ends in a
  /// control whose ink starts inside its box (see [qaulEdgePadding]).
  final double titleEndPadding;

  /// Space on both sides of [content]; zero when the content pads its rows
  /// itself.
  final double contentHorizontalPadding;

  // Material 3 defaults, kept for the vertical spacing.
  static const double _kTitleTop = 24;
  static const double _kTitleBottomWithoutContent = 20;
  static const double _kContentTop = 16;
  static const double _kBottom = 24;

  @override
  Widget build(BuildContext context) {
    final actionsInset = qaulEdgePadding(qaulTextButtonInset(context));
    final title = this.title;
    final content = this.content;
    final dialog = AlertDialog(
      scrollable: scrollable,
      titlePadding: EdgeInsets.only(
        top: _kTitleTop,
        bottom: content == null ? _kTitleBottomWithoutContent : 0,
      ),
      contentPadding: const EdgeInsets.only(
        top: _kContentTop,
        bottom: _kBottom,
      ),
      actionsPadding: EdgeInsetsDirectional.fromSTEB(
        actionsInset,
        0,
        actionsInset,
        _kBottom,
      ),
      title: title == null
          ? null
          : Padding(
              padding: EdgeInsetsDirectional.only(
                start: kQaulPageMargin,
                end: titleEndPadding,
              ),
              child: title,
            ),
      content: content == null
          ? null
          : Padding(
              padding: EdgeInsets.symmetric(
                horizontal: contentHorizontalPadding,
              ),
              child: content,
            ),
      actions: actions,
    );
    return TextButtonTheme(
      data: TextButtonThemeData(style: qaulTrailingTextButtonStyle(context)),
      child: dialog,
    );
  }
}

/// Padding for the title of a [SimpleDialog]: vertical only, because a
/// [SimpleDialog] scales its title's horizontal padding with the text size;
/// pad the title [kQaulPageMargin] horizontally instead.
const EdgeInsets kQaulSimpleDialogTitlePadding = EdgeInsets.only(top: 24);

/// Padding for a [SimpleDialogOption] at [kQaulPageMargin].
const EdgeInsets kQaulSimpleDialogOptionPadding = EdgeInsets.symmetric(
  horizontal: kQaulPageMargin,
  vertical: 8,
);
