import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/motion.dart';
import '../../../../core/widgets/responsive.dart';
import '../../../../core/widgets/state_view.dart';
import '../../data/models/portal_models.dart';
import '../providers/customer_portal_controller.dart';
import '../widgets/portal_widgets.dart';
import 'customer_purchase_detail_screen.dart';

/// The customer's bills from every linked shop (or one), newest first, filtered by shop, date and payment.
class CustomerPurchasesScreen extends StatefulWidget {
  const CustomerPurchasesScreen({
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
  State<CustomerPurchasesScreen> createState() =>
      _CustomerPurchasesScreenState();
}

/// Bill filters. Payments are not tied to one bill, so "paid" means paid when billed.
enum _PayFilter { all, credit, fullyPaid, partial, unpaid }

class _CustomerPurchasesScreenState extends State<CustomerPurchasesScreen> {
  DateTimeRange? _range;
  Future<List<PortalTransaction>>? _loading;
  late String? _shopId = widget.initialShopId;
  _PayFilter _pay = _PayFilter.all;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _loading = widget.controller.repository.allTransactions(
      shopId: _shopId,
      start: _range?.start,
      end: _range?.end.add(const Duration(days: 1)),
    );
  }

  bool _keep(PortalTransaction t) => switch (_pay) {
    _PayFilter.all => true,
    _PayFilter.credit => !t.cancelled && t.duePaisa > 0,
    _PayFilter.fullyPaid => !t.cancelled && t.duePaisa <= 0,
    _PayFilter.partial => !t.cancelled && t.duePaisa > 0 && t.paidPaisa > 0,
    _PayFilter.unpaid => !t.cancelled && t.duePaisa > 0 && t.paidPaisa <= 0,
  };

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final shops = widget.controller.shops;
        final names = {for (final x in shops) x.shopId: x.shopName};
        return Scaffold(
          appBar: AppBar(title: Text(s.purchases)),
          body:
              portalState(context, widget.controller, widget.customerMobile) ??
              ResponsiveContent(
                maxWidth: 900,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.l,
                        AppSpacing.m,
                        AppSpacing.l,
                        0,
                      ),
                      child: Wrap(
                        spacing: AppSpacing.s,
                        runSpacing: AppSpacing.s,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          DropdownButton<String?>(
                            value: _shopId,
                            items: [
                              DropdownMenuItem(child: Text(s.allShops)),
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
                          TextButton.icon(
                            onPressed: _pickRange,
                            icon: const Icon(Icons.calendar_today_outlined),
                            label: Text(
                              _range == null
                                  ? s.dateRange
                                  : '${formatDate(_range!.start)} – ${formatDate(_range!.end)}',
                            ),
                          ),
                          if (_range != null)
                            IconButton(
                              tooltip: s.clearFilters,
                              icon: const Icon(Icons.close),
                              onPressed: () => setState(() {
                                _range = null;
                                _load();
                              }),
                            ),
                        ],
                      ),
                    ),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.l,
                        vertical: AppSpacing.s,
                      ),
                      child: Row(
                        children: [
                          for (final (f, label) in [
                            (_PayFilter.all, s.all),
                            (_PayFilter.credit, s.filterCredit),
                            (_PayFilter.fullyPaid, s.filterFullyPaid),
                            (_PayFilter.partial, s.filterPartial),
                            (_PayFilter.unpaid, s.filterUnpaid),
                          ])
                            Padding(
                              padding: const EdgeInsets.only(
                                right: AppSpacing.s,
                              ),
                              child: ChoiceChip(
                                label: Text(label),
                                selected: _pay == f,
                                onSelected: (_) => setState(() => _pay = f),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: FutureBuilder<List<PortalTransaction>>(
                        future: _loading,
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
                          final rows = snapshot.data!.where(_keep).toList();
                          if (rows.isEmpty) {
                            return StateView(
                              icon: Icons.shopping_bag_outlined,
                              message: s.noPurchasesYet,
                            );
                          }
                          return RefreshIndicator(
                            onRefresh: () async {
                              setState(_load);
                              await _loading;
                            },
                            child: ListView.separated(
                              padding: const EdgeInsets.all(AppSpacing.l),
                              itemCount: rows.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: AppSpacing.s),
                              itemBuilder: (context, i) => FadeSlideIn(
                                index: i,
                                child: PortalPurchaseTile(
                                  purchase: rows[i],
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute<void>(
                                      builder: (_) =>
                                          CustomerPurchaseDetailScreen(
                                            purchase: rows[i],
                                            shopName:
                                                names[rows[i].shopId] ??
                                                rows[i].shopName,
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
                ),
              ),
        );
      },
    );
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: now,
      initialDateRange: _range,
    );
    if (range != null && mounted) {
      setState(() {
        _range = range;
        _load();
      });
    }
  }
}
