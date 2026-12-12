import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qaul_components/design_components/auth/qaul_auth_action_row.dart';
import 'package:qaul_components/design_components/auth/qaul_auth_page_scaffold.dart';

void main() {
  testWidgets('authentication header puts its arrow ink on the page margin', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: QaulAuthPageScaffold(child: SizedBox())),
    );
    final glyph = find.byIcon(Icons.arrow_back_rounded);
    // Icons.arrow_back_rounded's tip is at x = 4.4 of its 24 px grid, 5.5 px
    // into the 30 px arrow.
    expect(tester.getSize(glyph).width, 30);
    expect(tester.getRect(glyph).left + 5.5, closeTo(20, 0.1));
    // Its full 48 px tap target is laid out, reaching past the margin.
    final button = find.ancestor(of: glyph, matching: find.byType(IconButton));
    expect(tester.getSize(button).width, 48);
    expect(tester.getRect(button).left, closeTo(20 - 9 - 5.5, 0.1));
  });
  testWidgets('authentication action icon starts on its container edge', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: QaulAuthActionRow(
              label: 'Import',
              leading: SizedBox(
                key: ValueKey('auth-icon'),
                width: 25,
                height: 25,
              ),
            ),
          ),
        ),
      ),
    );
    expect(
      tester.getRect(find.byKey(const ValueKey('auth-icon'))).left,
      closeTo(20, 0.1),
    );
  });
}
