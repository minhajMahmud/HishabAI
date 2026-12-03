import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/motion.dart';
import '../../../../core/widgets/responsive.dart';
import '../../../../core/widgets/state_view.dart';
import '../providers/customer_portal_controller.dart';
import '../widgets/portal_widgets.dart';

enum _View { ledger, payments }

/// Running due balance and payments the shop has recorded for this customer.
class CustomerLedgerScreen extends StatefulWidget {
  const CustomerLedgerScreen({
    super.key,
    required this.controller,
    required this.customerMobile,
  });

  final CustomerPortalController controller;
  final String customerMobile;

  @override
  State<CustomerLedgerScreen> createState() => _CustomerLedgerScreenState();
}

class _CustomerLedgerScreenState extends State<CustomerLedgerScreen> {
  _View _view = _View.ledger;
  Future<List<Widget>>? _rows;
  String? _loadedKey;

  void _load(String shopId) {
    _loadedKey = '$shopId/$_view';
    final repo = widget.controller.repository;
    final s = AppStrings.of(context);
    _rows = switch (_view) {
      _View.ledger =>
        repo
            .ledger(shopId)
            .then(
              (entries) => [
                // Newest first; balance shown is the running balance after each entry.
                for (final e in entries.reversed)
                  ListTile(
                    leading: Icon(
                      e.deltaPaisa > 0
                          ? Icons.add_circle_outline
                          : Icons.remove_circle_outline,
                      color: e.deltaPaisa > 0
                          ? AppColors.due
                          : AppColors.success,
                    ),
                    title: Text(s.ledgerKindLabel(e.kind)),
                    subtitle: Text(
                      '${formatDateTime(e.occurredAt)} · ${e.deltaPaisa > 0 ? '+' : '−'}${formatMoney(e.deltaPaisa.abs())}',
                    ),
                    trailing: MoneyText(
                      e.balancePaisa,
                      color: e.balancePaisa > 0 ? AppColors.due : null,
                    ),
                  ),
              ],
            ),
      _View.payments =>
        repo
            .payments(shopId)
            .then(
              (payments) => [
                for (final p in payments)
                  ListTile(
                    leading: const Icon(
                      Icons.check_circle_outline,
                      color: AppColors.success,
                    ),
                    title: Text(s.paymentMethodLabel(p.method)),
                    subtitle: Text(formatDateTime(p.occurredAt)),
                    trailing: MoneyText(p.amountPaisa),
                  ),
              ],
            ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final shop = widget.controller.selectedShop;
        if (shop != null && '${shop.shopId}/$_view' != _loadedKey) {
          _load(shop.shopId);
        }
        return Scaffold(
          appBar: AppBar(
            title: Text(s.myLedger),
            actions: [ShopSwitcherButton(controller: widget.controller)],
          ),
          body:
              portalState(context, widget.controller, widget.customerMobile) ??
              ResponsiveContent(
                maxWidth: 760,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.l),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Card(
                            margin: EdgeInsets.zero,
                            child: ListTile(
                              title: Text(shop!.shopName),
                              subtitle: Text(s.totalDue),
                              trailing: MoneyText(
                                shop.duePaisa,
                                color: shop.duePaisa > 0 ? AppColors.due : null,
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.m),
                          SegmentedButton<_View>(
                            segments: [
                              ButtonSegment(
                                value: _View.ledger,
                                icon: const Icon(Icons.menu_book_outlined),
                                label: Text(s.ledger),
                              ),
                              ButtonSegment(
                                value: _View.payments,
                                icon: const Icon(Icons.payments_outlined),
                                label: Text(s.paymentHistory),
                              ),
                            ],
                            selected: {_view},
                            onSelectionChanged: (v) =>
                                setState(() => _view = v.single),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: FutureBuilder<List<Widget>>(
                        future: _rows,
                        builder: (context, snapshot) {
                          if (snapshot.hasError) {
                            final error = snapshot.error;
                            return StateView(
                              icon: Icons.error_outline,
                              message: s.error(
                                error is ApiException
                                    ? error.errorId
                                    : 'ERR-SEC-005',
                              ),
                              actionLabel: s.retry,
                              onAction: () =>
                                  setState(() => _load(shop.shopId)),
                            );
                          }
                          if (!snapshot.hasData) {
                            return const StateView.loading();
                          }
                          final rows = snapshot.data!;
                          if (rows.isEmpty) {
                            return StateView(
                              icon: Icons.menu_book_outlined,
                              message: _view == _View.ledger
                                  ? s.noLedgerEntries
                                  : s.noPaymentsYet,
                            );
                          }
                          return RefreshIndicator(
                            // Reload the shop too, so the total-due card matches the rows.
                            onRefresh: () async {
                              await widget.controller.load();
                              if (!mounted) return;
                              setState(() => _load(shop.shopId));
                              await _rows;
                            },
                            child: ListView(
                              padding: const EdgeInsets.fromLTRB(
                                AppSpacing.l,
                                0,
                                AppSpacing.l,
                                AppSpacing.l,
                              ),
                              children: [
                                FadeSlideIn(
                                  child: Card(
                                    clipBehavior: Clip.antiAlias,
                                    child: Column(children: rows),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
        );
      },
    );
  }
}
