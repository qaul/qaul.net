import 'dart:math' as math;
import 'dart:typed_data';

import 'package:utils/utils.dart';

import 'network_layout.dart';

/// How far a circle is pushed from its place, for a circle of the given
/// [radius] at ([x], [y]). [seed] is a number that stays the same for the
/// same circle.
typedef DriftDisplacement =
    (double dx, double dy) Function(
      int seed,
      double x,
      double y,
      double radius,
    );

/// Source of the view's slow, organic drift: a field of smooth noise that
/// carries every circle its own way.
///
/// The field swirls rather than squeezes: circles are carried around slow
/// eddies, the way things drift on water, instead of being pressed together
/// and pulled apart. Circles close to each other are carried in similar
/// directions. The eddies change smoothly over time and travel outwards from
/// the centre. On top of the field every circle has a small motion of its
/// own.
class NetworkDrift {
  NetworkDrift({int seed = 0}) : _noise = OpenSimplexNoise(seed);

  /// The furthest a circle is ever pushed, in design units.
  static const double reach = 9;

  /// Strength of the field. The noise mostly stays well inside its range, so
  /// this is larger than the reach the push is cut off at.
  static const double _flow = 5.5;

  /// A circle's own motion, as a share of its radius and at most this much.
  /// Small circles sit close together, so they mostly move with the field.
  static const double _wobbleShare = 0.05;
  static const double _wobbleMax = 1.5;

  /// Size of an eddy, in design units. Circles this far apart move
  /// independently.
  static const double _featureSize = 200;

  /// How fast the field changes, and how much later it arrives further out.
  static const double _speed = 0.12;
  static const double _lagPerUnit = 1 / 1100;

  /// The field is sampled on a grid and interpolated in between.
  static const double _cell = 56;

  final OpenSimplexNoise _noise;

  /// Seconds of drift played so far.
  double seconds = 0;

  var _side = 0;
  var _origin = 0.0;
  var _potential = Float64List(0);
  var _fieldX = Float64List(0);
  var _fieldY = Float64List(0);

  /// Samples the field for the current [seconds]. It then covers every point
  /// within [extent] design units of the centre, along both axes.
  void prepare(double extent) {
    final side = (2 * extent / _cell).ceil() + 2;
    // The push at a grid point is the slope of the noise around it, turned a
    // quarter of a circle, so the noise is needed one point further out.
    final wide = side + 2;
    if (side != _side) {
      _side = side;
      _potential = Float64List(wide * wide);
      _fieldX = Float64List(side * side);
      _fieldY = Float64List(side * side);
    }
    _origin = -(side - 1) * _cell / 2;

    for (var row = 0; row < wide; row++) {
      final y = _origin + (row - 1) * _cell;
      for (var column = 0; column < wide; column++) {
        final x = _origin + (column - 1) * _cell;
        final time = seconds * _speed - math.sqrt(x * x + y * y) * _lagPerUnit;
        _potential[row * wide + column] = _noise.noise4Classic(
          x / _featureSize,
          y / _featureSize,
          time,
          0,
        );
      }
    }

    // Slope per eddy size, so the strength does not depend on the grid.
    const slope = _featureSize / (2 * _cell);
    for (var row = 0; row < side; row++) {
      for (var column = 0; column < side; column++) {
        final at = (row + 1) * wide + column + 1;
        final index = row * side + column;
        _fieldX[index] =
            (_potential[at + wide] - _potential[at - wide]) * slope;
        _fieldY[index] = -(_potential[at + 1] - _potential[at - 1]) * slope;
      }
    }
  }

