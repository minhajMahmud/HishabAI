import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/adaptive_navigation.dart';
import '../../../core/widgets/bar_chart.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/responsive.dart';
import '../../../core/widgets/stat_card.dart';
import '../../../core/widgets/state_view.dart';
import '../../authentication/domain/entities/app_user.dart';
import '../../shop_profile/domain/entities/shop.dart';
import '../data/admin_repository.dart';

/// Admin Portal (srs_amendment_roles.md AR-ADM-01..06): its own navigation, separate from shop portals.
/// Platform accounts and shop profiles only; the server (CurrentAdmin) authorizes every call.
class AdminShell extends StatefulWidget {
  const AdminShell({
    super.key,
    required this.user,
    required this.repository,
    required this.locale,
    required this.onLogout,
  });

  final AppUser user;
  final AdminRepository repository;
  final ValueNotifier<Locale> locale;
  final Future<void> Function() onLogout;

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  int _index = 0;

  /// Filters for the list opened from an overview figure; the navigation opens lists unfiltered.
  AdminQuery _filter = const AdminQuery();

  void _open(int index, [AdminQuery filter = const AdminQuery()]) =>
      setState(() {
        _index = index;
        _filter = filter;
      });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final logout = IconButton(
      tooltip: s.logout,
      icon: const Icon(Icons.logout),
      onPressed: widget.onLogout,
    );
    final sections = [
      (Icons.space_dashboard_outlined, Icons.space_dashboard, s.overview),
      (Icons.people_outline, Icons.people, s.users),
      (Icons.storefront_outlined, Icons.storefront, s.shops),
      (Icons.history_outlined, Icons.history, s.auditLog),
      (Icons.monitor_heart_outlined, Icons.monitor_heart, s.system),
    ];
    return AdaptiveNavigationScaffold(
      selectedIndex: _index,
      onSelected: _open,
      brandIcon: Icons.admin_panel_settings_outlined,
      brandLabel: '${s.appTitle} · ${s.adminPortal}',
      destinations: [
        for (final (icon, selected, label) in sections)
          NavDestination(icon: icon, selectedIcon: selected, label: label),
      ],
      body: KeyedSubtree(
        key: ValueKey(_index),
        child: Scaffold(
          appBar: AppBar(title: Text(sections[_index].$3), actions: [logout]),
          body: switch (_index) {
            0 => _Overview(
              repository: widget.repository,
              onUsers: (filter) => _open(1, filter),
              onShops: (filter) => _open(2, filter),
            ),
            1 => _Users(repository: widget.repository, initial: _filter),
            2 => _Shops(repository: widget.repository, initial: _filter),
            3 => _Audit(repository: widget.repository),
            _ => _System(repository: widget.repository),
          },
        ),
      ),
    );
  }
}

String _errorId(Object? error) =>
    error is ApiException ? error.errorId : 'ERR-SEC-005';

/// Loading / error-with-retry / data, for one future.
class _Loader<T> extends StatefulWidget {
  const _Loader({required this.load, required this.builder, super.key});

  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data, VoidCallback reload)
  builder;

  @override
  State<_Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<_Loader<T>> {
  late Future<T> _future = widget.load();

  void _reload() => setState(() {
    _future = widget.load();
  });

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: _future,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return StateView(
          icon: Icons.cloud_off_outlined,
          message: AppStrings.of(context).error(_errorId(snapshot.error)),
          actionLabel: AppStrings.of(context).retry,
          onAction: _reload,
        );
      }
      if (!snapshot.hasData) return const StateView.loading();
      return widget.builder(context, snapshot.data as T, _reload);
    },
  );
}

class _Overview extends StatelessWidget {
  const _Overview({
    required this.repository,
    required this.onUsers,
    required this.onShops,
  });

