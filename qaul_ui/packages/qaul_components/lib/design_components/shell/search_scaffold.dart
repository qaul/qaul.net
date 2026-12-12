import 'package:flutter/material.dart';

import '../users/user_search_scaffold.dart';

/// Shell for screens with a search field: optional [title] header, search bar,
/// and a [body] driven by the parent (list, loading, etc.).
///
/// Same layout as [UserSearchScaffold].
class SearchScaffold extends StatelessWidget {
  const SearchScaffold({
    super.key,
    required this.searchHint,
    required this.onQueryChanged,
    required this.onClear,
    required this.body,
    this.title,
    this.controller,
  });

  final String? title;
  final String searchHint;
  final TextEditingController? controller;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onClear;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    return UserSearchScaffold(
      title: title,
      searchHint: searchHint,
      controller: controller,
      onQueryChanged: onQueryChanged,
      onClear: onClear,
      body: body,
    );
  }
}
