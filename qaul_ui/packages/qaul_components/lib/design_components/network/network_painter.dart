import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:utils/utils.dart';

import '../../styles/qaul_emoji.dart';
import 'network_graph.dart';
import 'network_layout.dart';

/// Colours of the network view that do not belong to a user.
@immutable
class NetworkPalette {
  const NetworkPalette({
    required this.unselected,
    required this.badgeFill,
    required this.badgeOutline,
    this.label = Colors.white,
    this.layers = const {
      3: Color(0xFFE2AF57),
      4: Color(0xFFB51700),
      5: Color(0xFF1E7AAA),
    },
  });

  factory NetworkPalette.of(ThemeData theme) {
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    return NetworkPalette(
      // The design's grey is black at 36 % on a white background.
      unselected: Color.alphaBlend(
        scheme.onSurface.withValues(alpha: 0.36),
        scheme.surface,
      ),
      badgeFill: scheme.surface,
      badgeOutline: dark
          ? Color.alphaBlend(
              scheme.onSurface.withValues(alpha: 0.6),
              scheme.surface,
            )
          : const Color(0xFF5E5E5E),
    );
  }

  /// Every circle of a branch that is not the selected one.
  final Color unselected;
  final Color badgeFill;
  final Color badgeOutline;

  /// Initials on user circles.
  final Color label;

  /// Fixed colours of the layers, by layer.
  final Map<int, Color> layers;

  @override
  bool operator ==(Object other) =>
      other is NetworkPalette &&
      other.unselected == unselected &&
      other.badgeFill == badgeFill &&
      other.badgeOutline == badgeOutline &&
      other.label == label;

  @override
  int get hashCode => Object.hash(unselected, badgeFill, badgeOutline, label);
}

enum NetworkVisualStyle {
  /// A filled circle: a user.
  filled,

  /// A filled circle with an outline and a "+N" label.
  badge,

  /// An outline only: a neighbour with no visible user.
  outline,
}

/// One circle as it is painted. Sizes are in design units.
@immutable
class NetworkVisual {
  const NetworkVisual({
    required this.id,
    required this.center,
    required this.radius,
    required this.style,
    required this.color,
    this.outline,
    this.label,
    this.labelColor,
    this.opacity = 1,
  });

  final String id;
  final Offset center;
  final double radius;
  final NetworkVisualStyle style;

  /// Fill colour. Unused for [NetworkVisualStyle.outline].
  final Color color;
  final Color? outline;
  final String? label;
  final Color? labelColor;
  final double opacity;

  NetworkVisual _withOpacity(double value) => NetworkVisual(
    id: id,
    center: center,
    radius: radius,
    style: style,
    color: color,
    outline: outline,
    label: label,
    labelColor: labelColor,
    opacity: value,
  );
}

/// Outline width of badges and placeholders, in design units.
const double _outlineWidth = 3.5;

/// Turns placed circles into what is painted: colours, labels, styles.
///
/// With [selectedVia] set, every user circle of every other branch takes the
/// palette's unselected colour.
List<NetworkVisual> buildNetworkVisuals(
  List<PlacedCircle> circles, {
  required NetworkGraphNode me,
  required NetworkPalette palette,
  String? selectedVia,
  Color Function(String id) userColor = colorGenerationStrategy,
}) {
  String? initialsOf(String name) =>
      name.trim().isEmpty ? null : initials(name);

  return [
    for (final circle in circles)
      switch (circle.kind) {
        NetworkCircleKind.me => NetworkVisual(
          id: circle.id,
          center: Offset(circle.x, circle.y),
          radius: circle.radius,
          style: NetworkVisualStyle.filled,
          color: userColor(me.id),
          label: initialsOf(me.name),
          labelColor: palette.label,
        ),
        NetworkCircleKind.head || NetworkCircleKind.child => NetworkVisual(
          id: circle.id,
          center: Offset(circle.x, circle.y),
          radius: circle.radius,
          style: NetworkVisualStyle.filled,
          color: selectedVia != null && circle.via != selectedVia
              ? palette.unselected
              : userColor(circle.node!.id),
          label: initialsOf(circle.node!.name),
          labelColor: palette.label,
        ),
        NetworkCircleKind.layer => NetworkVisual(
          id: circle.id,
          center: Offset(circle.x, circle.y),
          radius: circle.radius,
          style: NetworkVisualStyle.filled,
          color: selectedVia != null && circle.via != selectedVia
              ? palette.unselected
              : palette.layers[circle.layer] ?? palette.unselected,
        ),
        NetworkCircleKind.placeholder => NetworkVisual(
          id: circle.id,
          center: Offset(circle.x, circle.y),
          radius: circle.radius,
          style: NetworkVisualStyle.outline,
          color: palette.badgeFill,
          outline: selectedVia != null && circle.via != selectedVia
              ? palette.unselected
              : palette.badgeOutline,
        ),
        NetworkCircleKind.hop1Badge ||
        NetworkCircleKind.childBadge ||
        NetworkCircleKind.layerBadge => NetworkVisual(
          id: circle.id,
          center: Offset(circle.x, circle.y),
          radius: circle.radius,
          style: NetworkVisualStyle.badge,
          color: palette.badgeFill,
          outline: palette.badgeOutline,
          label: '+${circle.badgeCount}',
          labelColor: palette.badgeOutline,
        ),
      },
  ];
}

