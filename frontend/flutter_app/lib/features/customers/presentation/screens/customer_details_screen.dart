import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../../core/widgets/motion.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/shell_header.dart';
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
        final paid = operations.paidPaisa(current.id);
        // Opening due and adjustments count too, so total − paid is always the due shown.
        final transacted = current.duePaisa + paid;
        final about = [
          if (current.phone.isNotEmpty) current.phone,
          if (current.address.isNotEmpty) current.address,
          if (!current.isActive) s.inactive,
        ].join(' · ');
        return Scaffold(
          appBar: HxAppBar(s.customerAccount),
          body: HxPage(
            children: [
              Row(
                children: [
                  HxAvatar(current.displayName, size: 52),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          current.displayName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Hx.section.copyWith(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (current.alias.isNotEmpty)
                          Text(
                            '${s.onShopRecord}: ${current.alias}',
                            style: Hx.body.copyWith(fontSize: 14),
                          ),
                        if (about.isNotEmpty)
                          Text(about, style: Hx.body.copyWith(fontSize: 14)),
                      ],
                    ),
                  ),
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
                            partyId: current.id,
                            partyName: current.displayName,
                            duePaisa: current.duePaisa,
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
              Hx.gap,
              FadeSlideIn(
                child: _DueHero(
                  duePaisa: current.duePaisa,
                  transactedPaisa: transacted,
                  paidPaisa: paid,
                  onTakePayment: !operations.can(ShopPermission.payments)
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
              Hx.gap,
              HxPair(
                HxButton(
                  label: s.gaveOnCredit,
                  icon: Icons.arrow_forward,
                  // Inactive customers take no new sales; payments are still accepted.
                  onPressed:
                      current.isActive && operations.can(ShopPermission.sales)
                      ? () => _push(
                          context,
                          ManualTransactionScreen(
                            operations: operations,
                            initialKind: TransactionKind.sale,
                            initialCustomerId: current.id,
                            saleOnly: true,
                          ),
                        )
                      : null,
                ),
                HxButton(
                  label: s.sendReminder,
                  icon: Icons.notifications_none,
                  onPressed: current.duePaisa <= 0
                      ? null
                      : () => _sendReminder(context, s, current),
                ),
              ),
              Hx.gap,
              CustomerLedgerList(
                customer: current,
                operations: operations,
                limit: 10,
                onViewAll: () => _push(
                  context,
                  CustomerLedgerScreen(
                    customer: current,
                    operations: operations,
                  ),
                ),
              ),
              if (operations.can(ShopPermission.customers)) ...[
                const SizedBox(height: 16),
                HxButton(
                  kind: current.isActive
                      ? HxButtonKind.danger
                      : HxButtonKind.tinted,
                  icon: current.isActive
                      ? Icons.lock_outline
                      : Icons.lock_open_outlined,
                  label: current.isActive ? s.deactivate : s.activate,
                  // A customer with a due cannot change active state (deactivation rule).
                  onPressed: current.duePaisa > 0
                      ? null
                      : () => _toggleActive(context, s, current),
                ),
                if (current.isActive && current.duePaisa > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      s.deactivateNeedsZeroDue,
                      textAlign: TextAlign.center,
                      style: Hx.body,
                    ),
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
    final send = operations.sendReminder;
    String toast;
    var copy = true;
    try {
      if (send == null) {
        toast = s.reminderCopied;
      } else if (await send(current.id)) {
        // Reached the customer's portal: nothing to copy.
        toast = s.reminderSent;
        copy = false;
      } else {
        toast = s.reminderWaiting;
      }
    } on ApiException catch (e) {
      // Offline, or the customer not synced yet: the text is still copied for SMS.
      toast = e.errorId == 'ERR-NOTIF-005' ? s.error(e.errorId) : s.reminderCopied;
      copy = e.errorId != 'ERR-NOTIF-005';
    } on Exception {
      toast = s.reminderCopied;
    }
    if (copy) {
      // shortcut: no SMS gateway; the text is copied for the shopkeeper to send.
      await Clipboard.setData(
        ClipboardData(
          text: s.reminderMessage(current.name, formatMoney(current.duePaisa)),
        ),
      );
    }
    if (context.mounted) showHxToast(context, toast);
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

/// What the customer owes, with "পেমেন্ট নিন" beside it.
class _DueHero extends StatelessWidget {
  const _DueHero({
    required this.duePaisa,
    required this.transactedPaisa,
    required this.paidPaisa,
    required this.onTakePayment,
  });

  final int duePaisa;
  final int transactedPaisa;
  final int paidPaisa;
  final VoidCallback? onTakePayment;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    Widget amount(int paisa, double size) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        formatMoney(paisa),
        style: hxHeroValue.copyWith(fontSize: size),
      ),
    );
    Widget total(String label, int paisa) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: hxHeroLabel),
          amount(paisa, 22),
        ],
      ),
    );
    return HxHero(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.totalOutstanding, style: hxHeroLabel),
          Row(
            children: [
              Expanded(child: amount(duePaisa, 38)),
              const SizedBox(width: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: AppColors.primaryDeep,
                  disabledBackgroundColor: Colors.white54,
                  shape: const StadiumBorder(),
                  minimumSize: const Size(0, 46),
                ),
                onPressed: onTakePayment,
                icon: const Icon(Icons.account_balance_wallet_outlined),
                label: Text(s.takePayment),
              ),
            ],
          ),
          const Divider(height: 24, color: Color(0x66FFFFFF)),
          Row(
            children: [
              total(s.totalTransacted, transactedPaisa),
              const HxRule(height: 44, color: Color(0x66FFFFFF)),
              total(s.totalPaid, paidPaisa),
            ],
          ),
        ],
      ),
    );
  }
}
