import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:utils/utils.dart';

import 'network_drift.dart';
import 'network_graph.dart';
import 'network_layout.dart';
import 'network_painter.dart';

/// Holds the selected branch of a [QaulNetworkView].
///
/// With a branch selected, that branch keeps its colours and every other
/// branch turns grey. With none selected, everything is in colour.
class QaulNetworkViewController extends ChangeNotifier {
  /// The selected branch, by [NetworkGraphBranch.via], or `null`.
  String? get selectedVia => _selectedVia;
  String? _selectedVia;

  void select(String? via) {
    if (via == _selectedVia) return;
    _selectedVia = via;
    notifyListeners();
  }
}

/// The network picture: me in the centre, my neighbours around me, and the
/// users behind each neighbour fanned out behind it.
///
/// The picture is computed by [NetworkLayout]. This widget paints it, keeps
/// it drifting, and turns taps into selection and callbacks:
///
/// * the first tap on a branch selects it;
/// * a tap on a user of the selected branch calls [onNodeTap];
/// * a tap on a "+N" badge of the selected branch calls [onBadgeTap];
/// * a tap on the "+N" badge on the ring around me calls [onHiddenHeadsTap];
/// * a tap on me or on empty space clears the selection.
class QaulNetworkView extends StatefulWidget {
  const QaulNetworkView({
    super.key,
    required this.graph,
    this.controller,
    this.animate = true,
    this.userColor = colorGenerationStrategy,
    this.onNodeTap,
    this.onBadgeTap,
    this.onHiddenHeadsTap,
    this.onBackgroundTap,
  });

  final NetworkGraph graph;

  /// Selection state. The view keeps its own when this is `null`.
  final QaulNetworkViewController? controller;

  /// Whether the picture drifts. Turn it off while the view is not visible.
  /// The drift is also off whenever the system asks for reduced motion.
  final bool animate;

  /// Colour of a user's circle, by user id.
  final Color Function(String id) userColor;

  final ValueChanged<NetworkGraphNode>? onNodeTap;

  /// Called with the users a badge stands for.
  final ValueChanged<List<NetworkGraphNode>>? onBadgeTap;

  /// Called with the heads that did not fit on the ring around me.
  final ValueChanged<List<HiddenHead>>? onHiddenHeadsTap;

  /// Called for a tap on me or on empty space, after the selection is
  /// cleared.
  final VoidCallback? onBackgroundTap;

  @override
  State<QaulNetworkView> createState() => _QaulNetworkViewState();
}

