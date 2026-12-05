part of 'abstract_rpc_module_translator.dart';

class GetUserByIdResult {
  final User? user;
  GetUserByIdResult(this.user);
}

class UserUpdateResult {
  final User? user;
  UserUpdateResult(this.user);
}

class UsersTranslator extends RpcModuleTranslator {
  @override
  Modules get type => Modules.USERS;

  @override
  Future<RpcTranslatorResponse?> decodeMessageBytes(
      List<int> data, Ref ref) async {
    final message = Users.fromBuffer(data);
    switch (message.whichMessage()) {
      case Users_Message.userList:
        final userList = message.ensureUserList();
        final users = userList.user.map(_userFromEntry).toList();

        PaginationState? pagination;
        if (userList.hasPagination()) {
          final paginationMetadata = userList.pagination;
          pagination = PaginationState(
            hasMore: paginationMetadata.hasMore,
            total: paginationMetadata.total,
            offset: paginationMetadata.offset,
            limit: paginationMetadata.limit,
          );
        }
        return RpcTranslatorResponse(
          type,
          PaginatedUsers(users: users, pagination: pagination),
        );
      case Users_Message.securityNumberResponse:
        final res = message.ensureSecurityNumberResponse();
        final secNo = SecurityNumber(
          userId: Uint8List.fromList(res.userId),
          securityHash: Uint8List.fromList(res.securityHash),
          securityNumberBlocks: res.securityNumberBlocks,
        );
        return RpcTranslatorResponse(type, secNo);
      case Users_Message.getUserByIdResponse:
        final res = message.ensureGetUserByIdResponse();
        if (!res.hasUser()) {
          return RpcTranslatorResponse(type, GetUserByIdResult(null));
        }
        return RpcTranslatorResponse(
            type, GetUserByIdResult(_userFromEntry(res.user)));
      case Users_Message.userUpdateResponse:
        final res = message.ensureUserUpdateResponse();
        if (!res.hasUser()) {
          return RpcTranslatorResponse(type, UserUpdateResult(null));
        }
        return RpcTranslatorResponse(
            type, UserUpdateResult(_userFromEntry(res.user)));
      default:
        return super.decodeMessageBytes(data, ref);
    }
  }

  User _userFromEntry(UserEntry u) => User(
        name: u.name,
        id: Uint8List.fromList(u.id),
        conversationId: Uint8List.fromList(u.groupId),
        keyBase58: u.keyBase58,
        isBlocked: u.blocked,
        isVerified: u.verified,
        status: _mapFrom(u.connectivity),
        availableTypes: _mapFromRoutingTable(u.connections),
      );

  ConnectionStatus _mapFrom(Connectivity c) {
    if (c == Connectivity.Online) return ConnectionStatus.online;
    if (c == Connectivity.Reachable) return ConnectionStatus.reachable;
    return ConnectionStatus.offline;
  }

  Map<ConnectionType, ConnectionInfo> _mapFromRoutingTable(
      List<RoutingTableConnection> connections) {
    ConnectionType toType(RoutingTableConnection c) {
      if (c.module == ConnectionModule.LOCAL) {
        return ConnectionType.local;
      }
      if (c.module == ConnectionModule.LAN) {
        return ConnectionType.lan;
      }
      if (c.module == ConnectionModule.INTERNET) {
        return ConnectionType.internet;
      }
      if (c.module == ConnectionModule.BLE) {
        return ConnectionType.ble;
      }
      throw ArgumentError.value(c, 'ConnectionModule', 'value not mapped');
    }

    ConnectionInfo toConnectionInfo(RoutingTableConnection c) => ConnectionInfo(
          // An RTT of 0 means "not measured": the v2 router does not report one.
          ping: c.rtt == 0 ? null : c.rtt ~/ 1000,
          hopCount: c.hopCount == 0 ? 1 : c.hopCount,
          nodeID: Uint8List.fromList(c.via),
          nodeIDBase58: Base58Encode(c.via),
        );

    return Map.fromEntries(connections
        .where((c) => c.module != ConnectionModule.NONE)
        .map((e) => MapEntry(toType(e), toConnectionInfo(e))));
  }

  @override
  Future<void> processResponse(RpcTranslatorResponse res, Ref ref) async {
    // User responses are applied via LibqaulWorker futures (UsersStore).
    // Keep this override so the base implementation does not log a false
    // "unprocessed response" error after the matching pending future resolves.
  }
}
