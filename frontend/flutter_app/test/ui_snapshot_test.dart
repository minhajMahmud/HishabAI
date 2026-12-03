// Visual review harness, not a regression test. Renders key screens with real fonts at phone and tablet
// sizes and writes PNGs:  UI_SNAPSHOTS=/abs/out/dir flutter test test/ui_snapshot_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/app.dart';
import 'package:hishab_ai/core/localization/app_strings.dart';
import 'package:hishab_ai/core/routing/role_navigation.dart';
import 'package:hishab_ai/features/authentication/data/repositories/mock_auth_repository.dart';
import 'package:hishab_ai/features/shop_profile/data/repositories/mock_shop_repository.dart';
import 'package:hishab_ai/features/shop_profile/domain/entities/shop.dart';
import 'package:hishab_ai/shared/models/merchant_records.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_customer_portal_repository.dart';
import 'support/fake_merchant_operations_repository.dart';

final _out = Platform.environment['UI_SNAPSHOTS'] ?? '';
const bn = AppStrings.bn;

Future<void> _loadFonts() async {
  final sdk =
      Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable)
          .parent
          .parent
          .parent
          .parent
          .parent
          .parent
          .path;
  final material = '$sdk/bin/cache/artifacts/material_fonts';
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      if (File(f).existsSync()) {
        final bytes = File(f).readAsBytesSync();
        loader.addFont(Future.value(ByteData.view(bytes.buffer)));
      }
    }
    await loader.load();
  }

  await load('Roboto', [
    '$material/Roboto-Regular.ttf',
    '$material/Roboto-Medium.ttf',
    '$material/Roboto-Bold.ttf',
  ]);
  await load('MaterialIcons', ['$material/MaterialIcons-Regular.otf']);
  await load('Noto Sans Bengali', [
    '/usr/share/fonts/truetype/noto/NotoSansBengali-Regular.ttf',
    '/usr/share/fonts/truetype/noto/NotoSansBengali-Bold.ttf',
  ]);
}

FakeMerchantOperationsRepository _seeded() {
  final now = DateTime.now();
  return FakeMerchantOperationsRepository(
    customers: const [
      Customer(
        id: 'c1',
        name: 'করিম উদ্দিন',
        phone: '01811111111',
        duePaisa: 125000,
      ),
      Customer(id: 'c2', name: 'রহিমা বেগম', phone: '01922222222', duePaisa: 0),
    ],
    suppliers: const [
      Supplier(id: 's1', name: 'ঢাকা ট্রেডার্স', outstandingPaisa: 450000),
    ],
    products: [
      Product(
        id: 'p1',
        name: 'চাল (মিনিকেট)',
        category: 'grocery',
        unit: 'kg',
        purchasePricePaisa: 6000,
        sellingPricePaisa: 7000,
        minimumStock: 20,
        stock: 12,
        createdAt: now,
      ),
      Product(
        id: 'p2',
        name: 'সয়াবিন তেল',
        category: 'grocery',
        unit: 'litre',
        purchasePricePaisa: 16000,
        sellingPricePaisa: 18000,
        minimumStock: 5,
        stock: 40,
        createdAt: now,
      ),
    ],
    transactions: [
      TransactionRecord(
        id: 't1',
        kind: TransactionKind.sale,
        totalPaisa: 35000,
        paidPaisa: 35000,
        duePaisa: 0,
        paymentMethod: 'CASH',
        occurredAt: now,
        syncStatus: 'PENDING',
        items: const [
          TransactionItemDraft(
            productId: 'p1',
            quantity: 5,
            unitPricePaisa: 7000,
          ),
        ],
      ),
      TransactionRecord(
        id: 't2',
        kind: TransactionKind.sale,
        totalPaisa: 90000,
        paidPaisa: 40000,
        duePaisa: 50000,
        paymentMethod: 'CASH',
        occurredAt: now,
        syncStatus: 'PENDING',
        partyId: 'c1',
        partyName: 'করিম উদ্দিন',
        items: const [
          TransactionItemDraft(
            productId: 'p2',
            quantity: 5,
            unitPricePaisa: 18000,
          ),
        ],
      ),
      TransactionRecord(
        id: 't3',
        kind: TransactionKind.expense,
        totalPaisa: 15000,
        paidPaisa: 15000,
        duePaisa: 0,
        paymentMethod: 'CASH',
        occurredAt: now,
        syncStatus: 'SYNCED',
        items: const [],
        note: 'electricity: বিল',
      ),
    ],
  );
}

Future<void> Function(String) _shooter(
  WidgetTester tester,
  GlobalKey key,
  String name,
) => (label) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_out/${name}_$label.png')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
};

Future<void> _login(WidgetTester tester, String mobile, String password) async {
  await tester.enterText(find.byType(TextFormField).at(0), mobile);
  await tester.enterText(find.byType(TextFormField).at(1), password);
  await tester.tap(find.text(bn.login));
  await tester.pump();
}

const _sizes = [
  ('phone', Size(390, 844)),
  ('tablet', Size(1024, 768)),
  ('desktop', Size(1440, 900)),
];