class _QaulNetworkViewState extends State<QaulNetworkView>
    with TickerProviderStateMixin {
  static const _transitionDuration = Duration(milliseconds: 300);

  /// Logical pixels per design unit: the design's 100 % and 200 % sizes.
  static const _minScale = 0.5;
  static const _maxScale = 1.0;

  /// Free space kept around the picture when it is scaled to fit.
  static const _padding = 16.0;

  /// A tap this close to a circle, in logical pixels, still counts as on it.
  static const _tapSlack = 12.0;

  /// The drift is slow, so it is repainted at about 30 frames a second
  /// whatever the display's rate. Transitions repaint on every frame.
  static const _driftFrameInterval = Duration(milliseconds: 32);

  final _scene = NetworkScene();
  final _drift = NetworkDrift();
  late final Ticker _ticker;
  late final AnimationController _transition;

  QaulNetworkViewController? _ownController;
  QaulNetworkViewController get _controller =>
      widget.controller ?? (_ownController ??= QaulNetworkViewController());

  NetworkDriftRig _rig = NetworkDriftRig(NetworkLayout.empty);
  List<PlacedCircle> _placed = const [];

  /// Half width and half height of the picture at rest, in design units.
  Offset _restExtent = Offset.zero;

  /// The selected branch as the picture shows it: `null` when the branch is
  /// gone, whatever the controller still says.
  String? _selectedVia;

  /// The branch at 12 o'clock. It keeps its place while it exists, so the ring
  /// does not turn when branch sizes change.
  String? _anchorVia;

  /// The picture a transition starts from.
  List<NetworkVisual> _from = const [];
  double _fromScale = _minScale;

  Size _viewport = Size.zero;
  NetworkPalette? _palette;
  bool _reduceMotion = false;

  /// Drift time played before the ticker last started.
  Duration _driftBase = Duration.zero;
  Duration _lastTick = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _transition = AnimationController(
      vsync: this,
      duration: _transitionDuration,
      value: 1,
    )..addListener(_refreshScene);
    _controller.addListener(_onSelectionChanged);
    _relayout();
  }

  @override
  void didUpdateWidget(QaulNetworkView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      (oldWidget.controller ?? _ownController)?.removeListener(
        _onSelectionChanged,
      );
      _controller.addListener(_onSelectionChanged);
    }
    if (widget.graph != oldWidget.graph ||
        widget.controller != oldWidget.controller) {
      _relayout();
    } else if (widget.userColor != oldWidget.userColor) {
      _refreshScene();
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onSelectionChanged);
    _ownController?.dispose();
    _ticker.dispose();
    _transition.dispose();
    _scene.dispose();
    super.dispose();
  }

  void _onSelectionChanged() {
    // The picture already showed no selection.
    if (_controller.selectedVia == null && _selectedVia == null) return;
    _relayout();
    if (mounted) setState(() {});
  }

  /// Lays the picture out for the current graph and selection, and moves to
  /// it.
  void _relayout() {
    final graph = widget.graph;
    final via = _controller.selectedVia;
    _selectedVia = graph.branch(via) == null ? null : via;
    if (via != _selectedVia) {
      // Listeners are told once the frame is done.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            _controller.selectedVia == via &&
            widget.graph.branch(via) == null) {
          _controller.select(null);
        }
      });
    }
    if (graph.branch(_anchorVia) == null) {
      _anchorVia = graph.largestBranch?.via;
    }

    _rig = NetworkDriftRig(
      NetworkLayout.compute(
        graph,
        selectedVia: _selectedVia,
        anchorVia: _anchorVia,
      ),
    );
    var halfWidth = 0.0;
    var halfHeight = 0.0;
    for (final circle in _rig.rest) {
      halfWidth = math.max(halfWidth, circle.x.abs() + circle.radius);
      halfHeight = math.max(halfHeight, circle.y.abs() + circle.radius);
    }
    _restExtent = Offset(halfWidth, halfHeight);

    final hadPicture = _scene.visuals.isNotEmpty;
    _from = _scene.visuals;
    _fromScale = _scene.scale;
    if (hadPicture && !_reduceMotion) {
      _transition.forward(from: 0);
    } else {
      _transition.value = 1;
    }
    _refreshScene();
  }

  /// The scale at which the whole picture fits in the view, within the
  /// design's limits.
  double get _targetScale {
    if (_viewport.isEmpty || _restExtent == Offset.zero) return _minScale;
    final fit = math.min(
      (_viewport.width / 2 - _padding) / _restExtent.dx,
      (_viewport.height / 2 - _padding) / _restExtent.dy,
    );
    return fit.clamp(_minScale, _maxScale).toDouble();
  }

  /// Places every circle for the current moment and hands the result to the
  /// painter.
  void _refreshScene() {
    final palette = _palette;
    if (palette == null || _viewport.isEmpty) return;

    if (_reduceMotion) {
      _placed = _rig.rest;
    } else {
      _drift.prepare(_rig.extent + NetworkDrift.reach);
      _placed = _rig.solve(_drift.displacement);
    }
    var visuals = buildNetworkVisuals(
      _placed,
      me: widget.graph.me,
      palette: palette,
      selectedVia: _selectedVia,
      userColor: widget.userColor,
    );
    var scale = _targetScale;
    if (_transition.isAnimating) {
      final t = Curves.easeInOut.transform(_transition.value);
      visuals = lerpNetworkVisuals(_from, visuals, t);
      scale = lerpDouble(_fromScale, scale, t)!;
    }
    _scene.update(visuals, scale);
  }

  void _onTick(Duration elapsed) {
    final inTransition = _transition.isAnimating;
    if (!inTransition && elapsed - _lastTick < _driftFrameInterval) return;
    _lastTick = elapsed;
    _drift.seconds =
        (_driftBase + elapsed).inMicroseconds / Duration.microsecondsPerSecond;
    // A running transition repaints on its own, on every frame.
    if (!inTransition) _refreshScene();
  }

  void _setDriftRunning(bool run) {
    if (run == _ticker.isActive) return;
    if (run) {
      _ticker.start();
    } else {
      _driftBase += _lastTick;
      _lastTick = Duration.zero;
      _ticker.stop();
    }
  }

  void _onTapUp(TapUpDetails details) {
    final scale = _scene.scale;
    final point =
        (details.localPosition - _viewport.center(Offset.zero)) / scale;
    _onCircleTapped(_circleAt(point, _tapSlack / scale));
  }

  /// The circle under [point], or failing that the nearest one within
  /// [slack]. Both are in design units.
  PlacedCircle? _circleAt(Offset point, double slack) {
    PlacedCircle? nearest;
    var nearestGap = slack;
    for (final circle in _placed) {
      final gap = (point - Offset(circle.x, circle.y)).distance - circle.radius;
      if (gap <= 0) return circle;
      if (gap < nearestGap) {
        nearest = circle;
        nearestGap = gap;
      }
    }
    return nearest;
  }

  void _onCircleTapped(PlacedCircle? circle) {
    if (circle == null || circle.kind == NetworkCircleKind.me) {
      _controller.select(null);
      widget.onBackgroundTap?.call();
      return;
    }
    if (circle.kind == NetworkCircleKind.hop1Badge) {
      widget.onHiddenHeadsTap?.call(circle.hiddenHeads);
      return;
    }
    if (circle.via != _selectedVia) {
      _controller.select(circle.via);
      return;
    }
    switch (circle.kind) {
      case NetworkCircleKind.head:
      case NetworkCircleKind.child:
      case NetworkCircleKind.layer:
        widget.onNodeTap?.call(circle.node!);
      case NetworkCircleKind.childBadge:
      case NetworkCircleKind.layerBadge:
        widget.onBadgeTap?.call(circle.hiddenUsers);
      case NetworkCircleKind.placeholder:
      case NetworkCircleKind.me:
      case NetworkCircleKind.hop1Badge:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final palette = NetworkPalette.of(Theme.of(context));
    final fontFamily = DefaultTextStyle.of(context).style.fontFamily;
    final lookChanged =
        reduceMotion != _reduceMotion ||
        palette != _palette ||
        fontFamily != _scene.fontFamily;
    _scene.fontFamily = fontFamily;
    _reduceMotion = reduceMotion;
    _palette = palette;
    _setDriftRunning(widget.animate && !reduceMotion);

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = constraints.biggest;
        if (viewport != _viewport || lookChanged) {
          _viewport = viewport;
          _refreshScene();
        }

        // Room to pan to whatever does not fit, and to zoom out to the whole
        // disc.
        final scale = _targetScale;
        final marginX = math.max(
          _restExtent.dx * scale + _padding - viewport.width / 2,
          viewport.width * 0.34,
        );
        final marginY = math.max(
          _restExtent.dy * scale + _padding - viewport.height / 2,
          viewport.height * 0.34,
        );
        return InteractiveViewer(
          minScale: 0.6,
          maxScale: 2.5,
          boundaryMargin: EdgeInsets.symmetric(
            horizontal: marginX,
            vertical: marginY,
          ),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: _onTapUp,
            child: CustomPaint(
              painter: NetworkPainter(scene: _scene),
              size: Size.infinite,
            ),
          ),
        );
      },
    );
  }
}
