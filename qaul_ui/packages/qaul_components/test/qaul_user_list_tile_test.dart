import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qaul_components/qaul_components.dart';

void main() {
  Future<void> pumpTile(
    WidgetTester tester, {
    required Brightness brightness,
    bool selected = false,
    String? unread,
    String message = 'Short message',
    QaulUserListDeliveryStatus status = QaulUserListDeliveryStatus.none,
    double width = 360,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        key: ValueKey(brightness),
        theme: ThemeData(brightness: brightness),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: QaulUserListTile(
                avatar: const SizedBox(
                  key: ValueKey('avatar'),
                  width: 40,
                  height: 40,
                ),
                name: 'Name 2',
                message: message,
                date: '1m',
                selected: selected,
                unreadLabel: unread,
                deliveryStatus: status,
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets(
    'aligns avatar, text and trailing column, with one or two lines',
    (tester) async {
      for (final brightness in Brightness.values) {
        await pumpTile(tester, brightness: brightness, unread: '5');
        final avatar = tester.getRect(find.byKey(const ValueKey('avatar')));
        final name = tester.getRect(find.text('Name 2'));
        final badge = tester.getRect(
          find.byKey(const ValueKey('user-list-unread-badge')),
        );
        expect(name.left - avatar.left, 60);
        expect(avatar.top, 2);
        expect(badge.right, 360);
        final tile = tester.getSize(find.byType(QaulUserListTile));
        expect(tile.height, 48);
        await pumpTile(
          tester,
          brightness: brightness,
          unread: '5',
          message: List.filled(30, 'message').join(' '),
        );
        expect(tester.getSize(find.byType(QaulUserListTile)).height, 68);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('shows selection and unread count instead of delivery icon', (
    tester,
  ) async {
    for (final brightness in Brightness.values) {
      await pumpTile(
        tester,
        brightness: brightness,
        selected: true,
        unread: "7’349",
        status: QaulUserListDeliveryStatus.delivered,
      );
      final material = tester.widget<Material>(
        find
            .descendant(
              of: find.byType(QaulUserListTile),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(material.color, QaulColorSheet(brightness).surfaceContainer);
      expect(find.text("7’349"), findsOneWidget);
      expect(
        find.byKey(const ValueKey('user-list-delivery-status')),
        findsNothing,
      );
    }
  });

  testWidgets(
    'shows delivery states without unread count and handles narrow width',
    (tester) async {
      for (final status in [
        QaulUserListDeliveryStatus.sending,
        QaulUserListDeliveryStatus.sent,
        QaulUserListDeliveryStatus.delivered,
      ]) {
        await pumpTile(
          tester,
          brightness: Brightness.dark,
          status: status,
          width: 200,
          message: List.filled(12, 'long').join(' '),
        );
        expect(
          find.byKey(
            ValueKey(
              status == QaulUserListDeliveryStatus.sending
                  ? 'user-list-delivery-sending'
                  : 'user-list-delivery-status',
            ),
          ),
          findsOneWidget,
        );
        final indicator = tester.widget<Image>(
          find.byKey(
            ValueKey(
              status == QaulUserListDeliveryStatus.sending
                  ? 'user-list-delivery-sending'
                  : 'user-list-delivery-status',
            ),
          ),
        );
        final expectedAsset = switch (status) {
          QaulUserListDeliveryStatus.sending => 'chat_preview_pending.png',
          QaulUserListDeliveryStatus.sent => 'chat_preview_sent.png',
          QaulUserListDeliveryStatus.delivered => 'chat_preview_received.png',
          QaulUserListDeliveryStatus.none => throw StateError(
            'Unexpected status',
          ),
        };
        expect(
          (indicator.image as AssetImage).assetName,
          'assets/icons/$expectedAsset',
        );
        expect(tester.takeException(), isNull);
      }
    },
  );
}
