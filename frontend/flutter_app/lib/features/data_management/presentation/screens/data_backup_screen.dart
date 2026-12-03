import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';

/// SCR-DATA-01 — FR-SEC-02, AMB-16. Backup status is read-only and not yet available locally.
class DataBackupScreen extends StatefulWidget {
  const DataBackupScreen({
    super.key,
    required this.operations,
    required this.onOpenSyncStatus,
  });

  final MerchantOperationsController operations;
  final VoidCallback onOpenSyncStatus;

  @override
  State<DataBackupScreen> createState() => _DataBackupScreenState();
}

class _DataBackupScreenState extends State<DataBackupScreen> {
  late final Future<int> _storageSize = widget.operations.localStorageBytes();

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.dataAndBackup)),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.l),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.cloud_off_outlined),
              title: Text(s.lastBackup),
              subtitle: Text(s.backupUnavailable),
            ),
          ),
          Card(
            child: FutureBuilder<int>(
              future: _storageSize,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return ListTile(
                    leading: const Icon(Icons.error_outline),
                    title: Text(s.localStorageUsage),
                    subtitle: Text(s.dataReadError),
                  );
                }
                if (!snapshot.hasData) {
                  return const ListTile(leading: CircularProgressIndicator());
                }
                return ListTile(
                  leading: const Icon(Icons.storage_outlined),
                  title: Text(s.localStorageUsage),
                  trailing: Text(_formatBytes(snapshot.data!)),
                );
              },
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.sync_outlined),
              title: Text(s.pendingRecords),
              trailing: Text('${widget.operations.syncQueue.length}'),
              onTap: widget.onOpenSyncStatus,
            ),
          ),
        ],
      ),
    );
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
