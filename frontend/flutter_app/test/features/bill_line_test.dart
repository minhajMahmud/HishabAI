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

  test('switching unit converts the typed price', () {
    final line = BillLine(rice, quantity: 10, pricePaisa: 6000);
    line.switchUnit('বস্তা');
    expect(line.price.text, '1500');
    line.switchUnit('কেজি');
    expect((line.price.text, line.totalPaisa), ('60', 60000));
  });
}
