import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:local_notifications/local_notifications.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:qaul_rpc/qaul_rpc.dart';
import 'package:qaul_ui/helpers/user_prefs_helper.dart';
import 'package:qaul_ui/providers/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  setUpAll(() async {
    PathProviderPlatform.instance = _FakePathProvider();
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    await UserPrefsHelper.initialize(prefs: SharedPreferencesAsync());
  });

  testWidgets('a chat message is announced while the app is backgrounded, '
      'even with the chat tab open', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final notifications = _RecordingNotifications();
    LocalNotifications.instance = notifications;
    final libqaul = _FakeLibqaul();
    final container = ProviderContainer(
      overrides: [
        defaultUserProvider.overrideWith(
          (_) => User(name: 'Local', id: Uint8List.fromList([1])),
        ),
        qaulWorkerProvider.overrideWithValue(libqaul),
      ],
    );
    final poller = container.read(sessionPollerProvider);

    poller.start(foreground: true);
    await tester.pump(const Duration(seconds: 4));
    container.read(homeScreenControllerProvider.notifier).goToTab(TabType.chat);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    poller.start(foreground: false);

    libqaul.rooms = [
      ChatRoom(
        conversationId: Uint8List.fromList([2]),
        unreadCount: 1,
        lastMessagePreview: const TextMessageContent('hello'),
        lastMessageSenderId: Uint8List.fromList([3]),
      ),
    ];
    await tester.pump(const Duration(seconds: 10));

    expect(notifications.shown.map((n) => n.body), ['hello']);

    container.dispose();
    await tester.pump(const Duration(seconds: 1));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });
}

class _RecordingNotifications implements LocalNotifications {
  final shown = <LocalNotification>[];

  @override
  Future<void> displayNotification(LocalNotification message) async =>
      shown.add(message);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeLibqaul implements LibqaulWorker {
  List<ChatRoom> rooms = [];

  @override
  Future<PaginatedChatRooms?> getAllChatRooms({
    int? offset,
    int? limit,
  }) async => PaginatedChatRooms(rooms: rooms);

  @override
  Future<PaginatedGroupInvites?> getGroupInvitesReceived({
    int? offset,
    int? limit,
  }) async => PaginatedGroupInvites(invites: []);

  @override
  Future<PaginatedPosts?> requestPublicMessages({
    int? lastIndex,
    int? offset,
    int? limit,
  }) async => PaginatedPosts(posts: []);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} not stubbed');
}

class _FakePathProvider extends Fake
    with MockPlatformInterfaceMixin
    implements PathProviderPlatform {
  @override
  Future<String?> getApplicationDocumentsPath() async =>
      Directory.systemTemp.path;
}
