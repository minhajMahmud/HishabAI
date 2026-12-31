import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/core/localization/app_strings.dart';
import 'package:hishab_ai/features/customer_portal/presentation/providers/customer_portal_controller.dart';
import 'package:hishab_ai/features/customer_portal/presentation/screens/customer_purchases_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_customer_portal_repository.dart';

const en = AppStrings.en;

void main() {
  testWidgets('purchases list every shop; payment filters narrow it', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(900, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = CustomerPortalController(sampleCustomerPortal());
    await controller.load();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: CustomerPurchasesScreen(
          controller: controller,
          customerMobile: '01811111111',
        ),
      ),
    );
    await tester.pumpAndSettle();
    // All shops by default; the bill names its shop. ৳900 bill, ৳400 paid: partly paid.
    expect(find.textContaining('Rahim Store'), findsOneWidget);
    await tester.tap(find.text(en.filterUnpaid));
    await tester.pumpAndSettle();
    expect(find.text('Soybean oil'), findsNothing);
    await tester.tap(find.text(en.filterPartial));
    await tester.pumpAndSettle();
    expect(find.text('Soybean oil'), findsOneWidget);
    await tester.tap(find.text(en.filterFullyPaid));
    await tester.pumpAndSettle();
    expect(find.text('Soybean oil'), findsNothing);
  });
}
