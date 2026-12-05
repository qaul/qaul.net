part of 'widgets.dart';

/// A [start] pane with a draggable divider and an [end] pane filling the rest.
///
/// The start pane is [initialStartWidth] wide until the user drags the
/// divider. Its width stays between [minStartWidth] and [maxStartFraction] of
/// the available width, and follows window resizes. Dragging only rebuilds the
/// split, not the panes. With a [storageId], the chosen width survives the
/// split being rebuilt, e.g. when the window crosses a layout breakpoint.
class ResizableSplitView extends StatefulWidget {
  const ResizableSplitView({
    super.key,
    required this.start,
    required this.end,
    this.initialStartWidth = 300,
    this.minStartWidth = 240,
    this.maxStartFraction = 0.5,
    this.startKey,
    this.handleKey,
    this.storageId,
  });

  final Widget start;
  final Widget end;
  final double initialStartWidth;
  final double minStartWidth;
  final double maxStartFraction;
  final Key? startKey;
  final Key? handleKey;
  final Object? storageId;

  static const _handleWidth = 8.0;

  @override
  State<ResizableSplitView> createState() => _ResizableSplitViewState();
}

class _ResizableSplitViewState extends State<ResizableSplitView> {
  double? _startWidth;
  double _dragStartWidth = 0;
  double _dragOffset = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final id = widget.storageId;
    if (_startWidth == null && id != null) {
      _startWidth =
          PageStorage.maybeOf(context)?.readState(context, identifier: id)
              as double?;
    }
  }

  void _setStartWidth(double width) {
    setState(() => _startWidth = width);
    final id = widget.storageId;
    if (id != null) {
      PageStorage.maybeOf(context)?.writeState(context, width, identifier: id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth;
        final maxWidth = (available * widget.maxStartFraction)
            .clamp(widget.minStartWidth, available)
            .toDouble();
        final minWidth = widget.minStartWidth.clamp(0.0, maxWidth).toDouble();
        final startWidth = (_startWidth ?? widget.initialStartWidth)
            .clamp(minWidth, maxWidth)
            .toDouble();

        return Stack(
          children: [
            Row(
              children: [
                SizedBox(
                  key: widget.startKey,
                  width: startWidth,
                  child: widget.start,
                ),
                const VerticalDivider(width: 1),
                Expanded(child: widget.end),
              ],
            ),
            PositionedDirectional(
              start: startWidth + 0.5 - ResizableSplitView._handleWidth / 2,
              top: 0,
              bottom: 0,
              width: ResizableSplitView._handleWidth,
              child: MouseRegion(
                cursor: SystemMouseCursors.resizeLeftRight,
                child: GestureDetector(
                  key: widget.handleKey,
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (_) {
                    _dragStartWidth = startWidth;
                    _dragOffset = 0;
                  },
                  // Track the total drag from where it started, so the divider
                  // stays under the pointer after pushing past a bound.
                  onHorizontalDragUpdate: (details) {
                    _dragOffset += isRtl ? -details.delta.dx : details.delta.dx;
                    _setStartWidth(
                      (_dragStartWidth + _dragOffset)
                          .clamp(minWidth, maxWidth)
                          .toDouble(),
                    );
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
