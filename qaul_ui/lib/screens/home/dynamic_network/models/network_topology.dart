import 'package:equatable/equatable.dart';
import 'package:meta/meta.dart';
import 'package:qaul_components/qaul_components.dart'
    show NetworkGraph, NetworkGraphNode;
import 'package:qaul_rpc/qaul_rpc.dart';

/// Transport filter offered by the toolbar of the network view.
enum NetworkTypeFilter {
  bluetooth,
  lan,
  internet,
  all;

  /// The connection type this filter restricts the view to, or `null` for [all].
  ConnectionType? get connectionType => switch (this) {
    NetworkTypeFilter.bluetooth => ConnectionType.ble,
    NetworkTypeFilter.lan => ConnectionType.lan,
    NetworkTypeFilter.internet => ConnectionType.internet,
    NetworkTypeFilter.all => null,
  };
}

/// A reachable user, reduced to the one route the view draws it on.
@immutable
class NetworkUser extends Equatable {
  const NetworkUser({
    required this.user,
    required this.hop,
    required this.via,
    required this.transport,
  });

  final User user;

  /// Hop count of the chosen route. Always 1 or more.
  final int hop;

  /// Base58 id of the neighbour node the route starts at.
  ///
  /// This is a node id. It never equals a user id, so users behind a neighbour
  /// are found by grouping on this value.
  final String via;

  final ConnectionType transport;

  String get id => user.idBase58;

  @override
  List<Object?> get props => [user.idBase58, user.name, hop, via, transport];
}

/// The users the network view draws, and the picture's input built from them.
@immutable
class NetworkTopology extends Equatable {
  const NetworkTopology({required this.graph, required this.users});

  /// What the view draws: me, and one branch per neighbour.
  final NetworkGraph graph;

  /// Every user in [graph], by user id.
  final Map<String, NetworkUser> users;

  NetworkUser? user(String id) => users[id];

  /// Builds the topology from the users known to the app.
  ///
  /// Every user is placed by one route only: the one with the fewest hops,
  /// preferring LAN, then Internet, then Bluetooth. Ping plays no part. It is
  /// not reported by the v2 router and is unstable under v1.
  factory NetworkTopology.fromUsers(
    User me,
    Iterable<User> users, {
    NetworkTypeFilter filter = NetworkTypeFilter.all,
  }) {
    final routes = <String, NetworkUser>{};
    for (final user in users) {
      if (user.idBase58 == me.idBase58) continue;
      if (user.isBlocked ?? false) continue;
      final route = _primaryRoute(user, filter);
      if (route != null) routes[route.id] = route;
    }
    return NetworkTopology(
      users: routes,
      graph: NetworkGraph.fromRoutes(
        NetworkGraphNode(id: me.idBase58, name: me.name, hop: 0),
        [
          for (final route in routes.values)
            (
              node: NetworkGraphNode(
                id: route.id,
                name: route.user.name,
                hop: route.hop,
              ),
              via: route.via,
            ),
        ],
      ),
    );
  }

  @override
  List<Object?> get props => [graph, users];
}

const _transportRank = {
  ConnectionType.lan: 0,
  ConnectionType.internet: 1,
  ConnectionType.ble: 2,
};

NetworkUser? _primaryRoute(User user, NetworkTypeFilter filter) {
  final connections = user.availableTypes;
  if (connections == null) return null;

  NetworkUser? best;
  for (final entry in connections.entries) {
    final type = entry.key;
    // Other accounts on this device are not part of the network picture.
    if (type == ConnectionType.local) continue;
    final wanted = filter.connectionType;
    if (wanted != null && type != wanted) continue;

    final hop = entry.value.hopCount;
    final via = entry.value.nodeIDBase58;
    if (hop == null || via == null || via.isEmpty) continue;

    final candidate = NetworkUser(
      user: user,
      hop: hop < 1 ? 1 : hop,
      via: via,
      transport: type,
    );
    if (best == null ||
        candidate.hop < best.hop ||
        (candidate.hop == best.hop &&
            _transportRank[type]! < _transportRank[best.transport]!)) {
      best = candidate;
    }
  }
  return best;
}
