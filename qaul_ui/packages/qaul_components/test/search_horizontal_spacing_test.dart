import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qaul_components/design_components/chat/chat_room_list.dart';
import 'package:qaul_components/design_components/users/user_search_scaffold.dart';

void main() {
  for (final users in [false, true]) {
    testWidgets(
      '${users ? 'User' : 'Chat'} search aligns its icon with the page edge',
      (tester) async {
        tester.view.physicalSize = const Size(390, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            home: users
                ? UserSearchScaffold(
                    searchHint: 'Search',
                    onQueryChanged: (_) {},
                    onClear: () {},
                    body: const SizedBox(),
                  )
                : Scaffold(
                    body: ChatRoomList(
                      itemCount: 0,
                      itemBuilder: (_, _) => const SizedBox(),
                      onRefresh: () async {},
                      searchHint: 'Search',
                      onQueryChanged: (_) {},
                      onClear: () {},
                    ),
                  ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.getRect(find.byIcon(Icons.search)).left,
          closeTo(20, 0.1),
        );
        expect(
          tester.getRect(find.byIcon(Icons.clear_rounded)).right,
          closeTo(370, 0.1),
        );
      },
    );
  }
}
