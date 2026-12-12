import 'package:flutter/material.dart';

import '../../styles/qaul_spacing.dart';
import '../shell/qaul_edge_controls.dart';
import 'qaul_settings_tokens.dart';

const double _kCheckSize = 20;

class QaulSettingsOptionItem extends StatefulWidget {
  const QaulSettingsOptionItem({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<QaulSettingsOptionItem> createState() => _QaulSettingsOptionItemState();
}

class _QaulSettingsOptionItemState extends State<QaulSettingsOptionItem> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final isIOS = Theme.of(context).platform == TargetPlatform.iOS;
    final verticalPadding = isIOS ? 2.0 : 4.0;
    final rowHeight = isIOS ? 44.0 : 48.0;
    final letterSpacing = isIOS ? 1.0 : 1.8;
    final isActive = widget.selected || _isHovered;

    return Padding(
      padding: EdgeInsets.symmetric(vertical: verticalPadding),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(2),
          hoverColor: qaulSettingsHoverColor(context),
          onHover: (hovered) => setState(() => _isHovered = hovered),
          onTap: widget.onTap,
          child: SizedBox(
            height: rowHeight,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: kQaulPageMargin),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.label,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: qaulSettingsItemColor(
                          context,
                          selected: isActive,
                        ),
                        letterSpacing: letterSpacing,
                      ),
                    ),
                  ),
                  // The check's ink, not its em box, ends on the margin.
                  if (widget.selected)
                    QaulIconInk(
                      Icons.check,
                      size: _kCheckSize,
                      color: qaulSettingsItemColor(context, selected: true),
                      trimStart: false,
                      trimEnd: true,
                      inkFraction: QaulGlyphInk.searchOrCheck,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
