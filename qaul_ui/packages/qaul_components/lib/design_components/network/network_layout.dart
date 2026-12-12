import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'network_graph.dart';

/// Sizes and limits of the network view, in design units.
///
/// One design unit is half a logical pixel at the smallest zoom and one
/// logical pixel at the largest. Angles are in degrees, clockwise from
/// 12 o'clock.
abstract final class NetworkGeometry {
  static const double meDiameter = 161;
  static const double headDiameter = 100;
  static const double childDiameter = 62;

  /// Diameter of a layer circle, by layer (3, 4, and 5 for "5 or more").
  static const Map<int, double> layerDiameter = {3: 38, 4: 31, 5: 20};

  static const double hop1BadgeDiameter = 100;
  static const double childBadgeDiameter = 62;
  static const double layerBadgeDiameter = 51;

  /// Distance between my centre and a head's centre: the two circles touch.
  static const double headDistance = (meDiameter + headDiameter) / 2;

  /// Distance between a head's centre and a child's centre.
  static const double childDistance = (headDiameter + childDiameter) / 2;

  /// A head has at most this many child slots. More would overlap me.
  static const int maxChildSlots = 6;

  /// At most this many heads fit around me.
  static const int maxItems = 8;

  /// Width of the wedge a head occupies, by its number of child slots.
  static const List<double> wedge = [45, 45, 45, 52, 70, 90, 103];

  /// The outermost row centre of each layer, measured from my centre.
  static const Map<int, double> rowLimit = {3: 300, 4: 412.5, 5: 500};
  static const double rowTolerance = 2;

  /// Outer edge of a head with at least one child slot, and of a bare head.
  static const double edgeWithChildren =
      headDistance + childDistance + childDiameter / 2;
  static const double edgeWithoutChildren = headDistance + headDiameter / 2;

  /// Child slot angles, measured from the line that runs from me through the
  /// head. The first slot is the one a badge takes.
  static List<double> slotAngles(int slots) {
    final angles = <double>[];
    if (slots.isOdd) {
      angles.add(0);
      for (var i = 1; i <= slots ~/ 2; i++) {
        angles
          ..add(-45.0 * i)
          ..add(45.0 * i);
      }
    } else {
      for (var i = 0; i < slots ~/ 2; i++) {
        angles
          ..add(22.5 + 45.0 * i)
          ..add(-(22.5 + 45.0 * i));
      }
    }
    return angles;
  }
}

/// What a circle in the picture stands for.
enum NetworkCircleKind {
  me,
  head,
  child,
  layer,

  /// Stands in for a neighbour with no visible user.
  placeholder,
  hop1Badge,
  childBadge,
  layerBadge;

  bool get isBadge =>
      this == hop1Badge || this == childBadge || this == layerBadge;
}

/// A head hidden behind the badge on the hop-1 ring.
@immutable
class HiddenHead {
  const HiddenHead({
    required this.via,
    required this.node,
    required this.usersBehind,
    required this.isCarrier,
  });

  final String via;

  /// `null` for a neighbour with no visible user.
  final NetworkGraphNode? node;

  /// Users drawn behind this head when it is on the ring.
  final int usersBehind;

  /// Whether selecting the branch puts this very head on the ring. An extra
  /// head stays hidden: only its branch's carrier is guaranteed a place.
  final bool isCarrier;
}

/// One row of a layer: circles on an arc around the item's origin.
@immutable
class LayoutRow {
  const LayoutRow({
    required this.hop,
    required this.radius,
    required this.angles,
    required this.users,
  });

  final int hop;
  final double radius;

  /// Angle of each circle, measured from the item's axis.
  final List<double> angles;
  final List<NetworkGraphNode> users;
}

@immutable
class LayoutLayerBadge {
  const LayoutLayerBadge({
    required this.hop,
    required this.radius,
    required this.hidden,
  });

  final int hop;
  final double radius;
  final List<NetworkGraphNode> hidden;
}

/// One head on the ring around me, with everything drawn behind it, or the
/// badge that stands for the heads that did not fit.
@immutable
class LayoutItem {
  const LayoutItem({
    required this.key,
    required this.via,
    required this.axis,
    required this.wedge,
    required this.gap,
    required this.slots,
    this.head,
    this.isCarrier = false,
    this.children = const [],
    this.hiddenChildren = const [],
    this.rows = const [],
    this.layerBadges = const [],
    this.hiddenHeads = const [],
  });

