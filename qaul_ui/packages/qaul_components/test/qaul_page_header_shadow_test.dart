import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qaul_components/qaul_components.dart';
import 'package:qaul_components/styles/chat_surface_shadows.dart';

void main() {
  for (final brightness in Brightness.values) {
    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      testWidgets(
        'page header uses shared shadow for $brightness on $platform',
        (tester) async {
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(brightness: brightness, platform: platform),
              home: const Scaffold(appBar: QaulPageHeader(title: 'Settings')),
            ),
          );
          final decorated = tester.widget<DecoratedBox>(
            find
                .descendant(
                  of: find.byType(QaulPageHeader),
                  matching: find.byType(DecoratedBox),
                )
                .first,
          );
          final decoration = decorated.decoration as BoxDecoration;
          expect(
            decoration.boxShadow,
            chatSurfaceShadows(
              brightness,
              direction: ChatSurfaceShadowDirection.below,
            ),
          );
        },
      );
    }
  }
}
