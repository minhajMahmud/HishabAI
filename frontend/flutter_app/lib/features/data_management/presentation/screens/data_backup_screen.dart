import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/session_store_io.dart'
    if (dart.library.js_interop) '../../../../core/network/session_store_web.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';

/// SCR-DATA-01 — FR-SEC-02. Local storage use plus the owner's Google Drive backup
/// (docs/deployment/google_drive_backup.md). Every Google call is made by the server; this screen
/// never sees a Google token, the client secret or the backup key.
class DataBackupScreen extends StatefulWidget {
  const DataBackupScreen({super.key, required this.operations, this.api});

  final MerchantOperationsController operations;

  /// Null without a backend: only local storage is shown.
  final ApiClient? api;

  @override
  State<DataBackupScreen> createState() => _DataBackupScreenState();
}

class _DataBackupScreenState extends State<DataBackupScreen> {
  late final Future<int> _storageSize = widget.operations.localStorageBytes();
  Map<String, dynamic>? _status;
  List<Map<String, dynamic>> _history = const [];
  Map<String, dynamic>? _drive;
  Map<String, dynamic>? _run; // the backup being watched
  String? _error;
  bool _busy = false;
  Timer? _poll;

  ApiClient get _api =>
      widget.api!; // only used once widget.api is known to be set

