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
    this.contentPadding = EdgeInsets.zero,
    this.addRowHorizontalPadding = 20,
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
  final EdgeInsetsGeometry contentPadding;
  final double addRowHorizontalPadding;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: [
        Padding(
          padding: contentPadding,
          child: Column(
            children: [
              if (showTitle) ...[
                Row(
                  children: [
                    Icon(titleIcon),
                    const SizedBox(width: 8.0),
                    Text(title),
                  ],
                ),
                const SizedBox(height: 8.0),
              ],
              if (rowCount == 0)
                emptyStateWidget ?? Text(l10n.genericEmptyState)
              else
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  decoration: BoxDecoration(
                    border: Border.symmetric(
                      horizontal: BorderSide(
                        color: Theme.of(context).dividerColor,
                      ),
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
            ],
          ),
        ),
        if (addButtonEnabled) ...[
          const SizedBox(height: 12.0),
          ListTile(
            contentPadding: EdgeInsets.symmetric(horizontal: addRowHorizontalPadding),
            leading: const Icon(Icons.add),
            title: Text(addRowLabel),
            onTap: onAddRowPressed,
          ),
        ],
      ],
    );
  }
}
