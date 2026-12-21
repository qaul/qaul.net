import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:qaul_rpc/qaul_rpc.dart';
import 'package:qaul_ui/screens/home/tabs/tab.dart';
import 'package:qaul_ui/stores/stores.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'chat_tab/chat_tab_test.dart';
import 'test_utils/test_utils.dart';

class EmptyUsersWorker extends StubLibqaulWorker {
  EmptyUsersWorker(super.ref);

  @override
  Future<PaginatedUsers?> getUsers({int? offset, int? limit}) async =>
      PaginatedUsers(users: []);
}

void main() {
  testWidgets('distinguishes an empty user list from an unmatched search', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(
      overrides: [
        defaultUserProvider.overrideWith((_) => defaultUser),
        qaulWorkerProvider.overrideWith((ref) => EmptyUsersWorker(ref)),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: materialAppWithLocalizations(BaseTab.users()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No users added yet'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'missing');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('not found'), findsOneWidget);
    expect(find.text('No users added yet'), findsNothing);
    await tester.enterText(find.byType(TextField).first, '');
    await tester.pumpAndSettle();
    expect(find.text('No users added yet'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
  testWidgets('unmatched search does not claim existing users are absent', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(
      overrides: [
        defaultUserProvider.overrideWith((_) => defaultUser),
        qaulWorkerProvider.overrideWith((ref) => StubLibqaulWorker(ref)),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: materialAppWithLocalizations(BaseTab.users()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(container.read(usersStoreProvider), isNotEmpty);
    expect(find.byType(ListView), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'missing');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(container.read(usersStoreProvider), isNotEmpty);
    expect(find.text('not found'), findsOneWidget);
    expect(find.text('No users added yet'), findsNothing);
    await tester.enterText(find.byType(TextField).first, '');
    await tester.pumpAndSettle();
    expect(find.byType(ListView), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