  @override
  void initState() {
    super.initState();
    if (widget.api != null) _load();
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final status = (await _api.get('/backup/status') as Map)
          .cast<String, dynamic>();
      final connected = status['status'] == 'connected';
      final history = connected
          ? (await _api.get('/backup/history') as List)
                .cast<Map<String, dynamic>>()
          : <Map<String, dynamic>>[];
      Map<String, dynamic>? drive;
      if (connected) {
        try {
          drive = (await _api.get('/backup/storage') as Map)
              .cast<String, dynamic>();
        } on ApiException {
          drive = null; // storage is a nice-to-have; the rest still works
        }
      }
      if (!mounted) return;
      setState(() {
        _status = status;
        _history = history;
        _drive = drive;
        _error = null;
      });
      final last = status['last_run'] as Map?;
      if (last != null && _active(last['status'])) _watch(last['id'] as String);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.errorId);
    }
  }

  bool _active(Object? status) => status == 'queued' || status == 'running';

  /// Runs [action]; shows its error and reloads the status either way.
  Future<void> _do(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } on ApiException catch (e) {
      if (mounted) _say(AppStrings.of(context).error(e.errorId));
    } finally {
      if (mounted) setState(() => _busy = false);
      await _load();
    }
  }

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _connect() async {
    String? url;
    await _do(
      () async => url =
          (await _api.post('/backup/google/connect') as Map)['auth_url']
              as String,
    );
    if (url == null || !mounted) return;
    _showLink(url!);
  }

  Future<void> _showLink(String url) async {
    final s = AppStrings.of(context);
    if (openInNewTab(url)) return _say(s.googleTabOpened);
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.connectGoogle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.openGoogleLink),
            const SizedBox(height: 12),
            SelectableText(url, style: const TextStyle(fontSize: 12)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              await Clipboard.setData(ClipboardData(text: url));
              if (mounted) _say(s.linkCopied);
            },
            child: Text(s.copyLink),
          ),
        ],
      ),
    );
  }

  Future<void> _disconnect() async {
    final s = AppStrings.of(context);
    final ok = await _confirm(s.disconnectGoogle, s.disconnectGoogleBody);
    if (ok) await _do(() => _api.post('/backup/google/disconnect'));
  }

  Future<void> _password() async {
    final s = AppStrings.of(context);
    final isSet = _status?['password_set'] == true;
    final current = TextEditingController();
    final next = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isSet ? s.changeBackupPassword : s.setBackupPassword),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            HxNotice(tone: HxTone.danger, title: s.backupPasswordWarning),
            if (isSet)
              TextField(
                controller: current,
                obscureText: true,
                decoration: InputDecoration(labelText: s.currentBackupPassword),
              ),
            TextField(
              controller: next,
              obscureText: true,
              decoration: InputDecoration(labelText: s.newBackupPassword),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.backupPassword),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (next.text.length < 8) return _say(s.error('ERR-BAK-004'));
    await _do(
      () => _api.put('/backup/password', {
        'password': next.text,
        if (isSet) 'current_password': current.text,
      }),
    );
  }

  Future<void> _settings({bool? auto, String? frequency}) => _do(
    () => _api.put('/backup/settings', {
      'auto_enabled': auto ?? _status?['auto_enabled'] == true,
      'frequency': frequency ?? _status?['frequency'] ?? 'daily',
    }),
  );

  Future<void> _backupNow() => _do(() async {
    final run = (await _api.post('/backup/create') as Map)
        .cast<String, dynamic>();
    setState(() => _run = run);
    if (_active(run['status'])) _watch(run['id'] as String);
  });

  /// Shows the running backup's stage until it ends.
  void _watch(String id) {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 2), (timer) async {
      try {
        final run = (await _api.get('/backup/runs/$id') as Map)
            .cast<String, dynamic>();
        if (!mounted) return timer.cancel();
        setState(() => _run = run);
        if (!_active(run['status'])) {
          timer.cancel();
          await _load();
        }
      } on ApiException {
        timer.cancel();
      }
    });
  }

  Future<void> _restore() async {
    final s = AppStrings.of(context);
    List<Map<String, dynamic>> remote;
    try {
      remote = (await _api.get('/backup/remote') as List)
          .cast<Map<String, dynamic>>();
    } on ApiException catch (e) {
      return _say(s.error(e.errorId));
    }
    if (!mounted) return;
    if (remote.isEmpty) return _say(s.noBackupsYet);
    final chosen = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(title: Text(s.chooseBackup, style: Hx.title)),
            for (final b in remote)
              ListTile(
                leading: const Icon(Icons.cloud_done_outlined),
                title: Text(formatDateTime(DateTime.parse(b['created_at']))),
                subtitle: Text(
                  '${s.backupKind(b['kind'] as String)} · ${_bytes(b['size_bytes'] as int)}'
                  '${b['same_shop'] == true ? '' : ' · ${s.otherShopBackup}'}',
                ),
                onTap: () => Navigator.pop(context, b),
              ),
          ],
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    final password = TextEditingController();
    final typed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.restoreBackup),
        content: TextField(
          controller: password,
          obscureText: true,
          autofocus: true,
          decoration: InputDecoration(labelText: s.backupPassword),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.checkBackup),
          ),
        ],
      ),
    );
    if (typed != true || !mounted) return;
    final body = {'file_id': chosen['file_id'], 'password': password.text};
    setState(() => _busy = true);
    try {
      final plan = (await _api.post('/backup/restore/preview', body) as Map)
          .cast<String, dynamic>();
      var add = 0, same = 0, differ = 0;
      for (final t in (plan['summary'] as Map).values) {
        add += t['new'] as int;
        same += t['identical'] as int;
        differ += t['conflict'] as int;
      }
      if (!mounted) return;
      if (differ > 0) return _say(s.error('ERR-BAK-013'));
      setState(() => _busy = false); // no spinner behind the question
      final ok = await _confirm(
        s.restoreNow,
        '${s.restorePreview(add, same, differ)}\n\n${s.restoreBody}',
      );
      if (!ok || !mounted) return;
      setState(() => _busy = true);
      await _api.post('/backup/restore', {...body, 'confirm': true});
      if (mounted) _say(s.restored);
    } on ApiException catch (e) {
      if (mounted) _say(s.error(e.errorId));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm(String title, String body) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(AppStrings.of(context).cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(title),
            ),
          ],
        ),
      ) ==
      true;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.dataAndBackup),
        actions: [
          if (widget.api != null)
            IconButton(
              tooltip: s.refresh,
              onPressed: _busy ? null : _load,
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: HxPage(
        spacing: 12,
        children: [
          ..._drivePart(s),
          HxCard(
            children: [
              FutureBuilder<int>(
                future: _storageSize,
                builder: (context, snapshot) => HxRow(
                  leading: _icon(Icons.storage_outlined),
                  title: s.localStorageUsage,
                  subtitle: snapshot.hasError ? s.dataReadError : null,
                  trailingText: snapshot.hasData
                      ? _bytes(snapshot.data!)
                      : snapshot.hasError
                      ? '—'
                      : '…',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _drivePart(AppStrings s) {
    if (widget.api == null) {
      return [HxNotice(icon: Icons.cloud_off_outlined, title: s.driveOffline)];
    }
    final st = _status;
    if (st == null) {
      return [
        _error == null
            ? const Center(child: CircularProgressIndicator())
            : HxNotice(tone: HxTone.danger, title: s.error(_error!)),
      ];
    }
    if (st['configured'] != true) {
      return [
        HxNotice(icon: Icons.cloud_off_outlined, title: s.driveNotConfigured),
      ];
    }
    final status = st['status'] as String;
    final connected = status == 'connected';
    final lastError = (st['last_error'] as String?) ?? '';
    final run = _run ?? st['last_run'] as Map<String, dynamic>?;
    final running = run != null && _active(run['status']);
    return [
      HxSection(s.driveBackup),
      HxNotice(
        tone: HxTone.info,
        icon: Icons.lock_outline,
        title: s.driveLeavesLan,
      ),
      if (lastError.isNotEmpty) HxNotice(tone: HxTone.danger, title: lastError),
      HxCard(
        children: [
          HxRow(
            leading: _icon(Icons.account_circle_outlined),
            title: s.googleAccount,
            subtitle: connected
                ? st['google_email'] as String
                : s.backupStatusText(status),
          ),
          if (!connected)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: HxButton(
                label: s.connectGoogle,
                icon: Icons.link,
                kind: HxButtonKind.filled,
                busy: _busy,
                onPressed: _connect,
              ),
            ),
          HxRow(
            leading: _icon(Icons.key_outlined),
            title: s.backupPassword,
            subtitle: st['password_set'] == true
                ? s.passwordIsSet
                : s.passwordNotSet,
            trailing: TextButton(
              onPressed: _busy ? null : _password,
              child: Text(
                st['password_set'] == true
                    ? s.changeBackupPassword
                    : s.setBackupPassword,
              ),
            ),
          ),
        ],
      ),
      if (connected) ...[
        HxCard(
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(s.autoBackup),
              value: st['auto_enabled'] == true,
              onChanged: _busy || st['password_set'] != true
                  ? null
                  : (v) => _settings(auto: v),
            ),
            if (st['auto_enabled'] == true)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: SegmentedButton<String>(
                  segments: [
                    ButtonSegment(value: 'daily', label: Text(s.daily)),
                    ButtonSegment(value: 'weekly', label: Text(s.weekly)),
                    ButtonSegment(value: 'monthly', label: Text(s.monthly)),
                  ],
                  selected: {st['frequency'] as String},
                  onSelectionChanged: _busy
                      ? null
                      : (v) => _settings(frequency: v.first),
                ),
              ),
            HxKeyValue(s.lastBackup, _when(st['last_success_at'], s)),
            if (st['auto_enabled'] == true)
              HxKeyValue(s.nextBackup, _when(st['next_due_at'], s)),
            if (_drive?['limit'] != null)
              HxKeyValue(
                s.driveStorage,
                '${_bytes(int.parse('${_drive!['usage'] ?? 0}'))} / ${_bytes(int.parse('${_drive!['limit']}'))}',
              ),
          ],
        ),
        if (running)
          HxNotice(
            tone: HxTone.info,
            icon: Icons.cloud_upload_outlined,
            title:
                '${s.backupStatusText(run['status'] as String)} · ${s.backupStage(run['stage'] as String? ?? '')}',
          ),
        HxButton(
          label: s.backupNow,
          icon: Icons.cloud_upload_outlined,
          kind: HxButtonKind.filled,
          busy: _busy || running,
          onPressed: st['password_set'] == true ? _backupNow : null,
        ),
        HxButton(
          label: s.restoreBackup,
          icon: Icons.settings_backup_restore,
          busy: _busy,
          onPressed: _restore,
        ),
        HxSection(s.backupHistory),
        HxCard(
          children: [
            if (_history.isEmpty) HxRow(title: s.noBackupsYet),
            for (final r in _history.take(10))
              HxRow(
                title: formatDateTime(
                  DateTime.parse(r['created_at'] as String),
                ),
                subtitle: [
                  s.backupKind(r['kind'] as String),
                  if (r['size_bytes'] != null) _bytes(r['size_bytes'] as int),
                  if ((r['error'] as String? ?? '').isNotEmpty)
                    s.error(r['error'] as String),
                ].join(' · '),
                trailingText: s.backupStatusText(r['status'] as String),
                trailingColor: switch (r['status']) {
                  'failed' => AppColors.due,
                  'succeeded' || 'skipped' => AppColors.primary,
                  _ => AppColors.text,
                },
              ),
          ],
        ),
        TextButton(
          onPressed: _busy ? null : _disconnect,
          child: Text(
            s.disconnectGoogle,
            style: const TextStyle(color: AppColors.due),
          ),
        ),
      ],
    ];
  }

  String _when(Object? iso, AppStrings s) =>
      iso == null ? s.never : formatDateTime(DateTime.parse(iso as String));

  Widget _icon(IconData icon) => Container(
    width: 40,
    height: 40,
    decoration: BoxDecoration(
      color: AppColors.primaryLight,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Icon(icon, color: AppColors.primary, size: 20),
  );

  String _bytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }
}