  /// A [DriftDisplacement] for the field last sampled by [prepare].
  (double, double) displacement(int seed, double x, double y, double radius) {
    var dx = 0.0;
    var dy = 0.0;

    if (_side > 1) {
      final gx = ((x - _origin) / _cell).clamp(0.0, _side - 1.000001);
      final gy = ((y - _origin) / _cell).clamp(0.0, _side - 1.000001);
      final column = gx.floor();
      final row = gy.floor();
      final fx = gx - column;
      final fy = gy - row;
      final a = row * _side + column;
      final b = a + _side;
      double blend(Float64List field) =>
          (field[a] * (1 - fx) + field[a + 1] * fx) * (1 - fy) +
          (field[b] * (1 - fx) + field[b + 1] * fx) * fy;
      dx = _flow * blend(_fieldX);
      dy = _flow * blend(_fieldY);
    }

    // Each circle's own slow wobble, with its own pace and phase.
    final phaseA = (seed % 4096) / 4096 * 2 * math.pi;
    final phaseB = ((seed ~/ 4096) % 4096) / 4096 * 2 * math.pi;
    final pace = 0.4 + (seed % 61) / 125;
    final wobble = math.min(_wobbleMax, radius * _wobbleShare);
    dx += wobble * math.sin(seconds * pace + phaseA);
    dy += wobble * math.cos(seconds * pace * 0.83 + phaseB);

    final length = math.sqrt(dx * dx + dy * dy);
    if (length > reach) {
      dx *= reach / length;
      dy *= reach / length;
    }
    return (dx, dy);
  }
}

/// Moves the circles of a layout without breaking the picture.
///
/// Every circle is first pushed from its place by a [DriftDisplacement]. Then
/// the picture is put back in order, a few rounds over:
///
/// * circles that overlap are nudged apart, the smaller one giving way more;
/// * a head stays against me and a child against its head;
/// * every circle is kept inside the section of its neighbour.
///
/// Nothing carries over from one call to the next, so the result depends
/// only on the layout and on the displacement.
class NetworkDriftRig {
  NetworkDriftRig(NetworkLayout layout) : rest = layout.place() {
    _build(layout);
  }

  /// The picture at rest.
  final List<PlacedCircle> rest;

  /// Rounds of putting the picture back in order: for everything together,
  /// then for the heads and children among themselves, then for the layers
  /// around them.
  static const int rounds = 4;
  static const int skeletonRounds = 24;
  static const int layerRounds = 8;

  /// How much of its own push a child keeps. For the rest it goes where its
  /// head goes, so a ring of children moves together instead of being
  /// squeezed.
  static const double childShare = 0.3;

  /// How far, in design units, a head may lift off me and a child off its
  /// head.
  static const double headSlack = 4;
  static const double childSlack = 5;

  /// The largest distance of any circle's edge from the centre, along either
  /// axis, at rest.
  double get extent => _extent;
  var _extent = 0.0;

  late final Float64List _homeX;
  late final Float64List _homeY;
  late final Float64List _radius;

  /// How readily a circle gives way when two overlap. Zero never moves.
  late final Float64List _give;

  /// The circle this one stays against, or -1, and the distance to keep.
  late final Int32List _parent;
  late final Float64List _tetherMin;
  late final Float64List _tetherMax;

  /// Direction and half width of the circle's section, in radians, and the
  /// same as sines and cosines for the quick test in [_overrun].
  late final Float64List _axis;
  late final Float64List _halfSection;
  late final Float64List _axisSin;
  late final Float64List _axisCos;
  late final Float64List _halfSin;
  late final Float64List _halfCos;

  /// The push each circle was given, before the picture is put in order.
  late final Float64List _pushX;
  late final Float64List _pushY;

  late final Int32List _seed;

  /// Pairs of circles close enough to ever touch, as index, index, ...
  late final Int32List _pairs;

  /// The pairs among me, heads, children and their badges only.
  late final Int32List _tetheredPairs;

  late final Float64List _x;
  late final Float64List _y;

