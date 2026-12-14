import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../../core/widgets/motion.dart';
import '../../../../core/widgets/hishab_ui.dart';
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
        final transacted = operations.transactions
            .where((t) => t.partyId == current.id && !t.isCancelled)
            .fold<int>(0, (sum, t) => sum + t.totalPaisa);
        final paid = operations.payments
            .where((p) => p.partyId == current.id)
            .fold<int>(0, (sum, p) => sum + p.amountPaisa);
        return Scaffold(
          appBar: AppBar(
            title: Text(current.name),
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
                  ],
                ),
            ],
          ),
          body: HxPage(
            children: [
              FadeSlideIn(
                child: HxHeroCard(
                  label: s.totalOutstanding,
                  value: formatMoney(current.duePaisa),
                  left: '${s.totalTransacted} ${formatMoney(transacted)}',
                  right: '${s.totalPaid} ${formatMoney(paid)}',
                ),
              ),
              if (current.phone.isNotEmpty || !current.isActive)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    [
                      if (current.phone.isNotEmpty) current.phone,
                      if (current.address.isNotEmpty) current.address,
                      if (!current.isActive) s.inactive,
                    ].join(' · '),
                    style: Hx.subtitle,
                  ),
                ),
              Hx.gap,
              HxButton(
                kind: HxButtonKind.filled,
                label: s.takePayment(formatMoney(current.duePaisa)),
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
              const SizedBox(height: 10),
              HxPair(
                HxButton(
                  label: s.gaveOnCredit,
                  icon: Icons.arrow_upward,
                  // Inactive customers take no new sales; payments are still accepted.
                  onPressed:
                      current.isActive && operations.can(ShopPermission.sales)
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
                HxButton(
                  label: s.sendReminder,
                  icon: Icons.notifications_active_outlined,
                  onPressed: current.duePaisa <= 0
                      ? null
                      : () => _sendReminder(context, s, current),
                ),
              ),
              HxSection(
                s.transactionHistory,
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
              if (operations.can(ShopPermission.customers)) ...[
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: IntrinsicWidth(
                    child: HxButton(
                      height: 40,
                      kind: current.isActive
                          ? HxButtonKind.danger
                          : HxButtonKind.tinted,
                      label: current.isActive ? s.deactivate : s.activate,
                      // A customer with a due cannot change active state (deactivation rule).
                      onPressed: current.duePaisa > 0
                          ? null
                          : () => _toggleActive(context, s, current),
                    ),
                  ),
                ),
                if (current.isActive && current.duePaisa > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(s.deactivateNeedsZeroDue, style: Hx.subtitle),
                  ),
              ],
            ],
          ),
        );
      },
    );
  }

  static Future<void> _push(BuildContext context, Widget screen) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));

  Future<void> _sendReminder(
    BuildContext context,
    AppStrings s,
    Customer current,
  ) async {
    // shortcut: no SMS endpoint exists, so the reminder is copied for the shopkeeper to send;
    // switch to a server SMS call once the backend offers one.
    await Clipboard.setData(
      ClipboardData(
        text: s.reminderMessage(current.name, formatMoney(current.duePaisa)),
      ),
    );
    if (context.mounted) showHxToast(context, s.reminderCopied);
  }

  Future<void> _toggleActive(
    BuildContext context,
    AppStrings strings,
    Customer current,
  ) async {
    final deactivating = current.isActive;
    final confirmed = await showConfirmDialog(
      context,
      title: deactivating ? strings.deactivateTitle : null,
      message: deactivating ? strings.deactivateBody : strings.activate,
      confirmLabel: deactivating ? strings.confirmAction : strings.activate,
      danger: deactivating,
    );
    if (!confirmed) return;
    try {
      await operations.setCustomerActive(current.id, !current.isActive);
      if (!context.mounted) return;
      showHxToast(context, deactivating ? strings.deactivated : strings.saved);
      Navigator.pop(context);
    } on StateError catch (error) {
      if (context.mounted) {
        showHxToast(context, error.message.toString(), error: true);
      }
    } on Exception catch (error) {
      if (context.mounted) showHxToast(context, error.toString(), error: true);
    }
  }
}

enum _Action { edit, adjustDue }
