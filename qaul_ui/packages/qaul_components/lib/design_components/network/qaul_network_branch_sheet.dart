import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../users/qaul_avatar.dart';
import 'network_graph.dart';

/// Says what a [QaulNetworkBranchSheet] shows: its list, or one user's
/// profile in place of it.
class QaulNetworkBranchSheetController extends ChangeNotifier {
  _QaulNetworkBranchSheetState? _sheet;

  /// Id of the user whose profile is shown, or `null` for the list.
  String? get shownUserId => _shownUserId;
  String? _shownUserId;

  /// Shows [user]'s profile in place of the list, in the sheet of the
  /// user's branch.
  void showUser(NetworkGraphNode user) => _show(user.id);

  /// Goes back from a profile to the list, as it was.
  void showList() => _show(null);

  void _show(String? id) {
    if (id == _shownUserId) return;
    _shownUserId = id;
    notifyListeners();
  }

  /// Scrolls the list to the users at [hop], leaving a profile if one is
  /// open.
  ///
  /// A search is cleared first, so the section is there to scroll to. When
  /// the branch has nobody at [hop], the next hop that has users is shown.
  void showHop(int hop) => _sheet?._showHop(hop);

  /// Takes the keyboard from the search field.
  void unfocusSearch() => _sheet?._searchFocus.unfocus();

  void _attach(_QaulNetworkBranchSheetState sheet) => _sheet = sheet;

  /// A sheet that goes takes its profile with it: the next one starts with
  /// its list.
  void _detach(_QaulNetworkBranchSheetState sheet) {
    if (_sheet != sheet) return;
    _sheet = null;
    _shownUserId = null;
  }

  /// Drops a user that the sheet's branch does not have. The sheet shows its
  /// list either way, so nobody is told.
  void _forget() => _shownUserId = null;
}

/// The users of one branch, as a searchable list with a section per hop
/// count.
///
/// It is shown while a branch of a [QaulNetworkView] is selected. A row
/// opens that user's profile in place of the list, and the close button
/// becomes a back button that returns to the list as it was. The sheet fills
/// the height its parent gives it and keeps that height throughout.
class QaulNetworkBranchSheet extends StatefulWidget {
  const QaulNetworkBranchSheet({
    super.key,
    required this.branch,
    required this.searchHint,
    required this.hopLabel,
    required this.emptyLabel,
    this.controller,
    this.profileBuilder,
    this.onClosePressed,
  });

  final NetworkGraphBranch branch;

  /// Placeholder of the search field.
  final String searchHint;

  /// Title of the section for a hop count.
  final String Function(int hop) hopLabel;

  /// Shown instead of the list when the search matches nobody.
  final String emptyLabel;

  final QaulNetworkBranchSheetController? controller;

  /// Builds a user's profile. Without it the rows cannot be opened.
  final Widget Function(BuildContext context, NetworkGraphNode user)?
  profileBuilder;

  /// Called for the close button of the list. The back button of a profile
  /// is handled by the sheet.
  final VoidCallback? onClosePressed;

  @override
  State<QaulNetworkBranchSheet> createState() => _QaulNetworkBranchSheetState();
}

class _QaulNetworkBranchSheetState extends State<QaulNetworkBranchSheet> {
  static const _scrollDuration = Duration(milliseconds: 300);

  final _query = TextEditingController();
  final _searchFocus = FocusNode();
  final _scroll = ScrollController();

  QaulNetworkBranchSheetController? _ownController;
  QaulNetworkBranchSheetController get _controller =>
      widget.controller ??
      (_ownController ??= QaulNetworkBranchSheetController());

  /// The user whose profile is shown in place of the list, if any, as the
  /// branch has it now.
  NetworkGraphNode? get _shown {
    final id = _controller.shownUserId;
    if (id == null || widget.profileBuilder == null) return null;
    return _find(id);
  }

  /// One key per section, so a section can be found to scroll to.
  final _sectionKeys = <int, GlobalKey>{};

  List<_HopSection> _sections = const [];

  @override
  void initState() {
    super.initState();
    _sections = _buildSections();
    _listenTo(_controller);
  }

