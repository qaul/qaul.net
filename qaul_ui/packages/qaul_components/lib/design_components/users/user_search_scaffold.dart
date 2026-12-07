import 'package:flutter/material.dart';

/// Shell for screens that search users: optional [title] app bar, search field,
/// and a [body] driven by the parent (list, loading, etc.).
class UserSearchScaffold extends StatelessWidget {
  const UserSearchScaffold({
    super.key,
    required this.searchHint,
    required this.onQueryChanged,
    required this.onClear,
    required this.body,
    this.title,
    this.leading,
    this.controller,
  });

  final String? title;
  final String searchHint;
  final Widget? leading;
  final TextEditingController? controller;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onClear;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final hasTitle = title != null;
    final topPadding = MediaQuery.paddingOf(context).top;
    final searchHeight = Theme.of(context).platform == TargetPlatform.iOS
        ? 44.0
        : 40.0;
    final searchBar = PreferredSize(
      preferredSize: Size(
        double.maxFinite,
        searchHeight + (hasTitle ? 0 : topPadding),
      ),
      child: SafeArea(
        top: !hasTitle,
        bottom: false,
        left: false,
        right: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: SizedBox(
            height: searchHeight,
            child: TextField(
              controller: controller,
              decoration: InputDecoration(
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 40,
                  minHeight: 40,
                ),
                prefixIcon: const SizedBox(
                  width: 40,
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Icon(Icons.search),
                  ),
                ),
                hintText: searchHint,
                border: const UnderlineInputBorder(),
                focusedBorder: const UnderlineInputBorder(
                  borderSide: BorderSide(color: Colors.white),
                ),
                suffixIcon: IconButton(
                  onPressed: () {
                    controller?.clear();
                    onClear();
                  },
                  splashRadius: 16,
                  padding: EdgeInsets.zero,
                  alignment: AlignmentDirectional.centerEnd,
                  icon: const Icon(Icons.clear_rounded),
                ),
              ),
              onChanged: onQueryChanged,
            ),
          ),
        ),
      ),
    );

    return Scaffold(
      appBar: !hasTitle
          ? searchBar
          : AppBar(
              title: Text(title!),
              centerTitle: false,
              leading: leading,
              bottom: searchBar,
            ),
      body: body,
    );
  }
}
