import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../authentication/domain/entities/app_user.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';

/// SCR-SET-01 Settings — FR-AUTH-04, NFR-07.3, NFR-05.4, GAP-14.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.locale,
    required this.aiConsent,
    required this.user,
    required this.operations,
    required this.onLogout,
  });

  final ValueNotifier<Locale> locale;
  final ValueNotifier<bool> aiConsent;
  final AppUser user;
  final MerchantOperationsController operations;
  final Future<void> Function() onLogout;

  Future<void> _logout(BuildContext context) async {
    final s = AppStrings.of(context);
    final message = operations.syncQueue.isEmpty
        ? s.logoutConfirm
        : '${s.logoutConfirm}\n\n${s.logoutPendingSync}';
    final ok = await showConfirmDialog(
      context,
      message: message,
      confirmLabel: s.logout,
    );
    if (!ok || !context.mounted) return;
    final navigator = Navigator.of(context);
    await onLogout();
    navigator.popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.settings)),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.l),
        children: [
          Text(s.language, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: AppSpacing.s),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'bn', label: Text('বাংলা')),
              ButtonSegment(value: 'en', label: Text('English')),
            ],
            selected: {locale.value.languageCode},
            onSelectionChanged: (v) => locale.value = Locale(v.single),
          ),
          const SizedBox(height: AppSpacing.xl),
          Text(s.privacy, style: Theme.of(context).textTheme.titleMedium),
          ListenableBuilder(
            listenable: aiConsent,
            builder: (context, _) => SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(s.aiConsent),
              subtitle: Text(s.aiConsentDescription),
              value: aiConsent.value,
              onChanged: (value) => aiConsent.value = value,
            ),
          ),
          const SizedBox(height: AppSpacing.l),
          Text(s.account, style: Theme.of(context).textTheme.titleMedium),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.person_outline),
            title: Text(user.fullName),
            subtitle: Text(user.mobile),
          ),
          if (user.email != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.email_outlined),
              title: Text(user.email!),
            ),
          const SizedBox(height: AppSpacing.l),
          AppButton(
            label: s.logout,
            outlined: true,
            onPressed: () => _logout(context),
          ),
        ],
      ),
    );
  }
}