  void _build(NetworkLayout layout) {
    final count = rest.length;
    _homeX = Float64List(count);
    _homeY = Float64List(count);
    _radius = Float64List(count);
    _give = Float64List(count);
    _parent = Int32List(count)..fillRange(0, count, -1);
    _tetherMin = Float64List(count);
    _tetherMax = Float64List(count);
    _axis = Float64List(count);
    _halfSection = Float64List(count);
    _axisSin = Float64List(count);
    _axisCos = Float64List(count);
    _halfSin = Float64List(count);
    _halfCos = Float64List(count);
    _pushX = Float64List(count);
    _pushY = Float64List(count);
    _seed = Int32List(count);
    _x = Float64List(count);
    _y = Float64List(count);

    final headOfItem = <int, int>{};
    for (var i = 0; i < count; i++) {
      final circle = rest[i];
      _homeX[i] = circle.x;
      _homeY[i] = circle.y;
      _radius[i] = circle.radius;
      _seed[i] = circle.id.hashCode & 0x3fffffff;
      _extent = math.max(
        _extent,
        math.max(circle.x.abs(), circle.y.abs()) + circle.radius,
      );

      final item = circle.item;
      if (item != null) {
        _axis[i] = layout.items[item].axis * math.pi / 180;
        _halfSection[i] = layout.items[item].halfSection * math.pi / 180;
        _axisSin[i] = math.sin(_axis[i]);
        _axisCos[i] = math.cos(_axis[i]);
        _halfSin[i] = math.sin(_halfSection[i]);
        _halfCos[i] = math.cos(_halfSection[i]);
      }

      switch (circle.kind) {
        case NetworkCircleKind.me:
          _give[i] = 0;
        case NetworkCircleKind.head:
        case NetworkCircleKind.placeholder:
        case NetworkCircleKind.hop1Badge:
          headOfItem[item!] = i;
          _parent[i] = 0;
          _tetherMin[i] = rest[0].radius + circle.radius;
          _tetherMax[i] = _tetherMin[i] + headSlack;
          _give[i] = 0.15;
        case NetworkCircleKind.child:
        case NetworkCircleKind.childBadge:
          final head = headOfItem[item!]!;
          _parent[i] = head;
          _tetherMin[i] = rest[head].radius + circle.radius;
          _tetherMax[i] = _tetherMin[i] + childSlack;
          _give[i] = 0.5;
        case NetworkCircleKind.layerBadge:
          _give[i] = 0.35;
        case NetworkCircleKind.layer:
          _give[i] = 1;
      }
    }
    _pairs = _findPairs();
    _tetheredPairs = Int32List.fromList([
      for (var p = 0; p < _pairs.length; p += 2)
        if (_isSkeleton(_pairs[p]) && _isSkeleton(_pairs[p + 1])) ...[
          _pairs[p],
          _pairs[p + 1],
        ],
    ]);
  }

  /// Me and the circles that stay against another one.
  bool _isSkeleton(int i) => i == 0 || _parent[i] >= 0;

  /// Every pair of circles that the drift could bring into contact: those
  /// whose places are closer than their sizes plus twice the drift's reach.
  Int32List _findPairs() {
    const margin = 2 * NetworkDrift.reach + headSlack + childSlack;
    final count = rest.length;
    final order = List<int>.generate(count, (i) => i)
      ..sort((a, b) {
        final byLeft = (_homeX[a] - _radius[a]).compareTo(
          _homeX[b] - _radius[b],
        );
        return byLeft != 0 ? byLeft : a.compareTo(b);
      });

    final pairs = <int>[];
    for (var m = 0; m < count; m++) {
      final i = order[m];
      final right = _homeX[i] + _radius[i] + margin;
      for (var n = m + 1; n < count; n++) {
        final j = order[n];
        if (_homeX[j] - _radius[j] > right) break;
        // A circle and the one it stays against are kept apart by the tether.
        if (_parent[i] == j || _parent[j] == i) continue;
        final reach = _radius[i] + _radius[j] + margin;
        final dx = _homeX[i] - _homeX[j];
        final dy = _homeY[i] - _homeY[j];
        if (dx * dx + dy * dy < reach * reach) {
          pairs
            ..add(math.min(i, j))
            ..add(math.max(i, j));
        }
      }
    }
    return Int32List.fromList(pairs);
  }

