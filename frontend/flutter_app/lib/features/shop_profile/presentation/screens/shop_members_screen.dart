import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../../core/widgets/filter_pill_bar.dart';
import '../../../../core/widgets/motion.dart';
import '../../../../core/widgets/responsive.dart';
import '../../../../core/widgets/search_field.dart';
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

  void _snack(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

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
      if (mounted) _snack(s.error(_errorId(error)));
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
                _PermissionChips(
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
                    return StateView(
                      icon: Icons.history,
                      message: s.noResults,
                    );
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
      if (mounted) _snack(s.error(_errorId(error)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.workers)),
      body: ResponsiveContent(
        maxWidth: 640,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.l),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.l),
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        s.workerHelp,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: AppSpacing.l),
                      AppTextField(label: s.workerName, controller: _name),
                      AppTextField(
                        label: s.workerMobile,
                        controller: _mobile,
                        keyboardType: TextInputType.phone,
                        validator: Validators.mobile,
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: AppTextField(
                              label: s.isBn
                                  ? 'পদবি (ঐচ্ছিক)'
                                  : 'Designation (optional)',
                              controller: _designation,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.m),
                          Expanded(
                            child: AppTextField(
                              label: s.isBn
                                  ? 'কর্মী আইডি (ঐচ্ছিক)'
                                  : 'Employee ID (optional)',
                              controller: _employeeCode,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        s.permissionsLabel,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: AppSpacing.s),
                      _PermissionChips(
                        selected: _permissions,
                        onChanged: (value) =>
                            setState(() => _permissions = value),
                      ),
                      const SizedBox(height: AppSpacing.m),
                      if (_addError != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.m),
                          child: Text(
                            s.error(_addError!),
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      AppButton(
                        label: s.addWorker,
                        busy: _busy,
                        onPressed: _add,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SectionHeader(s.workers),
            AppSearchField(
              onChanged: (value) => setState(() => _query = value),
            ),
            const SizedBox(height: AppSpacing.s),
            FilterPillBar<MemberStatus?>(
              selected: _statusFilter,
              onSelected: (v) => setState(() => _statusFilter = v),
              options: [
                FilterPillOption(value: null, label: s.allNotifications),
                FilterPillOption(value: MemberStatus.active, label: s.active),
                FilterPillOption(
                  value: MemberStatus.invited,
                  label: s.invitedStatus,
                ),
                FilterPillOption(
                  value: MemberStatus.inactive,
                  label: s.accessOff,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s),
            FutureBuilder<List<ShopMember>>(
              future: _members,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return StateView(
                    icon: Icons.cloud_off_outlined,
                    message: s.error(_errorId(snapshot.error!)),
                    actionLabel: s.retry,
                    onAction: _reload,
                  );
                }
                if (!snapshot.hasData) return const StateView.loading();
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
                  return StateView(
                    icon: Icons.badge_outlined,
                    message: s.noWorkers,
                  );
                }
                return Column(
                  children: [
                    for (final (i, member) in members.indexed)
                      FadeSlideIn(
                        index: i,
                        child: _MemberCard(
                          member: member,
                          onSelected: (action) => switch (action) {
                            _MemberAction.permissions => _editPermissions(
                              member,
                            ),
                            _MemberAction.activity => _showActivity(member),
                            _MemberAction.toggle => _change(
                              () => widget.repository.updateMember(
                                member.userId,
                                active: member.status != MemberStatus.active,
                              ),
                            ),
                            _MemberAction.newCode => _change(
                              () =>
                                  widget.repository.renewInvite(member.userId),
                            ),
                            _MemberAction.remove => _remove(member),
                          },
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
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
        if (member.permissions.contains(p)) s.permissionLabel(p),
    ];
    return Card(
      child: ListTile(
        leading: const Icon(Icons.badge_outlined),
        title: Row(
          children: [
            Flexible(
              child: Text(member.fullName, overflow: TextOverflow.ellipsis),
            ),
            const SizedBox(width: AppSpacing.s),
            StatusPill(label: statusLabel, color: statusColor),
          ],
        ),
        subtitle: Text(
          [
            [
              member.mobile,
              if (member.designation != null && member.designation!.isNotEmpty)
                member.designation!,
              if (member.employeeCode != null &&
                  member.employeeCode!.isNotEmpty)
                member.employeeCode!,
            ].join(' · '),
            permissions.isEmpty ? '—' : permissions.join(', '),
            if (member.lastActiveAt != null)
              '${s.lastLogin}: ${formatDateTime(member.lastActiveAt!)}',
          ].join('\n'),
        ),
        isThreeLine: true,
        trailing: PopupMenuButton<_MemberAction>(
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
            PopupMenuItem(value: _MemberAction.remove, child: Text(s.remove)),
          ],
        ),
      ),
    );
  }
}

class _PermissionChips extends StatelessWidget {
  const _PermissionChips({required this.selected, required this.onChanged});

  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpacing.s,
          runSpacing: AppSpacing.s,
          children: [
            for (final entry in ShopPermission.templates.entries)
              ActionChip(
                label: Text(_templateLabel(s, entry.key)),
                onPressed: () => onChanged({...entry.value}),
              ),
            ActionChip(
              label: Text(s.isBn ? 'ডিফল্ট' : 'Reset defaults'),
              onPressed: () => onChanged({...ShopPermission.defaults}),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.m),
        Wrap(
          spacing: AppSpacing.s,
          runSpacing: AppSpacing.s,
          children: [
            for (final p in ShopPermission.all)
              FilterChip(
                label: Text(s.permissionLabel(p)),
                selected: selected.contains(p),
                onSelected: (on) =>
                    onChanged(on ? {...selected, p} : ({...selected}..remove(p))),
              ),
          ],
        ),
      ],
    );
  }

  static String _templateLabel(AppStrings s, PermissionTemplate template) =>
      switch (template) {
        PermissionTemplate.cashier => s.isBn ? 'ক্যাশিয়ার' : 'Cashier',
        PermissionTemplate.salesAssistant =>
          s.isBn ? 'বিক্রয় সহকারী' : 'Sales Assistant',
        PermissionTemplate.inventoryAssistant =>
          s.isBn ? 'মজুদ সহকারী' : 'Inventory Assistant',
        PermissionTemplate.accountant => s.isBn ? 'হিসাবরক্ষক' : 'Accountant',
      };
}
