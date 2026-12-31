import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/search_field.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/motion.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/shell_header.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import 'add_customer_screen.dart';
import 'customer_details_screen.dart';
import '../../../shop_profile/domain/entities/shop_member.dart';

/// SCR-CUST-01 — FR-CUST-02, FR-SYNC-01.
class CustomerListScreen extends StatefulWidget {
  const CustomerListScreen({
    super.key,
    required this.operations,
    required this.onReauthenticate,
    this.ownerActions = false,
  });

  final MerchantOperationsController operations;
  final Future<String?> Function(String password) onReauthenticate;

  /// Owner-only actions (cancel / adjust due). Off for merchants: the server rejects them (ERR-SEC-002).
  final bool ownerActions;

  @override
  State<CustomerListScreen> createState() => _CustomerListScreenState();
}

enum _Sort { due, name }

class _CustomerListScreenState extends State<CustomerListScreen> {
  String _query = '';
  _Sort _sort = _Sort.due;
  bool _dueOnly = false;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final canEdit = widget.operations.can(ShopPermission.customers);
    return Scaffold(
      appBar: HxAppBar(s.customerKhata),
      body: AnimatedBuilder(
        animation: widget.operations,
        builder: (context, _) {
          final query = _query.toLowerCase();
          final customers =
              widget.operations.customers
                  .where(
                    (customer) =>
                        (!_dueOnly || customer.duePaisa > 0) &&
                        (customer.name.toLowerCase().contains(query) ||
                            customer.accountName.toLowerCase().contains(query) ||
                            customer.phone.contains(query)),
                  )
                  .toList()
                ..sort(
                  (a, b) => switch (_sort) {
                    _Sort.due => b.duePaisa.compareTo(a.duePaisa),
                    _Sort.name => a.name.toLowerCase().compareTo(
                      b.name.toLowerCase(),
                    ),
                  },
                );
          final totalDue = widget.operations.customers.fold<int>(
            0,
            (sum, customer) => sum + customer.duePaisa,
          );
          if (widget.operations.isLoading && customers.isEmpty) {
            return const StateView.loading();
          }
          // Latest transaction per customer for the "শেষ লেনদেন" line.
          final last = <String, DateTime>{};
          for (final t in widget.operations.transactions) {
            final id = t.partyId;
            if (id == null) continue;
            final seen = last[id];
            if (seen == null || t.occurredAt.isAfter(seen)) {
              last[id] = t.occurredAt;
            }
          }
          final now = DateTime.now();
          final all = widget.operations.customers;
          return HxPage(
            children: [
              if (widget.operations.error case final error?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: HxNotice(tone: HxTone.danger, title: error),
                ),
              if (all.isEmpty)
                HxEmpty(
                  art: 'empty_customers',
                  title: s.noCustomersYet,
                  body: s.noCustomersBody,
                  actionLabel: s.addNewCustomer,
                  onAction: canEdit ? _addCustomer : null,
                )
              else ...[
                HxHeroCard(
                  label: s.totalDue,
                  value: formatMoney(totalDue),
                  left: s.customerCount(all.length),
                  art: 'hero_book',
                ),
                Hx.gap,
                Row(
                  children: [
                    Expanded(
                      child: AppSearchField(
                        label: s.searchNameOrMobile,
                        onChanged: (value) => setState(() => _query = value),
                      ),
                    ),
                    const SizedBox(width: 10),
                    PopupMenuButton<_Sort>(
                      tooltip: s.sortBy,
                      initialValue: _sort,
                      onSelected: (value) => setState(() => _sort = value),
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: _Sort.due,
                          child: Text(s.sortByDue),
                        ),
                        PopupMenuItem(
                          value: _Sort.name,
                          child: Text(s.sortByName),
                        ),
                      ],
                      child: Container(
                        height: 50,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: AppColors.primaryLight,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          spacing: 6,
                          children: [
                            const Icon(
                              Icons.swap_vert,
                              color: AppColors.primary,
                            ),
                            Text(
                              s.sortBy,
                              style: Hx.section.copyWith(
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                Hx.gap,
                HxChipBar(
                  chips: [
                    HxChip(
                      label: '${s.all} ${all.length}',
                      selected: !_dueOnly,
                      onTap: () => setState(() => _dueOnly = false),
                    ),
                    HxChip(
                      label: '${s.withDueOnly} · ${formatMoney(totalDue)}',
                      selected: _dueOnly,
                      tone: HxTone.danger,
                      onTap: () => setState(() => _dueOnly = true),
                    ),
                  ],
                ),
                Hx.gap,
                if (customers.isEmpty)
                  SizedBox(
                    height: 220,
                    child: StateView(
                      icon: Icons.people_outline,
                      message: s.noResults,
                    ),
                  ),
                for (final (index, customer) in customers.indexed) ...[
                  FadeSlideIn(
                    index: index,
                    child: _CustomerCard(
                      customer: customer,
                      subtitle: [
                        if (last[customer.id] case final seen?)
                          s.lastTransactionOn(s.relativeDay(seen, now))
                        else if (customer.phone.isNotEmpty)
                          customer.phone,
                        if (!customer.isActive) s.inactive,
                      ].join(' · '),
                      onOpen: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => CustomerDetailsScreen(
                            customer: customer,
                            operations: widget.operations,
                            onReauthenticate: widget.onReauthenticate,
                            ownerActions: widget.ownerActions,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Hx.gap,
                ],
                if (canEdit)
                  HxButton(
                    kind: HxButtonKind.filled,
                    height: 54,
                    label: s.addNewCustomer,
                    icon: Icons.person_add_alt,
                    onPressed: _addCustomer,
                  ),
              ],
            ],
          );
        },
      ),
    );
  }

  void _addCustomer() => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => AddCustomerScreen(operations: widget.operations),
    ),
  );
}

/// One customer: name and due, then "হিসাব দেখুন".
class _CustomerCard extends StatelessWidget {
  const _CustomerCard({
    required this.customer,
    required this.subtitle,
    required this.onOpen,
  });

  final Customer customer;
  final String subtitle;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final color = customer.duePaisa > 0 ? AppColors.due : AppColors.success;
    return HxCard(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      children: [
        InkWell(
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                HxAvatar(customer.displayName, size: 46),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        customer.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Hx.section.copyWith(fontSize: 18),
                      ),
                      if (customer.alias.isNotEmpty)
                        Text(
                          '${s.onShopRecord}: ${customer.alias}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Hx.body,
                        ),
                      if (subtitle.isNotEmpty) Text(subtitle, style: Hx.body),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(s.due, style: Hx.body.copyWith(color: color)),
                    Text(
                      formatMoney(customer.duePaisa),
                      style: Hx.amount.copyWith(fontSize: 18, color: color),
                    ),
                  ],
                ),
                const Icon(Icons.chevron_right, color: AppColors.textMuted),
              ],
            ),
          ),
        ),
        TextButton.icon(
          style: TextButton.styleFrom(
            foregroundColor: AppColors.primary,
            minimumSize: const Size(0, 46),
          ),
          onPressed: onOpen,
          icon: const Icon(Icons.menu_book_outlined, size: 22),
          label: Text(s.viewAccount),
        ),
      ],
    );
  }
}