  /// The picture with every circle pushed by [displacement] and put back in
  /// order.
  List<PlacedCircle> solve(DriftDisplacement displacement) {
    final count = rest.length;
    _x[0] = _homeX[0];
    _y[0] = _homeY[0];
    for (var i = 1; i < count; i++) {
      final (dx, dy) = displacement(_seed[i], _homeX[i], _homeY[i], _radius[i]);
      _pushX[i] = dx;
      _pushY[i] = dy;
      final parent = _parent[i];
      if (parent <= 0) {
        _x[i] = _homeX[i] + dx;
        _y[i] = _homeY[i] + dy;
        // A head is settled at once: its children start from where it ends
        // up.
        if (parent == 0) {
          _tetherOne(i);
          _confineOne(i);
        }
      } else {
        // A child goes where its head went, plus a share of its own push.
        _x[i] =
            _homeX[i] +
            (_x[parent] - _homeX[parent]) +
            childShare * (dx - _pushX[parent]);
        _y[i] =
            _homeY[i] +
            (_y[parent] - _homeY[parent]) +
            childShare * (dy - _pushY[parent]);
      }
    }

    for (var round = 0; round < rounds; round++) {
      _separate(_pairs);
      _tether();
      _confine();
    }
    // Heads and children carry the picture, and there are few of them: a
    // few more rounds among themselves settle them.
    for (var round = 0; round < skeletonRounds; round++) {
      _separate(_tetheredPairs);
      _tether();
      _confine(onlyTethered: true);
    }
    // Confining a head moves it a hair after its children were placed.
    _tether();
    // They are now fixed. Whatever still touches them, or each other, steps
    // aside.
    for (var round = 0; round < layerRounds; round++) {
      _separate(_pairs, onlyFree: true);
      _confine(onlyFree: true);
    }
    _separate(_pairs, onlyFree: true);

    return [for (var i = 0; i < count; i++) rest[i].movedTo(_x[i], _y[i])];
  }

  /// Nudges overlapping circles apart. With [onlyFree], circles that stay
  /// against another one do not move; the others make all the room.
  void _separate(Int32List pairs, {bool onlyFree = false}) {
    for (var p = 0; p < pairs.length; p += 2) {
      final i = pairs[p];
      final j = pairs[p + 1];
      final giveI = onlyFree && _parent[i] >= 0 ? 0.0 : _give[i];
      final giveJ = onlyFree && _parent[j] >= 0 ? 0.0 : _give[j];
      final give = giveI + giveJ;
      if (give == 0) continue;
      final dx = _x[j] - _x[i];
      final dy = _y[j] - _y[i];
      final room = _radius[i] + _radius[j];
      final squared = dx * dx + dy * dy;
      if (squared >= room * room || squared < 1e-12) continue;
      final distance = math.sqrt(squared);
      final push = (room - distance) / distance / give;
      _x[i] -= dx * push * giveI;
      _y[i] -= dy * push * giveI;
      _x[j] += dx * push * giveJ;
      _y[j] += dy * push * giveJ;
    }
  }

  /// A parent always comes before the circles that stay against it, so one
  /// pass settles heads first and then their children.
  void _tether() {
    for (var i = 1; i < rest.length; i++) {
      if (_parent[i] >= 0) _tetherOne(i);
    }
  }

  void _tetherOne(int i) {
    final parent = _parent[i];
    var dx = _x[i] - _x[parent];
    var dy = _y[i] - _y[parent];
    var distance = math.sqrt(dx * dx + dy * dy);
    if (distance < 1e-9) {
      dx = _homeX[i] - _homeX[parent];
      dy = _homeY[i] - _homeY[parent];
      distance = math.sqrt(dx * dx + dy * dy);
    }
    final kept = distance.clamp(_tetherMin[i], _tetherMax[i]);
    if (kept == distance) return;
    _x[i] = _x[parent] + dx * kept / distance;
    _y[i] = _y[parent] + dy * kept / distance;
  }

