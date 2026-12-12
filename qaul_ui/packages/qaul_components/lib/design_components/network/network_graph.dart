import 'package:flutter/foundation.dart';

/// A user in the network picture.
@immutable
class NetworkGraphNode {
  const NetworkGraphNode({required this.id, required this.name, this.hop = 1});

  /// Stable id of the user. It also picks the colour of the user's circle.
  final String id;

  /// Display name. The circle shows its initials.
  final String name;

  /// Hop count of the route to this user. Always 1 or more.
  final int hop;

  @override
  bool operator ==(Object other) =>
      other is NetworkGraphNode &&
      other.id == id &&
      other.name == name &&
      other.hop == hop;

  @override
  int get hashCode => Object.hash(id, name, hop);

  @override
  String toString() => 'NetworkGraphNode($name, hop $hop)';
}

/// All users whose route starts at the same neighbour.
@immutable
class NetworkGraphBranch {
  const NetworkGraphBranch({
    required this.via,
    this.heads = const [],
    this.children = const [],
    this.layers = const {},
  });

  /// The deepest layer. Users further away than this share it.
  static const int outerLayer = 5;

  /// Id of the neighbour node every route of this branch starts at. A node
  /// id, never a user id.
  final String via;

  /// Hop-1 users, in display order. The first one is the [carrier].
  final List<NetworkGraphNode> heads;

  /// Hop-2 users, in display order.
  final List<NetworkGraphNode> children;

  /// Users at hop 3, 4 and 5-or-more, keyed by 3, 4 and [outerLayer].
  final Map<int, List<NetworkGraphNode>> layers;

  /// The head that the children and layers are drawn behind. `null` when the
  /// neighbour has no visible user, in which case a placeholder stands in.
  NetworkGraphNode? get carrier => heads.isEmpty ? null : heads.first;

  /// Hop-1 users beyond the [carrier]. They are drawn with nothing behind
  /// them.
  List<NetworkGraphNode> get extraHeads =>
      heads.length <= 1 ? const [] : heads.sublist(1);

  List<NetworkGraphNode> layer(int hop) => layers[hop] ?? const [];

  int get deepCount =>
      layers.values.fold(0, (total, users) => total + users.length);

  int get size => heads.length + children.length + deepCount;

  /// Every user of this branch: heads, then children, then the layers from
  /// the nearest outwards.
  Iterable<NetworkGraphNode> get users sync* {
    yield* heads;
    yield* children;
    for (final hop in layers.keys.toList()..sort()) {
      yield* layers[hop]!;
    }
  }

  int get usersBehindCarrier => children.length + deepCount;

  @override
  bool operator ==(Object other) {
    if (other is! NetworkGraphBranch ||
        other.via != via ||
        !listEquals(other.heads, heads) ||
        !listEquals(other.children, children) ||
        other.layers.length != layers.length) {
      return false;
    }
    for (final entry in layers.entries) {
      if (!listEquals(other.layers[entry.key], entry.value)) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    via,
    Object.hashAll(heads),
    Object.hashAll(children),
    Object.hashAll([
      for (final hop in layers.keys.toList()..sort())
        Object.hashAll(layers[hop]!),
    ]),
  );
}

/// The network as the view draws it: me, and one branch per neighbour.
@immutable
class NetworkGraph {
  const NetworkGraph({required this.me, this.branches = const []});

  final NetworkGraphNode me;

  /// Branches ordered by [NetworkGraphBranch.via], which keeps their order
  /// stable between refreshes.
  final List<NetworkGraphBranch> branches;

  /// Groups reachable users into branches.
  ///
  /// Each route names a user and the neighbour its route starts at. Users of
  /// a branch are ordered by name, then id, and split by hop: 1 are heads, 2
  /// are children, 3 and 4 have a layer each, and everything beyond shares
  /// the outer layer.
  factory NetworkGraph.fromRoutes(
    NetworkGraphNode me,
    Iterable<({NetworkGraphNode node, String via})> routes,
  ) {
    final byVia = <String, List<NetworkGraphNode>>{};
    for (final route in routes) {
      byVia.putIfAbsent(route.via, () => []).add(route.node);
    }

    final vias = byVia.keys.toList()..sort();
    return NetworkGraph(
      me: me,
      branches: [
        for (final via in vias) _branch(via, byVia[via]!..sort(_byNameThenId)),
      ],
    );
  }

  static NetworkGraphBranch _branch(String via, List<NetworkGraphNode> nodes) {
    final heads = <NetworkGraphNode>[];
    final children = <NetworkGraphNode>[];
    final layers = <int, List<NetworkGraphNode>>{};
    for (final node in nodes) {
      if (node.hop <= 1) {
        heads.add(node);
      } else if (node.hop == 2) {
        children.add(node);
      } else {
        final layer = node.hop > NetworkGraphBranch.outerLayer
            ? NetworkGraphBranch.outerLayer
            : node.hop;
        layers.putIfAbsent(layer, () => []).add(node);
      }
    }
    return NetworkGraphBranch(
      via: via,
      heads: heads,
      children: children,
      layers: layers,
    );
  }

  static int _byNameThenId(NetworkGraphNode a, NetworkGraphNode b) {
    final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    return byName != 0 ? byName : a.id.compareTo(b.id);
  }

  NetworkGraphBranch? branch(String? via) {
    if (via == null) return null;
    for (final branch in branches) {
      if (branch.via == via) return branch;
    }
    return null;
  }

  /// The branch with the most users, ties broken by `via`.
  NetworkGraphBranch? get largestBranch {
    NetworkGraphBranch? largest;
    for (final branch in branches) {
      if (largest == null || branch.size > largest.size) largest = branch;
    }
    return largest;
  }

  /// Number of users in the network, not counting me.
  int get userCount => branches.fold(0, (total, branch) => total + branch.size);

  @override
  bool operator ==(Object other) =>
      other is NetworkGraph &&
      other.me == me &&
      listEquals(other.branches, branches);

  @override
  int get hashCode => Object.hash(me, Object.hashAll(branches));
}
