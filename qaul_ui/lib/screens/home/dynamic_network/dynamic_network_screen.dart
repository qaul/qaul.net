import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/legacy.dart';
import 'package:qaul_components/qaul_components.dart'
    show
        HiddenHead,
        NetworkGraphBranch,
        QaulNetworkBranchPanel,
        QaulNetworkBranchSheet,
        QaulNetworkBranchSheetController,
        QaulNetworkView,
        QaulNetworkViewController;
import 'package:qaul_rpc/qaul_rpc.dart';
import 'package:utils/utils.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/providers.dart';
import '../../../stores/stores.dart';
import '../../../widgets/widgets.dart';
import 'models/network_topology.dart';

part 'widgets/network_node_info_bottom_sheet.dart';

part 'widgets/network_type_filter.dart';

part 'widgets/network_user_list_sheet.dart';

/// The network tab.
///
/// It turns the users known to the app into the picture's input, shows the
/// picture with [QaulNetworkView], and lists the selected branch in a sheet
/// over the lower part of it. A user's profile opens in that sheet.
class DynamicNetworkScreen extends ConsumerStatefulWidget {
  const DynamicNetworkScreen({super.key});

  @override
  ConsumerState<DynamicNetworkScreen> createState() =>
      _DynamicNetworkScreenState();
}

class _DynamicNetworkScreenState extends ConsumerState<DynamicNetworkScreen> {
  /// Height of the picture that the branch sheet always leaves showing.
  static const _minPictureHeight = 56.0;

  /// Space kept under the toolbar when it sits at the bottom.
  static const _toolbarGap = 16.0;

  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _selection = QaulNetworkViewController();
  final _branchSheet = QaulNetworkBranchSheetController();

  /// The list of the neighbours that did not fit on the ring, shown in place
  /// of the branch sheet.
  PersistentBottomSheetController? _sheet;

  /// Height of the branch sheet, taken when it opens. It does not follow the
  /// tab's height, which shrinks when the keyboard comes up for the sheet's
  /// own search field.
  double? _branchSheetHeight;

  @override
  void initState() {
    super.initState();
    _selection.addListener(_onSelectionChanged);
  }

  @override
  void dispose() {
    _selection.dispose();
    _branchSheet.dispose();
    super.dispose();
  }

  void _onSelectionChanged() {
    // A sheet belongs to the selection it was opened under.
    _closeSheet();
    _rebuild();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  void _showSheet(WidgetBuilder builder) {
    final scaffold = _scaffoldKey.currentState;
    if (scaffold == null) return;
    _branchSheet.unfocusSearch();
    final controller = scaffold.showBottomSheet(
      builder,
      backgroundColor: Colors.transparent,
    );
    _sheet = controller;
    controller.closed.whenComplete(() {
      if (_sheet != controller) return;
      _sheet = null;
      _rebuild();
    });
    _rebuild();
  }

  void _closeSheet() {
    final sheet = _sheet;
    if (sheet == null) return;
    _sheet = null;
    sheet.close();
    _rebuild();
  }

  void _showHiddenHeads(NetworkTopology topology, List<HiddenHead> heads) {
    _showSheet(
      (_) => _NetworkUserListSheet(
        onClosePressed: _closeSheet,
        entries: [
          for (final head in heads)
            _NetworkListEntry(
              user: topology.user(head.node?.id ?? '')?.user,
              via: head.via,
              trailing: head.usersBehind > 0 ? '+${head.usersBehind}' : null,
              onTap: () {
                // Selecting closes this sheet, brings the branch's carrier
                // onto the ring and lists the branch. Any other head may
                // still not fit on the ring, so show it directly.
                _selection.select(head.via);
                _closeSheet();
                final node = head.node;
                if (node != null && !head.isCarrier) {
                  _branchSheet.showUser(node);
                }
              },
            ),
        ],
      ),
    );
  }

  Widget _buildBranchSheet(
    BuildContext context,
    NetworkTopology topology,
    NetworkGraphBranch branch,
  ) {
    final l10n = AppLocalizations.of(context)!;
    return QaulNetworkBranchSheet(
      branch: branch,
      controller: _branchSheet,
      searchHint: l10n.searchUser,
      hopLabel: (hop) => '${l10n.hopCount}: $hop',
      emptyLabel: l10n.noneAvailableMessage,
      profileBuilder: (context, node) {
        final user = topology.user(node.id);
        if (user == null) return const SizedBox.shrink();
        return _NetworkNodeInfoBottomSheet(user: user.user);
      },
      onClosePressed: () => _selection.select(null),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topology = ref.watch(_networkTopology);
    final onNetworkTab =
        ref.watch(homeScreenControllerProvider) == TabType.network;
    final branch = topology.graph.branch(_selection.selectedVia);
    final sheetDuration = QaulNetworkBranchPanel.durationOf(context);

    return Scaffold(
      key: _scaffoldKey,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final available = constraints.maxHeight;
          if (branch == null) _branchSheetHeight = null;
          final sheetHeight = branch == null
              ? 0.0
              : math.min(
                  _branchSheetHeight ??=
                      available * QaulNetworkBranchPanel.heightShare,
                  math.max(0.0, available - _minPictureHeight),
                );
          return SizedBox.expand(
            child: Stack(
              alignment: Platform.isIOS
                  ? AlignmentDirectional.bottomCenter
                  : AlignmentDirectional.topEnd,
              children: [
                Positioned.fill(
                  child: QaulNetworkView(
                    graph: topology.graph,
                    controller: _selection,
                    animate: onNetworkTab,
                    onNodeTap: (node) {
                      _closeSheet();
                      _branchSheet.showUser(node);
                    },
                    // The branch sheet already lists the users behind a badge.
                    onBadgeTap: (nodes) {
                      _closeSheet();
                      _branchSheet.showHop(
                        nodes.map((node) => node.hop).reduce(math.min),
                      );
                    },
                    onHiddenHeadsTap: (heads) =>
                        _showHiddenHeads(topology, heads),
                    onBackgroundTap: _closeSheet,
                  ),
                ),
                // At the bottom, the toolbar stays above the sheet. With the
                // keyboard up there is no room left for it.
                if (available - sheetHeight >=
                    _toolbarGap + _NetworkTypeFilterToolbar.height)
                  AnimatedPadding(
                    duration: sheetDuration,
                    curve: Curves.easeInOut,
                    padding: EdgeInsets.only(bottom: _toolbarGap + sheetHeight),
                    child: const _NetworkTypeFilterToolbar(),
                  ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: QaulNetworkBranchPanel(
                    branch: branch,
                    height: sheetHeight,
                    // Out of the way while another sheet is showing.
                    hidden: _sheet != null,
                    sheetBuilder: (context, branch) =>
                        _buildBranchSheet(context, topology, branch),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
