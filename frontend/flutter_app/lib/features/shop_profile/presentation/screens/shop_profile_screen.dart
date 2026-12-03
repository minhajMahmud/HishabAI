import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/widgets/form_body.dart';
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
      body: FormBody(
        maxWidth: 600,
        child: ShopForm(
          initial: shops.shop!,
          submitLabel: s.saveChanges,
          onSubmit: (Shop shop) async {
            final error = await shops.save(shop);
            if (error == null && context.mounted) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(s.saved)));
            }
            return error;
          },
        ),
      ),
    );
  }
}
