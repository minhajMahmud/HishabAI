import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../../core/widgets/hishab_ui.dart';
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
      body: HxPage(
        children: [
          HxSection(s.language),
          HxSegments<String>(
            options: const [('bn', 'বাংলা'), ('en', 'English')],
            selected: locale.value.languageCode,
            onSelected: (v) => locale.value = Locale(v),
          ),
          const SizedBox(height: 20),
          HxSection(s.privacy),
          HxCard(
            children: [
              ListenableBuilder(
                listenable: aiConsent,
                builder: (context, _) => SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(s.aiConsent, style: Hx.title),
                  subtitle: Text(s.aiConsentDescription, style: Hx.subtitle),
                  value: aiConsent.value,
                  onChanged: (value) => aiConsent.value = value,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          HxSection(s.account),
          HxCard(
            children: [
              HxRow(
                leading: HxAvatar(user.fullName),
                title: user.fullName,
                subtitle: user.email == null
                    ? user.mobile
                    : '${user.mobile} · ${user.email}',
              ),
            ],
          ),
          const SizedBox(height: 20),
          HxButton(
            kind: HxButtonKind.white,
            icon: Icons.logout,
            label: s.logout,
            onPressed: () => _logout(context),
          ),
        ],
      ),
    );
  }
}
