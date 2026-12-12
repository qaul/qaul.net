import 'package:flutter/material.dart';

import '../shell/qaul_edge_controls.dart';
import 'qaul_auth_tokens.dart';

class QaulAuthSectionTitle extends StatelessWidget {
  const QaulAuthSectionTitle({
    super.key,
    this.icon,
    this.leading,
    required this.label,
  });

  final IconData? icon;
  final Widget? leading;
  final String label;

  @override
  Widget build(BuildContext context) {
    final icon = this.icon;
    final titleIcon =
        leading ??
        (icon == null
            ? const SizedBox.shrink()
            : QaulIconInk(
                icon,
                color: qaulAuthPrimaryTextColor(context),
                size: kQaulAuthIconSize,
              ));

    return SizedBox(
      height: kQaulAuthSectionHeaderHeight,
      child: Row(
        children: [
          QaulAuthLeadingIcon(
            gap: kQaulAuthAvatarTextGap / 2,
            child: titleIcon,
          ),
          Text(label, style: qaulAuthLabelTextStyle(context)),
        ],
      ),
    );
  }
}