  /// Whether a circle at ([x], [y]) lies inside circle [i]'s section. Sections
  /// narrower than half a circle are tested without any trigonometry.
  bool _isInside(int i, double x, double y) {
    if (_halfSection[i] >= math.pi / 2) return _overrun(i, x, y) <= 0;
    // Along the section's axis, and across it.
    final along = x * _axisSin[i] - y * _axisCos[i];
    final across = x * _axisCos[i] + y * _axisSin[i];
    // Distance to the nearer edge of the section.
    final toEdge = along * _halfSin[i] - across.abs() * _halfCos[i];
    return toEdge >= _radius[i];
  }

  /// How far, in radians, the point reaches outside circle [i]'s section.
  /// Zero or less means it is inside.
  double _overrun(int i, double x, double y) {
    final distance = math.sqrt(x * x + y * y);
    if (distance < 1e-9) return 0;
    var off = math.atan2(x, -y) - _axis[i];
    while (off > math.pi) {
      off -= 2 * math.pi;
    }
    while (off < -math.pi) {
      off += 2 * math.pi;
    }
    final reach = math.asin(math.min(1.0, _radius[i] / distance));
    return off.abs() - math.max(0.0, _halfSection[i] - reach);
  }

  /// Brings every circle back inside its section. A child turns about its
  /// head, so it keeps touching it. Any other circle turns about me.
  void _confine({bool onlyTethered = false, bool onlyFree = false}) {
    for (var i = 1; i < rest.length; i++) {
      if (onlyTethered && _parent[i] < 0) continue;
      if (onlyFree && _parent[i] >= 0) continue;
      _confineOne(i);
    }
  }

  void _confineOne(int i) {
    final x = _x[i];
    final y = _y[i];
    if (_isInside(i, x, y)) return;
    final overrun = _overrun(i, x, y);
    if (overrun <= 0) return;

    final parent = _parent[i];
    if (parent <= 0) {
      // Turning about me: straight back to the edge of the section.
      final distance = math.sqrt(x * x + y * y);
      var off = math.atan2(x, -y) - _axis[i];
      while (off > math.pi) {
        off -= 2 * math.pi;
      }
      while (off < -math.pi) {
        off += 2 * math.pi;
      }
      final angle = off - (off > 0 ? overrun : -overrun) + _axis[i];
      _x[i] = distance * math.sin(angle);
      _y[i] = -distance * math.cos(angle);
      return;
    }

    final px = _x[parent];
    final py = _y[parent];
    final rx = x - px;
    final ry = y - py;
    double overrunAt(double turn) {
      final c = math.cos(turn);
      final s = math.sin(turn);
      return _overrun(i, px + rx * c - ry * s, py + rx * s + ry * c);
    }

    // Which way round leads back in, then the smallest turn that gets
    // there. If no turn does, the one that comes closest.
    const probe = 0.01;
    final direction = overrunAt(probe) < overrunAt(-probe) ? 1.0 : -1.0;
    var best = 0.0;
    var bestOverrun = overrun;
    var outside = 0.0;
    for (var turn = probe * direction; turn.abs() < 1.3; turn *= 2) {
      final here = overrunAt(turn);
      if (here >= bestOverrun) break;
      best = turn;
      bestOverrun = here;
      if (here <= 0) break;
      outside = turn;
    }
    if (bestOverrun <= 0) {
      for (var step = 0; step < 6; step++) {
        final middle = (outside + best) / 2;
        if (overrunAt(middle) <= 0) {
          best = middle;
        } else {
          outside = middle;
        }
      }
    }
    final c = math.cos(best);
    final sn = math.sin(best);
    _x[i] = px + rx * c - ry * sn;
    _y[i] = py + rx * sn + ry * c;
  }
}
