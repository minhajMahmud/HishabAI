import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/core/network/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('a stored refresh token resumes the session after a reload', () async {
    FlutterSecureStorage.setMockInitialValues({'refresh_token': 'old'});
    final client = ApiClient(
      'http://api.test',
      persistSession: true,
      httpClient: MockClient((request) async {
        expect(request.url.path, '/api/v1/auth/refresh');
        expect(jsonDecode(request.body), {'refresh_token': 'old'});
        return http.Response(
          jsonEncode({'access_token': 'a', 'refresh_token': 'new', 'user': {}}),
          200,
        );
      }),
    );
    expect(await client.resumeSession(), isNotNull);
    expect(client.hasSession, isTrue);
    expect(await const FlutterSecureStorage().read(key: 'refresh_token'), 'new');
  });

  test('an expired token is removed; offline keeps it for next time', () async {
    FlutterSecureStorage.setMockInitialValues({'refresh_token': 'old'});
    final offline = ApiClient(
      'http://api.test',
      persistSession: true,
      httpClient: MockClient((_) async => throw http.ClientException('down')),
    );
    expect(await offline.resumeSession(), isNull);
    expect(await const FlutterSecureStorage().read(key: 'refresh_token'), 'old');

    final expired = ApiClient(
      'http://api.test',
      persistSession: true,
      httpClient: MockClient(
        (_) async => http.Response(
          jsonEncode({'error': {'id': 'ERR-SEC-001'}}),
          401,
        ),
      ),
    );
    expect(await expired.resumeSession(), isNull);
    await Future<void>.delayed(Duration.zero);
    expect(await const FlutterSecureStorage().read(key: 'refresh_token'), isNull);
  });

  test('two requests on an expired token share one refresh and stay signed in', () async {
    var refreshes = 0;
    var current = 'r1';
    var expired = false;
    final client = ApiClient(
      'http://api.test',
      httpClient: MockClient((request) async {
        if (request.url.path == '/api/v1/auth/refresh') {
          refreshes++;
          // The server rotates: only the current refresh token works, once.
          if (jsonDecode(request.body)['refresh_token'] != current) {
            return http.Response(jsonEncode({'error': {'id': 'ERR-SEC-001'}}), 401);
          }
          current = 'r${refreshes + 1}';
          await Future<void>.delayed(const Duration(milliseconds: 10));
          return http.Response(
            jsonEncode({'access_token': 'a2', 'refresh_token': current, 'user': {}}),
            200,
          );
        }
        if (request.headers['authorization'] == 'Bearer a1') {
          return http.Response(jsonEncode({'error': {'id': 'ERR-SEC-001'}}), 401);
        }
        return http.Response('{}', 200);
      }),
    )..onSessionExpired = () => expired = true;
    client.setSession({'access_token': 'a1', 'refresh_token': 'r1'});
    await Future.wait([client.get('/a'), client.get('/b')]);
    expect(refreshes, 1);
    expect(expired, isFalse);
    expect(client.hasSession, isTrue);
  });
}