  final AdminRepository repository;
  final ValueChanged<AdminQuery> onUsers;
  final ValueChanged<AdminQuery> onShops;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return _Loader<AdminSummary>(
      load: repository.summary,
      builder: (context, d, reload) {
        void users([AdminQuery q = const AdminQuery()]) => onUsers(q);
        void shops([AdminQuery q = const AdminQuery()]) => onShops(q);
        final now = DateTime.now();
        final cards = [
          (s.totalUsers, d.usersTotal, Icons.people_outline, users),
          (
            s.activeUsers,
            d.usersActive,
            Icons.verified_user_outlined,
            () => users(const AdminQuery(active: true)),
          ),
          (
            s.suspendedUsers,
            d.usersInactive,
            Icons.block_outlined,
            () => users(const AdminQuery(active: false)),
          ),
          (
            s.shopOwners,
            d.owners,
            Icons.storefront_outlined,
            () => users(const AdminQuery(kind: 'owner')),
          ),
          (
            s.workers,
            d.workers,
            Icons.badge_outlined,
            () => users(const AdminQuery(kind: 'worker')),
          ),
          (
            s.customersLabel,
            d.customers,
            Icons.person_outline,
            () => users(const AdminQuery(kind: 'customer')),
          ),
          (
            s.totalShops,
            d.shopsTotal,
            Icons.store_mall_directory_outlined,
            shops,
          ),
          (
            s.suspendedShops,
            d.shopsSuspended,
            Icons.storefront,
            () => shops(const AdminQuery(active: false)),
          ),
          (
            s.newMerchants30d,
            d.newOwners30d,
            Icons.fiber_new_outlined,
            () => users(
              AdminQuery(
                kind: 'owner',
                // The server filters by UTC day.
                from: DateUtils.dateOnly(
                  now.toUtc().subtract(const Duration(days: 30)),
                ),
                to: DateUtils.dateOnly(now),
              ),
            ),
          ),
        ];
        return RefreshIndicator(
          onRefresh: () async => reload(),
          child: ResponsiveContent(
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.l),
              children: [
                GridView(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 240,
                    mainAxisExtent: 116,
                    mainAxisSpacing: AppSpacing.s,
                    crossAxisSpacing: AppSpacing.s,
                  ),
                  children: [
                    for (final (i, (label, value, icon, onTap))
                        in cards.indexed)
                      FadeSlideIn(
                        index: i,
                        child: StatCard(
                          label: label,
                          value: '$value',
                          icon: icon,
                          onTap: onTap,
                        ),
                      ),
                  ],
                ),
                for (final (title, months) in [
                  (s.shopRegistrations, d.shopsByMonth),
                  (s.userRegistrations, d.usersByMonth),
                ])
                  if (months.isNotEmpty) ...[
                    SectionHeader(title),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.l),
                        child: BarChart(
                          values: [for (final (_, c) in months) c],
                          labels: [for (final (m, _) in months) m.substring(5)],
                          semanticSummary:
                              '$title: ${months.map((e) => '${e.$1} ${e.$2}').join(', ')}',
                        ),
                      ),
                    ),
                  ],
                const SizedBox(height: AppSpacing.m),
                Text(
                  s.adminNoFinanceNote,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: AppColors.textMuted),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Asks for the required reason; null when cancelled.
Future<String?> _askReason(BuildContext context, String action) {
  final s = AppStrings.of(context);
  // No controller: the dialog's exit animation outlives showDialog's future, so disposing one there crashes.
  var reason = '';
  final form = GlobalKey<FormState>();
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(action),
      content: Form(
        key: form,
        child: TextFormField(
          autofocus: true,
          onChanged: (v) => reason = v,
          maxLength: 500,
          decoration: InputDecoration(labelText: s.reasonLabel),
          validator: (v) => (v ?? '').trim().isEmpty ? s.reasonRequired : null,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        FilledButton(
          onPressed: () {
            if (form.currentState!.validate()) {
              Navigator.pop(context, reason.trim());
            }
          },
          child: Text(action),
        ),
      ],
    ),
  );
}

/// Suspend / reactivate with a reason; failures are shown by error ID, never as success.
Future<void> _changeStatus(
  BuildContext context, {
  required bool active,
  required Future<void> Function(String reason) apply,
  required VoidCallback onDone,
}) async {
  final s = AppStrings.of(context);
  final reason = await _askReason(context, active ? s.reactivate : s.suspend);
  if (reason == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await apply(reason);
    onDone();
    messenger.showSnackBar(SnackBar(content: Text(s.workerUpdated)));
  } on Exception catch (error) {
    messenger.showSnackBar(SnackBar(content: Text(s.error(_errorId(error)))));
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final color = active ? AppColors.success : AppColors.due;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.s),
      ),
      child: Text(
        active ? s.active : s.statusSuspended,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
      ),
    );
  }
}

