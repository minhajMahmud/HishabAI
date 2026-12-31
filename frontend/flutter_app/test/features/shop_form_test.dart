import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/core/localization/app_strings.dart';
import 'package:hishab_ai/features/shop_profile/domain/entities/shop.dart';
import 'package:hishab_ai/features/shop_profile/presentation/widgets/shop_form.dart';
import 'package:material_ui/material_ui.dart';

const en = AppStrings.en;

void main() {
  testWidgets('saving an untouched shop profile says nothing changed and sends nothing', (tester) async {
    tester.view
      ..physicalSize = const Size(800, 3000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final sent = <Shop>[];
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: Scaffold(
          body: SingleChildScrollView(
            child: ShopForm(
              initial: Shop(
                id: 'shop-1',
                ownerUserId: 'u1',
                shopName: 'Rahim Store',
                ownerName: 'Rahim Uddin',
                mobile: '01712345678',
                address: 'Maijdee Bazar',
                businessType: Shop.businessTypes.first,
              ),
              submitLabel: en.saveChanges,
              onSubmit: (shop) async {
                sent.add(shop);
                return null;
              },
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text(en.saveChanges));
    await tester.pump();
    expect(sent, isEmpty);
    expect(find.text(en.noChanges), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'Rahim Store'), 'Rahim Store 2');
    await tester.tap(find.text(en.saveChanges));
    await tester.pumpAndSettle(const Duration(seconds: 5));
    expect(sent.single.shopName, 'Rahim Store 2');
  });
}
