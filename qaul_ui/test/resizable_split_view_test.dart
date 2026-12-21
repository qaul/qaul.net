import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qaul_ui/widgets/widgets.dart';

void main() {
  testWidgets('sidebar bounds follow window width', (tester) async {
    const startKey = Key('start');
    const handleKey = Key('handle');
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: Size(1200, 800)),
          child: ResizableSplitView(
            startKey: startKey,
            handleKey: handleKey,
            start: SizedBox(),
            end: SizedBox(),
          ),
        ),
      ),
    );
    await tester.drag(find.byKey(handleKey), const Offset(-1000, 0));
    await tester.pump();
    expect(tester.getSize(find.byKey(startKey)).width, 200);
    await tester.drag(find.byKey(handleKey), const Offset(1500, 0));
    await tester.pump();
    expect(tester.getSize(find.byKey(startKey)).width, 600);
  });
}
