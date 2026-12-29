import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../domain/entities/shop.dart';
import '../providers/shop_controller.dart';
import '../widgets/shop_form.dart';

/// SCR-SHOP-02 Shop profile view/edit — FR-SHOP-02.
class ShopProfileScreen extends StatelessWidget {
  const ShopProfileScreen({super.key, required this.shops});

  final ShopController shops;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.shopProfile)),
      body: HxPage(
        children: [
          // Design header: large shop initial and name over the form.
          Column(
            children: [
              HxAvatar(shops.shop!.shopName, size: 72),
              const SizedBox(height: 8),
              Text(shops.shop!.shopName, style: Hx.title),
              const SizedBox(height: 16),
            ],
          ),
          ShopForm(
            initial: shops.shop!,
            submitLabel: s.saveChanges,
            onSubmit: (Shop shop) async {
              final error = await shops.save(shop);
              if (error == null && context.mounted) {
                showHxToast(context, s.saved);
              }
              return error;
            },
          ),
        ],
      ),
    );
  }
}
