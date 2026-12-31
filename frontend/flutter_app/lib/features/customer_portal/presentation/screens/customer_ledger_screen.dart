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

/// Khata: every shop combined (default) or one shop's own ledger, and the payments shops recorded.
class CustomerLedgerScreen extends StatefulWidget {
  const CustomerLedgerScreen({
    super.key,
    required this.controller,
    required this.customerMobile,
    this.initialShopId,
  });

  final CustomerPortalController controller;
  final String customerMobile;

  /// Opened from one shop's card: that shop only. Null: every linked shop.
  final String? initialShopId;

  @override
  State<CustomerLedgerScreen> createState() => _CustomerLedgerScreenState();
}

class _CustomerLedgerScreenState extends State<CustomerLedgerScreen> {
  _View _view = _View.ledger;
  Future<List<Widget>>? _rows;
  late String? _shopId = widget.initialShopId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _rows ??= _build();
  }

  void _load() {
    _rows = _build();
  }

  /// One shop: its own ledger. All shops: every shop's lines merged by time, each with its shop name,
  /// that shop's balance and the running total across shops.
  Future<List<Widget>> _build() async {
    final repo = widget.controller.repository;
    final s = AppStrings.of(context);
    final shopId = _shopId;
    if (_view == _View.payments) {
      final ids = shopId == null
          ? [for (final x in widget.controller.shops) x.shopId]
          : [shopId];
      final names = {
        for (final x in widget.controller.shops) x.shopId: x.shopName,
      };
      final lists = await Future.wait(ids.map(repo.payments));
      final rows = [
        for (final (i, list) in lists.indexed)
          for (final p in list) (ids[i], p),
      ]..sort((a, b) => b.$2.occurredAt.compareTo(a.$2.occurredAt));
      return [
        for (final (id, p) in rows)
          ListTile(
            leading: const Icon(
              Icons.check_circle_outline,
              color: AppColors.success,
            ),
            title: Text(s.paymentMethodLabel(p.method)),
            subtitle: Text(
              [
                if (shopId == null) names[id] ?? '',
                formatDateTime(p.occurredAt),
              ].join(' · '),
            ),
            trailing: MoneyText(p.amountPaisa),
          ),
      ];
    }
    final entries = shopId == null ? await repo.khata() : await repo.ledger(shopId);
    return [
      // Newest first; + adds to what is owed (bought on credit), − reduces it (paid, returned).
      for (final e in entries.reversed)
        ListTile(
          leading: Icon(
            e.deltaPaisa > 0
                ? Icons.add_circle_outline
                : Icons.remove_circle_outline,
            color: e.deltaPaisa > 0 ? AppColors.due : AppColors.success,
          ),
          title: Text(
            [
              s.ledgerKindLabel(e.kind),
              if (shopId == null && e.shopName.isNotEmpty) e.shopName,
            ].join(' · '),
          ),
          subtitle: Text(
            [
              '${formatDateTime(e.occurredAt)} · ${e.deltaPaisa > 0 ? '+' : '−'}${formatMoney(e.deltaPaisa.abs())}',
              if (shopId == null) s.shopBalance(formatMoney(e.balancePaisa)),
            ].join('\n'),
          ),
          trailing: MoneyText(
            e.runningPaisa ?? e.balancePaisa,
            color: (e.runningPaisa ?? e.balancePaisa) > 0
                ? AppColors.due
                : null,
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final shops = widget.controller.shops;
        final shop = shops.where((x) => x.shopId == _shopId).firstOrNull;
        final int due =
            shop?.duePaisa ?? shops.fold<int>(0, (sum, x) => sum + x.duePaisa);
        return Scaffold(
          appBar: AppBar(title: Text(s.myLedger)),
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
                          DropdownButton<String?>(
                            value: _shopId,
                            isExpanded: true,
                            items: [
                              DropdownMenuItem(child: Text(s.combinedKhata)),
                              for (final x in shops)
                                DropdownMenuItem(
                                  value: x.shopId,
                                  child: Text(x.shopName),
                                ),
                            ],
                            onChanged: (v) => setState(() {
                              _shopId = v;
                              _load();
                            }),
                          ),
                          Card(
                            margin: EdgeInsets.zero,
                            child: ListTile(
                              title: Text(shop?.shopName ?? s.allShops),
                              subtitle: Text(s.totalDue),
                              trailing: MoneyText(
                                due,
                                color: due > 0 ? AppColors.due : null,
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
                            onSelectionChanged: (v) => setState(() {
                              _view = v.single;
                              _load();
                            }),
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
                              onAction: () => setState(_load),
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
                            // Reload the shops too, so the total-due card matches the rows.
                            onRefresh: () async {
                              await widget.controller.load();
                              if (!mounted) return;
                              setState(_load);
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
