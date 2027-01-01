import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/features/transactions/presentation/widgets/product_picker_sheet.dart';
import 'package:hishab_ai/shared/models/merchant_records.dart';

void main() {
  const rice = Product(
    id: 'p1',
    name: 'মিনিকেট চাল',
    category: 'মুদি',
    unit: 'কেজি',
    purchasePricePaisa: 6000,
    sellingPricePaisa: 7200,
    minimumStock: 0,
    baseName: 'চাল',
    variant: 'মিনিকেট',
    packUnit: 'বস্তা',
    packQuantity: 25,
  );

  test('a pack line is saved in the stock unit', () {
    final line = BillLine(rice, quantity: 2, pricePaisa: 150000, unit: 'বস্তা');
    expect(line.inPacks, isTrue);
    final item = line.toDraft();
    // 2 বস্তা × 25 = 50 কেজি at ৳60 per কেজি = ৳3000.
    expect((item.quantity, item.unitPricePaisa), (50, 6000));
    expect((line.totalPaisa, item.totalPaisa), (300000, 300000));
  });

  test('a purchase line carries the new selling price, a sale never', () {
    final line = BillLine(rice, quantity: 10, pricePaisa: 6500);
    expect(line.sell.text, '72');
    line.sell.text = '80';
    expect(line.toDraft(purchase: true).sellingPricePaisa, 8000);
    expect(line.toDraft().sellingPricePaisa, isNull);
    line.sell.text = '';
    expect(line.toDraft(purchase: true).sellingPricePaisa, isNull);
  });

  test('switching unit converts the typed price', () {
    final line = BillLine(rice, quantity: 10, pricePaisa: 6000);
    line.switchUnit('বস্তা');
    expect(line.price.text, '1500');
    line.switchUnit('কেজি');
    expect((line.price.text, line.totalPaisa), ('60', 60000));
  });

  test(
    'units convert to the stock unit, packs too, and never across kinds',
    () {
      const dal = Product(
        id: 'd',
        name: 'Mug Dal',
        category: 'Grocery',
        unit: 'কেজি',
        purchasePricePaisa: 9000,
        sellingPricePaisa: 10000,
        minimumStock: 0,
        packUnit: 'বস্তা',
        packQuantity: 25,
      );
      expect(unitFactor(dal, 'গ্রাম'), 0.001);
      expect(unitFactor(dal, 'kg'), 1);
      expect(unitFactor(dal, 'বস্তা'), 25);
      expect(unitFactor(dal, 'sack'), 25);
      expect(unitFactor(dal, 'পিস'), isNull);
      expect(unitChoicesFor(dal), containsAll(['কেজি', 'বস্তা', 'গ্রাম']));
      final line = BillLine(dal, quantity: 500, pricePaisa: 10, unit: 'গ্রাম');
      expect((line.stockQuantity, line.stockUnitPrice), (0.5, 10000));
      line.dispose();
    },
  );
}