  /// Stable name of this item.
  final String key;

  /// The branch this item belongs to. `null` for the hop-1 badge.
  final String? via;

  /// Direction of the item, seen from my centre.
  final double axis;

  /// Width of the wedge the item occupies at rest.
  final double wedge;

  /// Free angle between this wedge and the next.
  final double gap;

  /// Number of child slots.
  final int slots;

  /// The hop-1 user. `null` for a placeholder and for the hop-1 badge.
  final NetworkGraphNode? head;

  /// Whether the branch's children and layers are drawn behind this item.
  final bool isCarrier;

  /// The children that are drawn, in slot order.
  final List<NetworkGraphNode> children;

  /// The children counted in the badge. Empty when all of them are drawn.
  final List<NetworkGraphNode> hiddenChildren;

  final List<LayoutRow> rows;
  final List<LayoutLayerBadge> layerBadges;

  /// The heads this badge stands for. Empty unless [isHop1Badge].
  final List<HiddenHead> hiddenHeads;

  bool get isHop1Badge => via == null;
  bool get isPlaceholder => !isHop1Badge && head == null;

  /// Half of the section: the wedge plus half the gap on each side.
  double get halfSection => wedge / 2 + gap / 2;
}

/// A circle with a position, ready to be drawn or hit-tested.
@immutable
class PlacedCircle {
  const PlacedCircle({
    required this.id,
    required this.kind,
    required this.x,
    required this.y,
    required this.diameter,
    this.via,
    this.node,
    this.layer,
    this.hiddenUsers = const [],
    this.hiddenHeads = const [],
    this.item,
  });

  /// Stable across refreshes for the same user or badge.
  final String id;
  final NetworkCircleKind kind;

  /// Centre in design units. My centre is the origin; y grows downwards.
  final double x;
  final double y;
  final double diameter;

  /// The branch this circle belongs to. `null` for me and the hop-1 badge.
  final String? via;

  /// The user this circle stands for. `null` for me, badges and placeholders.
  final NetworkGraphNode? node;

  /// 3, 4 or 5 for layer circles and layer badges.
  final int? layer;

  /// For child and layer badges: the users it stands for.
  final List<NetworkGraphNode> hiddenUsers;

  /// For the hop-1 badge: the heads it stands for.
  final List<HiddenHead> hiddenHeads;

  /// Index of the item this circle belongs to. `null` for me.
  final int? item;

  double get radius => diameter / 2;

  PlacedCircle movedTo(double x, double y) => PlacedCircle(
    id: id,
    kind: kind,
    x: x,
    y: y,
    diameter: diameter,
    via: via,
    node: node,
    layer: layer,
    hiddenUsers: hiddenUsers,
    hiddenHeads: hiddenHeads,
    item: item,
  );

  int get badgeCount => kind == NetworkCircleKind.hop1Badge
      ? hiddenHeads.length
      : hiddenUsers.length;
}

/// The network view's picture: where every circle sits at rest. A pure
/// function of the graph and the selection.
@immutable
class NetworkLayout {
  const NetworkLayout._({required this.items});

  /// An empty picture: only me.
  static const NetworkLayout empty = NetworkLayout._(items: []);

  /// Items in clockwise order, starting at 12 o'clock.
  final List<LayoutItem> items;

