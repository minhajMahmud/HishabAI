import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/core/localization/app_strings.dart';
import 'package:hishab_ai/core/network/api_client.dart';
import 'package:hishab_ai/core/theme/app_theme.dart';
import 'package:hishab_ai/features/data_management/presentation/screens/data_backup_screen.dart';
import 'package:hishab_ai/features/transactions/presentation/providers/merchant_operations_controller.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_merchant_operations_repository.dart';

/// The server side of the backup API as the screen sees it.
class FakeBackupServer {
  bool connected = false;
  final calls = <String>[];
  Map<String, dynamic>? restoreBody;
  String runStatus = 'running';

  Map<String, dynamic> get status => {
    'configured': true,
    'status': connected ? 'connected' : 'disconnected',
    'google_email': connected ? 'owner@example.com' : '',
    'password_set': connected,
    'auto_enabled': false,
    'frequency': 'daily',
    'last_success_at': null,
    'next_due_at': null,
    'last_error': '',
    'last_run': null,
  };

  Map<String, dynamic> run(String state) => {
    'id': 'run-1',
    'kind': 'full',
    'trigger': 'manual',
    'status': state,
    'stage': state == 'running' ? 'uploading' : 'done',
    'attempts': 1,
    'error': '',
    'record_counts': {'customers': 1},
    'size_bytes': 2048,
    'created_at': '2026-12-30T10:00:00Z',
    'finished_at': null,
  };

  Future<http.Response> handle(http.Request r) async {
    final path = r.url.path.replaceFirst('/api/v1', '');
    calls.add('${r.method} $path');
    final Object? body = switch ('${r.method} $path') {
      'GET /backup/status' => status,
      'GET /backup/history' => [run(runStatus)],
      'GET /backup/storage' => {'limit': '1073741824', 'usage': '1048576'},
      'POST /backup/google/connect' => {
        'auth_url': 'https://accounts.google.com/o/oauth2/v2/auth?state=x',
      },
      'POST /backup/create' => run('running'),
      'GET /backup/runs/run-1' => run(runStatus),
      'GET /backup/remote' => [
        {
          'file_id': 'f1',
          'backup_id': 'run-1',
          'shop_id': 'shop-1',
          'kind': 'full',
          'created_at': '2026-12-30T10:00:00Z',
          'size_bytes': 2048,
          'same_shop': true,
        },
      ],
      'POST /backup/restore/preview' => {
        'summary': {
          'customers': {'new': 2, 'identical': 1, 'conflict': 0},
        },
      },
      'POST /backup/restore' => () {
        restoreBody = jsonDecode(r.body) as Map<String, dynamic>;
        return {'restored': true};
      }(),
      _ => null,
    };
    return body == null
        ? http.Response('{"error":{"id":"ERR-API-404"}}', 404)
        : http.Response(
            jsonEncode(body),
            200,
            headers: {'content-type': 'application/json'},
          );
  }
}

Future<FakeBackupServer> _open(WidgetTester tester) async {
  final server = FakeBackupServer();
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      locale: const Locale('en'),
      supportedLocales: AppStrings.supportedLocales,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: DataBackupScreen(
        operations: MerchantOperationsController(
          FakeMerchantOperationsRepository(),
        )..load('shop-1'),
        api: ApiClient(
          'http://server.test',
          httpClient: MockClient(server.handle),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return server;
}

void main() {
  testWidgets('owner connects Google, backs up and sees the stages', (
    tester,
  ) async {
    final server = await _open(tester);
    expect(find.text('Not connected'), findsOneWidget);

    await tester.tap(find.text('Connect Google account'));
    await tester.pumpAndSettle();
    // No browser in tests: the link is shown to copy, never a token or secret.
    expect(find.textContaining('accounts.google.com'), findsOneWidget);
    await tester.tap(find.text('Copy link'));
    await tester.pumpAndSettle();

    server.connected = true;
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();
    expect(find.text('owner@example.com'), findsOneWidget);
    expect(find.text('1.0 MB / 1.0 GB'), findsOneWidget);

    await tester.tap(find.text('Back up now'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Running · Uploading'), findsOneWidget);
    server.runStatus = 'succeeded';
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Running · Uploading'), findsNothing);
    expect(find.text('Done'), findsOneWidget);
  });

  testWidgets('restore shows a preview and needs confirmation', (tester) async {
    final server = await _open(tester);
    server.connected = true;
    server.runStatus = 'succeeded';
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Restore from backup'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore from backup'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.cloud_done_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'shop-backup-pass');
    await tester.tap(find.text('Check'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('To add: 2, already here: 1, different: 0'),
      findsOneWidget,
    );
    expect(server.restoreBody, isNull); // nothing written before confirming
    await tester.tap(find.widgetWithText(FilledButton, 'Restore'));
    await tester.pumpAndSettle();
    expect(server.restoreBody, {
      'file_id': 'f1',
      'password': 'shop-backup-pass',
      'confirm': true,
    });
    expect(find.text('Records restored from the backup'), findsOneWidget);
  });
}
