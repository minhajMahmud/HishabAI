import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/search_field.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/motion.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/money_text.dart';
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
      appBar: AppBar(
        title: Text(s.customerKhata),
        actions: [
          PopupMenuButton<_Sort>(
            tooltip: s.sortBy,
            icon: const Icon(Icons.sort),
            initialValue: _sort,
            onSelected: (value) => setState(() => _sort = value),
            itemBuilder: (_) => [
              PopupMenuItem(value: _Sort.due, child: Text(s.sortByDue)),
              PopupMenuItem(value: _Sort.name, child: Text(s.sortByName)),
            ],
          ),
        ],
      ),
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
          return HxPage(
            children: [
              AppSearchField(
                label: s.searchNameOrMobile,
                onChanged: (value) => setState(() => _query = value),
              ),
              Hx.gap,
              HxChipBar(
                chips: [
                  HxChip(
                    label: '${s.all} ${widget.operations.customers.length}',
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
              if (widget.operations.error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: HxNotice(
                    tone: HxTone.danger,
                    title: widget.operations.error!,
                  ),
                ),
              if (customers.isEmpty)
                SizedBox(
                  height: 260,
                  child: StateView(
                    icon: Icons.people_outline,
                    message: s.noCustomers,
                  ),
                )
              else
                HxCard(
                  children: [
                    for (final (index, customer) in customers.indexed)
                      FadeSlideIn(
                        index: index,
                        child: HxRow(
                          leading: HxAvatar(customer.name),
                          title: customer.name,
                          subtitle: [
                            if (last[customer.id] case final seen?)
                              '${s.lastTransaction}: ${s.relativeDay(seen, now)}'
                            else if (customer.phone.isNotEmpty)
                              customer.phone,
                            if (!customer.isActive) s.inactive,
                          ].join(' · '),
                          trailingText: formatMoney(customer.duePaisa),
                          trailingColor: customer.duePaisa > 0
                              ? AppColors.due
                              : AppColors.success,
                          onTap: () => Navigator.push(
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
                  ],
                ),
              if (canEdit) ...[
                Hx.gap,
                HxButton(
                  label: s.addNewCustomer,
                  icon: Icons.person_add_alt_1,
                  onPressed: () => _openEditor(context),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  void _openEditor(BuildContext context, [Customer? customer]) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => AddCustomerScreen(
          customer: customer,
          operations: widget.operations,
        ),
      ),
    );
  }
}
