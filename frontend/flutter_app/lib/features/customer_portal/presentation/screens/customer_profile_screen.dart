import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/responsive.dart';
import '../../../authentication/domain/entities/app_user.dart';
import '../providers/customer_portal_controller.dart';

class CustomerProfileScreen extends StatelessWidget {
  const CustomerProfileScreen({
    super.key,
    required this.user,
    required this.controller,
    required this.locale,
    required this.onLogout,
  });

  final AppUser user;
  final CustomerPortalController controller;
  final ValueNotifier<Locale> locale;
  final Future<void> Function() onLogout;

  Future<void> _logout(BuildContext context) async {
    final s = AppStrings.of(context);
    final navigator = Navigator.of(context);
    final ok = await showConfirmDialog(
      context,
      message: s.logoutConfirm,
      confirmLabel: s.logout,
    );
    if (!ok) return;
    await onLogout();
    navigator.popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.profile)),
      body: ResponsiveContent(
        maxWidth: 640,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.l),
          children: [
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                  foregroundColor: AppColors.primaryDark,
                  child: Text(user.fullName.characters.first.toUpperCase()),
                ),
                title: Text(user.fullName),
                subtitle: Text(
                  [
                    user.mobile,
                    if (user.email != null) user.email!,
                  ].join(' · '),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.verified_outlined,
                      size: AppIconSize.s,
                      color: AppColors.success,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      s.verifiedNumber,
                      style: const TextStyle(color: AppColors.success),
                    ),
                  ],
                ),
              ),
            ),
            SectionHeader(s.linkedShops),
            AnimatedBuilder(
              animation: controller,
              builder: (context, _) => Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    if (controller.shops.isEmpty)
                      ListTile(title: Text(s.noLinkedShops(user.mobile))),
                    for (final shop in controller.shops)
                      ListTile(
                        leading: const Icon(Icons.storefront_outlined),
                        title: Text(shop.shopName),
                        subtitle: Text(s.shopLine(shop.shopAddress, shop.suspended)),
                        trailing: MoneyText(
                          shop.duePaisa,
                          color: shop.duePaisa > 0 ? AppColors.due : null,
                        ),
                        selected: shop.shopId == controller.selectedShopId,
                        onTap: () => controller.selectShop(shop.shopId),
                      ),
                  ],
                ),
              ),
            ),
            SectionHeader(s.language),
            ValueListenableBuilder(
              valueListenable: locale,
              builder: (context, value, _) => SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'bn', label: Text('বাংলা')),
                  ButtonSegment(value: 'en', label: Text('English')),
                ],
                selected: {value.languageCode},
                onSelectionChanged: (v) => locale.value = Locale(v.single),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            AppButton(
              label: s.logout,
              outlined: true,
              onPressed: () => _logout(context),
            ),
          ],
        ),
      ),
    );
  }
}
