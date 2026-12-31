import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/core/localization/app_strings.dart';
import 'package:hishab_ai/core/network/api_client.dart';
import 'package:hishab_ai/features/customer_portal/data/models/portal_models.dart';
import 'package:hishab_ai/features/customer_portal/presentation/providers/customer_portal_controller.dart';
import 'package:hishab_ai/features/direct_payments/data/direct_payment_models.dart';
import 'package:hishab_ai/features/direct_payments/data/shop_payment_api.dart';
import 'package:hishab_ai/features/direct_payments/presentation/payment_requests_screen.dart';
import 'package:hishab_ai/features/direct_payments/presentation/portal_pay_screen.dart';
import 'package:hishab_ai/shared/models/merchant_records.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_customer_portal_repository.dart';

const en = AppStrings.en;

Widget host(Widget home) => MaterialApp(
  locale: const Locale('en'),
  supportedLocales: AppStrings.supportedLocales,
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  home: home,
);

void main() {
  setUp(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(800, 2400);
    view.devicePixelRatio = 1;
    addTearDown(view.reset);
  });

  test('the account name wins; the shop name stays as an alias', () {
    const c = Customer(name: 'Rahim bhai', accountName: 'Rahim Uddin');
    expect(c.displayName, 'Rahim Uddin');
    expect(c.alias, 'Rahim bhai');
    const plain = Customer(name: 'Rahim bhai');
    expect(plain.displayName, 'Rahim bhai');
    expect(plain.alias, '');
  });

  testWidgets('customer submits a bKash payment for verification', (
    tester,
  ) async {
    const shop = LinkedShop(
      shopId: 's1',
      shopName: 'Rahim Store',
      shopAddress: 'Noakhali',
      shopMobile: '01712345678',
      customerName: 'Karim',
      duePaisa: 50000,
    );
    final repo = FakeCustomerPortalRepository(
      linked: const [shop],
      methods: const [
        PaymentMethodSetting(method: 'bkash', accountNumber: '01712345678'),
      ],
    );
    final controller = CustomerPortalController(repo);
    await tester.pumpWidget(
      host(PortalPayScreen(controller: controller, shop: shop)),
    );
    await tester.pumpAndSettle();
    expect(find.text('01712345678'), findsWidgets);

    // No transaction ID: nothing is sent.
    await tester.tap(find.text(en.submitForVerification));
    await tester.pumpAndSettle();
    expect(repo.submitted, isEmpty);

    await tester.enterText(
      find.widgetWithText(TextFormField, en.transactionIdLabel),
      'abc12345xy',
    );
    await tester.tap(find.text(en.submitForVerification));
    await tester.pumpAndSettle();
    expect(repo.submitted, hasLength(1));
    expect(repo.submitted.single.amountPaisa, 50000);
    expect(repo.submitted.single.method, 'bkash');
    expect(repo.submitted.single.status, 'pending');
  });

  testWidgets('shop verifies a pending request once, then syncs', (
    tester,
  ) async {
    var status = 'pending';
    final calls = <String>[];
    Map<String, Object?> row() => {
      'id': 'pr1',
      'shop_id': 's1',
      'shop_name': 'Rahim Store',
      'customer_id': 'c1',
      'customer_name': 'Karim',
      'method': 'bkash',
      'to_number': '01712345678',
      'amount_paisa': 20000,
      'external_txn_id': 'ABC12345XY',
      'paid_at': '2027-01-01T08:00:00Z',
      'status': status,
      'created_at': '2027-01-01T08:01:00Z',
    };
    final client = MockClient((request) async {
      calls.add('${request.method} ${request.url.path}');
      if (request.url.path.endsWith('/verify')) {
        status = 'verified';
        return http.Response(jsonEncode(row()), 200);
      }
      return http.Response(jsonEncode([row()]), 200);
    });
    var synced = 0;
    await tester.pumpWidget(
      host(
        PaymentRequestsScreen(
          api: ShopPaymentApi(
            ApiClient('http://server.test', httpClient: client),
          ),
          onRecorded: () async => synced++,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('ABC12345XY'), findsWidgets);

    await tester.tap(find.text(en.verifyPayment));
    await tester.pumpAndSettle();
    // Confirm dialog: its own verify button.
    await tester.tap(find.text(en.verifyPayment).last);
    await tester.pumpAndSettle();

    expect(
      calls.where((c) => c.endsWith('/payment-requests/pr1/verify')),
      hasLength(1),
    );
    expect(synced, 1);
    expect(find.text(en.verifyPayment), findsNothing);
  });
}
