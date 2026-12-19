import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qaul_components/qaul_components.dart';

void main() {
  testWidgets('search action precedes existing actions and invokes callback', (
    tester,
  ) async {
    var pressed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: QaulPageHeader(
            title: 'Chat',
            onSearchPressed: () => pressed = true,
            searchTooltip: 'Search',
            actions: const [Icon(Icons.more_vert, key: ValueKey('menu'))],
          ),
        ),
      ),
    );
    expect(
      tester.getTopLeft(find.byTooltip('Search')).dx,
      lessThan(tester.getTopLeft(find.byKey(const ValueKey('menu'))).dx),
    );
    await tester.tap(find.byTooltip('Search'));
    expect(pressed, isTrue);
  });

  testWidgets('simple search passes text changes to its consumer', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    var query = '';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QaulSimpleSearchField(
            controller: controller,
            hintText: 'Search Chat',
            onChanged: (value) => query = value,
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Max');
    expect(query, 'Max');
    expect(controller.text, 'Max');
  });

  testWidgets('header shadow can be hidden during simple search', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: QaulHeaderBar(
            surfaceKey: ValueKey('surface'),
            showShadow: false,
            child: Text('Chat'),
          ),
        ),
      ),
    );
    final surface = tester.widget<DecoratedBox>(
      find.byKey(const ValueKey('surface')),
    );
    expect((surface.decoration as BoxDecoration).boxShadow, isEmpty);
  });
}