/// The picture between two states: circles present in both move, resize and
/// recolour; new ones fade in and removed ones fade out.
List<NetworkVisual> lerpNetworkVisuals(
  List<NetworkVisual> from,
  List<NetworkVisual> to,
  double t,
) {
  if (t >= 1) return to;
  final previous = {for (final visual in from) visual.id: visual};
  final result = <NetworkVisual>[];
  for (final target in to) {
    final source = previous.remove(target.id);
    if (source == null) {
      result.add(target._withOpacity(target.opacity * t));
      continue;
    }
    result.add(
      NetworkVisual(
        id: target.id,
        center: Offset.lerp(source.center, target.center, t)!,
        radius: lerpDouble(source.radius, target.radius, t)!,
        style: target.style,
        color: Color.lerp(source.color, target.color, t)!,
        outline: Color.lerp(source.outline, target.outline, t),
        label: target.label,
        labelColor: target.labelColor,
        opacity: lerpDouble(source.opacity, target.opacity, t)!,
      ),
    );
  }
  for (final gone in previous.values) {
    result.add(gone._withOpacity(gone.opacity * (1 - t)));
  }
  return result;
}

/// What the painter draws right now. Notifies when it changes, so a new frame
/// repaints without rebuilding any widget.
class NetworkScene extends ChangeNotifier {
  List<NetworkVisual> get visuals => _visuals;
  List<NetworkVisual> _visuals = const [];

  /// Logical pixels per design unit.
  double get scale => _scale;
  double _scale = 0.5;

  /// Font of the labels. The surrounding text style's family, so initials
  /// look like the rest of the app.
  String? get fontFamily => _fontFamily;
  String? _fontFamily;
  set fontFamily(String? value) {
    if (value == _fontFamily) return;
    _fontFamily = value;
    _clearLabels();
  }

  final _labels = <(String, int, int, bool), TextPainter>{};

  void _clearLabels() {
    for (final painter in _labels.values) {
      painter.dispose();
    }
    _labels.clear();
  }

  void update(List<NetworkVisual> visuals, double scale, {bool notify = true}) {
    _visuals = visuals;
    _scale = scale;
    if (notify) notifyListeners();
  }

  TextPainter _label(String text, double fontSize, Color color, bool bold) {
    // Sizes are bucketed to a tenth of a pixel so a transition does not
    // lay out a new paragraph for every circle on every frame.
    final key = (text, (fontSize * 10).round(), color.toARGB32(), bold);
    final cached = _labels[key];
    if (cached != null) return cached;
    if (_labels.length > 400) _clearLabels();
    final emoji = isEmojiOnlyGrapheme(text);
    return _labels[key] = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: key.$2 / 10,
          height: 1,
          color: color,
          fontWeight: bold ? FontWeight.bold : FontWeight.normal,
          fontFamily: _fontFamily,
          fontFamilyFallback: emoji ? kQaulEmojiFontFamilyFallback : null,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
  }

  @override
  void dispose() {
    _clearLabels();
    super.dispose();
  }
}

/// Paints a [NetworkScene] with my circle at the centre of the canvas.
class NetworkPainter extends CustomPainter {
  NetworkPainter({required this.scene}) : super(repaint: scene);

  final NetworkScene scene;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = scene.scale;
    final origin = size.center(Offset.zero);
    final fill = Paint()..isAntiAlias = true;
    final stroke = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeWidth = _outlineWidth * scale;

    for (final visual in scene.visuals) {
      if (visual.opacity <= 0) continue;
      final center = origin + visual.center * scale;
      final radius = visual.radius * scale;
      Color faded(Color color) =>
          color.withValues(alpha: color.a * visual.opacity);

      switch (visual.style) {
        case NetworkVisualStyle.filled:
          canvas.drawCircle(center, radius, fill..color = faded(visual.color));
        case NetworkVisualStyle.badge:
          canvas.drawCircle(center, radius, fill..color = faded(visual.color));
          canvas.drawCircle(
            center,
            radius - stroke.strokeWidth / 2,
            stroke..color = faded(visual.outline ?? visual.color),
          );
        case NetworkVisualStyle.outline:
          canvas.drawCircle(
            center,
            radius - stroke.strokeWidth / 2,
            stroke..color = faded(visual.outline ?? visual.color),
          );
      }

      final label = visual.label;
      if (label == null) continue;
      final isBadge = visual.style == NetworkVisualStyle.badge;
      // Initials take 40 % of the diameter, badge counts a little less so
      // three digits still fit.
      final fontSize = radius * 2 * (isBadge ? 0.34 : 0.4);
      if (fontSize < 4) continue;
      final painter = scene._label(
        label,
        fontSize,
        faded(visual.labelColor ?? Colors.white),
        isBadge,
      );
      painter.paint(
        canvas,
        center - Offset(painter.width / 2, painter.height / 2),
      );
    }
  }

  @override
  bool shouldRepaint(NetworkPainter oldDelegate) => oldDelegate.scene != scene;
}
