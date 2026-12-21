import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/motion.dart';
import '../../../../core/widgets/search_field.dart';
import '../../../../core/widgets/shell_header.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../domain/entities/shop_member.dart';
import '../../domain/repositories/shop_repository.dart';

/// Owner's worker management (srs_amendment_roles.md AR-WORK-01..05): invite with a one-time code, choose
/// permissions, turn access off/on, remove. The server enforces owner-only access and every permission.
class ShopMembersScreen extends StatefulWidget {
  const ShopMembersScreen({super.key, required this.repository});

  final ShopRepository repository;

  @override
  State<ShopMembersScreen> createState() => _ShopMembersScreenState();
}

class _ShopMembersScreenState extends State<ShopMembersScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _mobile = TextEditingController();
  final _designation = TextEditingController();
  final _employeeCode = TextEditingController();
  Set<String> _permissions = {...ShopPermission.defaults};
  late Future<List<ShopMember>> _members = widget.repository.members();
  bool _busy = false;
  String? _addError;
  String _query = '';
  MemberStatus? _statusFilter;

  /// Null until the owner picks a tab: a shop that has workers opens on the list, a new one on the form.
  bool? _showList;

  @override
  void initState() {
    super.initState();
    _members.then((members) {
      if (mounted && _showList == null && members.isNotEmpty) {
        setState(() => _showList = true);
      }
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _name.dispose();
    _mobile.dispose();
    _designation.dispose();
    _employeeCode.dispose();
    super.dispose();
  }

  void _reload() => setState(() {
    _members = widget.repository.members();
  });

  static String _errorId(Object error) =>
      error is ApiException ? error.errorId : 'ERR-SEC-005';

  void _snack(String message, {bool error = false}) =>
      showHxToast(context, message, error: error);

  Future<void> _add() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _addError = null;
    });
    final ShopMember member;
    try {
      member = await widget.repository.addMember(
        mobile: _mobile.text,
        fullName: _name.text,
        permissions: _permissions,
        designation: _designation.text.trim().isEmpty
            ? null
            : _designation.text.trim(),
        employeeCode: _employeeCode.text.trim().isEmpty
            ? null
            : _employeeCode.text.trim(),
      );
    } on Exception catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _addError = _errorId(error);
        });
      }
      return;
    }
    if (!mounted) return;
    _name.clear();
    _mobile.clear();
    _designation.clear();
    _employeeCode.clear();
    // Stop the spinner before the code dialog opens over the form.
    setState(() {
      _busy = false;
      _permissions = {...ShopPermission.defaults};
      _showList = true;
    });
    _reload();
    final code = member.inviteCode;
    if (code == null) {
      _snack(AppStrings.of(context).workerAdded);
    } else {
      await _showCode(member.mobile, code);
    }
  }

  Future<void> _showCode(String mobile, String code) {
    final s = AppStrings.of(context);
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text(s.inviteCodeTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SelectableText(
              code,
              style: AppTypography.money(
                Theme.of(context).textTheme.headlineMedium,
              )?.copyWith(letterSpacing: 4, color: AppColors.primaryDark),
            ),
            const SizedBox(height: AppSpacing.m),
            Text(s.inviteCodeMessage(mobile)),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: Text(s.done),
          ),
        ],
      ),
    );
  }

  /// Runs an update; reports failures by error ID, never as success.
  Future<void> _change(Future<ShopMember> Function() action) async {
    final s = AppStrings.of(context);
    try {
      final member = await action();
      if (!mounted) return;
      _reload();
      final code = member.inviteCode;
      if (code != null) {
        await _showCode(member.mobile, code);
      } else {
        _snack(s.workerUpdated);
      }
    } on Exception catch (error) {
      if (mounted) _snack(s.error(_errorId(error)), error: true);
    }
  }

  Future<void> _editPermissions(ShopMember member) async {
    final s = AppStrings.of(context);
    var selected = {...member.permissions};
    final save = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.l),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${s.permissionsLabel} · ${member.fullName}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.m),
                _PermissionPicker(
                  selected: selected,
                  onChanged: (value) => setSheet(() => selected = value),
                ),
                const SizedBox(height: AppSpacing.l),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(s.save),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (save == true) {
      final newlyGrantedSensitive = selected
          .difference(member.permissions)
          .intersection(ShopPermission.sensitive);
      if (newlyGrantedSensitive.isNotEmpty && mounted) {
        final ok = await showConfirmDialog(
          context,
          message: s.isBn
              ? 'সংবেদনশীল অনুমতি (${newlyGrantedSensitive.map(s.permissionLabel).join(', ')}) প্রদান করতে চান?'
              : 'Grant sensitive permissions (${newlyGrantedSensitive.map(s.permissionLabel).join(', ')})?',
          confirmLabel: s.save,
        );
        if (!ok) return;
      }
      await _change(
        () => widget.repository.updateMember(
          member.userId,
          permissions: selected,
        ),
      );
    }
  }

  Future<void> _showActivity(ShopMember member) async {
    final s = AppStrings.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        builder: (context, scroll) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.l,
                0,
                AppSpacing.l,
                AppSpacing.s,
              ),
              child: Text(
                '${member.fullName} · ${s.accountActivity}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Expanded(
              child: FutureBuilder<List<MemberActivity>>(
                future: widget.repository.activity(userId: member.userId),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return StateView(
                      icon: Icons.cloud_off_outlined,
                      message: s.error(_errorId(snapshot.error!)),
                    );
                  }
                  if (!snapshot.hasData) return const StateView.loading();
                  final items = snapshot.data!;
                  if (items.isEmpty) {
                    return StateView(icon: Icons.history, message: s.noResults);
                  }
                  return ListView.separated(
                    controller: scroll,
                    padding: const EdgeInsets.all(AppSpacing.l),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const Divider(),
                    itemBuilder: (context, i) {
                      final item = items[i];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(item.action),
                        subtitle: Text(
                          '${item.entityType} · ${formatDateTime(item.createdAt)}',
                        ),
                      );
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

  Future<void> _remove(ShopMember member) async {
    final s = AppStrings.of(context);
    final ok = await showConfirmDialog(
      context,
      message: s.removeWorkerConfirm(member.fullName),
      confirmLabel: s.remove,
    );
    if (!ok) return;
    try {
      await widget.repository.removeMember(member.userId);
      _reload();
    } on Exception catch (error) {
      if (mounted) _snack(s.error(_errorId(error)), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: HxAppBar(s.workers),
      body: HxPage(
        children: [
          HxSegments<bool>(
            options: [(false, s.addWorker), (true, s.workerList)],
            selected: _showList ?? false,
            onSelected: (value) => setState(() => _showList = value),
          ),
          Hx.gap,
          if (_showList ?? false) ..._list(s) else _addForm(s),
        ],
      ),
    );
  }

  Widget _addForm(AppStrings s) => Form(
    key: _form,
    child: HxCard(
      divided: false,
      padding: const EdgeInsets.all(14),
      children: [
        _IconNote(Icons.person_add_alt, s.workerCodeHint),
        const SizedBox(height: 14),
        HxField(
          child: TextFormField(
            controller: _name,
            decoration: hxInput(
              icon: Icons.person_outline,
              label: s.workerName,
            ),
            validator: (value) => switch (Validators.fullName(value)) {
              null => null,
              final id => s.error(id),
            },
          ),
        ),
        HxField(
          child: TextFormField(
            controller: _mobile,
            decoration: hxInput(icon: Icons.smartphone, label: s.workerMobile),
            keyboardType: TextInputType.phone,
            validator: (value) => switch (Validators.mobile(value)) {
              null => null,
              final id => s.error(id),
            },
          ),
        ),
        HxPair(
          HxField(
            child: TextFormField(
              controller: _designation,
              decoration: hxInput(
                icon: Icons.work_outline,
                label: s.designationOptional,
              ),
            ),
          ),
          HxField(
            child: TextFormField(
              controller: _employeeCode,
              decoration: hxInput(
                icon: Icons.badge_outlined,
                label: s.employeeCodeOptional,
              ),
            ),
          ),
        ),
        _PermissionPicker(
          selected: _permissions,
          onChanged: (value) => setState(() => _permissions = value),
        ),
        const SizedBox(height: 14),
        _IconNote(Icons.lock_outline, s.ownerOnlyNote),
        if (_addError != null) ...[
          Hx.gap,
          HxNotice(tone: HxTone.danger, title: s.error(_addError!)),
        ],
        const SizedBox(height: 14),
        HxButton(
          kind: HxButtonKind.filled,
          height: 54,
          icon: Icons.person_add_alt,
          label: s.addWorker,
          busy: _busy,
          onPressed: _add,
        ),
      ],
    ),
  );

  List<Widget> _list(AppStrings s) => [
    AppSearchField(
      label: s.searchNameOrNumber,
      onChanged: (value) => setState(() => _query = value),
    ),
    Hx.gap,
    HxChipBar(
      chips: [
        for (final (status, label) in [
          (null, s.allStatuses),
          (MemberStatus.active, s.active),
          (MemberStatus.invited, s.invitedStatus),
          (MemberStatus.inactive, s.accessOff),
        ])
          HxChip(
            label: label,
            selected: _statusFilter == status,
            onTap: () => setState(() => _statusFilter = status),
          ),
      ],
    ),
    Hx.gap,
    FutureBuilder<List<ShopMember>>(
      future: _members,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return SizedBox(
            height: 260,
            child: StateView(
              icon: Icons.cloud_off_outlined,
              message: s.error(_errorId(snapshot.error!)),
              actionLabel: s.retry,
              onAction: _reload,
            ),
          );
        }
        if (!snapshot.hasData) {
          return const SizedBox(height: 260, child: StateView.loading());
        }
        if (snapshot.data!.isEmpty) {
          return HxEmpty(
            art: 'empty_workers',
            title: s.noWorkers,
            actionLabel: s.addWorker,
            onAction: () => setState(() => _showList = false),
          );
        }
        final q = _query.trim().toLowerCase();
        final members = snapshot.data!.where((m) {
          if (_statusFilter != null && m.status != _statusFilter) {
            return false;
          }
          if (q.isEmpty) return true;
          return m.fullName.toLowerCase().contains(q) ||
              m.mobile.contains(q) ||
              (m.designation ?? '').toLowerCase().contains(q) ||
              (m.employeeCode ?? '').toLowerCase().contains(q);
        }).toList();
        if (members.isEmpty) {
          return SizedBox(
            height: 260,
            child: StateView(
              icon: Icons.badge_outlined,
              message: s.noMatchingWorkers,
            ),
          );
        }
        return Column(
          spacing: 12,
          children: [
            for (final (i, member) in members.indexed)
              FadeSlideIn(
                index: i,
                child: _MemberCard(
                  member: member,
                  onSelected: (action) => switch (action) {
                    _MemberAction.permissions => _editPermissions(member),
                    _MemberAction.activity => _showActivity(member),
                    _MemberAction.toggle => _change(
                      () => widget.repository.updateMember(
                        member.userId,
                        active: member.status != MemberStatus.active,
                      ),
                    ),
                    _MemberAction.newCode => _change(
                      () => widget.repository.renewInvite(member.userId),
                    ),
                    _MemberAction.remove => _remove(member),
                  },
                ),
              ),
          ],
        );
      },
    ),
  ];
}

