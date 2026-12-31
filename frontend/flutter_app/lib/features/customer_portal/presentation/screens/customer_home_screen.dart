import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/hover_card.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/motion.dart';
import '../../../../core/widgets/responsive.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../data/models/portal_models.dart';
import '../providers/customer_portal_controller.dart';
import '../widgets/portal_widgets.dart';
import 'customer_purchase_detail_screen.dart';

/// Customer home: greeting and shop → amount owed → actions → recent purchases.
class CustomerHomeScreen extends StatelessWidget {
  const CustomerHomeScreen({
    super.key,
    required this.controller,
    required this.customerMobile,
    required this.onOpenPurchases,
    required this.onOpenLedger,
  });

  final CustomerPortalController controller;
  final String customerMobile;
  final VoidCallback onOpenPurchases;
  final VoidCallback onOpenLedger;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final shop = controller.selectedShop;
        final summary = controller.summary;
        return Scaffold(
          appBar: AppBar(
            title: Text(shop?.shopName ?? s.appTitle),
            actions: [ShopSwitcherButton(controller: controller)],
          ),
          body:
              portalState(context, controller, customerMobile) ??
              RefreshIndicator(
                onRefresh: controller.load,
                child: ResponsiveContent(
                  maxWidth: 760,
                  child: ListView(
                    padding: const EdgeInsets.all(AppSpacing.l),
                    children: [
                      FadeSlideIn(
                        child: Text(
                          s.greeting(shop!.customerName),
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.s),
                      if (shop.suspended)
                        HxNotice(
                          tone: HxTone.warning,
                          title: s.shopSuspendedNotice,
                        ),
                      _ShopInfo(shop: shop),
                      const SizedBox(height: AppSpacing.l),
                      FadeSlideIn(
                        index: 1,
                        child: _DueCard(
                          merchant: controller.merchant,
                          duePaisa: shop.duePaisa,
                          lastPaymentAt: shop.lastPaymentAt,
                        ),
                      ),
                      if (controller.shops.length > 1) ...[
                        const SizedBox(height: AppSpacing.l),
                        _AllShopsDue(controller: controller),
                      ],
                      const SizedBox(height: AppSpacing.l),
                      FadeSlideIn(
                        index: 2,
                        // Equal tile heights even when one label wraps.
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: _Action(
                                  icon: Icons.shopping_bag_outlined,
                                  label: s.purchases,
                                  onTap: onOpenPurchases,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.s),
                              Expanded(
                                child: _Action(
                                  icon: Icons.menu_book_outlined,
                                  label: s.myLedger,
                                  onTap: onOpenLedger,
                                ),
                              ),
                              // A merchant receives money; paying online is a customer action.
                              if (!controller.merchant) ...[
                                const SizedBox(width: AppSpacing.s),
                                Expanded(
                                  child: _Action(
                                    icon: Icons.payments_outlined,
                                    label: s.payOnline,
                                    caption: s.payOnlineSoon,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      SectionHeader(
                        s.recentPurchases,
                        trailing: (summary?.transactionCount ?? 0) > 0
                            ? TextButton(
                                onPressed: onOpenPurchases,
                                child: Text(s.viewAll),
                              )
                            : null,
                      ),
                      if (summary == null)
                        const Padding(
                          padding: EdgeInsets.all(AppSpacing.xl),
                          child: StateView.loading(),
                        )
                      else if (summary.recentTransactions.isEmpty)
                        Text(s.noPurchasesYet)
                      else
                        for (final (i, t) in summary.recentTransactions.indexed)
                          Padding(
                            padding: const EdgeInsets.only(
                              bottom: AppSpacing.s,
                            ),
                            child: FadeSlideIn(
                              index: 3 + i,
                              child: PortalPurchaseTile(
                                purchase: t,
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        CustomerPurchaseDetailScreen(
                                          purchase: t,
                                          shopName: shop.shopName,
                                        ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
              ),
        );
      },
    );
  }
}

/// Shop name, address and mobile of the selected shop.
class _ShopInfo extends StatelessWidget {
  const _ShopInfo({required this.shop});

  final LinkedShop shop;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final muted = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: AppColors.textMuted);
    Widget row(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: AppColors.textMuted),
          const SizedBox(width: 6),
          Expanded(child: SelectableText(text, style: muted)),
        ],
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.m),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.storefront_outlined, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    shop.shopName,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            if (shop.shopAddress.trim().isNotEmpty)
              row(Icons.place_outlined, shop.shopAddress),
            if (shop.shopMobile.trim().isNotEmpty)
              row(Icons.call_outlined, shop.shopMobile),
            row(Icons.person_outline, '${s.customer}: ${shop.customerName}'),
          ],
        ),
      ),
    );
  }
}

/// Owed in every linked shop, added up; a row opens that shop.
class _AllShopsDue extends StatelessWidget {
  const _AllShopsDue({required this.controller});

