import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../../features/transactions/presentation/providers/merchant_operations_controller.dart';

/// SCR-SYNC-01 — FR-SYNC-03..05, NFR-03.4, NFR-11.4. Lists operations not yet accepted by the server.
class SyncStatusScreen extends StatelessWidget {
  const SyncStatusScreen({super.key, required this.operations, this.onSyncNow});

  final MerchantOperationsController operations;

  /// Uploads pending records; returns an SRS error ID or null. Null when no backend is configured.
  final Future<String?> Function()? onSyncNow;

  Future<void> _sync(BuildContext context) async {
    final s = AppStrings.of(context);
    final error = await onSyncNow!();
    if (!context.mounted) return;
    showHxToast(
      context,
      error == null ? s.syncComplete : s.error(error),
      error: error != null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.syncStatus),
        actions: [
          if (onSyncNow != null)
            IconButton(
              tooltip: s.syncNow,
              onPressed: () => _sync(context),
              icon: const Icon(Icons.sync),
            ),
        ],
      ),
      body: AnimatedBuilder(
        animation: operations,
        builder: (context, _) {
          if (operations.isLoading && operations.syncQueue.isEmpty) {
            return const StateView.loading();
          }
          if (operations.syncQueue.isEmpty) {
            return StateView(
              icon: Icons.cloud_done_outlined,
              message:
                  '${s.noPendingSync}\n${onSyncNow == null ? s.localOnlyNotice : s.serverSyncNotice}',
            );
          }
          return HxPage(
            spacing: 12,
            children: [
              HxNotice(
                tone: HxTone.warning,
                icon: Icons.cloud_upload_outlined,
                title: '${s.pendingSync}: ${operations.syncQueue.length}',
                body: onSyncNow == null
                    ? s.localOnlyNotice
                    : s.serverSyncNotice,
              ),
              if (onSyncNow != null)
                HxButton(
                  kind: HxButtonKind.filled,
                  icon: Icons.sync,
                  label: s.syncNow,
                  onPressed: () => _sync(context),
                ),
              HxCard(
                children: [
                  for (final item in operations.syncQueue)
                    HxRow(
                      title: item.entityType,
                      subtitle: formatDateTime(item.createdAt),
                      trailingText: item.status,
                      trailingColor: AppColors.warning,
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
