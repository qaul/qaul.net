import 'package:flutter/material.dart';
import 'package:qaul_components/qaul_components.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _frame(BuildContext context, List<Widget> children) => Material(
  color: QaulColorSheet(Theme.of(context).brightness).background,
  child: ListView.separated(
    padding: const EdgeInsets.all(20),
    itemCount: children.length,
    separatorBuilder: (_, _) => const SizedBox(height: 30),
    itemBuilder: (_, index) => children[index],
  ),
);

Widget _avatar(String name, {bool online = false}) => QaulAvatarBadge(
  isVisible: online,
  child: QaulAvatar(name: name, id: name),
);

@widgetbook.UseCase(
  name: 'Text messages',
  type: QaulUserListTile,
  path: 'design_components/users',
)
Widget buildUserListTextUseCase(BuildContext context) => _frame(context, [
  QaulUserListTile(
    avatar: _avatar('miär', online: true),
    name: 'miär',
    message:
        'Das isch en Mitteilung wo zum Bispiel gad cho isch aber nonig gläse dänn hät si...',
    date: 'now',
    unreadLabel: '5',
  ),
  QaulUserListTile(
    avatar: _avatar('Name 2', online: true),
    name: 'Name 2',
    message: 'A short message only',
    date: '1m',
    deliveryStatus: QaulUserListDeliveryStatus.delivered,
  ),
  QaulUserListTile(
    avatar: _avatar('name 3'),
    name: 'name 3',
    message:
        'Very long message shortened to two lines meaning I have to type more and more text',
    date: '5d',
    unreadLabel: "7’349",
  ),
  QaulUserListTile(
    avatar: _avatar('Reto Rota'),
    name: 'Reto Rota',
    message:
        'Das isch en Mitteilung wo zum Bispiel gad cho isch aber nonig gläse dänn hät si...',
    date: '29 Sep 2026',
  ),
  const QaulUserListTile(
    avatar: QaulAvatar.group(),
    name: 'Groupname',
    sender: 'GroupuserName',
    message: 'Das isch en Mitteilung cho isch cho und gläse...',
    date: '29 Feb 2026',
    unreadLabel: '1',
  ),
]);

@widgetbook.UseCase(
  name: 'Selected',
  type: QaulUserListTile,
  path: 'design_components/users',
)
Widget buildUserListSelectedUseCase(BuildContext context) => _frame(context, [
  QaulUserListTile(
    avatar: _avatar('Reto Rota'),
    name: 'Reto Rota',
    message:
        'Das isch en Mitteilung wo zum Bispiel gad cho isch aber nonig gläse dänn hät si...',
    date: '29 Sep 2026',
    selected: true,
  ),
]);

@widgetbook.UseCase(
  name: 'Delivery states',
  type: QaulUserListTile,
  path: 'design_components/users',
)
Widget buildUserListDeliveryUseCase(BuildContext context) => _frame(context, [
  for (final status in [
    QaulUserListDeliveryStatus.sending,
    QaulUserListDeliveryStatus.sent,
    QaulUserListDeliveryStatus.delivered,
  ])
    QaulUserListTile(
      avatar: _avatar('Name 2', online: true),
      name: 'Name 2',
      message: 'A short message only',
      date: '1m',
      deliveryStatus: status,
    ),
]);

@widgetbook.UseCase(
  name: 'Long text and counts',
  type: QaulUserListTile,
  path: 'design_components/users',
)
Widget buildUserListOverflowUseCase(BuildContext context) => _frame(context, [
  QaulUserListTile(
    avatar: _avatar('Long name'),
    name: 'A very long user name that does not fit on one line',
    sender: 'A long group sender name',
    message:
        'A long message to demonstrate truncation on the second line without overlapping the timestamp or unread count.',
    date: '29 Sep 2026',
    unreadLabel: "7’349",
  ),
]);
