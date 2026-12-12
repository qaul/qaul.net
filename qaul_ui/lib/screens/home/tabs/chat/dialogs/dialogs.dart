// ignore_for_file: use_build_context_synchronously
part of '../../tab.dart';

class _CreateNewRoomDialog extends StatelessWidget {
  const _CreateNewRoomDialog();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SearchUserDecorator(
      title: AppLocalizations.of(context)!.newChatTooltip,
      builder: (_, users) {
        return ListView.separated(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: users.length + 1,
          separatorBuilder: (_, _) => const Divider(height: 12.0),
          itemBuilder: (context, i) {
            if (i == 0) {
              return _CreateGroupListItem(
                label: l10n.createNewGroup,
                onTap: () async {
                  final result = await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => _CreateNewGroupDialog()),
                  );
                  Navigator.pop(context, result);
                },
              );
            }
            final usr = users[i - 1];
            return QaulListTile.user(
              usr,
              onTap: () => Navigator.pop(context, usr),
            );
          },
        );
      },
    );
  }
}

class _CreateGroupListItem extends StatelessWidget {
  const _CreateGroupListItem({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: kQaulPageMargin,
          vertical: 8,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Stack(
              alignment: AlignmentDirectional.topStart,
              children: [
                QaulAvatar.groupSmall(),
                const QaulIconInk(
                  Icons.add,
                  size: 12,
                  inkFraction: QaulGlyphInk.addOrClose,
                ),
              ],
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CreateNewGroupDialog extends HookConsumerWidget {
  _CreateNewGroupDialog();

  final _nameKey = GlobalKey<FormFieldState>();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loading = useState(false);
    final nameCtrl = useTextEditingController();

    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: qaulPageAppBar(context, title: l10n.groupInvite),
      body: LoadingDecorator(
        isLoading: loading.value,
        backgroundColor: Colors.black38,
        child: ListView(
          padding: const EdgeInsets.symmetric(
            horizontal: kQaulPageMargin,
            vertical: 8,
          ),
          children: [
            const SizedBox(height: 140, width: double.maxFinite),
            QaulAvatar.groupLarge(),
            const SizedBox(height: 20),
            LayoutBuilder(
              builder: (context, constraints) {
                return SizedBox(
                  width: constraints.constrainWidth(400),
                  child: TextFormField(
                    key: _nameKey,
                    controller: nameCtrl,
                    validator: (val) {
                      if (val == null || val.isEmpty) {
                        return l10n.fieldRequiredErrorMessage;
                      }
                      return null;
                    },
                    decoration: InputDecoration(hintText: l10n.createGroupHint),
                  ),
                );
              },
            ),
            const SizedBox(height: 20),
            QaulButton(
              label: l10n.createButtonHint,
              onPressed: () async {
                if (!_nameKey.currentState!.validate()) return;
                loading.value = true;

                var name = nameCtrl.text;
                await createChatGroup(name, ref);
                if (!context.mounted) return;

                final group = ref
                    .read(chatRoomsProvider)
                    .firstWhereOrNull((g) => g.name == name);
                if (group == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l10n.genericErrorMessage)),
                  );
                  Navigator.pop(context);
                  return;
                }

                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => InviteUsersToGroupDialog(room: group),
                  ),
                );

                if (!context.mounted) return;
                var chatRoom = ref
                    .read(chatRoomsProvider)
                    .firstWhereOrNull((g) => g.name == name);

                Navigator.pop(context, chatRoom);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> createChatGroup(String name, WidgetRef ref) async {
    ref.read(qaulWorkerProvider).createGroup(name);
    for (var i = 0; i < 60; i++) {
      final groups = ref.read(chatRoomsProvider);
      if (groups.where((g) => g.name == name).isNotEmpty) break;

      await ref.read(chatRoomsStoreProvider.notifier).refreshChatRooms();
      await Future.delayed(const Duration(milliseconds: 1000));
    }
  }
}

class InviteUsersToGroupDialog extends StatefulHookConsumerWidget {
  const InviteUsersToGroupDialog({super.key, required this.room});

  final ChatRoom room;

  @override
  ConsumerState<InviteUsersToGroupDialog> createState() =>
      _InviteUsersToGroupDialogState();
}

class _InviteUsersToGroupDialogState
    extends ConsumerState<InviteUsersToGroupDialog> {
  final selected = <User>{};

  /// Space between the floating Invite button and the bottom edge.
  static const _inviteButtonBottom = 8.0;
  final _inviteButtonKey = GlobalKey();

  /// The Invite button's laid-out height, so that the list's last row can
  /// scroll clear of it at any text scale.
  double _inviteButtonHeight = 0;

  void _measureInviteButton() {
    if (!mounted) return;
    final height = _inviteButtonKey.currentContext?.size?.height ?? 0;
    if (height != _inviteButtonHeight) {
      setState(() => _inviteButtonHeight = height);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _measureInviteButton(),
    );
    return SearchUserDecorator(
      title: AppLocalizations.of(context)!.inviteUser,
      builder: (_, users) {
        return SafeArea(
          top: false,
          left: false,
          right: false,
          child: Stack(
            children: [
              ListView.separated(
                padding: EdgeInsets.fromLTRB(
                  0,
                  8,
                  0,
                  _inviteButtonHeight + 2 * _inviteButtonBottom,
                ),
                itemCount: users.length,
                separatorBuilder: (_, _) => const Divider(height: 12.0),
                itemBuilder: (context, i) {
                  final usr = users[i];
                  return QaulListTile.user(
                    usr,
                    onTap: () {
                      if (selected.contains(usr)) {
                        setState(() => selected.remove(usr));
                        return;
                      }
                      setState(() => selected.add(usr));
                    },
                    trailingIcon: Checkbox(
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                      visualDensity: VisualDensity.standard,
                      value: selected.contains(usr),
                      onChanged: (ok) {
                        if (ok ?? false) {
                          setState(() => selected.add(usr));
                          return;
                        }
                        setState(() => selected.remove(usr));
                      },
                    ),
                    // The box, not its tap target, ends on the margin.
                    trailingInkInset: qaulCentredInkInset(
                      slotWidth: kMinInteractiveDimension,
                      inkWidth: Checkbox.width,
                    ),
                  );
                },
              ),
              Positioned.directional(
                textDirection: Directionality.of(context),
                end: kQaulPageMargin,
                bottom: _inviteButtonBottom,
                child: QaulButton(
                  key: _inviteButtonKey,
                  backgroundColor: Theme.of(context).scaffoldBackgroundColor,
                  onPressed: () async {
                    final worker = ref.read(qaulWorkerProvider);
                    for (final user in selected) {
                      worker.inviteUserToGroup(user, widget.room);
                    }
                    Navigator.pop(context);
                  },
                  label: l10n.invite,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _InviteDetailsDialog extends HookConsumerWidget {
  const _InviteDetailsDialog(this.invite);

  final GroupInvite invite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final users = ref.watch(usersStoreProvider);

    final replyInvite = useCallback(({required bool accepted}) {
      final worker = ref.read(qaulWorkerProvider);
      worker.replyToGroupInvite(
        invite.groupDetails.conversationId,
        accepted: accepted,
      );

      Navigator.pop(context);
    }, []);

    final sender = users.firstWhereOrNull((s) => s.id.equals(invite.senderId));

    final l10n = AppLocalizations.of(context)!;
    return QaulDialog(
      title: l10n.groupInvite,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${l10n.groupName}: ${invite.groupDetails.name}'),
          Text('${l10n.createdAt}: ${invite.groupDetails.createdAt}'),
          Text('${l10n.noOfMembers}: ${invite.groupDetails.members.length}'),
          if (sender != null) ...[Text('${l10n.invitedBy}: ${sender.name}')],
        ],
      ),
      button1Label: l10n.accept,
      onButton1Pressed: () => replyInvite(accepted: true),
      button2Label: l10n.decline,
      onButton2Pressed: () => replyInvite(accepted: false),
    );
  }
}
