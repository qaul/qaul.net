import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qaul_components/design_components/chat/chat_room_list.dart';
import 'package:qaul_components/design_components/users/user_search_scaffold.dart';
import 'package:qaul_components/qaul_components.dart' show kQaulPageMargin;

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
        // The glyphs' ink, not their em boxes, sits on the page margin:
        // Icons.search draws from x = 3 of its 24 px grid, and
        // Icons.clear_rounded's cross ends 5.4 px before the grid's end.
        final search = tester.getRect(find.byIcon(Icons.search));
        expect(search.width, 24);
        expect(search.left + 3, closeTo(kQaulPageMargin, 0.1));
        final clear = tester.getRect(find.byIcon(Icons.clear_rounded));
        expect(clear.width, 24);
        expect(clear.right - 5.4, closeTo(390 - kQaulPageMargin, 0.1));
        // The clear button keeps its full 48 px tap target, centred on the
        // glyph.
        final button = tester.getRect(
          find.ancestor(
            of: find.byIcon(Icons.clear_rounded),
            matching: find.byType(IconButton),
          ),
        );
        expect(button.width, 48);
        expect(button.center.dx, closeTo(clear.center.dx, 0.1));
      },
    );
  }
}
