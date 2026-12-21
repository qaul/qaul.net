part of 'widgets.dart';

/// The shared page header as a [Scaffold.appBar], sized for the current zoom.
PreferredSizeWidget qaulPageAppBar(
  BuildContext context, {
  required String title,
  Widget? leadingVisual,
  double leadingVisualSize = qc.kQaulPageHeaderIconSize,
  double leadingVisualGap = qc.kQaulHeaderVisualTitleGap,
  double leadingVisualInkInset = 0,
  List<Widget> actions = const [],
  bool showBackButton = true,
  bool showShadow = true,
  VoidCallback? onSearchPressed,
  String? searchTooltip,
}) {
  return qc.QaulPageHeader(
    title: title,
    leadingVisual: leadingVisual,
    leadingVisualSize: leadingVisualSize,
    leadingVisualGap: leadingVisualGap,
    leadingVisualInkInset: leadingVisualInkInset,
    actions: actions,
    showShadow: showShadow,
    onSearchPressed: onSearchPressed,
    searchTooltip: searchTooltip,
    showBackButton: showBackButton,
    height: qc.qaulHeaderHeight(MediaQuery.textScalerOf(context)),
  );
}

class ResponsiveScaffold extends StatelessWidget {
  const ResponsiveScaffold({
    super.key,
    required this.body,
    this.title,
    this.icon,
    this.titleIcon,
    this.titleIconInkInset = 0,
    this.actions,
    this.backgroundColor,
    this.bodyAlignment = Alignment.center,
    this.scrollHorizontalPadding = 20,
    this.scrollTopPadding = 20,
    this.hasAppBar = true,
    this.wrapWithScrollable = false,
  });
  final Widget body;
  final bool hasAppBar;
  final String? title;
  final IconData? icon;
  final Widget? titleIcon;

  /// Space between [titleIcon]'s box and its ink on the start side, once
  /// scaled to the header's icon size; the icon's ink starts on the margin.
  final double titleIconInkInset;
  final List<Widget>? actions;
  final Color? backgroundColor;
  final AlignmentGeometry bodyAlignment;
  final double scrollHorizontalPadding;
  final double scrollTopPadding;
  final bool wrapWithScrollable;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: !hasAppBar
          ? null
          : qaulPageAppBar(
              context,
              title: title ?? '',
              leadingVisual:
                  titleIcon ??
                  (icon == null
                      ? null
                      : Icon(icon, color: qc.kQaulPageHeaderControlColor)),
              leadingVisualInkInset: titleIcon != null
                  ? titleIconInkInset
                  : icon != null
                  ? qc.qaulIconInkInset(qc.kQaulPageHeaderIconSize)
                  : 0,
              actions: actions ?? const [],
            ),
      body: Align(
        alignment: bodyAlignment,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.constrainWidth(1200);

            if (!wrapWithScrollable) return SizedBox(width: width, child: body);

            final maxWidth = constraints.maxWidth;
            final horizontalPadding = EdgeInsets.symmetric(
              horizontal: (maxWidth - width) / 2,
            );

            final viewPadding = MediaQuery.of(context).viewPadding
                .copyWith(
                  left: scrollHorizontalPadding,
                  right: scrollHorizontalPadding,
                  top: scrollTopPadding,
                )
                .add(horizontalPadding);

            return SingleChildScrollView(padding: viewPadding, child: body);
          },
        ),
      ),
    );
  }
}
