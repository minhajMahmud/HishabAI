import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'features/transactions/data/repositories/sqflite_merchant_operations_repository.dart';

void main() {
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
