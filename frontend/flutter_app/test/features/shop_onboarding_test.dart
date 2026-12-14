import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/core/localization/app_strings.dart';
import 'package:hishab_ai/core/network/api_client.dart';
import 'package:hishab_ai/features/shop_profile/data/repositories/mock_shop_repository.dart';
import 'package:hishab_ai/features/shop_profile/domain/entities/shop.dart';
import 'package:hishab_ai/features/shop_profile/presentation/providers/shop_controller.dart';
import 'package:hishab_ai/features/shop_profile/presentation/screens/shop_setup_screen.dart';
import 'package:material_ui/material_ui.dart';

const en = AppStrings.en;

/// Server-like repository: can drop the response of a create that succeeded, and refuses a second shop.
class _FlakyShops extends MockShopRepository {
  int creates = 0;
  bool loseNextResponse = false;
  Completer<void>? hold;

  @override
  Future<Shop> save(Shop shop) async {
    if (shop.id.isEmpty) {
      creates++;
      await hold?.future;
      if (await findByOwner(shop.ownerUserId) != null) {
        throw const ApiException('ERR-SHOP-409', 409);
      }
      final stored = await super.save(shop);
      if (loseNextResponse) {
        loseNextResponse = false;
        throw const ApiException('ERR-SYNC-002', 0);
      }
      return stored;
    }
    return super.save(shop);
  }
}

class _RefusingShops extends MockShopRepository {
  @override
  Future<Shop> save(Shop shop) async =>
      throw const ApiException('ERR-SHOP-005', 400);
}

const _draft = Shop(
  ownerUserId: 'u1',
  shopName: 'Rahim Store',
  ownerName: 'Rahim',
  mobile: '01712345678',
  address: 'Maijdee',
  businessType: 'grocery',
);

void main() {
  test(
    'a lost create response is reported, and the retry finds the shop instead of making a second',
    () async {
      final repo = _FlakyShops()..loseNextResponse = true;
      final shops = ShopController(repo);
      await shops.loadFor('u1');

      expect(await shops.save(_draft), 'ERR-SYNC-002');
      expect(shops.shop, isNull); // never assumed created
      expect(shops.showWelcome, isFalse);

      expect(await shops.save(_draft), isNull);
      expect(shops.shop?.ownerUserId, 'u1');
      expect(shops.showWelcome, isTrue);
      expect(repo.creates, 2);
      expect(await repo.findByOwner('u1'), isNotNull);
    },
  );

  test('other server errors are shown by their own ID', () async {
    final shops = ShopController(_RefusingShops());
    await shops.loadFor('u1');
    expect(await shops.save(_draft), 'ERR-SHOP-005');
    expect(shops.shop, isNull);
  });

  testWidgets('create shop sends one request however often it is tapped', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(800, 2000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _FlakyShops()..hold = Completer<void>();
    final shops = ShopController(repo);
    await shops.loadFor('u1');
    var loggedOut = false;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: ShopSetupScreen(
          shops: shops,
          userId: 'u1',
          ownerName: 'Rahim',
          mobile: '01712345678',
          onLogout: () async => loggedOut = true,
        ),
      ),
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, en.shopName),
      'Rahim Store',
    );
    await tester.tap(find.text(en.businessType));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.businessTypeLabel('grocery')).last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, en.shopAddress),
      'Maijdee',
    );
    await tester.tap(find.text(en.next));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.next));
    await tester.pumpAndSettle();

    await tester.tap(find.text(en.createShop));
    await tester.pump();
    await tester.tap(find.byType(FilledButton).last, warnIfMissed: false);
    await tester.pump();
    repo.hold!.complete();
    await tester.pumpAndSettle();
    expect(repo.creates, 1);
    expect(shops.shop?.shopName, 'Rahim Store');

    // Leaving an unfinished setup asks first.
    await tester.tap(find.byTooltip(en.logout));
    await tester.pumpAndSettle();
    expect(find.textContaining(en.leaveSetupMessage), findsOneWidget);
    await tester.tap(find.text(en.cancel));
    await tester.pumpAndSettle();
    expect(loggedOut, isFalse);
  });
}
