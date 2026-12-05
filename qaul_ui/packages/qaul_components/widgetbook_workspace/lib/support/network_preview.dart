import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:qaul_components/qaul_components.dart';

import 'network_fixtures.dart';

/// A [QaulNetworkView] with the sheet of its selected branch. A user's
/// profile is a stand-in for the app's, and the badge on the ring opens a
/// list.
class NetworkViewPreview extends StatefulWidget {
  const NetworkViewPreview({
    super.key,
    required this.graph,
    this.animate = true,
  });

  final NetworkGraph graph;

  final bool animate;

  @override
  State<NetworkViewPreview> createState() => _NetworkViewPreviewState();
}

class _NetworkViewPreviewState extends State<NetworkViewPreview> {
  final _selection = QaulNetworkViewController();
  final _branchSheet = QaulNetworkBranchSheetController();

  @override
  void initState() {
    super.initState();
    _selection.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _selection.dispose();
    _branchSheet.dispose();
    super.dispose();
  }

  void _showList(
    String title,
    List<(String name, String detail, String? via)> rows,
  ) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: rows.length,
                itemBuilder: (context, index) {
                  final (name, detail, via) = rows[index];
                  return ListTile(
                    dense: true,
                    title: Text(name),
                    trailing: Text(detail),
                    onTap: via == null
                        ? null
                        : () {
                            Navigator.of(context).pop();
                            _selection.select(via);
                          },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final graph = widget.graph;
    final theme = Theme.of(context);
    final sheet = QaulColorSheet(theme.brightness);
    final branch = graph.branch(_selection.selectedVia);
    final drawn = NetworkLayout.compute(
      graph,
      selectedVia: _selection.selectedVia,
    ).place().where((circle) => circle.node != null).length;

    final caption = [
      '${graph.userCount} users behind ${graph.branches.length} neighbours',
      '$drawn drawn',
      if (_selection.selectedVia != null) 'selected: ${_selection.selectedVia}',
    ].join('  ·  ');

    return Material(
      color: sheet.background,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final sheetHeight = branch == null
              ? 0.0
              : constraints.maxHeight * QaulNetworkBranchPanel.heightShare;
          return Stack(
            children: [
              Positioned.fill(
                child: QaulNetworkView(
                  graph: graph,
                  controller: _selection,
                  animate: widget.animate,
                  onNodeTap: _branchSheet.showUser,
                  // The branch sheet already lists the users behind a badge.
                  onBadgeTap: (nodes) => _branchSheet.showHop(
                    nodes.map((node) => node.hop).reduce(math.min),
                  ),
                  onHiddenHeadsTap: (heads) =>
                      _showList('${heads.length} more neighbours', [
                        for (final head in heads)
                          (
                            head.node?.name ?? 'No visible user (${head.via})',
                            head.usersBehind > 0 ? '+${head.usersBehind}' : '',
                            head.via,
                          ),
                      ]),
                ),
              ),
              Positioned(
                left: 12,
                top: 12,
                right: 12,
                child: IgnorePointer(
                  child: Text(caption, style: theme.textTheme.bodySmall),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: QaulNetworkBranchPanel(
                  branch: branch,
                  height: sheetHeight,
                  sheetBuilder: (context, branch) => QaulNetworkBranchSheet(
                    branch: branch,
                    controller: _branchSheet,
                    searchHint: 'Search user...',
                    hopLabel: (hop) => 'Hop Count: $hop',
                    emptyLabel: 'None available',
                    profileBuilder: (context, node) =>
                        _ProfileStandIn(user: node, via: branch.via),
                    onClosePressed: () => _selection.select(null),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Stands in for the app's profile of a user, which needs the app's data.
class _ProfileStandIn extends StatelessWidget {
  const _ProfileStandIn({required this.user, required this.via});

  final NetworkGraphNode user;
  final String via;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: QaulAvatar(name: user.name, id: user.id),
    title: Text(user.name),
    subtitle: Text('ID: ${user.id}\nHop Count: ${user.hop}\nVia: $via'),
    isThreeLine: true,
  );
}

/// A [NetworkViewPreview] over a network that changes every [interval], the
/// way the app's picture does when it refreshes.
class NetworkLivePreview extends StatefulWidget {
  const NetworkLivePreview({
    super.key,
    this.neighbours = 6,
    this.users = 400,
    this.interval = const Duration(seconds: 3),
  });

  final int neighbours;
  final int users;
  final Duration interval;

  @override
  State<NetworkLivePreview> createState() => _NetworkLivePreviewState();
}

class _NetworkLivePreviewState extends State<NetworkLivePreview> {
  late NetworkSimulation _simulation;
  late NetworkGraph _graph;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(NetworkLivePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.neighbours != widget.neighbours ||
        oldWidget.users != widget.users ||
        oldWidget.interval != widget.interval) {
      _start();
    }
  }

  void _start() {
    _timer?.cancel();
    _simulation = NetworkSimulation(
      neighbours: widget.neighbours,
      users: widget.users,
    );
    _graph = _simulation.graph;
    _timer = Timer.periodic(widget.interval, (_) {
      _simulation.step();
      setState(() => _graph = _simulation.graph);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => NetworkViewPreview(graph: _graph);
}
