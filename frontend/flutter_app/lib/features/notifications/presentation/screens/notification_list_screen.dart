import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';

/// SCR-NOTIF-01 — FR-NOTIF-01..04, GAP-15.
class NotificationListScreen extends StatefulWidget {
  const NotificationListScreen({
    super.key,
    required this.operations,
    required this.onOpenTarget,
  });

  final MerchantOperationsController operations;
  final void Function(MerchantNotification notification) onOpenTarget;

  @override
  State<NotificationListScreen> createState() => _NotificationListScreenState();
}

class _NotificationListScreenState extends State<NotificationListScreen> {
  MerchantNotificationType? _filter;
  late Future<void> _loading = widget.operations.refreshNotifications();

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.notifications),
        actions: [
          IconButton(
            tooltip: s.markAllRead,
            icon: const Icon(Icons.done_all),
            onPressed: () => _markAllRead(),
          ),
          IconButton(
            tooltip: s.retry,
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(
              () => _loading = widget.operations.refreshNotifications(),
            ),
          ),
        ],
      ),
      body: FutureBuilder<void>(
        future: _loading,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return StateView(
              icon: Icons.error_outline,
              message: s.error('ERR-NOTIF-001'),
            );
          }
          if (snapshot.connectionState != ConnectionState.done) {
            return const StateView.loading();
          }
          return AnimatedBuilder(
            animation: widget.operations,
            builder: (context, _) {
              final items = widget.operations.notifications.where(
                (notification) =>
                    _filter == null || notification.type == _filter,
              );
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Wrap(
                      spacing: 8,
                      children: [
                        _filterChip(s.allNotifications, null),
                        _filterChip(
                          s.stockNotifications,
                          MerchantNotificationType.lowStock,
                        ),
                        _filterChip(
                          s.dueNotifications,
                          MerchantNotificationType.customerDue,
                        ),
                        _filterChip(
                          s.supplierNotifications,
                          MerchantNotificationType.supplierOutstanding,
                        ),
                        _filterChip(
                          s.businessNotifications,
                          MerchantNotificationType.businessAlert,
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: items.isEmpty
                        ? StateView(
                            icon: Icons.notifications_none,
                            message: s.noNotifications,
                          )
                        : ListView(
                            children: [
                              for (final item in items)
                                Card(
                                  child: ListTile(
                                    leading: Icon(_icon(item.type)),
                                    title: Text(
                                      s.notificationTitle(item.type.name),
                                      style: item.isRead
                                          ? null
                                          : const TextStyle(
                                              fontWeight: FontWeight.bold,
                                            ),
                                    ),
                                    subtitle: Text(
                                      s.notificationDetail(
                                        item.type.name,
                                        item.targetName,
                                        _balance(item),
                                      ),
                                    ),
                                    trailing: item.isRead
                                        ? null
                                        : IconButton(
                                            tooltip: s.markNotificationRead,
                                            icon: const Icon(
                                              Icons.mark_email_read_outlined,
                                            ),
                                            onPressed: () => _markRead(item.id),
                                          ),
                                    onTap: () => _openTarget(item),
                                  ),
                                ),
                            ],
                          ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _filterChip(String label, MerchantNotificationType? type) =>
      FilterChip(
        label: Text(label),
        selected: _filter == type,
        onSelected: (_) => setState(() => _filter = type),
      );

  IconData _icon(MerchantNotificationType type) => switch (type) {
    MerchantNotificationType.lowStock => Icons.inventory_2_outlined,
    MerchantNotificationType.customerDue => Icons.people_outline,
    MerchantNotificationType.supplierOutstanding =>
      Icons.local_shipping_outlined,
    MerchantNotificationType.businessAlert => Icons.campaign_outlined,
  };

  String _balance(MerchantNotification item) {
    final amount = switch (item.type) {
      MerchantNotificationType.lowStock => null,
      MerchantNotificationType.customerDue =>
        widget.operations.customers
            .where((customer) => customer.id == item.targetId)
            .firstOrNull
            ?.duePaisa,
      MerchantNotificationType.supplierOutstanding =>
        widget.operations.suppliers
            .where((supplier) => supplier.id == item.targetId)
            .firstOrNull
            ?.outstandingPaisa,
      MerchantNotificationType.businessAlert => null,
    };
    return amount == null ? '' : formatMoney(amount);
  }

  Future<void> _markRead(String id) async {
    try {
      await widget.operations.markNotificationRead(id);
    } on DatabaseException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppStrings.of(context).error('ERR-NOTIF-001')),
          ),
        );
      }
    }
  }

  Future<void> _markAllRead() async {
    try {
      for (final notification in widget.operations.notifications) {
        if (!notification.isRead) {
          await widget.operations.markNotificationRead(notification.id);
        }
      }
    } on DatabaseException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppStrings.of(context).error('ERR-NOTIF-001')),
          ),
        );
      }
    }
  }

  Future<void> _openTarget(MerchantNotification item) async {
    await _markRead(item.id);
    if (!mounted) return;
    widget.onOpenTarget(item);
  }
}