  /// Lays the graph out.
  ///
  /// [selectedVia] only affects which heads are shown when not all fit: a
  /// selected branch is never hidden. [anchorVia] names the branch that sits
  /// at 12 o'clock.
  factory NetworkLayout.compute(
    NetworkGraph graph, {
    String? selectedVia,
    String? anchorVia,
  }) {
    if (graph.branches.isEmpty) return empty;

    final carriers = [
      for (final branch in graph.branches)
        _Slot(branch: branch, head: branch.carrier, isCarrier: true),
    ];
    final byPriority = [...carriers]
      ..sort((a, b) {
        final aSelected = a.branch.via == selectedVia;
        final bSelected = b.branch.via == selectedVia;
        if (aSelected != bSelected) return aSelected ? -1 : 1;
        final bySize = b.branch.size.compareTo(a.branch.size);
        return bySize != 0 ? bySize : a.branch.via.compareTo(b.branch.via);
      });

    // Extra heads take what is left, one per branch in turn.
    final extras = <_Slot>[];
    for (var round = 0; ; round++) {
      var added = false;
      for (final carrier in byPriority) {
        final heads = carrier.branch.extraHeads;
        if (heads.length > round) {
          extras.add(
            _Slot(branch: carrier.branch, head: heads[round], isCarrier: false),
          );
          added = true;
        }
      }
      if (!added) break;
    }
    final priority = [...byPriority, ...extras];

    var budget = 360.0;
    var kept = priority;
    var hidden = const <_Slot>[];
    if (priority.length > NetworkGeometry.maxItems) {
      kept = priority.sublist(0, NetworkGeometry.maxItems - 1);
      hidden = priority.sublist(NetworkGeometry.maxItems - 1);
      budget -= NetworkGeometry.wedge[0];
    }

    for (final slot in kept) {
      slot.slots = math.min(slot.childCount, 2);
      budget -= NetworkGeometry.wedge[slot.slots];
    }
    var progressed = true;
    while (progressed) {
      progressed = false;
      for (final slot in kept) {
        if (slot.slots >= NetworkGeometry.maxChildSlots) continue;
        if (slot.childCount <= slot.slots) continue;
        final cost =
            NetworkGeometry.wedge[slot.slots + 1] -
            NetworkGeometry.wedge[slot.slots];
        if (cost <= budget + 1e-9) {
          slot.slots++;
          budget -= cost;
          progressed = true;
        }
      }
    }

    // Clockwise order: branches by `via`, starting at the anchor, each
    // carrier followed by its extra heads.
    final keptSet = kept.toSet();
    final branches = graph.branches;
    var start = branches.indexWhere((branch) => branch.via == anchorVia);
    if (start < 0) start = 0;
    final clockwise = <_Slot>[];
    for (var i = 0; i < branches.length; i++) {
      final via = branches[(start + i) % branches.length].via;
      clockwise.addAll(
        priority.where((s) => s.branch.via == via && keptSet.contains(s)),
      );
    }

    final wedgeCount = clockwise.length + (hidden.isEmpty ? 0 : 1);
    final gap = math.max(0.0, budget) / wedgeCount;

    final items = <LayoutItem>[];
    var angle = -NetworkGeometry.wedge[clockwise.first.slots] / 2;
    for (var i = 0; i < clockwise.length; i++) {
      final slot = clockwise[i];
      final wedge = NetworkGeometry.wedge[slot.slots];
      items.add(slot.toItem(axis: angle + wedge / 2, gap: gap));
      angle += wedge + gap;

      if (i == 0 && hidden.isNotEmpty) {
        final badgeWedge = NetworkGeometry.wedge[0];
        items.add(
          LayoutItem(
            key: 'hop1-badge',
            via: null,
            axis: angle + badgeWedge / 2,
            wedge: badgeWedge,
            gap: gap,
            slots: 0,
            hiddenHeads: [
              for (final h in hidden)
                HiddenHead(
                  via: h.branch.via,
                  node: h.head,
                  usersBehind: h.isCarrier ? h.branch.usersBehindCarrier : 0,
                  isCarrier: h.isCarrier,
                ),
            ],
          ),
        );
        angle += badgeWedge + gap;
      }
    }
    return NetworkLayout._(items: items);
  }

