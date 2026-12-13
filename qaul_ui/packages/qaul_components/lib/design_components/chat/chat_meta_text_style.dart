import 'package:flutter/material.dart';

import '../../styles/qaul_color_sheet.dart';
import '../../styles/qaul_typography.dart';

/// Shared style for centered chat meta text (date dividers, join/rename
/// notices). Kept in one place so the meta renderers can't drift apart.
TextStyle chatMetaTextStyle(BuildContext context) =>
    QaulTypography.chatDateDivider.copyWith(
  fontWeight: FontWeight.w400,
  letterSpacing: 0,
  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55),
);

TextStyle chatDateDividerTextStyle(BuildContext context) =>
    QaulTypography.chatDateDivider.copyWith(
  color: QaulColorSheet(Theme.of(context).brightness).chatDateDividerText,
);
