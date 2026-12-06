import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import 'app.dart';
import 'features/transactions/data/repositories/sqflite_merchant_operations_repository.dart';

void main() {
  // sqflite has no native plugin on Windows/Linux; the FFI factory uses the bundled SQLite there.
  // The browser uses SQLite compiled to wasm (web/sqlite3.wasm, web/sqflite_sw.js).
  if (kIsWeb) {
    databaseFactory = databaseFactoryFfiWeb;
  } else if (defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.linux) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
  // OFL 1.1 requires the licence to travel with the bundled font; it appears on the licences page.
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Noto Sans Bengali',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  runApp(
    HishabApp(
      merchantOperationsRepository: SqfliteMerchantOperationsRepository(),
    ),
  );
}
