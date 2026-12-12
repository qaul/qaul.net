import 'package:flutter/material.dart';

import '../shell/qaul_header_bar.dart';
import '../shell/qaul_page_header.dart';
import '../shell/qaul_search_field.dart';

/// Shell for screens that search users: optional [title] header (with a back
/// button), search field, and a [body] driven by the parent (list, loading,
/// etc.).
class UserSearchScaffold extends StatelessWidget {
  const UserSearchScaffold({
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
    final title = this.title;
    final topPadding = MediaQuery.paddingOf(context).top;
    final searchHeight = Theme.of(context).platform == TargetPlatform.iOS
        ? 44.0
        : 40.0;
    final searchBar = SafeArea(
      top: title == null,
      bottom: false,
      left: false,
      right: false,
      child: SizedBox(
        height: searchHeight,
        child: QaulSearchField(
          controller: controller,
          hintText: searchHint,
          iconSlotHeight: searchHeight,
          focusedBorderSide: const BorderSide(color: Colors.white),
          onChanged: onQueryChanged,
          onClear: onClear,
        ),
      ),
    );

    if (title == null) {
      return Scaffold(
        appBar: PreferredSize(
          preferredSize: Size(double.maxFinite, searchHeight + topPadding),
          child: searchBar,
        ),
        body: body,
      );
    }

    final headerHeight = qaulHeaderHeight(MediaQuery.textScalerOf(context));
    return Scaffold(
      appBar: PreferredSize(
        preferredSize: Size(
          double.maxFinite,
          topPadding + headerHeight + searchHeight,
        ),
        child: Column(
          children: [
            QaulPageHeader(title: title, height: headerHeight),
            searchBar,
          ],
        ),
      ),
      body: body,
    );
  }
}
