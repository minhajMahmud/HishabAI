import '../../../payments/presentation/screens/due_adjustment_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../payments/presentation/screens/record_payment_screen.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import 'add_supplier_screen.dart';
import '../../../shop_profile/domain/entities/shop_member.dart';

/// SCR-SUP-03 (Figma "সাপ্লায়ার লেজার") — FR-SUP-02..04, FR-PAY-04.
class SupplierLedgerScreen extends StatelessWidget {
  const SupplierLedgerScreen({
    super.key,
    required this.supplier,
    required this.operations,
    this.onReauthenticate,
  });

  final Supplier supplier;
  final MerchantOperationsController operations;

  /// Owner only: shows "adjust due" (an old outstanding from before the app, or a correction).
  final Future<String?> Function(String password)? onReauthenticate;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return AnimatedBuilder(
      animation: operations,
      builder: (context, _) {
        final current =
            operations.suppliers
                .where((item) => item.id == supplier.id)
                .firstOrNull ??
            supplier;
        final canPay = operations.can(ShopPermission.payments);
        return Scaffold(
          appBar: AppBar(
            title: Text(s.supplierDetails),
            actions: [
              if (onReauthenticate != null)
                IconButton(
                  tooltip: s.adjustDue,
                  icon: const Icon(Icons.tune),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => DueAdjustmentScreen(
                        partyType: 'supplier',
                        partyId: current.id,
                        partyName: current.name,
                        duePaisa: current.outstandingPaisa,
                        operations: operations,
                        onReauthenticate: onReauthenticate!,
                      ),
                    ),
                  ),
                ),
              if (operations.can(ShopPermission.suppliers))
                IconButton(
                  tooltip: s.editSupplier,
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => AddSupplierScreen(
                        supplier: current,
                        operations: operations,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          bottomNavigationBar: !canPay
              ? null
              : Material(
                  color: AppColors.surface,
                  elevation: 8,
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Text(s.payableNow, style: Hx.subtitle),
                              const SizedBox(width: 6),
                              Text(
                                formatMoney(current.outstandingPaisa),
                                style: Hx.amount.copyWith(color: AppColors.due),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          HxButton(
                            kind: HxButtonKind.filled,
                            height: 52,
                            label: s.paySupplier,
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => RecordPaymentScreen(
                                  operations: operations,
                                  direction: PaymentDirection.supplierPayment,
                                  initialPartyId: current.id,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
          body: HxPage(
            children: [
              _Profile(supplier: current),
              Hx.gap,
              FutureBuilder<List<LedgerEntry>>(
                future: operations.ledger(
                  partyType: 'supplier',
                  partyId: current.id,
                ),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return StateView(
                      icon: Icons.error_outline,
                      message: snapshot.error.toString(),
                    );
                  }
                  if (!snapshot.hasData) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: StateView.loading(),
                    );
                  }
                  final entries = snapshot.data!.reversed.toList();
                  final paid = operations.paidPaisa(current.id);
                  final bought = current.outstandingPaisa + paid;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      HxCard(
                        divided: false,
                        padding: const EdgeInsets.all(16),
                        children: [
                          Text(s.ledgerSummary, style: Hx.section),
                          const SizedBox(height: 12),
                          HxPair(
                            _Metric(
                              label: s.totalTransacted,
                              value: formatMoney(bought),
                              color: AppColors.text,
                              tint: AppColors.background,
                            ),
                            _Metric(
                              label: s.totalPaid,
                              value: formatMoney(paid),
                              color: AppColors.success,
                              tint: Hx.successTint,
                            ),
                          ),
                          const SizedBox(height: 12),
                          _Metric(
                            label: s.totalOutstanding,
                            value: formatMoney(current.outstandingPaisa),
                            color: AppColors.due,
                            tint: Hx.dueTint,
                            large: true,
                          ),
                        ],
                      ),
                      HxSection(s.paymentHistory),
                      if (entries.isEmpty)
                        StateView(
                          icon: Icons.menu_book_outlined,
                          message: s.noTransactions,
                        )
                      else
                        HxCard(
                          children: [
                            for (final entry in entries)
                              HxRow(
                                leading: Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: entry.deltaPaisa > 0
                                        ? Hx.dueTint
                                        : Hx.successTint,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    entry.deltaPaisa > 0
                                        ? Icons.description_outlined
                                        : Icons.south_west,
                                    size: 18,
                                    color: entry.deltaPaisa > 0
                                        ? AppColors.due
                                        : AppColors.success,
                                  ),
                                ),
                                title: s.ledgerDescription(entry.description),
                                subtitle:
                                    '${formatDateTime(entry.occurredAt)} · ${s.due} ${formatMoney(entry.balancePaisa)}',
                                trailingText:
                                    '${entry.deltaPaisa > 0 ? '+' : '−'}${formatMoney(entry.deltaPaisa.abs())}',
                                trailingColor: entry.deltaPaisa > 0
                                    ? AppColors.due
                                    : AppColors.success,
                              ),
                          ],
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Profile extends StatelessWidget {
  const _Profile({required this.supplier});

  final Supplier supplier;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return HxCard(
      divided: false,
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            HxAvatar(supplier.name, size: 52),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    supplier.name,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                  if (supplier.contactPerson.isNotEmpty)
                    Text(supplier.contactPerson, style: Hx.subtitle),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: supplier.isActive ? Hx.successTint : Hx.dueTint,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                supplier.isActive ? s.active : s.inactive,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: supplier.isActive ? AppColors.success : AppColors.due,
                ),
              ),
            ),
          ],
        ),
        if (supplier.phone.isNotEmpty || supplier.email.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              if (supplier.phone.isNotEmpty)
                _Fact(Icons.phone_outlined, supplier.phone),
              if (supplier.email.isNotEmpty)
                _Fact(Icons.mail_outline, supplier.email),
            ],
          ),
        ],
        if (supplier.address.isNotEmpty) ...[
          const SizedBox(height: 10),
          _Fact(Icons.location_on_outlined, supplier.address),
        ],
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 16, color: AppColors.textMuted),
      const SizedBox(width: 6),
      Flexible(child: Text(text, style: Hx.subtitle.copyWith(fontSize: 13))),
    ],
  );
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.value,
    required this.color,
    required this.tint,
    this.large = false,
  });

  final String label;
  final String value;
  final Color color;
  final Color tint;
  final bool large;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: tint,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Hx.subtitle.copyWith(fontWeight: FontWeight.w500)),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: Hx.amount.copyWith(fontSize: large ? 24 : 17, color: color),
          ),
        ),
      ],
    ),
  );
}
