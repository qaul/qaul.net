import 'package:flutter/material.dart';

import 'qaul_auth_tokens.dart';

/// Space between the icon box and the label: the icon used to be centred in
/// a slot 17 wider than [kQaulAuthIconSize].
const double _kIconLabelGap = 17 / 2;

class QaulAuthActionRow extends StatelessWidget {
  const QaulAuthActionRow({
    super.key,
    required this.label,
    this.icon,
    this.leading,
    this.value,
    this.trailing,
    this.labelColor,
    this.onTap,
  });

  final String label;
  final IconData? icon;
  final Widget? leading;
  final String? value;
  final Widget? trailing;
  final Color? labelColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final secondaryColor = qaulAuthSecondaryTextColor(context);

    return InkWell(
      onTap: onTap,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final valueWidth = constraints.maxWidth < 360 ? 160.0 : 220.0;

          return SizedBox(
            height: kQaulAuthSectionHeaderHeight,
            child: Row(
              children: [
                QaulAuthLeadingIcon(
                  gap: _kIconLabelGap,
                  child:
                      leading ??
                      Icon(
                        icon,
                        color: secondaryColor,
                        size: kQaulAuthIconSize,
                      ),
                ),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: qaulAuthLabelTextStyle(context, color: labelColor),
                  ),
                ),
                if (value != null)
                  SizedBox(
                    width: valueWidth,
                    child: Text(
                      value!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: qaulAuthSecondaryTextStyle(context),
                    ),
                  ),
                if (trailing != null) ...[const SizedBox(width: 8), trailing!],
              ],
            ),
          );
        },
      ),
    );
  }
}
