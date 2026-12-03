import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/responsive.dart';
import '../../data/models/portal_models.dart';

class CustomerPurchaseDetailScreen extends StatelessWidget {
  const CustomerPurchaseDetailScreen({
    super.key,
    required this.purchase,
    required this.shopName,
  });

  final PortalTransaction purchase;
  final String shopName;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.purchaseDetails)),
      body: ResponsiveContent(
        maxWidth: 640,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.l),
          children: [
            Text(shopName, style: Theme.of(context).textTheme.titleLarge),
            Text(
              formatDateTime(purchase.occurredAt),
              style: const TextStyle(color: AppColors.textMuted),
            ),
            if (purchase.cancelled)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.s),
                child: Chip(
                  avatar: const Icon(Icons.block, size: AppIconSize.s),
                  label: Text(s.cancelledPurchase),
                ),
              ),
            SectionHeader(s.itemCount(purchase.items.length)),
            Card(
              child: Column(
                children: [
                  for (final item in purchase.items)
                    ListTile(
                      title: Text(item.productName),
                      subtitle: Text(
                        '${_qty(item.quantity)} ${item.unit} × ${formatMoney(item.unitPricePaisa)}',
                      ),
                      trailing: MoneyText(item.totalPaisa),
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.m),
            Card(
              child: Column(
                children: [
                  ListTile(
                    title: Text(s.total),
                    trailing: MoneyText(purchase.totalPaisa),
                  ),
                  ListTile(
                    title: Text(s.paid),
                    subtitle: Text(
                      s.paymentMethodLabel(purchase.paymentMethod),
                    ),
                    trailing: MoneyText(purchase.paidPaisa),
                  ),
                  ListTile(
                    title: Text(s.due),
                    trailing: MoneyText(
                      purchase.duePaisa,
                      color: purchase.duePaisa > 0 ? AppColors.due : null,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _qty(double q) =>
      q == q.roundToDouble() ? q.toStringAsFixed(0) : q.toString();
}