void main() {
  for (final (name, size) in [..._sizes, ('small', const Size(360, 640))]) {
    testWidgets('customer snapshots $name', (tester) async {
      await tester.runAsync(_loadFonts);
      final view = tester.view
        ..physicalSize = size * 2
        ..devicePixelRatio = 2;
      addTearDown(view.reset);
      final key = GlobalKey();
      final shot = _shooter(tester, key, 'customer_$name');
      final auth = MockAuthRepository();
      await auth.register(
        fullName: 'Karim',
        mobile: '01811111111',
        password: 'Karim@123',
        role: AppRole.customer,
      );
      await auth.requestPhoneVerification();
      await auth.confirmPhoneVerification(MockAuthRepository.resetCode);
      await auth.logout();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: HishabApp(
            authRepository: auth,
            merchantOperationsRepository: FakeMerchantOperationsRepository(),
            customerPortalRepository: sampleCustomerPortal(),
          ),
        ),
      );
      await _login(tester, '01811111111', 'Karim@123');
      await shot('01_home');
      await tester.tap(find.text(bn.purchases).last);
      await shot('02_purchases');
      await tester.tap(find.byType(ListTile).hitTestable().first);
      await shot('03_purchase_detail');
      expect(find.byType(BackButton), findsOneWidget);
      tester.state<NavigatorState>(find.byType(Navigator).last).pop();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text(bn.myLedger).last);
      await shot('04_ledger');
      await tester.tap(find.text(bn.profile).last);
      await shot('05_profile');
    }, skip: _out.isEmpty);
  }

  for (final (name, size) in [..._sizes, ('small', const Size(360, 640))]) {
    testWidgets('onboarding snapshots $name', (tester) async {
      await tester.runAsync(_loadFonts);
      final view = tester.view
        ..physicalSize = size * 2
        ..devicePixelRatio = 2;
      addTearDown(view.reset);
      final key = GlobalKey();
      final shot = _shooter(tester, key, 'onboarding_$name');
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: HishabApp(
            merchantOperationsRepository: FakeMerchantOperationsRepository(),
          ),
        ),
      );
      await tester.tap(find.text(bn.createAccount));
      await shot('01_register');
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'মোঃ রহিম');
      await tester.enterText(fields.at(1), '01812345678');
      await tester.enterText(fields.at(3), 'Rahim@123');
      await tester.enterText(fields.at(4), 'Rahim@123');
      await tester.ensureVisible(find.byType(Checkbox));
      await tester.tap(find.byType(Checkbox));
      await tester.ensureVisible(find.text(bn.register));
      await tester.tap(find.text(bn.register));
      await shot('02_shop_details');
      await tester.enterText(
        find.widgetWithText(TextFormField, bn.shopName),
        'রহিম জেনারেল স্টোর',
      );
      await tester.tap(find.text(bn.businessType));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text(bn.businessTypeLabel('grocery')).last);
      await tester.pump(const Duration(seconds: 1));
      await tester.enterText(
        find.widgetWithText(TextFormField, bn.shopAddress),
        'মাইজদী, নোয়াখালী',
      );
      await tester.ensureVisible(find.text(bn.next));
      await tester.tap(find.text(bn.next));
      await shot('03_business_settings');
      await tester.ensureVisible(find.text(bn.next));
      await tester.tap(find.text(bn.next));
      await shot('04_review');
      await tester.ensureVisible(find.text(bn.createShop));
      await tester.tap(find.text(bn.createShop));
      await shot('05_welcome');
      await tester.ensureVisible(find.text(bn.goToDashboard));
      await tester.tap(find.text(bn.goToDashboard));
      await shot('06_new_owner_dashboard');
    }, skip: _out.isEmpty);
  }

  for (final (name, size) in _sizes) {
    testWidgets('snapshots $name', (tester) async {
      await tester.runAsync(
        _loadFonts,
      ); // real file I/O must run outside fake async
      final view = tester.view
        ..physicalSize = size * 2
        ..devicePixelRatio = 2;
      addTearDown(view.reset);
      final key = GlobalKey();
      final shot = _shooter(tester, key, name);

      final auth = MockAuthRepository();
      await auth.register(
        fullName: 'Rahim',
        mobile: '01712345678',
        password: 'Rahim@123',
      );
      final shops = MockShopRepository();
      await shops.save(
        const Shop(
          ownerUserId: 'user-1',
          shopName: 'রহিম জেনারেল স্টোর',
          ownerName: 'Rahim',
          mobile: '01712345678',
          address: 'Noakhali',
          businessType: 'grocery',
          openingCashPaisa: 500000,
        ),
      );
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: HishabApp(
            authRepository: auth,
            shopRepository: shops,
            merchantOperationsRepository: _seeded(),
          ),
        ),
      );
      await shot('01_login');
      await _login(tester, '01712345678', 'Rahim@123');
      await shot('02_dashboard');
      for (final (i, label) in [
        (1, '03_transactions'),
        (2, '04_voice'),
        (3, '05_khata'),
        (4, '06_more'),
      ]) {
        await tester.tap(
          find
              .text([bn.home, bn.transactions, bn.voice, bn.khata, bn.more][i])
              .last,
        );
        await shot(label);
        if (i == 2) {
          await tester.tap(find.text(bn.startDemoRecording));
          await shot('04b_voice_listening');
          await tester.tap(find.text(bn.cancel));
        }
        if (i == 3) {
          await tester.tap(find.text('করিম উদ্দিন'));
          await shot('05b_customer_khata');
          tester.state<NavigatorState>(find.byType(Navigator).last).pop();
          await tester.pump(const Duration(seconds: 1));
        }
      }
    }, skip: _out.isEmpty);
  }
}
