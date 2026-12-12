part of 'widgets.dart';

class QaulTable extends StatelessWidget {
  const QaulTable({
    super.key,
    required this.titleIcon,
    required this.title,
    required this.rowCount,
    required this.rowBuilder,
    required this.addRowLabel,
    required this.onAddRowPressed,
    this.emptyStateWidget,
    this.addButtonEnabled = true,
    this.showTitle = true,
  });
  final IconData titleIcon;
  final String title;
  final int rowCount;
  final Widget Function(BuildContext, int) rowBuilder;
  final String addRowLabel;
  final VoidCallback onAddRowPressed;
  final Widget? emptyStateWidget;
  final bool addButtonEnabled;
  final bool showTitle;

  /// The table spans its pane: the rows (e.g. [QaulListTile]) pad themselves
  /// to the page margin, and the table pads its own title, empty state and add
  /// row the same way.
  static const double _kIconSize = 24;

  static const _chromePadding = EdgeInsets.symmetric(
    horizontal: qc.kQaulPageMargin,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: [
        if (showTitle) ...[
          Padding(
            // The title icon's ink, not its em box, starts on the margin.
            padding: EdgeInsetsDirectional.only(
              start: qc.qaulEdgePadding(qc.qaulIconInkInset(_kIconSize)),
              end: qc.kQaulPageMargin,
            ),
            child: Row(
              children: [
                Icon(titleIcon, size: _kIconSize),
                const SizedBox(width: 8.0),
                Text(title),
              ],
            ),
          ),
          const SizedBox(height: 8.0),
        ],
        if (rowCount == 0)
          Padding(
            padding: _chromePadding,
            child: emptyStateWidget ?? Text(l10n.genericEmptyState),
          )
        else
          Container(
            padding: const EdgeInsets.symmetric(vertical: 4),
            decoration: BoxDecoration(
              border: Border.symmetric(
                horizontal: BorderSide(color: Theme.of(context).dividerColor),
              ),
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: rowCount,
              separatorBuilder: (_, _) => const Divider(height: 12.0),
              itemBuilder: rowBuilder,
            ),
          ),
        if (addButtonEnabled) ...[
          const SizedBox(height: 12.0),
          ListTile(
            contentPadding: EdgeInsetsDirectional.only(
              start: qc.qaulEdgePadding(
                qc.qaulIconInkInset(
                  _kIconSize,
                  fraction: qc.QaulGlyphInk.addOrClose,
                ),
              ),
              end: qc.kQaulPageMargin,
            ),
            leading: const Icon(Icons.add, size: _kIconSize),
            title: Text(addRowLabel),
            onTap: onAddRowPressed,
          ),
        ],
      ],
    );
  }
}