/// Search box, type / status / registration-date filters and server-side paging above a reloadable list.
class _SearchList<T> extends StatefulWidget {
  const _SearchList({
    required this.hint,
    required this.load,
    required this.itemBuilder,
    required this.initial,
    this.filters = const [],
  });

  final String hint;
  final Future<List<T>> Function(AdminQuery query) load;
  final Widget Function(BuildContext context, T item, VoidCallback reload)
  itemBuilder;

  /// Filters selected when the list opens.
  final AdminQuery initial;

  /// (value, label) for AdminQuery.kind; the first chip clears it.
  final List<(String?, String)> filters;

  @override
  State<_SearchList<T>> createState() => _SearchListState<T>();
}

class _SearchListState<T> extends State<_SearchList<T>> {
  final _text = TextEditingController();
  late String? _kind = widget.initial.kind;
  late bool? _active = widget.initial.active;
  late DateTimeRange? _range = switch (widget.initial) {
    AdminQuery(:final from?, :final to?) => DateTimeRange(start: from, end: to),
    _ => null,
  };
  int _offset = 0;
  int _generation = 0;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// Applies a filter change and goes back to the first page.
  void _apply([VoidCallback? change]) => setState(() {
    change?.call();
    _offset = 0;
    _generation++;
  });

  void _page(int offset) => setState(() {
    _offset = offset;
    _generation++;
  });

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now,
      initialDateRange: _range,
    );
    if (range != null) _apply(() => _range = range);
  }

  Widget _chip(String label, bool selected, VoidCallback onSelected) => Padding(
    padding: const EdgeInsets.only(right: AppSpacing.s),
    child: ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final range = _range;
    return ResponsiveContent(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.l,
              AppSpacing.l,
              AppSpacing.l,
              AppSpacing.s,
            ),
            child: TextField(
              controller: _text,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _apply(),
              decoration: InputDecoration(
                hintText: widget.hint,
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  tooltip: s.search,
                  icon: const Icon(Icons.arrow_forward),
                  onPressed: _apply,
                ),
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
            child: Row(
              children: [
                for (final (value, label) in widget.filters)
                  _chip(
                    label,
                    _kind == value,
                    () => _apply(() => _kind = value),
                  ),
                if (widget.filters.isNotEmpty)
                  const SizedBox(width: AppSpacing.m),
                for (final (value, label) in [
                  (null, s.allStatuses),
                  (true, s.active),
                  (false, s.statusSuspended),
                ])
                  _chip(
                    label,
                    _active == value,
                    () => _apply(() => _active = value),
                  ),
                const SizedBox(width: AppSpacing.m),
                InputChip(
                  avatar: const Icon(Icons.date_range, size: 18),
                  label: Text(
                    range == null
                        ? s.dateRange
                        : '${formatDate(range.start)} – ${formatDate(range.end)}',
                  ),
                  selected: range != null,
                  onPressed: _pickRange,
                  onDeleted: range == null
                      ? null
                      : () => _apply(() => _range = null),
                  deleteButtonTooltipMessage: s.clear,
                ),
              ],
            ),
          ),
          Expanded(
            child: _Loader<List<T>>(
              key: ValueKey(_generation),
              load: () => widget.load(
                AdminQuery(
                  text: _text.text,
                  kind: _kind,
                  active: _active,
                  from: range?.start,
                  to: range?.end,
                  offset: _offset,
                ),
              ),
              builder: (context, items, reload) => Column(
                children: [
                  Expanded(
                    child: items.isEmpty
                        ? StateView(
                            icon: Icons.search_off,
                            message: s.noResults,
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(AppSpacing.l),
                            itemCount: items.length,
                            itemBuilder: (context, i) => FadeSlideIn(
                              index: i,
                              child: widget.itemBuilder(
                                context,
                                items[i],
                                reload,
                              ),
                            ),
                          ),
                  ),
                  _Pager(offset: _offset, count: items.length, onPage: _page),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Previous / next for an offset-paged list; "next" only when the last page came back full.
class _Pager extends StatelessWidget {
  const _Pager({
    required this.offset,
    required this.count,
    required this.onPage,
  });

  final int offset;
  final int count;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    if (offset == 0 && count < adminPageSize) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.l,
        vertical: AppSpacing.s,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          TextButton.icon(
            onPressed: offset == 0
                ? null
                : () => onPage((offset - adminPageSize).clamp(0, offset)),
            icon: const Icon(Icons.chevron_left),
            label: Text(s.previousPage),
          ),
          Text(s.pageNumber(offset ~/ adminPageSize + 1)),
          TextButton.icon(
            onPressed: count < adminPageSize
                ? null
                : () => onPage(offset + adminPageSize),
            icon: const Icon(Icons.chevron_right),
            label: Text(s.next),
          ),
        ],
      ),
    );
  }
}

class _Users extends StatelessWidget {
  const _Users({required this.repository, required this.initial});

  final AdminRepository repository;
  final AdminQuery initial;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return _SearchList<AdminUser>(
      hint: s.searchUsers,
      load: repository.users,
      initial: initial,
      filters: [
        (null, s.allRoles),
        for (final role in const ['owner', 'worker', 'customer', 'admin'])
          (role, s.roleLabel(role)),
      ],
      itemBuilder: (context, user, reload) => Card(
        child: ListTile(
          leading: const Icon(Icons.person_outline),
          title: Row(
            children: [
              Flexible(
                child: Text(user.fullName, overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(width: AppSpacing.s),
              _StatusPill(active: user.isActive),
            ],
          ),
          subtitle: Text(
            [user.mobile, s.roleLabel(user.role), ?user.shopName].join(' · '),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _openUser(context, user, reload),
        ),
      ),
    );
  }

  void _openUser(BuildContext context, AdminUser user, VoidCallback reload) {
    final s = AppStrings.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        builder: (context, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.all(AppSpacing.l),
          children: [
            Text(user.fullName, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: AppSpacing.s),
            _Fact(s.mobile, user.mobile),
            if (user.email != null) _Fact('Email', user.email!),
            _Fact(s.accountType, s.roleLabel(user.role)),
            if (user.shopName != null)
              _Fact(
                s.shops,
                '${user.shopName} (${s.roleLabel(user.shopRole ?? '')})',
              ),
            _Fact(s.registeredOn, formatDate(user.createdAt)),
            _Fact(
              s.lastLogin,
              user.lastLoginAt == null
                  ? '—'
                  : formatDateTime(user.lastLoginAt!),
            ),
            const SizedBox(height: AppSpacing.m),
            // Admin accounts are managed through server provisioning only (ERR-ADMIN-001).
            if (user.role != 'admin')
              FilledButton.tonal(
                onPressed: () => _changeStatus(
                  sheet,
                  active: !user.isActive,
                  apply: (reason) =>
                      repository.setUserActive(user.id, !user.isActive, reason),
                  onDone: () {
                    Navigator.pop(sheet);
                    reload();
                  },
                ),
                child: Text(user.isActive ? s.suspend : s.reactivate),
              ),
            SectionHeader(s.accountActivity),
            SizedBox(
              height: 320,
              child: _Loader<List<AdminAuditEntry>>(
                load: () => repository.userActivity(user.id),
                builder: (context, items, _) => _AuditList(items: items),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Shops extends StatelessWidget {
  const _Shops({required this.repository, required this.initial});

  final AdminRepository repository;
  final AdminQuery initial;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return _SearchList<AdminShop>(
      hint: s.searchShops,
      load: repository.shops,
      initial: initial,
      filters: [
        (null, s.allRoles),
        for (final type in Shop.businessTypes)
          (type, s.businessTypeLabel(type)),
      ],
      itemBuilder: (context, shop, reload) => Card(
        child: ExpansionTile(
          leading: const Icon(Icons.storefront_outlined),
          title: Row(
            children: [
              Flexible(
                child: Text(shop.shopName, overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(width: AppSpacing.s),
              _StatusPill(active: shop.isActive),
            ],
          ),
          subtitle: Text('${shop.ownerName} · ${shop.ownerMobile}'),
          childrenPadding: const EdgeInsets.fromLTRB(
            AppSpacing.l,
            0,
            AppSpacing.l,
            AppSpacing.l,
          ),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Fact(s.businessTypeLabel(shop.businessType), shop.address),
            _Fact(s.mobile, shop.mobile),
            _Fact(s.workerCount, '${shop.workerCount}'),
            _Fact(s.registeredOn, formatDate(shop.createdAt)),
            const SizedBox(height: AppSpacing.s),
            FilledButton.tonal(
              onPressed: () => _changeStatus(
                context,
                active: !shop.isActive,
                apply: (reason) =>
                    repository.setShopActive(shop.id, !shop.isActive, reason),
                onDone: reload,
              ),
              child: Text(shop.isActive ? s.suspend : s.reactivate),
            ),
            SectionHeader(s.shopActivity),
            SizedBox(
              height: 240,
              child: _Loader<List<AdminAuditEntry>>(
                load: () => repository.shopActivity(shop.id),
                builder: (context, items, _) => _AuditList(items: items),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Audit extends StatefulWidget {
  const _Audit({required this.repository});

  final AdminRepository repository;

  @override
  State<_Audit> createState() => _AuditState();
}

class _AuditState extends State<_Audit> {
  int _offset = 0;

  @override
  Widget build(BuildContext context) => _Loader<List<AdminAuditEntry>>(
    key: ValueKey(_offset),
    load: () => widget.repository.auditLog(offset: _offset),
    builder: (context, items, reload) => ResponsiveContent(
      child: Column(
        children: [
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async => reload(),
              child: _AuditList(items: items),
            ),
          ),
          _Pager(
            offset: _offset,
            count: items.length,
            onPage: (offset) => setState(() => _offset = offset),
          ),
        ],
      ),
    ),
  );
}

class _AuditList extends StatelessWidget {
  const _AuditList({required this.items});

  final List<AdminAuditEntry> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return StateView(
        icon: Icons.history,
        message: AppStrings.of(context).noResults,
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.l),
      itemCount: items.length,
      separatorBuilder: (_, _) => const Divider(),
      itemBuilder: (context, i) {
        final e = items[i];
        return ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(e.action),
          subtitle: Text(
            [
              formatDateTime(e.createdAt),
              ?e.actorName,
              if (e.entityType != null)
                '${e.entityType} ${e.entityId == null ? '' : e.entityId!.substring(0, e.entityId!.length.clamp(0, 8))}'
                    .trim(),
              ?e.reason,
            ].join(' · '),
          ),
        );
      },
    );
  }
}

/// Live service checks from the server; nothing is shown as healthy without one.
class _System extends StatelessWidget {
  const _System({required this.repository});

  final AdminRepository repository;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return _Loader<PlatformHealth>(
      load: repository.health,
      builder: (context, h, reload) => RefreshIndicator(
        onRefresh: () async => reload(),
        child: ResponsiveContent(
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.l),
            children: [
              Text(
                s.checkedAt(formatDateTime(h.checkedAt)),
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: AppColors.textMuted),
              ),
              const SizedBox(height: AppSpacing.s),
              for (final service in h.services)
                Card(
                  child: ListTile(
                    leading: Icon(
                      service.healthy
                          ? Icons.check_circle_outline
                          : Icons.error_outline,
                      color: service.healthy
                          ? AppColors.success
                          : AppColors.due,
                    ),
                    title: Text(s.serviceName(service.name)),
                    subtitle: Text(
                      [
                        s.healthStatus(service.status),
                        ?service.detail,
                        if (service.lastSuccessAt != null)
                          s.lastSuccess(formatDateTime(service.lastSuccessAt!)),
                      ].join(' · '),
                    ),
                  ),
                ),
              const SizedBox(height: AppSpacing.m),
              Text(
                s.healthNote,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: AppColors.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: AppColors.textMuted),
          ),
        ),
        Expanded(child: Text(value)),
      ],
    ),
  );
}
