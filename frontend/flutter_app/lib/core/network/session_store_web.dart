import 'package:web/web.dart' as web;

// shortcut: plain localStorage, because secure storage needs HTTPS and the LAN build is http; switch to flutter_secure_storage once served over HTTPS.
const _key = 'hishab.refresh_token';

Future<String?> readRefreshToken() async => web.window.localStorage.getItem(_key);

Future<void> writeRefreshToken(String? token) async => token == null
    ? web.window.localStorage.removeItem(_key)
    : web.window.localStorage.setItem(_key, token);

// Per browser tab, so a page reload reopens the tab the user was on.
const _sectionKey = 'hishab.section';

String? readLastSection() => web.window.sessionStorage.getItem(_sectionKey);

void writeLastSection(String name) =>
    web.window.sessionStorage.setItem(_sectionKey, name);

// Google's sign-in page, opened beside the app so the app keeps its state.
bool openInNewTab(String url) {
  web.window.open(url, '_blank');
  return true;
}
