import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qaul_components/design_components/auth/qaul_auth_action_row.dart';
import 'package:qaul_components/design_components/auth/qaul_auth_page_scaffold.dart';
import 'package:qaul_components/design_components/shell/qaul_header_glyphs.dart';

void main() {
  testWidgets(
    'authentication header positions its arrow 20 pixels from the edge',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: QaulAuthPageScaffold(child: SizedBox())),
      );
      final glyph = find.byType(QaulHeaderBackGlyph);
      expect(tester.getRect(glyph).left, closeTo(20, 0.1));
      final button = find.ancestor(
        of: glyph,
        matching: find.byType(IconButton),
      );
      expect(tester.getSize(button).width, greaterThanOrEqualTo(48));
    },
  );
  testWidgets('authentication action icon aligns with its container', (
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
