import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:qaul_rpc/qaul_rpc.dart';
import 'package:qaul_ui/screens/home/tabs/tab.dart';
import 'package:qaul_ui/providers/providers.dart';

import 'package:qaul_ui/stores/stores.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'chat_tab/chat_tab_test.dart';
import 'test_utils/test_utils.dart';

class EmptyRooms extends ChatRoomListNotifier {
  @override
  List<ChatRoom> build() => [];
}

void main() {
  testWidgets('distinguishes an empty chat list from an unmatched search', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          defaultUserProvider.overrideWith((_) => defaultUser),
          chatNotificationControllerProvider.overrideWithValue(
            NullChatNotificationController(),
          ),
          chatRoomsProvider.overrideWith(EmptyRooms.new),
          usersStoreProvider.overrideWith(TestUsersStore.new),
          qaulWorkerProvider.overrideWith((ref) => StubLibqaulWorker(ref)),
        ],
        child: materialAppWithLocalizations(BaseTab.chat()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No chat rooms yet'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'missing');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('not found'), findsOneWidget);
    expect(find.text('No chat rooms yet'), findsNothing);
    await tester.enterText(find.byType(TextField).first, '');
    await tester.pumpAndSettle();
    expect(find.text('No chat rooms yet'), findsOneWidget);
  });
  testWidgets('unmatched search does not claim existing chats are absent', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    TestChatRoomListNotifier.rooms = [buildGroupChat()];
    final container = ProviderContainer(
      overrides: [
        defaultUserProvider.overrideWith((_) => defaultUser),
        chatNotificationControllerProvider.overrideWithValue(
          NullChatNotificationController(),
        ),
        chatRoomsProvider.overrideWith(TestChatRoomListNotifier.new),
        usersStoreProvider.overrideWith(TestUsersStore.new),
        qaulWorkerProvider.overrideWith((ref) => StubLibqaulWorker(ref)),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: materialAppWithLocalizations(BaseTab.chat()),
      ),
    );
    await tester.pumpAndSettle();
    expect(container.read(chatRoomsProvider), isNotEmpty);
    await tester.enterText(find.byType(TextField).first, 'missing');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(container.read(chatRoomsProvider), isNotEmpty);
    expect(find.text('not found'), findsOneWidget);
    expect(find.text('No chat rooms yet'), findsNothing);
    await tester.enterText(find.byType(TextField).first, '');
    await tester.pumpAndSettle();
    expect(container.read(chatRoomsProvider), isNotEmpty);
    expect(find.text('not found'), findsNothing);
  });
}
