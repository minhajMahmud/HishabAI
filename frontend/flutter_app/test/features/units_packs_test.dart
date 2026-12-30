import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/core/localization/app_strings.dart';
import 'package:hishab_ai/features/inventory/presentation/widgets/product_row.dart';
import 'package:hishab_ai/features/transactions/data/repositories/sqflite_merchant_operations_repository.dart';
import 'package:hishab_ai/features/transactions/presentation/widgets/product_picker_sheet.dart';
import 'package:hishab_ai/shared/models/merchant_records.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Buy in sacks, sell in sacks, kg and gram, open a sack: one stock number, sealed packs on top of it,
/// the same rules as the server (backend test_units_packs.py), on the real offline store.
void main() {
  const shop = 'shop-1';
  late SqfliteMerchantOperationsRepository repo;

  setUpAll(() => databaseFactory = databaseFactoryFfi);
  setUp(() async {
    await deleteDatabase('${await getDatabasesPath()}/hishab_ai.db');
    repo = SqfliteMerchantOperationsRepository();
  });

  const rice = Product(
    name: 'Miniket Rice',
    category: 'grocery',
    unit: 'কেজি',
    purchasePricePaisa: 6000,
    sellingPricePaisa: 7500,
    minimumStock: 0,
    packUnit: 'বস্তা',
    packQuantity: 20,
    packSellingPricePaisa: 145000,
  );

  Future<Product> product(String id) async =>
      (await repo.products(shop)).firstWhere((p) => p.id == id);

  Future<void> sell(
    String pid,
    double kg, {
    double? typed,
    String unit = '',
    double? factor,
  }) => repo.createTransaction(
    shop,
    TransactionDraft(
      kind: TransactionKind.sale,
      paidPaisa: (kg * 7500).round(),
      items: [
        TransactionItemDraft(
          productId: pid,
          quantity: kg,
          unitPricePaisa: 7500,
          enteredQuantity: typed,
          enteredUnit: unit,
          unitFactor: factor,
        ),
      ],
    ),
  );

  test(
    'stock stays one number; sealed packs follow sales and opening',
    () async {
      final supplier = await repo.saveSupplier(
        shop,
        const Supplier(name: 'Dhaka Traders'),
      );
      final p = await repo.saveProduct(shop, rice);
      expect(p.packSellingPricePaisa, 145000);
      await repo.createTransaction(
        shop,
        TransactionDraft(
          kind: TransactionKind.purchase,
          supplierId: supplier.id,
          paidPaisa: 1200000,
          items: [
            TransactionItemDraft(
              productId: p.id,
              quantity: 200,
              unitPricePaisa: 6000,
              enteredQuantity: 10,
              enteredUnit: 'বস্তা',
              unitFactor: 20,
            ),
          ],
        ),
      );
      Future<(double, double)> state() async {
        final x = await product(p.id);
        return (x.stock, x.sealedPacks);
      }

      expect(await state(), (200.0, 10.0));
      await sell(p.id, 20, typed: 1, unit: 'বস্তা', factor: 20);
      expect(await state(), (180.0, 9.0));
      await sell(p.id, 5); // no loose: a sack is opened
      expect(await state(), (175.0, 8.0));
      await sell(p.id, 2, typed: 2000, unit: 'গ্রাম', factor: 0.001);
      expect(await state(), (173.0, 8.0));
      expect((await product(p.id)).looseStock, 13);

      await repo.openPack(shop, p.id, 1);
      expect(await state(), (173.0, 7.0));
      expect(() => repo.openPack(shop, p.id, 8), throwsStateError);
      await sell(p.id, 7);
      expect(await state(), (166.0, 7.0));

      final history = await repo.inventoryMovements(shop, p.id);
      expect(history.first.stockAfter, 166);
      expect(history.first.stockBefore, 173);
      expect(history[1].packChange, -1); // the opened sack
      expect(history[1].quantityChange, 0);
      expect(
        (history.last.enteredQuantity, history.last.enteredUnit),
        (10, 'বস্তা'),
      );

      final ops = await repo.pendingOperations(shop, limit: 100);
      final open = ops.singleWhere((o) => o.type == 'stock.openPack');
      expect((open.payload['product_id'], open.payload['packs']), (p.id, 1));
      final purchase = ops.firstWhere((o) => o.type == 'transaction.create');
      final item = (purchase.payload['items']! as List).first as Map;
      expect(
        (item['entered_quantity'], item['entered_unit'], item['unit_factor']),
        (10, 'বস্তা', 20),
      );
    },
  );

  test('cancelling a sale in packs puts the pack back sealed', () async {
    final p = await repo.saveProduct(shop, rice, openingStock: 0);
    final supplier = await repo.saveSupplier(shop, const Supplier(name: 'S'));
    await repo.createTransaction(
      shop,
      TransactionDraft(
        kind: TransactionKind.purchase,
        supplierId: supplier.id,
        paidPaisa: 0,
        items: [
          TransactionItemDraft(
            productId: p.id,
            quantity: 40,
            unitPricePaisa: 6000,
            enteredQuantity: 2,
            enteredUnit: 'বস্তা',
            unitFactor: 20,
          ),
        ],
      ),
    );
    await sell(p.id, 20, typed: 1, unit: 'বস্তা', factor: 20);
    final sale = (await repo.transactions(shop))
        .firstWhere((t) => t.kind == TransactionKind.sale);
    expect(sale.items.single.enteredUnit, 'বস্তা');
    await repo.cancelTransaction(shop, sale.id, reason: 'mistake');
    final after = await product(p.id);
    expect((after.stock, after.sealedPacks), (40.0, 2.0));
  });

  test('bill line keeps the typed unit and uses the pack price on a sale', () {
    final p = Product(
      id: 'rice',
      name: rice.name,
      category: rice.category,
      unit: rice.unit,
      purchasePricePaisa: rice.purchasePricePaisa,
      sellingPricePaisa: rice.sellingPricePaisa,
      minimumStock: 0,
      stock: 200,
      packUnit: rice.packUnit,
      packQuantity: rice.packQuantity,
      packSellingPricePaisa: 145000,
    );
    final line = BillLine(p, quantity: 2, pricePaisa: 7500);
    line.switchUnit('বস্তা', sale: true);
    expect(
      line.price.text,
      isNot(contains('1500')),
    ); // not 20 x 75: the sack has its own price
    final draft = line.toDraft();
    expect((draft.quantity, draft.unitPricePaisa), (40.0, 7250));
    expect(
      (draft.enteredQuantity, draft.enteredUnit, draft.unitFactor),
      (2.0, 'বস্তা', 20.0),
    );
    expect(draft.totalPaisa, 290000);

    line.switchUnit('কেজি', sale: true);
    expect(
      line.toDraft().enteredQuantity,
      isNull,
    ); // typed in the stock unit: nothing extra kept
    line.dispose();
  });

  test('pack rule matches the server on edge cases', () {
    const sack = {'বস্তা': 20.0};
    // 9 sealed + 0 loose, sell 25 kg: opens 2 sacks (25 > 20).
    expect(packPlanFor(sack, 180, {'বস্তা': 9}, -25), {'বস্তা': -2});
    // More sacks typed than are sealed: only sealed ones count; the rest come from loose.
    expect(packPlanFor(sack, 50, {'বস্তা': 1}, -40, typed: {'বস্তা': 2}), {
      'বস্তা': -1,
    });
    // A smaller pack size set later never shows more sealed packs than the stock holds.
    expect(onHandPacksFor(sack, 30, {'বস্তা': 5}), {'বস্তা': 1});
    expect(packPlanFor(const {}, 10, const {}, -5), isEmpty);
    // Sizes 10/25/40 kg: bigger kept first; a loose sale opens the smallest.
    const sizes = {'S10': 10.0, 'S25': 25.0, 'S40': 40.0};
    expect(onHandPacksFor(sizes, 60, {'S10': 3, 'S25': 2}), {
      'S25': 2,
      'S10': 1,
    });
    expect(packPlanFor(sizes, 113, {'S25': 4, 'S10': 0}, -15), {'S25': -1});
    expect(packPlanFor(sizes, 123, {'S25': 4, 'S10': 1}, -15), {'S10': -1});
  });

  const eggUnits = UnitConfig(
    whole: true,
    displayUnit: 'Dozen',
    defaultSaleUnit: 'Hali',
    units: [
      ProductUnit(name: 'Hali', nameBn: 'হালি', factor: 4, pricePaisa: 5800),
      ProductUnit(name: 'Dozen', nameBn: 'ডজন', factor: 12, pricePaisa: 16800),
      ProductUnit(name: 'Tray', nameBn: 'ট্রে', factor: 30, pricePaisa: 42500),
      ProductUnit(name: 'Carton', nameBn: 'কার্টন', factor: 360, of: 'Tray'),
      ProductUnit(name: 'Crate', factor: 100, active: false),
    ],
  );
  const eggs = Product(
    name: 'Deshi Egg',
    category: 'grocery',
    unit: 'পিস',
    purchasePricePaisa: 1200,
    sellingPricePaisa: 1500,
    minimumStock: 0,
    unitConfig: eggUnits,
  );

  test(
    'egg units: one stock, own prices, whole numbers, mixed lines',
    () async {
      final p = await repo.saveProduct(shop, eggs, openingStock: 140);
      final saved = await product(p.id);
      expect(saved.unitConfig.units.map((u) => u.factor), [
        4,
        12,
        30,
        360,
        100,
      ]);
      expect(saved.unitConfig.defaultSaleUnit, 'Hali');

      final s = AppStrings.bn;
      expect(stockEquivalents(s, saved, 140), [
        '35 হালি',
        '11 ডজন + 8 পিস',
        '4 ট্রে + 20 পিস',
      ]);
      expect(stockText(s, saved, 140), '140 পিস (= 11 ডজন + 8 পিস)');
      expect(
        unitChoicesFor(saved),
        containsAll(['হালি', 'ডজন', 'ট্রে', 'কার্টন']),
      );
      expect(unitChoicesFor(saved), isNot(contains('Crate')));

      // A new sale line starts in the owner's sale unit at its own price.
      final hali = BillLine.start(saved, sale: true);
      expect(
        (hali.unit, hali.price.text, hali.totalPaisa),
        ('হালি', '58', 5800),
      );
      hali.quantity.text = '0.5';
      expect(hali.wholeOnlyBroken, isTrue);
      // ৳425 a tray is not a whole paisa per egg: the line still totals ৳425.
      final tray = BillLine(saved, pricePaisa: 1500)
        ..switchUnit('ট্রে', sale: true);
      expect((tray.totalPaisa, tray.toDraft().totalPaisa), (42500, 42500));
      // No price set for a carton: worked out from the egg price.
      final carton = BillLine(saved, pricePaisa: 1500)
        ..switchUnit('কার্টন', sale: true);
      expect(carton.price.text, '5400');
      final egg = BillLine(saved, pricePaisa: 1500, quantity: 0.5);
      expect(egg.wholeOnlyBroken, isTrue);

      // 1 ডজন + 2 হালি + 3 পিস: three lines, 23 eggs off one stock.
      final dozen = BillLine(saved, pricePaisa: 1500)
        ..switchUnit('ডজন', sale: true);
      final twoHali = BillLine(saved, pricePaisa: 1500, quantity: 2)
        ..switchUnit('হালি', sale: true);
      final three = BillLine(saved, pricePaisa: 1500, quantity: 3);
      final lines = [dozen, twoHali, three];
      await repo.createTransaction(
        shop,
        TransactionDraft(
          kind: TransactionKind.sale,
          paidPaisa: 32900,
          items: [for (final l in lines) l.toDraft()],
        ),
      );
      expect((await product(p.id)).stock, 117);
      final sale = (await repo.transactions(shop)).first;
      expect(sale.totalPaisa, 32900);
      expect(sale.items.first.enteredPricePaisa, 16800);
    },
  );

  test('repack loose stock back into sealed packs', () async {
    final supplier = await repo.saveSupplier(
      shop,
      const Supplier(name: 'Dhaka Traders'),
    );
    final p = await repo.saveProduct(shop, rice);
    await repo.createTransaction(
      shop,
      TransactionDraft(
        kind: TransactionKind.purchase,
        supplierId: supplier.id,
        paidPaisa: 1200000,
        items: [
          TransactionItemDraft(
            productId: p.id,
            quantity: 200,
            unitPricePaisa: 6000,
            enteredQuantity: 10,
            enteredUnit: 'বস্তা',
            unitFactor: 20,
          ),
        ],
      ),
    );
    await repo.openPack(shop, p.id, 2);
    expect((await product(p.id)).sealedPacks, 8);
    await repo.openPack(shop, p.id, -2);
    final back = await product(p.id);
    expect((back.stock, back.sealedPacks), (200, 10));
    expect(() => repo.openPack(shop, p.id, -1), throwsStateError);
  });

  test('sacks of 10, 25 and 40 kg each keep their own closed count', () async {
    const sacks = Product(
      name: 'Nazirshail Rice',
      category: 'grocery',
      unit: 'কেজি',
      purchasePricePaisa: 6000,
      sellingPricePaisa: 7500,
      minimumStock: 0,
      unitConfig: UnitConfig(
        units: [
          ProductUnit(
            name: 'Sack 10',
            nameBn: 'বস্তা ১০',
            factor: 10,
            sealed: true,
          ),
          ProductUnit(
            name: 'Sack 25',
            nameBn: 'বস্তা ২৫',
            factor: 25,
            sealed: true,
            pricePaisa: 180000,
          ),
          ProductUnit(
            name: 'Sack 40',
            nameBn: 'বস্তা ৪০',
            factor: 40,
            sealed: true,
          ),
        ],
      ),
    );
    final p = await repo.saveProduct(
      shop,
      sacks,
      openingStock: 113,
      openingPacks: {'Sack 25': 4},
    );
    Future<List<Object>> state() async {
      final x = await product(p.id);
      return [x.stock, x.sealedUnits, x.looseStock];
    }

    expect(await state(), [
      113.0,
      {'Sack 25': 4.0},
      13.0,
    ]);
    expect(
      sealedText(AppStrings.bn, await product(p.id)),
      '4 বস্তা ২৫ বন্ধ + 13 কেজি খোলা',
    );
    final supplier = await repo.saveSupplier(
      shop,
      const Supplier(name: 'Dhaka Traders'),
    );
    await repo.createTransaction(
      shop,
      TransactionDraft(
        kind: TransactionKind.purchase,
        supplierId: supplier.id,
        paidPaisa: 120000,
        items: [
          TransactionItemDraft(
            productId: p.id,
            quantity: 20,
            unitPricePaisa: 6000,
            enteredQuantity: 2,
            enteredUnit: 'বস্তা ১০',
            unitFactor: 10,
          ),
        ],
      ),
    );
    expect((await state())[1], {'Sack 25': 4.0, 'Sack 10': 2.0});

    // One 25 kg sack at its own price.
    final line = BillLine(await product(p.id), pricePaisa: 7500)
      ..switchUnit('বস্তা ২৫', sale: true);
    expect(line.totalPaisa, 180000);
    final sale = await repo.createTransaction(
      shop,
      TransactionDraft(
        kind: TransactionKind.sale,
        paidPaisa: 180000,
        items: [line.toDraft()],
      ),
    );
    expect(await state(), [
      108.0,
      {'Sack 25': 3.0, 'Sack 10': 2.0},
      13.0,
    ]);
    // 15 kg loose with 13 loose: the smallest sack is opened.
    await sell(p.id, 15);
    expect(await state(), [
      93.0,
      {'Sack 25': 3.0, 'Sack 10': 1.0},
      8.0,
    ]);

    await repo.openPack(shop, p.id, 1, unit: 'Sack 25');
    expect((await state())[1], {'Sack 25': 2.0, 'Sack 10': 1.0});
    await repo.openPack(shop, p.id, -1, unit: 'Sack 25');
    expect((await state())[1], {'Sack 25': 3.0, 'Sack 10': 1.0});

    await repo.cancelTransaction(shop, sale.id, reason: 'mistake');
    expect(await state(), [
      118.0,
      {'Sack 25': 4.0, 'Sack 10': 1.0},
      8.0,
    ]);
    final history = await repo.inventoryMovements(shop, p.id);
    expect(history.any((m) => m.unitPacks['Sack 25'] == -1), isTrue);
  });
}
