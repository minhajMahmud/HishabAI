import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hishab_ui.dart';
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
      body: HxPage(
        spacing: 12,
        children: [
          HxNotice(
            tone: HxTone.warning,
            icon: Icons.cloud_off_outlined,
            title: s.lastBackup,
            body: s.backupUnavailable,
          ),
          HxCard(
            children: [
              FutureBuilder<int>(
                future: _storageSize,
                builder: (context, snapshot) => HxRow(
                  leading: _icon(Icons.storage_outlined),
                  title: s.localStorageUsage,
                  subtitle: snapshot.hasError ? s.dataReadError : null,
                  trailingText: snapshot.hasData
                      ? _formatBytes(snapshot.data!)
                      : snapshot.hasError
                      ? '—'
                      : '…',
                ),
              ),
              HxRow(
                leading: _icon(Icons.sync_outlined),
                title: s.pendingRecords,
                trailingText: '${widget.operations.syncQueue.length}',
                onTap: widget.onOpenSyncStatus,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _icon(IconData icon) => Container(
    width: 40,
    height: 40,
    decoration: BoxDecoration(
      color: AppColors.primaryLight,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Icon(icon, color: AppColors.primary, size: 20),
  );

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
