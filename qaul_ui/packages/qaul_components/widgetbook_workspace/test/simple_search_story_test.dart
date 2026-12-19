import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qaul_components_widgetbook/use_cases/design_components/shell/simple_search.dart';

void main() {
  testWidgets('search filters and closing restores the original list', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: Builder(builder: simpleSearchInteractive)),
    );
    expect(find.text('Pigeon'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Pigeon'), findsNothing);
    await tester.enterText(find.byType(TextField), 'max');
    await tester.pumpAndSettle();
    expect(find.text('Max'), findsOneWidget);
    expect(find.text('Maria'), findsNothing);
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Pigeon'), findsOneWidget);
  });
}
