import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../../core/widgets/motion.dart';
import '../../../../core/widgets/responsive.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../payments/presentation/screens/record_payment_screen.dart';
import '../../../payments/presentation/screens/due_adjustment_screen.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import '../../../transactions/presentation/screens/manual_transaction_screen.dart';
import 'add_customer_screen.dart';
import 'customer_ledger_screen.dart';
import '../../../shop_profile/domain/entities/shop_member.dart';

/// SCR-CUST-03 — FR-CUST-02..03.
class CustomerDetailsScreen extends StatelessWidget {
  const CustomerDetailsScreen({
    super.key,
    required this.customer,
    required this.operations,
    required this.onReauthenticate,
    this.ownerActions = false,
  });

  final Customer customer;
  final MerchantOperationsController operations;
  final Future<String?> Function(String password) onReauthenticate;

  /// Owner-only actions (adjust due). Off for workers: the server rejects them (ERR-SEC-002).
  final bool ownerActions;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return AnimatedBuilder(
      animation: operations,
      builder: (context, _) {
        final matches = operations.customers.where(
          (item) => item.id == customer.id,
        );
        final current = matches.isEmpty ? customer : matches.first;
        return Scaffold(
          appBar: AppBar(
            title: Text(s.customerDetails),
            actions: [
              if (operations.can(ShopPermission.customers))
                PopupMenuButton<_Action>(
                  tooltip: s.moreActions,
                  onSelected: (action) => switch (action) {
                    _Action.edit => _push(
                      context,
                      AddCustomerScreen(
                        customer: current,
                        operations: operations,
                      ),
                    ),
                    _Action.adjustDue => _push(
                      context,
                      DueAdjustmentScreen(
                        customer: current,
                        operations: operations,
                        onReauthenticate: onReauthenticate,
                      ),
                    ),
                    _Action.toggleActive => _toggleActive(context, s, current),
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: _Action.edit,
                      child: ListTile(
                        leading: const Icon(Icons.edit_outlined),
                        title: Text(s.editCustomer),
                      ),
                    ),
                    if (ownerActions)
                      PopupMenuItem(
                        value: _Action.adjustDue,
                        child: ListTile(
                          leading: const Icon(Icons.tune),
                          title: Text(s.adjustDue),
                        ),
                      ),
                    // A customer with a due cannot change active state (deactivation rule).
                    PopupMenuItem(
                      value: _Action.toggleActive,
                      enabled: current.duePaisa <= 0,
                      child: ListTile(
                        leading: Icon(
                          current.isActive
                              ? Icons.person_off_outlined
                              : Icons.person_outline,
                        ),
                        title: Text(current.isActive ? s.inactive : s.active),
                      ),
                    ),
                  ],
                ),
            ],
          ),
          body: ResponsiveContent(
            maxWidth: 760,
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.l),
              children: [
                FadeSlideIn(child: _Header(customer: current)),
                const SizedBox(height: AppSpacing.l),
                FadeSlideIn(
                  index: 1,
                  child: Row(
                    children: [
                      Expanded(
                        child: _KhataButton(
                          label: s.gaveOnCredit,
                          icon: Icons.arrow_upward,
                          color: AppColors.due,
                          // Inactive customers take no new sales; payments are still accepted.
                          onPressed:
                              current.isActive &&
                                  operations.can(ShopPermission.sales)
                              ? () => _push(
                                  context,
                                  ManualTransactionScreen(
                                    operations: operations,
                                    initialKind: TransactionKind.sale,
                                    initialCustomerId: current.id,
                                  ),
                                )
                              : null,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.m),
                      Expanded(
                        child: _KhataButton(
                          label: s.gotPayment,
                          icon: Icons.arrow_downward,
                          color: AppColors.success,
                          onPressed: !operations.can(ShopPermission.payments)
                              ? null
                              : () => _push(
                                  context,
                                  RecordPaymentScreen(
                                    operations: operations,
                                    direction: PaymentDirection.customerReceipt,
                                    initialPartyId: current.id,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
                SectionHeader(
                  s.ledger,
                  trailing: TextButton(
                    onPressed: () => _push(
                      context,
                      CustomerLedgerScreen(
                        customer: current,
                        operations: operations,
                      ),
                    ),
                    child: Text(s.viewAll),
                  ),
                ),
                CustomerLedgerList(
                  customer: current,
                  operations: operations,
                  limit: 10,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static Future<void> _push(BuildContext context, Widget screen) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));

  Future<void> _toggleActive(
    BuildContext context,
    AppStrings strings,
    Customer current,
  ) async {
    final label = current.isActive ? strings.inactive : strings.active;
    final confirmed = await showConfirmDialog(
      context,
      message: label,
      confirmLabel: label,
    );
    if (!confirmed) return;
    try {
      await operations.setCustomerActive(current.id, !current.isActive);
      if (context.mounted) Navigator.pop(context);
    } on StateError catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message.toString())));
      }
    } on Exception catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }
}

enum _Action { edit, adjustDue, toggleActive }

/// Name, contact and the current due in large type: the first thing a shopkeeper checks.
class _Header extends StatelessWidget {
  const _Header({required this.customer});

  final Customer customer;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final text = Theme.of(context).textTheme;
    final owes = customer.duePaisa > 0;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.l),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                  foregroundColor: AppColors.primaryDark,
                  child: Text(customer.name.characters.firstOrNull ?? '?'),
                ),
                const SizedBox(width: AppSpacing.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(customer.name, style: text.titleLarge),
                      Text(
                        [
                          customer.phone,
                          if (customer.address.isNotEmpty) customer.address,
                          if (!customer.isActive) s.inactive,
                        ].join(' · '),
                        style: text.bodyMedium?.copyWith(
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: AppSpacing.xl),
            Text(s.due, style: text.titleSmall),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: AnimatedNumberText(
                value: customer.duePaisa,
                format: formatMoney,
                style: AppTypography.money(text.headlineMedium)
                    ?.copyWith(color: owes ? AppColors.due : AppColors.success),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Large khata action: "gave on credit" is filled red; "got payment" is a white outlined button
/// with green icon and label, so green stays a small indicator, never a button fill.
class _KhataButton extends StatelessWidget {
  const _KhataButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => PressFeedback(
    enabled: onPressed != null,
    child: color == AppColors.success
        ? OutlinedButton.icon(
            onPressed: onPressed,
            style: OutlinedButton.styleFrom(
              backgroundColor: AppColors.surface,
              foregroundColor: color,
              minimumSize: const Size.fromHeight(56),
            ),
            icon: Icon(icon),
            label: Text(label, textAlign: TextAlign.center),
          )
        : FilledButton.icon(
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: color,
              minimumSize: const Size.fromHeight(56),
            ),
            icon: Icon(icon),
            label: Text(label, textAlign: TextAlign.center),
          ),
  );
}
