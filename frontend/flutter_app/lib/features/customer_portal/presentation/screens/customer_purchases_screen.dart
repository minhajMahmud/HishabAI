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

/// The customer's own purchases at the selected shop, newest first, with an optional date range.
class CustomerPurchasesScreen extends StatefulWidget {
  const CustomerPurchasesScreen({
    super.key,
    required this.controller,
    required this.customerMobile,
  });

  final CustomerPortalController controller;
  final String customerMobile;

  @override
  State<CustomerPurchasesScreen> createState() =>
      _CustomerPurchasesScreenState();
}

class _CustomerPurchasesScreenState extends State<CustomerPurchasesScreen> {
  DateTimeRange? _range;
  Future<List<PortalTransaction>>? _loading;
  String? _loadedFor;

  void _load(String shopId) {
    _loadedFor = shopId;
    _loading = widget.controller.repository.transactions(
      shopId,
      start: _range?.start,
      end: _range?.end.add(const Duration(days: 1)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final shop = widget.controller.selectedShop;
        if (shop != null && shop.shopId != _loadedFor) _load(shop.shopId);
        return Scaffold(
          appBar: AppBar(
            title: Text(s.purchases),
            actions: [ShopSwitcherButton(controller: widget.controller)],
          ),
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
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              shop!.shopName,
                              style: Theme.of(context).textTheme.titleMedium,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () => _pickRange(shop.shopId),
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
                                _load(shop.shopId);
                              }),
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
                              icon: Icons.shopping_bag_outlined,
                              message: s.noPurchasesYet,
                            );
                          }
                          return RefreshIndicator(
                            onRefresh: () async {
                              setState(() => _load(shop.shopId));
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
                                            shopName: shop.shopName,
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

  Future<void> _pickRange(String shopId) async {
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
        _load(shopId);
      });
    }
  }
}
