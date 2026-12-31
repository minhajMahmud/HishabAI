import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens the account type dropdown on the registration form and picks [label].
Future<void> pickAccountType(WidgetTester tester, String label) async {
  await tester.tap(find.byKey(const ValueKey('account-type')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

/// Fills the shop fields of a shop keeper / merchant registration and picks [category] (a label).
Future<void> fillShop(WidgetTester tester, {required String name, required String address,
    required String nameLabel, required String addressLabel, required String categoryField,
    required String category}) async {
  await tester.enterText(find.widgetWithText(TextFormField, nameLabel), name);
  await tester.enterText(find.widgetWithText(TextFormField, addressLabel), address);
  await tester.ensureVisible(find.text(categoryField));
  await tester.tap(find.text(categoryField));
  await tester.pumpAndSettle();
  await tester.tap(find.text(category).last);
  await tester.pumpAndSettle();
}
