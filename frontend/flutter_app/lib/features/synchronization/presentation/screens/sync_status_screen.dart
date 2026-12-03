import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../../features/transactions/presentation/providers/merchant_operations_controller.dart';

/// SCR-SYNC-01 — FR-SYNC-03..05, NFR-03.4, NFR-11.4. Lists operations not yet accepted by the server.
class SyncStatusScreen extends StatelessWidget {
  const SyncStatusScreen({super.key, required this.operations, this.onSyncNow});

  final MerchantOperationsController operations;

  /// Uploads pending records; returns an SRS error ID or null. Null when no backend is configured.
  final Future<String?> Function()? onSyncNow;

  Future<void> _sync(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final s = AppStrings.of(context);
    final error = await onSyncNow!();
    messenger.showSnackBar(
      SnackBar(content: Text(error == null ? s.syncComplete : s.error(error))),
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
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Card(
                  child: ListTile(
                    leading: const Icon(Icons.cloud_upload_outlined),
                    title: Text(
                      '${s.pendingSync}: ${operations.syncQueue.length}',
                    ),
                    subtitle: Text(
                      onSyncNow == null
                          ? s.localOnlyNotice
                          : s.serverSyncNotice,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: operations.syncQueue.length,
                  itemBuilder: (context, index) {
                    final item = operations.syncQueue[index];
                    return ListTile(
                      leading: const Icon(Icons.schedule),
                      title: Text(item.entityType),
                      subtitle: Text(item.createdAt.toLocal().toString()),
                      trailing: Chip(label: Text(item.status)),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
