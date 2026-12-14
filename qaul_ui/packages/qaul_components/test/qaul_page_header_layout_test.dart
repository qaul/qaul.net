import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qaul_components/qaul_components.dart';

void main() {
  testWidgets('page and chat headers share the default toolbar height', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(appBar: QaulPageHeader(title: 'Settings')),
      ),
    );
    expect(
      tester.getSize(find.byType(QaulPageHeader)).height,
      kChatHeaderToolbarHeight,
    );
    final title = tester.widget<Text>(find.text('Settings'));
    expect(title.style?.fontFamily, kQaulFontFamily);
    expect(title.style?.letterSpacing, 0.5);
    expect(tester.getSize(find.byType(IconButton)).width, 40);
  });
}
