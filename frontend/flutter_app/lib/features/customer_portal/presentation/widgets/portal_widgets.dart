import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/state_view.dart';
import '../../data/models/portal_models.dart';
import '../providers/customer_portal_controller.dart';

/// App-bar action to switch between linked shops (shown only when there is more than one).
class ShopSwitcherButton extends StatelessWidget {
  const ShopSwitcherButton({super.key, required this.controller});

  final CustomerPortalController controller;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    if (controller.shops.length < 2) return const SizedBox.shrink();
    return IconButton(
      tooltip: s.chooseShop,
      icon: const Icon(Icons.storefront_outlined),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (sheet) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.l,
                  0,
                  AppSpacing.l,
                  AppSpacing.s,
                ),
                child: Text(
                  s.chooseShop,
                  style: Theme.of(sheet).textTheme.titleMedium,
                ),
              ),
              for (final shop in controller.shops)
                ListTile(
                  leading: Icon(
                    shop.shopId == controller.selectedShopId
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                  ),
                  title: Text(shop.shopName),
                  subtitle: Text(s.shopLine(shop.shopAddress, shop.suspended)),
                  trailing: MoneyText(
                    shop.duePaisa,
                    color: shop.duePaisa > 0 ? AppColors.due : null,
                  ),
                  onTap: () {
                    Navigator.pop(sheet);
                    controller.selectShop(shop.shopId);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One purchase row: products bought, date, paid/due and total.
class PortalPurchaseTile extends StatelessWidget {
  const PortalPurchaseTile({super.key, required this.purchase, this.onTap});

  final PortalTransaction purchase;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final names = purchase.items
        .map((i) => i.productName)
        .where((n) => n.isNotEmpty);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: AppColors.primary.withValues(alpha: 0.12),
          foregroundColor: AppColors.primaryDark,
          child: const Icon(
            Icons.shopping_bag_outlined,
            size: AppIconSize.s + 2,
          ),
        ),
        title: Text(
          names.isEmpty ? s.itemCount(purchase.items.length) : names.join(', '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          [
            if (purchase.shopName.isNotEmpty) purchase.shopName,
            formatDateTime(purchase.occurredAt),
            if (purchase.kind.endsWith('Return')) s.returnLabel,
            if (purchase.cancelled)
              s.cancelledPurchase
            else if (purchase.duePaisa > 0)
              '${s.due}: ${formatMoney(purchase.duePaisa)}',
          ].join(' · '),
        ),
        trailing: MoneyText(
          purchase.totalPaisa,
          style: AppTypography.money(Theme.of(context).textTheme.titleMedium)
              ?.copyWith(
                decoration: purchase.cancelled
                    ? TextDecoration.lineThrough
                    : null,
              ),
        ),
      ),
    );
  }
}

/// Shows loading / error-with-retry / no-linked-shop states shared by every customer screen.
/// Returns null when the controller has a selected shop and content can be shown.
Widget? portalState(
  BuildContext context,
  CustomerPortalController controller,
  String mobile,
) {
  final s = AppStrings.of(context);
  if (controller.isLoading && controller.shops.isEmpty) {
    return const StateView.loading();
  }
  if (controller.errorId != null && controller.shops.isEmpty) {
    return StateView(
      icon: Icons.cloud_off_outlined,
      message: s.error(controller.errorId!),
      actionLabel: s.retry,
      onAction: controller.load,
    );
  }
  if (controller.selectedShop == null) {
    return StateView(
      icon: Icons.storefront_outlined,
      message: s.noLinkedShops(mobile),
      actionLabel: s.retry,
      onAction: controller.load,
    );
  }
  return null;
}
