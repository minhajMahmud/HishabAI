import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/form_body.dart';
import '../../../../core/widgets/responsive.dart';
import '../../domain/entities/shop.dart';

/// First screen after the server confirmed shop creation (AR-REG-01): the account now owns [shop].
/// Shows the profile summary and first steps only; a new shop has no figures, so none are shown.
class OwnerWelcomeScreen extends StatelessWidget {
  const OwnerWelcomeScreen({
    super.key,
    required this.shop,
    required this.onContinue,
  });

  final Shop shop;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);
    final steps = [
      (Icons.inventory_2_outlined, s.addProduct),
      (Icons.person_add_alt, s.addCustomer),
      (Icons.badge_outlined, s.addWorker),
      (Icons.point_of_sale, s.recordFirstSale),
    ];
    return Scaffold(
      body: FormBody(
        maxWidth: 560,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(
              Icons.storefront_rounded,
              size: 64,
              color: AppColors.primary,
            ),
            const SizedBox(height: AppSpacing.m),
            Text(
              s.welcomeTitle(shop.shopName),
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: AppSpacing.s),
            Text(
              s.welcomeHelp,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.xl),
            Card(
              child: ListTile(
                leading: const Icon(Icons.store_outlined),
                title: Text(shop.shopName),
                subtitle: Text(
                  [
                    if (shop.businessType != null)
                      s.businessTypeLabel(shop.businessType!),
                    shop.address,
                    ?shop.district,
                  ].join(' · '),
                ),
              ),
            ),
            SectionHeader(s.gettingStarted),
            Card(
              child: Column(
                children: [
                  for (final (icon, label) in steps)
                    ListTile(
                      leading: Icon(icon, color: AppColors.primary),
                      title: Text(label),
                      trailing: const Icon(Icons.radio_button_unchecked),
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            AppButton(label: s.goToDashboard, onPressed: onContinue),
          ],
        ),
      ),
    );
  }
}
