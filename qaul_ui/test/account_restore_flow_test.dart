import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:qaul_components/qaul_components.dart';
import 'package:qaul_rpc/qaul_rpc.dart';
import 'package:qaul_ui/coordinators/account_management_coordinator.dart';
import 'package:qaul_ui/helpers/navigation_helper.dart';
import 'package:qaul_ui/l10n/app_localizations.dart';
import 'package:qaul_ui/screens/home/home_screen.dart';

import 'chat_tab/chat_tab_test.dart';

class _FailingRestoreWorker extends StubLibqaulWorker {
  _FailingRestoreWorker(super.ref);

  @override
  Future<RestoreAccountResult?> restoreAccount(String archivePath) async =>
      null;
}

class _SingleFilePicker extends FilePicker {
  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async => FilePickerResult([
    PlatformFile(name: 'a.qaul_export', size: 1, path: '/tmp/a.qaul_export'),
  ]);
}

void main() {
  testWidgets('a failed restore stays on the auth screen', (tester) async {
    FilePicker.platform = _SingleFilePicker();
    const importKey = ValueKey('import');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          qaulWorkerProvider.overrideWith(_FailingRestoreWorker.new),
        ],
        child: MaterialApp(
          localizationsDelegates: [
            ...AppLocalizations.localizationsDelegates,
            QaulComponentsLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          onGenerateRoute: NavigationHelper.onGenerateRoute,
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => TextButton(
                key: importKey,
                onPressed: () =>
                    AccountManagementCoordinator.showRestoreFlow(context, ref),
                child: const Text('import'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(importKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose export file'));
    await tester.pumpAndSettle();

    expect(find.byType(HomeScreen), findsNothing);
    expect(find.byKey(importKey), findsOneWidget);
    expect(find.text('RpcRequestException: Restore failed'), findsOneWidget);
  });
}