/// Tinted line with an icon: how joining works, what stays with the owner.
class _IconNote extends StatelessWidget {
  const _IconNote(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => HxSurface(
    color: AppColors.primaryLight,
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Icon(icon, size: 28, color: AppColors.primary),
          const HxRule(color: Color(0xFFC9BDEB)),
          Expanded(
            child: Text(
              text,
              style: Hx.body.copyWith(fontSize: 14, color: AppColors.text),
            ),
          ),
        ],
      ),
    ),
  );
}

enum _MemberAction { permissions, activity, toggle, newCode, remove }

class _MemberCard extends StatelessWidget {
  const _MemberCard({required this.member, required this.onSelected});

  final ShopMember member;
  final ValueChanged<_MemberAction> onSelected;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final (statusLabel, statusColor) = switch (member.status) {
      MemberStatus.active => (s.active, AppColors.success),
      MemberStatus.invited => (s.invitedStatus, AppColors.info),
      MemberStatus.inactive => (s.accessOff, AppColors.textMuted),
    };
    final permissions = [
      for (final p in ShopPermission.all)
        if (member.permissions.contains(p) &&
            !ShopPermission.notToggled.contains(p))
          s.permissionLabel(p),
    ];
    return HxCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            HxAvatar(member.fullName, size: 46),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        member.fullName,
                        style: Hx.section.copyWith(fontSize: 17),
                      ),
                      StatusPill(label: statusLabel, color: statusColor),
                    ],
                  ),
                  Text(
                    [
                      [
                        member.mobile,
                        if (member.designation?.isNotEmpty ?? false)
                          member.designation!,
                        if (member.employeeCode?.isNotEmpty ?? false)
                          member.employeeCode!,
                      ].join(' · '),
                      permissions.isEmpty ? '—' : permissions.join(', '),
                      if (member.lastActiveAt != null)
                        '${s.lastLogin}: ${formatDateTime(member.lastActiveAt!)}',
                    ].join('\n'),
                    style: Hx.body,
                  ),
                ],
              ),
            ),
            PopupMenuButton<_MemberAction>(
              tooltip: s.moreActions,
              onSelected: onSelected,
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: _MemberAction.permissions,
                  child: Text(s.editPermissions),
                ),
                PopupMenuItem(
                  value: _MemberAction.activity,
                  child: Text(s.accountActivity),
                ),
                if (member.status == MemberStatus.invited)
                  PopupMenuItem(
                    value: _MemberAction.newCode,
                    child: Text(s.newInviteCode),
                  )
                else
                  PopupMenuItem(
                    value: _MemberAction.toggle,
                    child: Text(
                      member.status == MemberStatus.active
                          ? s.turnOffAccess
                          : s.turnOnAccess,
                    ),
                  ),
                PopupMenuItem(
                  value: _MemberAction.remove,
                  child: Text(s.remove),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

/// Role list that fills in the permissions, and a tick box for each one.
class _PermissionPicker extends StatelessWidget {
  const _PermissionPicker({required this.selected, required this.onChanged});

  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    // A role is only a starting set; any other combination reads "নিজের মতো".
    final role = ShopPermission.templates.entries
        .where((entry) => setEquals(entry.value.toSet(), selected))
        .firstOrNull
        ?.key;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<PermissionTemplate>(
          key: ValueKey(role),
          isExpanded: true,
          initialValue: role,
          hint: Text(s.templateLabel(null)),
          // Dropdown text ignores the surrounding style, so keep the theme's Bangla font.
          style: Theme.of(context).textTheme.titleMedium!.merge(Hx.section),
          decoration: hxInput(
            icon: Icons.verified_user_outlined,
            iconColor: AppColors.primary,
            label: s.workerRole,
          ).copyWith(floatingLabelBehavior: FloatingLabelBehavior.always),
          items: [
            for (final template in ShopPermission.templates.keys)
              DropdownMenuItem(
                value: template,
                child: Text(s.templateLabel(template)),
              ),
          ],
          onChanged: (template) {
            if (template != null) {
              onChanged({...ShopPermission.templates[template]!});
            }
          },
        ),
        const SizedBox(height: 14),
        Text(s.permissionsLabel, style: Hx.section.copyWith(fontSize: 17)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in ShopPermission.all)
              if (!ShopPermission.notToggled.contains(p))
                FilterChip(
                  showCheckmark: false,
                  avatar: Icon(
                    selected.contains(p)
                        ? Icons.check_box
                        : Icons.check_box_outline_blank,
                    size: 22,
                    color: AppColors.primary,
                  ),
                  label: Text(s.permissionLabel(p)),
                  backgroundColor: AppColors.surface,
                  selectedColor: const Color(0xFFDFD0FF),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: AppColors.outline),
                  ),
                  selected: selected.contains(p),
                  onSelected: (on) => onChanged(
                    on ? {...selected, p} : ({...selected}..remove(p)),
                  ),
                ),
          ],
        ),
      ],
    );
  }
}
