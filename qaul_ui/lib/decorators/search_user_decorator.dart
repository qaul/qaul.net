import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:qaul_components/qaul_components.dart';
import 'package:qaul_rpc/qaul_rpc.dart';

import '../l10n/app_localizations.dart';
import '../stores/stores.dart';

typedef SearchUserResultBuilder =
    Widget Function(BuildContext context, List<User> users);

List<User> _localUsersForPicker(WidgetRef ref) {
  final defaultUser = ref.watch(defaultUserProvider)!;
  return ref
      .watch(usersStoreProvider)
      .where((u) => !u.id.equals(defaultUser.id) && !(u.isBlocked ?? false))
      .toList()
    ..sort();
}

class SearchUserDecorator extends HookConsumerWidget {
  const SearchUserDecorator({
    super.key,
    required this.builder,
    this.title,
    this.showSearchField = true,
    this.hideUnfiltered = false,
  });
  final bool showSearchField;
  final bool hideUnfiltered;
  final String? title;
  final SearchUserResultBuilder builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = useTextEditingController();
    final searchNotifier = ref.read(usersSearchProvider.notifier);

    useEffect(() {
      return () {
        // Hook cleanup runs while Flutter is unmounting the widget tree. A
        // provider update at that point triggers Riverpod's lifecycle guard,
        // so clear the search after the frame has completed instead.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          searchNotifier.clear();
        });
      };
    }, [searchNotifier]);

    final search = ref.watch(usersSearchProvider);
    final users = search.isActive ? search.results : _localUsersForPicker(ref);

    if (!showSearchField) {
      return builder(context, hideUnfiltered && !search.isActive ? [] : users);
    }

    final l10n = AppLocalizations.of(context)!;
    return UserSearchScaffold(
      title: title,
      searchHint: l10n.searchUser,
      controller: controller,
      onQueryChanged: searchNotifier.setQuery,
      onClear: () {
        controller.clear();
        searchNotifier.clear();
      },
      body: builder(context, users),
    );
  }
}
