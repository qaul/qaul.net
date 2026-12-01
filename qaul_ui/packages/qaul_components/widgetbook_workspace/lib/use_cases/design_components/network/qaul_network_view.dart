import 'package:flutter/material.dart';
import 'package:qaul_components/qaul_components.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

import '../../../support/network_fixtures.dart';
import '../../../support/network_preview.dart';

const _path = 'design_components/network';

bool _animate(BuildContext context) =>
    context.knobs.boolean(label: 'Drift', initialValue: true);

@widgetbook.UseCase(
  name: 'Very big network',
  type: QaulNetworkView,
  path: _path,
)
Widget buildNetworkVeryBigUseCase(BuildContext context) {
  final users = context.knobs.int.slider(
    label: 'Users',
    initialValue: 5000,
    min: 100,
    max: 20000,
    divisions: 199,
  );
  final neighbours = context.knobs.int.slider(
    label: 'Neighbours',
    initialValue: 14,
    min: 1,
    max: 40,
  );
  final seed = context.knobs.int.slider(
    label: 'Seed',
    initialValue: 1,
    min: 1,
    max: 20,
  );
  final graph = networkVeryBig(
    neighbours: neighbours,
    users: users,
    seed: seed,
  );
  return NetworkViewPreview(
    key: ValueKey((users, neighbours, seed)),
    graph: graph,
    animate: _animate(context),
  );
}

@widgetbook.UseCase(
  name: 'Changing network',
  type: QaulNetworkView,
  path: _path,
)
Widget buildNetworkChangingUseCase(BuildContext context) {
  final users = context.knobs.int.slider(
    label: 'Users at the start',
    initialValue: 400,
    min: 20,
    max: 5000,
  );
  final neighbours = context.knobs.int.slider(
    label: 'Neighbours at the start',
    initialValue: 6,
    min: 1,
    max: 12,
  );
  final seconds = context.knobs.int.slider(
    label: 'Seconds between refreshes',
    initialValue: 3,
    min: 1,
    max: 10,
  );
  return NetworkLivePreview(
    neighbours: neighbours,
    users: users,
    interval: Duration(seconds: seconds),
  );
}

@widgetbook.UseCase(
  name: 'Every branch with layers',
  type: QaulNetworkView,
  path: _path,
)
Widget buildNetworkAllLayersUseCase(BuildContext context) {
  return NetworkViewPreview(
    graph: networkAllLayers(),
    animate: _animate(context),
  );
}

@widgetbook.UseCase(name: 'Only me', type: QaulNetworkView, path: _path)
Widget buildNetworkEmptyUseCase(BuildContext context) {
  return NetworkViewPreview(
    graph: const NetworkGraph(me: networkMe),
    animate: _animate(context),
  );
}
