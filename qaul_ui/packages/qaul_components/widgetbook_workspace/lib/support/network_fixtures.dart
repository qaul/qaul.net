import 'dart:math';

import 'package:qaul_components/qaul_components.dart';

typedef NetworkRoute = ({NetworkGraphNode node, String via});

const networkMe = NetworkGraphNode(
  id: '12D3KooWMhJfeARChreuJe5XPVTuHUph8wUtVSFh9GTvd513xXgG',
  name: 'Me',
  hop: 0,
);

/// Builds the users of a simulated network. The same [seed] always gives the
/// same people, so a picture can be compared from one run to the next.
class NetworkFixture {
  NetworkFixture({int seed = 1}) : _random = Random(seed), _seed = seed;

  final Random _random;
  final int _seed;
  var _count = 0;

  final routes = <NetworkRoute>[];

  String _letter() => String.fromCharCode(0x41 + _random.nextInt(26));

  /// One or two letters, which is all the picture shows of a name.
  String _name() =>
      _random.nextInt(8) == 0 ? _letter() : '${_letter()} ${_letter()}';

  NetworkGraphNode user(int hop) {
    final n = _count++;
    return NetworkGraphNode(
      id: 'user-$_seed-${n.toRadixString(36).padLeft(4, '0')}',
      name: _name(),
      hop: hop,
    );
  }

  /// Adds one branch: [heads] users at hop 1, [children] at hop 2 and [deep]
  /// users per hop, all behind the neighbour [via].
  void branch(
    String via, {
    int heads = 1,
    int children = 0,
    Map<int, int> deep = const {},
  }) {
    void add(int hop, int count) {
      for (var i = 0; i < count; i++) {
        routes.add((node: user(hop), via: via));
      }
    }

    add(1, heads);
    add(2, children);
    deep.forEach(add);
  }

  NetworkGraph build() => NetworkGraph.fromRoutes(networkMe, routes);
}

String _via(int index) => 'node-${index.toString().padLeft(3, '0')}';

/// Four neighbours that all carry users at every depth.
NetworkGraph networkAllLayers() {
  final fixture = NetworkFixture(seed: 6)
    ..branch(_via(0), children: 17, deep: {3: 40, 4: 139, 5: 297})
    ..branch(_via(1), children: 4, deep: {3: 30, 4: 60})
    ..branch(_via(2), children: 5, deep: {3: 50, 4: 10, 5: 200})
    ..branch(_via(3), children: 2, deep: {3: 25, 4: 40, 5: 120});
  return fixture.build();
}

/// A network far larger than the picture can show.
///
/// [users] people are spread unevenly over [neighbours] neighbours: a few
/// neighbours carry most of them. Depth runs from 1 to 9 hops, with most
/// people four or more hops away.
NetworkGraph networkVeryBig({
  int neighbours = 14,
  int users = 5000,
  int seed = 1,
}) {
  final fixture = NetworkFixture(seed: seed);
  final random = Random(seed * 31 + 7);

  // An uneven split: neighbour i gets a share proportional to 1 / (i + 1)^0.8.
  final weights = [for (var i = 0; i < neighbours; i++) 1 / pow(i + 1, 0.8)];
  final total = weights.fold(0.0, (sum, w) => sum + w);

  // Share of a branch's users at each hop from 2 to 9.
  const depth = {2: 6, 3: 14, 4: 25, 5: 25, 6: 14, 7: 9, 8: 5, 9: 2};

  for (var i = 0; i < neighbours; i++) {
    final size = max(1, (users * weights[i] / total).round());
    // Every fourth neighbour is a gateway that reports a few users at hop 1.
    final heads = min(size, i % 4 == 3 ? 2 + random.nextInt(4) : 1);
    final behind = size - heads;
    final deep = <int, int>{};
    var placed = 0;
    for (final entry in depth.entries) {
      final count = (behind * entry.value / 100).floor();
      deep[entry.key] = count;
      placed += count;
    }
    deep[4] = deep[4]! + (behind - placed);
    final children = deep.remove(2)!;
    fixture.branch(_via(i), heads: heads, children: children, deep: deep);
  }
  return fixture.build();
}

/// A network that keeps changing, the way the app sees it between refreshes:
/// people come and go, move closer or further, and now and then a whole
/// neighbour appears or disappears.
class NetworkSimulation {
  NetworkSimulation({int neighbours = 6, int users = 400, int seed = 3})
    : _fixture = NetworkFixture(seed: seed),
      _random = Random(seed) {
    for (var i = 0; i < neighbours; i++) {
      _addNeighbour(users ~/ neighbours);
    }
  }

  final NetworkFixture _fixture;
  final Random _random;
  var _neighbours = 0;

  List<NetworkRoute> get _routes => _fixture.routes;

  NetworkGraph get graph => _fixture.build();

  void _addNeighbour(int users) {
    final via = _via(_neighbours++);
    _fixture.branch(via);
    for (var i = 0; i < users - 1; i++) {
      _routes.add((node: _fixture.user(_randomHop()), via: via));
    }
  }

  int _randomHop() => 2 + min(7, (_random.nextDouble() * 4.2).floor());

  /// One refresh.
  void step() {
    final vias = {for (final route in _routes) route.via}.toList()..sort();

    // About one user in thirty leaves.
    _routes.removeWhere(
      (route) => route.node.hop > 1 && _random.nextInt(30) == 0,
    );

    // About as many arrive, somewhere behind an existing neighbour.
    if (vias.isNotEmpty) {
      final arrivals = 2 + _random.nextInt(max(1, _routes.length ~/ 30));
      for (var i = 0; i < arrivals; i++) {
        _routes.add((
          node: _fixture.user(_randomHop()),
          via: vias[_random.nextInt(vias.length)],
        ));
      }
    }

    // A few move one hop closer or further.
    for (var i = 0; i < _routes.length; i++) {
      final route = _routes[i];
      if (route.node.hop < 2 || _random.nextInt(40) != 0) continue;
      final hop = max(2, route.node.hop + (_random.nextBool() ? 1 : -1));
      _routes[i] = (
        node: NetworkGraphNode(
          id: route.node.id,
          name: route.node.name,
          hop: hop,
        ),
        via: route.via,
      );
    }

    // Now and then a neighbour drops out, or a new one shows up.
    final roll = _random.nextInt(10);
    if (roll == 0 && vias.length > 2) {
      final gone = vias[_random.nextInt(vias.length)];
      _routes.removeWhere((route) => route.via == gone);
    } else if (roll == 1 && vias.length < 11) {
      _addNeighbour(5 + _random.nextInt(60));
    }
  }
}