  final CustomerPortalController controller;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final total = controller.shops.fold(0, (sum, shop) => sum + shop.duePaisa);
    return Card(
      child: Column(
        children: [
          ListTile(
            title: Text(
              s.dueInAllShops(controller.shops.length),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            trailing: MoneyText(
              total,
              color: total > 0 ? AppColors.due : AppColors.success,
            ),
          ),
          const Divider(height: 1),
          for (final shop in controller.shops)
            ListTile(
              dense: true,
              selected: shop.shopId == controller.selectedShopId,
              leading: const Icon(Icons.storefront_outlined),
              title: Text(shop.shopName),
              subtitle: shop.shopAddress.trim().isEmpty && !shop.suspended
                  ? null
                  : Text(s.shopLine(shop.shopAddress.trim(), shop.suspended)),
              trailing: MoneyText(
                shop.duePaisa,
                color: shop.duePaisa > 0 ? AppColors.due : null,
              ),
              onTap: () => controller.selectShop(shop.shopId),
            ),
        ],
      ),
    );
  }
}

class _DueCard extends StatelessWidget {
  const _DueCard({
    required this.merchant,
    required this.duePaisa,
    required this.lastPaymentAt,
  });

  final bool merchant;
  final int duePaisa;
  final DateTime? lastPaymentAt;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(AppRadius.l),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            duePaisa <= 0
                ? s.nothingDue
                : merchant
                ? s.shopOwesYou
                : s.yourDue,
            style: text.titleSmall?.copyWith(color: Colors.white70),
          ),
          const SizedBox(height: AppSpacing.s),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AnimatedNumberText(
              value: duePaisa,
              format: formatMoney,
              style: AppTypography.money(text.displaySmall)
                  ?.copyWith(color: Colors.white),
            ),
          ),
          const SizedBox(height: AppSpacing.s),
          Text(
            '${s.lastPayment}: ${lastPaymentAt == null ? s.notYet : formatDate(lastPaymentAt!)}',
            style: text.bodySmall?.copyWith(color: Colors.white70),
          ),
        ],
      ),
    );
  }
}

/// Quick action tile; with no [onTap] it is shown disabled with an explanation.
class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    this.onTap,
    this.caption,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final color = enabled ? AppColors.primary : AppColors.textMuted;
    final tile = HoverLift(
      enabled: enabled,
      scale: 1.03,
      highlightBorder: true,
      child: PressFeedback(
        enabled: enabled,
        child: Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: AppSpacing.l,
                horizontal: AppSpacing.s,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: color),
                  const SizedBox(height: AppSpacing.s),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: TextStyle(
                      color: enabled ? null : AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (enabled) return tile;
    // Disabled action stays visible with its reason, for touch (tap) and pointer (hover) users.
    return Tooltip(
      message: caption ?? '',
      triggerMode: TooltipTriggerMode.tap,
      child: Semantics(
        enabled: false,
        button: true,
        hint: caption,
        child: tile,
      ),
    );
  }
}
