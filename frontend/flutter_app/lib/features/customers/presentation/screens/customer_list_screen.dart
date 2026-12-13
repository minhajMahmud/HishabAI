import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/hover_card.dart';
import '../../../../core/widgets/search_field.dart';
import '../../../../core/widgets/responsive.dart';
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
    return Scaffold(
      appBar: AppBar(
        title: Text(s.khata),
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
      floatingActionButton: !widget.operations.can(ShopPermission.customers)
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _openEditor(context),
              icon: const Icon(Icons.person_add_alt_1),
              label: Text(s.addCustomer),
            ),
      body: ResponsiveContent(
        maxWidth: 900,
        child: AnimatedBuilder(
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
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.l),
                  child: Column(
                    children: [
                      AppSearchField(
                        onChanged: (value) => setState(() => _query = value),
                      ),
                      const SizedBox(height: AppSpacing.s),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FilterChip(
                          label: Text(s.withDueOnly),
                          selected: _dueOnly,
                          onSelected: (value) =>
                              setState(() => _dueOnly = value),
                        ),
                      ),
                      Card(
                        child: ListTile(
                          title: Text(s.totalDue),
                          trailing: MoneyText(totalDue, color: AppColors.due),
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.operations.error != null)
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.l),
                    child: Text(
                      widget.operations.error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                Expanded(
                  child: customers.isEmpty
                      ? StateView(
                          icon: Icons.people_outline,
                          message: s.noCustomers,
                          actionLabel: s.addCustomer,
                          onAction: () => _openEditor(context),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.l,
                            0,
                            AppSpacing.l,
                            88,
                          ),
                          itemCount: customers.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: AppSpacing.s),
                          itemBuilder: (context, index) {
                            final customer = customers[index];
                            return FadeSlideIn(
                              index: index,
                              child: HoverLift(
                                scale: 1.015,
                                highlightBorder: true,
                                child: Card(
                                  margin: EdgeInsets.zero,
                                  clipBehavior: Clip.antiAlias,
                                  child: ListTile(
                                    leading: Container(
                                      width: 40,
                                      height: 40,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: AppColors.primaryLight,
                                        borderRadius: BorderRadius.circular(
                                          AppRadius.m,
                                        ),
                                      ),
                                      child: Text(
                                        customer.name.characters.first
                                            .toUpperCase(),
                                        style: const TextStyle(
                                          color: AppColors.primaryDark,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 16,
                                        ),
                                      ),
                                    ),
                                  title: Text(customer.name),
                                  subtitle: Text(
                                    [
                                      if (customer.phone.isNotEmpty)
                                        customer.phone,
                                      if (!customer.isActive) s.inactive,
                                    ].join(' · '),
                                  ),
                                  trailing: MoneyText(
                                    customer.duePaisa,
                                    color: customer.duePaisa > 0
                                        ? AppColors.due
                                        : AppColors.textMuted,
                                  ),
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute<void>(
                                      builder: (_) => CustomerDetailsScreen(
                                        customer: customer,
                                        operations: widget.operations,
                                        onReauthenticate:
                                            widget.onReauthenticate,
                                        ownerActions: widget.ownerActions,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        ),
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
