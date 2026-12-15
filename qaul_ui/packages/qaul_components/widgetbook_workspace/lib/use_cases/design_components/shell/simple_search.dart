import 'package:flutter/material.dart';
import 'package:qaul_components/qaul_components.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

class SimpleSearchStory {
  const SimpleSearchStory();
}

@widgetbook.UseCase(
  name: 'Interactive',
  type: SimpleSearchStory,
  path: 'design_components/shell',
)
Widget simpleSearchInteractive(BuildContext context) => const _SearchExample();

@widgetbook.UseCase(
  name: 'Search results',
  type: SimpleSearchStory,
  path: 'design_components/shell',
)
Widget simpleSearchResults(BuildContext context) =>
    const _SearchExample(initiallyOpen: true, initialQuery: 'ma');

class _SearchExample extends StatefulWidget {
  const _SearchExample({this.initiallyOpen = false, this.initialQuery = ''});
  final bool initiallyOpen;
  final String initialQuery;
  @override
  State<_SearchExample> createState() => _SearchExampleState();
}

class _SearchExampleState extends State<_SearchExample> {
  late bool open = widget.initiallyOpen;
  late final controller = TextEditingController(text: widget.initialQuery);
  bool scrolled = false;
  static const names = ['Mathias Jud', 'Max', 'Maria', 'Pigeon', 'Reto Rota'];

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = controller.text.toLowerCase();
    final results = open
        ? (query.isEmpty
              ? <String>[]
              : names.where((n) => n.toLowerCase().contains(query)).toList())
        : names;
    return Scaffold(
      appBar: QaulPageHeader(
        title: 'Chat',
        showBackButton: false,
        showShadow:
            !open ||
            scrolled ||
            Theme.of(context).brightness == Brightness.dark,
        onSearchPressed: () => setState(() {
          open = !open;
          scrolled = false;
          if (!open) controller.clear();
        }),
      ),
      body: Column(
        children: [
          if (open)
            QaulSimpleSearchField(
              controller: controller,
              hintText: 'Search Chat',
              onChanged: (_) => setState(() {}),
            ),
          Expanded(
            child: NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                final next = notification.metrics.pixels > 0;
                if (next != scrolled) setState(() => scrolled = next);
                return false;
              },
              child: ListView.builder(
                itemCount: results.length,
                itemBuilder: (context, index) => ListTile(
                  leading: CircleAvatar(child: Text(results[index][0])),
                  title: Text(results[index]),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
