import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/features/finance/domain/usecases/profit_loss_calculator.dart';
import 'package:hishab_ai/features/transactions/data/repositories/sqflite_merchant_operations_repository.dart';
import 'package:hishab_ai/shared/models/merchant_records.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Sales and purchase returns on the real offline store (sqflite via FFI), mirroring the server rules.
void main() {
  const shop = 'shop-1';
  late SqfliteMerchantOperationsRepository repo;

  setUpAll(() => databaseFactory = databaseFactoryFfi);
  setUp(() async {
    await deleteDatabase('${await getDatabasesPath()}/hishab_ai.db');
    repo = SqfliteMerchantOperationsRepository();
  });

  Future<(Customer, Product)> seed() async {
    final customer = await repo.saveCustomer(
      shop,
      const Customer(name: 'Karim'),
    );
    final product = await repo.saveProduct(
      shop,
      const Product(
        name: 'Rice',
        category: 'grocery',
        unit: 'kg',
        purchasePricePaisa: 5000,
        sellingPricePaisa: 6000,
        minimumStock: 1,
      ),
      openingStock: 10,
    );
    return (customer, product);
  }

  Future<double> stock(String pid) async =>
      (await repo.products(shop)).firstWhere((p) => p.id == pid).stock;
  Future<int> due(String cid) async =>
      (await repo.customers(shop)).firstWhere((c) => c.id == cid).duePaisa;

  test('partial and full sale returns restore stock and due', () async {
    final (c, p) = await seed();
    final sale = await repo.createTransaction(
      shop,
      TransactionDraft(
        kind: TransactionKind.sale,
        customerId: c.id,
        paidPaisa: 0,
        items: [
          TransactionItemDraft(
            productId: p.id,
            quantity: 4,
            unitPricePaisa: 6000,
          ),
        ],
      ),
    );
    final first = await repo.returnTransaction(
      shop,
      sale.id,
      quantities: {p.id: 1},
      refundPaisa: 0,
      paymentMethod: 'CASH',
      reason: 'returned',
    );
    expect(
      (first.kind, first.totalPaisa, first.returnsId),
      (TransactionKind.saleReturn, 6000, sale.id),
    );
    expect((await stock(p.id), await due(c.id)), (7.0, 18000));

    await expectLater(
      repo.returnTransaction(
        shop,
        sale.id,
        quantities: {p.id: 4},
        refundPaisa: 0,
        paymentMethod: 'CASH',
        reason: 'too many',
      ),
      throwsStateError,
    );
    final rest = await repo.returnTransaction(
      shop,
      sale.id,
      quantities: {p.id: 3},
      refundPaisa: 3000,
      paymentMethod: 'CASH',
      reason: 'returned',
    );
    expect(rest.totalPaisa, 18000);
    expect((await stock(p.id), await due(c.id)), (10.0, 3000));

    await expectLater(
      repo.cancelTransaction(shop, sale.id, reason: 'x'),
      throwsStateError,
    );
    await repo.cancelTransaction(shop, rest.id, reason: 'undo');
    expect((await stock(p.id), await due(c.id)), (7.0, 18000));

    final ops = await repo.pendingOperations(shop);
    final ret = ops.firstWhere((o) => o.type == 'transaction.return');
    expect(ret.payload['transaction_id'], sale.id);
    expect(ret.payload['refund_paisa'], 0);
  });

  test('walk-in return must be refunded in full', () async {
    final (_, p) = await seed();
    final sale = await repo.createTransaction(
      shop,
      TransactionDraft(
        kind: TransactionKind.sale,
        paidPaisa: 12000,
        items: [
          TransactionItemDraft(
            productId: p.id,
            quantity: 2,
            unitPricePaisa: 6000,
          ),
        ],
      ),
    );
    await expectLater(
      repo.returnTransaction(
        shop,
        sale.id,
        quantities: {p.id: 1},
        refundPaisa: 0,
        paymentMethod: 'CASH',
        reason: 'r',
      ),
      throwsStateError,
    );
    final r = await repo.returnTransaction(
      shop,
      sale.id,
      quantities: {p.id: 1},
      refundPaisa: 6000,
      paymentMethod: 'CASH',
      reason: 'r',
    );
    expect(r.duePaisa, 0);
  });

  test('profit and loss nets sale returns at the original cost', () {
    final at = DateTime(2026, 12, 2, 10);
    TransactionRecord t(
      String id,
      TransactionKind kind,
      int total,
      double q, {
      String? returnsId,
    }) => TransactionRecord(
      id: id,
      kind: kind,
      totalPaisa: total,
      paidPaisa: total,
      duePaisa: 0,
      occurredAt: at,
      syncStatus: 'SYNCED',
      returnsId: returnsId,
      items: [
        TransactionItemDraft(productId: 'p', quantity: q, unitPricePaisa: 6000),
      ],
    );
    final summary = ProfitLossCalculator.calculate(
      transactions: [
        t('s', TransactionKind.sale, 12000, 2),
        t('r', TransactionKind.saleReturn, 6000, 1, returnsId: 's'),
      ],
      products: const [
        Product(
          id: 'p',
          name: 'Rice',
          category: 'g',
          unit: 'kg',
          purchasePricePaisa: 5000,
          sellingPricePaisa: 6000,
          minimumStock: 0,
        ),
      ],
      priceHistory: {
        'p': [
          ProductPriceChange(
            purchasePricePaisa: 5000,
            sellingPricePaisa: 6000,
            effectiveAt: DateTime(2026, 1, 1),
          ),
        ],
      },
      from: at,
      through: at,
    );
    expect((summary.revenuePaisa, summary.costOfGoodsSoldPaisa), (6000, 5000));
  });

  // One supplier name per shop on the offline store too (server rule ERR-SUP-006).
  test('a second supplier with the same name is refused; editing the same one is not', () async {
    final first = await repo.saveSupplier(shop, const Supplier(name: 'Karim Traders'));
    expect(
      () => repo.saveSupplier(shop, const Supplier(name: '  karim   TRADERS ')),
      throwsA(isA<ArgumentError>().having((e) => e.message, 'id', 'ERR-SUP-006')),
    );
    final edited = await repo.saveSupplier(
      shop,
      Supplier(id: first.id, name: 'Karim Traders', phone: '01911111111'),
    );
    expect(edited.phone, '01911111111');
    // Another shop may use the same name.
    await repo.saveSupplier('shop-2', const Supplier(name: 'Karim Traders'));
  });
}