  @override
  void didUpdateWidget(QaulNetworkBranchSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      (oldWidget.controller ?? _ownController)
        ?..removeListener(_onShownChanged)
        .._detach(this);
      _listenTo(_controller);
    }
    if (widget.branch != oldWidget.branch) {
      _sections = _buildSections();
      if (_shown == null) _controller._forget();
    }
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onShownChanged)
      .._detach(this);
    _ownController?.dispose();
    _query.dispose();
    _searchFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _listenTo(QaulNetworkBranchSheetController controller) {
    controller
      .._attach(this)
      ..addListener(_onShownChanged);
    if (_shown == null) controller._forget();
  }

  void _onShownChanged() {
    if (_shown != null) _searchFocus.unfocus();
    setState(() {});
  }

  /// The branch's user with this id, as the branch has it now.
  NetworkGraphNode? _find(String id) {
    for (final user in widget.branch.users) {
      if (user.id == id) return user;
    }
    return null;
  }

  /// The branch's users that match the search, grouped by hop count, nearest
  /// first. Within a hop they keep the branch's order, which is by name.
  List<_HopSection> _buildSections() {
    final query = _query.text.trim().toLowerCase();
    final byHop = <int, List<NetworkGraphNode>>{};
    for (final user in widget.branch.users) {
      if (query.isNotEmpty &&
          !user.name.toLowerCase().contains(query) &&
          !user.id.toLowerCase().contains(query)) {
        continue;
      }
      byHop.putIfAbsent(math.max(1, user.hop), () => []).add(user);
    }
    final hops = byHop.keys.toList()..sort();
    return [for (final hop in hops) _HopSection(hop, byHop[hop]!)];
  }

  void _onQueryChanged() {
    setState(() => _sections = _buildSections());
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _clearQuery() {
    if (_query.text.isEmpty) return;
    _query.clear();
    _onQueryChanged();
  }

  void _showHop(int hop) {
    _controller.showList();
    _clearQuery();
    // The sections are measured once they are laid out.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final section = _sections
          .where((section) => section.hop >= hop)
          .firstOrNull;
      final sliver = _sectionKeys[section?.hop]?.currentContext
          ?.findRenderObject();
      if (sliver is! RenderSliver) return;
      // What is before a section is exactly how far the list has to scroll
      // for the section to reach the top.
      final target = math.min(
        sliver.constraints.precedingScrollExtent,
        _scroll.position.maxScrollExtent,
      );
      if (MediaQuery.disableAnimationsOf(context)) {
        _scroll.jumpTo(target);
      } else {
        _scroll.animateTo(
          target,
          duration: _scrollDuration,
          curve: Curves.easeInOut,
        );
      }
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labels = MaterialLocalizations.of(context);
    final branch = widget.branch;
    final shown = _shown;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Material(
        color: theme.colorScheme.surface,
        clipBehavior: Clip.antiAlias,
        // The picture shows around the sheet and may have its colour, so the
        // sheet is given an edge.
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          side: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Row(
                children: [
                  if (shown == null)
                    _HeaderButton(
                      icon: Icons.close_rounded,
                      label: labels.closeButtonTooltip,
                      onTap: widget.onClosePressed,
                    )
                  else
                    _HeaderButton(
                      icon: Icons.arrow_back_rounded,
                      label: labels.backButtonTooltip,
                      onTap: _controller.showList,
                    ),
                  // A profile names its own user. The branch's title would
                  // read as that user's.
                  if (shown == null) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        // A neighbour with no visible user has only its id.
                        branch.carrier?.name ?? branch.via,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text('${branch.size}', style: theme.textTheme.bodySmall),
                  ],
                ],
              ),
            ),
            Expanded(
              // The list stays built under a profile, so going back finds
              // its search and its place.
              child: IndexedStack(
                index: shown == null ? 0 : 1,
                sizing: StackFit.expand,
                children: [
                  _buildList(theme),
                  if (shown == null)
                    const SizedBox.shrink()
                  else
                    SingleChildScrollView(
                      // One profile's scroll position is not the next one's.
                      key: ValueKey(shown.id),
                      child: widget.profileBuilder!(context, shown),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildList(ThemeData theme) {
    final searchHeight = theme.platform == TargetPlatform.iOS ? 44.0 : 40.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Inset so its icons line up with the ones of the title row.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: SizedBox(
            height: searchHeight,
            child: TextField(
              controller: _query,
              focusNode: _searchFocus,
              onChanged: (_) => _onQueryChanged(),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: widget.searchHint,
                // All three, or the theme's own border shows on focus.
                border: const UnderlineInputBorder(),
                enabledBorder: UnderlineInputBorder(
                  borderSide: BorderSide(
                    color: theme.colorScheme.outlineVariant,
                  ),
                ),
                focusedBorder: UnderlineInputBorder(
                  borderSide: BorderSide(color: theme.colorScheme.onSurface),
                ),
                suffixIcon: IconButton(
                  onPressed: _clearQuery,
                  splashRadius: 16,
                  icon: const Icon(Icons.clear_rounded),
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: _sections.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      widget.emptyLabel,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                )
              : CustomScrollView(
                  controller: _scroll,
                  slivers: [
                    for (final section in _sections) _section(section),
                    const SliverPadding(padding: EdgeInsets.only(bottom: 8)),
                  ],
                ),
        ),
      ],
    );
  }

  /// A hop's users under a title that stays at the top while they scroll.
  Widget _section(_HopSection section) {
    final users = section.users;
    return SliverMainAxisGroup(
      key: _sectionKeys.putIfAbsent(section.hop, GlobalKey.new),
      slivers: [
        PinnedHeaderSliver(
          child: _SectionHeader(
            title: widget.hopLabel(section.hop),
            count: users.length,
          ),
        ),
        // Every row is as high as the first, so a long list scrolls to any
        // place without building the rows on the way.
        SliverPrototypeExtentList.builder(
          prototypeItem: _UserRow(user: users.first),
          itemCount: users.length,
          itemBuilder: (context, index) {
            final user = users[index];
            return _UserRow(
              user: user,
              onTap: widget.profileBuilder == null
                  ? null
                  : () => _controller.showUser(user),
            );
          },
        ),
      ],
    );
  }
}

/// The button at the start of the title row: close, or back from a profile.
class _HeaderButton extends StatelessWidget {
  const _HeaderButton({required this.icon, required this.label, this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(onTap: onTap, child: Icon(icon)),
  );
}

class _HopSection {
  const _HopSection(this.hop, this.users);

  final int hop;
  final List<NetworkGraphNode> users;
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall;
    // Opaque, so the rows pass under it.
    return ColoredBox(
      color: theme.colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(width: 12),
            Text('$count', style: style),
          ],
        ),
      ),
    );
  }
}

/// A user the way the users list shows one: avatar, name and id.
class _UserRow extends StatelessWidget {
  const _UserRow({required this.user, this.onTap});

  final NetworkGraphNode user;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Row(
          children: [
            QaulAvatar(name: user.name, id: user.id),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    user.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'ID: ${user.id}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.bodySmall?.copyWith(fontSize: 10),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