  /// Every circle of the picture, at rest: every head touches me, every child
  /// touches its head, and the layers sit in their rows.
  List<PlacedCircle> place() {
    final circles = <PlacedCircle>[
      const PlacedCircle(
        id: 'me',
        kind: NetworkCircleKind.me,
        x: 0,
        y: 0,
        diameter: NetworkGeometry.meDiameter,
      ),
    ];

    for (var index = 0; index < items.length; index++) {
      final item = items[index];
      final axis = item.axis;
      final (ax, ay) = _unit(axis);
      final hx = ax * NetworkGeometry.headDistance;
      final hy = ay * NetworkGeometry.headDistance;

      if (item.isHop1Badge) {
        circles.add(
          PlacedCircle(
            id: 'badge:hop1',
            kind: NetworkCircleKind.hop1Badge,
            x: hx,
            y: hy,
            diameter: NetworkGeometry.hop1BadgeDiameter,
            hiddenHeads: item.hiddenHeads,
            item: index,
          ),
        );
        continue;
      }

      final via = item.via!;
      circles.add(
        PlacedCircle(
          id: item.head == null ? 'placeholder:$via' : 'user:${item.head!.id}',
          kind: item.head == null
              ? NetworkCircleKind.placeholder
              : NetworkCircleKind.head,
          x: hx,
          y: hy,
          diameter: NetworkGeometry.headDiameter,
          via: via,
          node: item.head,
          item: index,
        ),
      );

      final slotAngles = NetworkGeometry.slotAngles(item.slots);
      var child = 0;
      for (var s = 0; s < slotAngles.length; s++) {
        final (ux, uy) = _unit(axis + slotAngles[s]);
        final cx = hx + ux * NetworkGeometry.childDistance;
        final cy = hy + uy * NetworkGeometry.childDistance;
        if (s == 0 && item.hiddenChildren.isNotEmpty) {
          circles.add(
            PlacedCircle(
              id: 'badge:children:$via',
              kind: NetworkCircleKind.childBadge,
              x: cx,
              y: cy,
              diameter: NetworkGeometry.childBadgeDiameter,
              via: via,
              hiddenUsers: item.hiddenChildren,
              item: index,
            ),
          );
        } else if (child < item.children.length) {
          final user = item.children[child++];
          circles.add(
            PlacedCircle(
              id: 'user:${user.id}',
              kind: NetworkCircleKind.child,
              x: cx,
              y: cy,
              diameter: NetworkGeometry.childDiameter,
              via: via,
              node: user,
              item: index,
            ),
          );
        }
      }

      for (final row in item.rows) {
        for (var j = 0; j < row.angles.length; j++) {
          final (ux, uy) = _unit(axis + row.angles[j]);
          circles.add(
            PlacedCircle(
              id: 'user:${row.users[j].id}',
              kind: NetworkCircleKind.layer,
              x: ux * row.radius,
              y: uy * row.radius,
              diameter: NetworkGeometry.layerDiameter[row.hop]!,
              via: via,
              node: row.users[j],
              layer: row.hop,
              item: index,
            ),
          );
        }
      }

      for (final badge in item.layerBadges) {
        circles.add(
          PlacedCircle(
            id: 'badge:layer${badge.hop}:$via',
            kind: NetworkCircleKind.layerBadge,
            x: ax * badge.radius,
            y: ay * badge.radius,
            diameter: NetworkGeometry.layerBadgeDiameter,
            via: via,
            layer: badge.hop,
            hiddenUsers: badge.hidden,
            item: index,
          ),
        );
      }
    }
    return circles;
  }
}

/// A head while the circle is being shared out.
class _Slot {
  _Slot({required this.branch, required this.head, required this.isCarrier});

  final NetworkGraphBranch branch;
  final NetworkGraphNode? head;
  final bool isCarrier;
  int slots = 0;

  int get childCount => isCarrier ? branch.children.length : 0;

  LayoutItem toItem({required double axis, required double gap}) {
    final wedge = NetworkGeometry.wedge[slots];
    if (!isCarrier) {
      return LayoutItem(
        key: 'head:${head!.id}',
        via: branch.via,
        axis: axis,
        wedge: wedge,
        gap: gap,
        slots: 0,
        head: head,
      );
    }

    final all = branch.children;
    final overflow = all.length > slots;
    final drawn = overflow ? all.sublist(0, slots - 1) : all;
    final hiddenChildren = overflow
        ? all.sublist(slots - 1)
        : const <NetworkGraphNode>[];

    final rows = <LayoutRow>[];
    final badges = <LayoutLayerBadge>[];
    var edge = slots > 0
        ? NetworkGeometry.edgeWithChildren
        : NetworkGeometry.edgeWithoutChildren;
    for (final hop in const [3, 4, 5]) {
      final users = branch.layer(hop);
      if (users.isEmpty) continue;
      final placed = _placeLayer(wedge / 2, edge, hop, users);
      rows.addAll(placed.rows);
      if (placed.badge != null) badges.add(placed.badge!);
      edge = placed.edge;
    }

    return LayoutItem(
      key: 'branch:${branch.via}',
      via: branch.via,
      axis: axis,
      wedge: wedge,
      gap: gap,
      slots: slots,
      head: head,
      isCarrier: true,
      children: drawn,
      hiddenChildren: hiddenChildren,
      rows: rows,
      layerBadges: badges,
    );
  }
}

