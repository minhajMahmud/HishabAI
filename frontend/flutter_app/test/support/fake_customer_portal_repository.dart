import 'package:hishab_ai/core/network/api_client.dart';
import 'package:hishab_ai/features/customer_portal/data/models/portal_models.dart';
import 'package:hishab_ai/features/customer_portal/data/repositories/customer_portal_repository.dart';

/// In-memory customer portal data for widget and snapshot tests.
class FakeCustomerPortalRepository implements CustomerPortalRepository {
  FakeCustomerPortalRepository({
    this.linked = const [],
    this.purchases = const {},
    this.failWith,
  });

  final List<LinkedShop> linked;
  final Map<String, List<PortalTransaction>> purchases;
  final String? failWith;

  /// Times [shops] was called, so tests can see a refresh reach the server.
  int shopCalls = 0;

  Future<T> _guard<T>(T value) async {
    if (failWith != null) throw ApiException(failWith!, 0);
    return value;
  }

  @override
  Future<List<LinkedShop>> shops() {
    shopCalls++;
    return _guard(linked);
  }

  @override
  Future<PortalSummary> summary(String shopId) => _guard(
    PortalSummary(
      shop: linked.firstWhere((s) => s.shopId == shopId),
      recentTransactions: (purchases[shopId] ?? const []).take(5).toList(),
      transactionCount: (purchases[shopId] ?? const []).length,
    ),
  );

  @override
  Future<List<PortalTransaction>> transactions(
    String shopId, {
    DateTime? start,
    DateTime? end,
  }) => _guard(purchases[shopId] ?? const []);

  @override
  Future<List<PortalLedgerEntry>> ledger(String shopId) => _guard([
    PortalLedgerEntry(
      id: 'l1',
      kind: 'transaction',
      deltaPaisa: 90000,
      balancePaisa: 90000,
      occurredAt: DateTime(2026, 11, 30, 10),
    ),
    PortalLedgerEntry(
      id: 'l2',
      kind: 'payment',
      deltaPaisa: -40000,
      balancePaisa: 50000,
      occurredAt: DateTime(2026, 12, 1, 9),
    ),
  ]);

  @override
  Future<List<PortalPayment>> payments(String shopId) => _guard([
    PortalPayment(
      id: 'p1',
      amountPaisa: 40000,
      method: 'CASH',
      occurredAt: DateTime(2026, 12, 1, 9),
    ),
  ]);
}

FakeCustomerPortalRepository sampleCustomerPortal() =>
    FakeCustomerPortalRepository(
      linked: [
        LinkedShop(
          shopId: 's1',
          shopName: 'Rahim Store',
          shopAddress: 'Noakhali',
          shopMobile: '01712345678',
          customerName: 'Karim',
          duePaisa: 50000,
          lastPaymentAt: DateTime(2026, 12, 1, 9),
        ),
        const LinkedShop(
          shopId: 's2',
          shopName: 'Maa Pharmacy',
          shopAddress: 'Feni',
          shopMobile: '01733333333',
          customerName: 'Karim',
          duePaisa: 0,
        ),
      ],
      purchases: {
        's1': [
          PortalTransaction(
            id: 't1',
            occurredAt: DateTime(2026, 11, 30, 10),
            totalPaisa: 90000,
            paidPaisa: 40000,
            duePaisa: 50000,
            paymentMethod: 'CASH',
            cancelled: false,
            items: const [
              PortalItem(
                productName: 'Soybean oil',
                unit: 'litre',
                quantity: 5,
                unitPricePaisa: 18000,
                totalPaisa: 90000,
              ),
            ],
          ),
        ],
      },
    );
