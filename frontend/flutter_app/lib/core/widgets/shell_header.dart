import 'package:material_ui/material_ui.dart';

import '../../features/transactions/presentation/providers/merchant_operations_controller.dart';
import '../localization/app_strings.dart';
import '../theme/app_theme.dart';
import 'hishab_ui.dart';

/// Actions every shop page offers in its header. Null hides an action (no permission).
class ShellActions extends InheritedWidget {
  const ShellActions({
    super.key,
    required this.operations,
    required this.onScanInvoice,
    required this.onNotifications,
    required super.child,
  });

  final MerchantOperationsController operations;

  /// Both get the page's own context, so the opened page stays inside the current tab.
  final void Function(BuildContext context)? onScanInvoice;
  final void Function(BuildContext context)? onNotifications;

  static ShellActions? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellActions>();

  @override
  bool updateShouldNotify(ShellActions oldWidget) =>
      operations != oldWidget.operations ||
      (onScanInvoice == null) != (oldWidget.onScanInvoice == null) ||
      (onNotifications == null) != (oldWidget.onNotifications == null);
}

/// Page header: back (or the shop mark on a tab's first page), title, "চালান স্ক্যান" and the bell.
class HxAppBar extends StatelessWidget implements PreferredSizeWidget {
  const HxAppBar(this.title, {super.key});

  final String title;

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    final shell = ShellActions.maybeOf(context);
    final canGoBack = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
    return AppBar(
      toolbarHeight: 64,
      leading: canGoBack
          ? null
          : const Icon(
              Icons.storefront_outlined,
              size: 30,
              color: AppColors.primary,
            ),
      title: FittedBox(fit: BoxFit.scaleDown, child: Text(title)),
      actions: [
        if (shell?.onScanInvoice case final scan?)
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: ScanPill(onTap: () => scan(context)),
          ),
        if (shell?.onNotifications case final open?)
          NotificationBell(
            operations: shell!.operations,
            onTap: () => open(context),
          ),
        const SizedBox(width: 8),
      ],
    );
  }
}

/// Gradient "চালান স্ক্যান" button.
class ScanPill extends StatelessWidget {
  const ScanPill({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: HxSurface(
      gradient: true,
      radius: 13,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.document_scanner_outlined,
                size: 19,
                color: Colors.white,
              ),
              const SizedBox(width: 6),
              Text(
                AppStrings.of(context).scanInvoice,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Bell with the number of unread notifications.
class NotificationBell extends StatelessWidget {
  const NotificationBell({
    super.key,
    required this.operations,
    required this.onTap,
  });

  final MerchantOperationsController operations;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: operations,
    builder: (context, _) {
      final unread = operations.notifications.where((n) => !n.isRead).length;
      return IconButton(
        tooltip: AppStrings.of(context).notifications,
        onPressed: onTap,
        icon: Badge(
          isLabelVisible: unread > 0,
          backgroundColor: AppColors.due,
          label: Text('$unread'),
          child: const Icon(
            Icons.notifications_none,
            size: 28,
            color: AppColors.text,
          ),
        ),
      );
    },
  );
}