typedef _RowSpec = ({double radius, int capacity, double step, double usable});

/// The rows a layer may use: from [edge] outwards up to the layer's limit.
/// A row holds one circle fewer than would touch both sides of the wedge, so
/// its circles always have room to move.
List<_RowSpec> _layerRows(double halfWedge, double edge, int hop) {
  final rho = NetworkGeometry.layerDiameter[hop]! / 2;
  final limit = NetworkGeometry.rowLimit[hop]! + NetworkGeometry.rowTolerance;
  final rows = <_RowSpec>[];
  for (var r = edge + rho; r <= limit; r += 2 * rho) {
    final reach = _asinDegrees(rho / r);
    final usable = halfWedge - reach;
    final step = 2 * reach;
    final capacity = math.max(0, (2 * usable / step + 1e-9).floor());
    rows.add((radius: r, capacity: capacity, step: step, usable: usable));
  }
  return rows;
}

({List<LayoutRow> rows, LayoutLayerBadge? badge, double edge}) _placeLayer(
  double halfWedge,
  double edge,
  int hop,
  List<NetworkGraphNode> users,
) {
  final rho = NetworkGeometry.layerDiameter[hop]! / 2;
  const badgeRadius = NetworkGeometry.layerBadgeDiameter / 2;
  final specs = _layerRows(halfWedge, edge, hop);
  if (specs.isEmpty) {
    return (
      rows: const [],
      badge: LayoutLayerBadge(
        hop: hop,
        radius: edge + badgeRadius,
        hidden: users,
      ),
      edge: edge + 2 * badgeRadius,
    );
  }

  final capacity = specs.fold(0, (total, spec) => total + spec.capacity);
  final rows = <LayoutRow>[];

  if (users.length <= capacity) {
    var next = 0;
    for (final spec in specs) {
      final count = math.min(spec.capacity, users.length - next);
      if (count > 0) {
        rows.add(
          LayoutRow(
            hop: hop,
            radius: spec.radius,
            angles: [
              for (var j = 0; j < count; j++) (j - (count - 1) / 2) * spec.step,
            ],
            users: users.sublist(next, next + count),
          ),
        );
        next += count;
      }
      if (next == users.length) {
        return (rows: rows, badge: null, edge: spec.radius + rho);
      }
    }
  }

  // Not everything fits: a badge takes the middle of the layer and the
  // positions under it are given up.
  final badgeCentre = (specs.first.radius + specs.last.radius) / 2;
  final clearance = rho + badgeRadius;
  var next = 0;
  for (final spec in specs) {
    final angles = <double>[];
    for (var j = 0; j < spec.capacity; j++) {
      final angle = (j - (spec.capacity - 1) / 2) * spec.step;
      final (ux, uy) = _unit(angle);
      final dx = ux * spec.radius;
      final dy = uy * spec.radius + badgeCentre;
      if (math.sqrt(dx * dx + dy * dy) >= clearance) angles.add(angle);
    }
    if (angles.isEmpty) continue;
    // Nearest the axis first, so the users kept are spread around the badge.
    angles.sort((a, b) => a.abs().compareTo(b.abs()));
    final count = math.min(angles.length, users.length - next);
    rows.add(
      LayoutRow(
        hop: hop,
        radius: spec.radius,
        angles: angles.sublist(0, count),
        users: users.sublist(next, next + count),
      ),
    );
    next += count;
  }
  return (
    rows: rows,
    badge: LayoutLayerBadge(
      hop: hop,
      radius: badgeCentre,
      hidden: users.sublist(next),
    ),
    edge: specs.last.radius + rho,
  );
}

/// Unit vector for an angle in degrees, clockwise from 12 o'clock, in a frame
/// where y grows downwards.
(double, double) _unit(double degrees) {
  final a = _radians(degrees);
  return (math.sin(a), -math.cos(a));
}

double _radians(double degrees) => degrees * math.pi / 180;

double _degrees(double radians) => radians * 180 / math.pi;

double _asinDegrees(double x) => _degrees(math.asin(x));
