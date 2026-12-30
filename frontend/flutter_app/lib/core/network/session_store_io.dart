import 'package:flutter_secure_storage/flutter_secure_storage.dart';

// Refresh token survives an app restart on devices (Keychain / Keystore / DPAPI).
const _storage = FlutterSecureStorage();
const _key = 'refresh_token';

Future<String?> readRefreshToken() => _storage.read(key: _key);

Future<void> writeRefreshToken(String? token) => token == null
    ? _storage.delete(key: _key)
    : _storage.write(key: _key, value: token);

// Devices do not reload a page, so a restart starts on the first tab.
String? readLastSection() => null;

void writeLastSection(String name) {}

// No browser here: the caller shows the link to copy instead.
bool openInNewTab(String url) => false;
