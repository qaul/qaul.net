import 'package:flutter/material.dart';

import '../../styles/qaul_spacing.dart';

/// A [PopupMenuItem] whose label sits [kQaulPageMargin] inside the menu
/// surface (Material 3 pads items by 12).
class QaulPopupMenuItem<T> extends PopupMenuItem<T> {
  const QaulPopupMenuItem({
    super.key,
    super.value,
    super.onTap,
    super.enabled,
    super.height,
    super.textStyle,
    super.labelTextStyle,
    super.mouseCursor,
    required super.child,
  }) : super(padding: const EdgeInsets.symmetric(horizontal: kQaulPageMargin));
}
