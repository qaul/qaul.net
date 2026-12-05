import 'package:flutter/material.dart';

import 'network_graph.dart';

/// The place of the selected branch's sheet: along the bottom edge of the
/// network picture.
///
/// The sheet slides up when a branch is selected and down when none is. With
/// another branch selected, the old sheet slides out as the new one slides
/// in.
class QaulNetworkBranchPanel extends StatelessWidget {
  const QaulNetworkBranchPanel({
    super.key,
    required this.branch,
    required this.height,
    required this.sheetBuilder,
    this.hidden = false,
  });

  /// Share of the picture's height the sheet takes when there is room.
  static const double heightShare = 0.45;

  static const _maxWidth = 600.0;
  static const _duration = Duration(milliseconds: 250);

  /// How long the sheet takes to slide. Nothing when the system asks for
  /// reduced motion.
  static Duration durationOf(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : _duration;

  /// The selected branch, or `null` for no sheet.
  final NetworkGraphBranch? branch;

  final double height;

  /// Whether the sheet is moved out of the way, for something shown in its
  /// place.
  final bool hidden;

  final Widget Function(BuildContext context, NetworkGraphBranch branch)
  sheetBuilder;

  @override
  Widget build(BuildContext context) {
    final branch = this.branch;
    final duration = durationOf(context);
    return ClipRect(
      child: AnimatedSlide(
        offset: hidden ? const Offset(0, 1) : Offset.zero,
        duration: duration,
        curve: Curves.easeInOut,
        child: AnimatedSwitcher(
          duration: duration,
          switchInCurve: Curves.easeInOut,
          switchOutCurve: Curves.easeInOut,
          transitionBuilder: (child, animation) => SlideTransition(
            position: Tween(
              begin: const Offset(0, 1),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.bottomCenter,
            children: [...previous, ?current],
          ),
          child: branch == null
              ? const SizedBox.shrink()
              : ConstrainedBox(
                  // One sheet per branch, so a new selection starts with a
                  // new search.
                  key: ValueKey(branch.via),
                  constraints: const BoxConstraints(maxWidth: _maxWidth),
                  child: SizedBox(
                    height: height,
                    child: sheetBuilder(context, branch),
                  ),
                ),
        ),
      ),
    );
  }
}
