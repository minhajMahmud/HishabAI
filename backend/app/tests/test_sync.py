from app.tests.conftest import API, uid


def op(kind, payload, op_id=None):
    return {"op_id": op_id or uid(), "type": kind, "payload": payload}


def test_offline_batch_applies_in_order_and_replays_safely(client, merchant):
    cid, pid, tid = uid(), uid(), uid()
    batch = [
        op("customer.upsert", {"id": cid, "name": "Karim", "opening_due_paisa": 1000}),
        op("product.upsert", {"id": pid, "name": "Rice", "category": "grocery", "unit": "kg",
                              "purchase_price_paisa": 5000, "selling_price_paisa": 6000, "opening_stock": 5}),
        op("transaction.create", {"id": tid, "kind": "sale", "customer_id": cid, "paid_paisa": 0,
                                  "occurred_at": "2026-11-30T10:00:00Z", "payment_method": "UNKNOWN",
                                  "items": [{"product_id": pid, "quantity": 2, "unit_price_paisa": 6000}]}),
        op("payment.create", {"id": uid(), "direction": "customerReceipt", "party_id": cid, "amount_paisa": 3000}),
        op("stock.adjust", {"id": uid(), "product_id": pid, "quantity_change": -1, "reason": "damaged"}),
    ]
    first = client.post(f"{API}/sync/operations", json={"operations": batch}, headers=merchant).json()
    assert [r["status"] for r in first] == ["SYNCED"] * 5, first
    second = client.post(f"{API}/sync/operations", json={"operations": batch}, headers=merchant).json()
    assert [r["status"] for r in second] == ["DUPLICATE"] * 5
    assert client.get(f"{API}/customers/{cid}", headers=merchant).json()["due_paisa"] == 1000 + 12000 - 3000
    assert client.get(f"{API}/products/{pid}", headers=merchant).json()["stock"] == 2
    t = client.get(f"{API}/transactions/{tid}", headers=merchant).json()
    assert t["source"] == "sync" and t["occurred_at"].startswith("2026-11-30T10:00")
    assert client.get(f"{API}/sync/status", headers=merchant).json()["applied"] == 5


def test_failed_operation_is_retryable_without_side_effects(client, merchant):
    pid, tid = uid(), uid()
    sale = op("transaction.create", {"id": tid, "kind": "sale", "paid_paisa": 6000,
                                     "items": [{"product_id": pid, "quantity": 1, "unit_price_paisa": 6000}]})
    result = client.post(f"{API}/sync/operations", json={"operations": [sale]}, headers=merchant).json()[0]
    assert result["status"] == "FAILED" and result["error_id"] == "ERR-TRANS-003"
    assert result["retryable"] is True
    assert client.get(f"{API}/transactions", headers=merchant).json() == []
    product = op("product.upsert", {"id": pid, "name": "Oil", "category": "grocery", "unit": "litre",
                                    "purchase_price_paisa": 5000, "selling_price_paisa": 6000, "opening_stock": 3})
    results = client.post(f"{API}/sync/operations", json={"operations": [product, sale]}, headers=merchant).json()
    assert [r["status"] for r in results] == ["SYNCED", "SYNCED"]
    status = client.get(f"{API}/sync/status", headers=merchant).json()
    assert (status["applied"], status["failed"]) == (2, 0)  # the earlier failure was retried successfully


def test_invalid_and_conflicting_operations(client, merchant):
    bad = client.post(f"{API}/sync/operations", json={"operations": [op("transaction.create", {"kind": "sale",
                                                                                              "items": "x"})]},
                      headers=merchant).json()[0]
    assert bad["error_id"] == "ERR-SYNC-004" and bad["retryable"] is False
    unknown = client.post(f"{API}/sync/operations", json={"operations": [op("ledger.delete", {})]},
                          headers=merchant).json()[0]
    assert unknown["error_id"] == "ERR-SYNC-004"
    op_id = uid()
    client.post(f"{API}/sync/operations", json={"operations": [op("supplier.upsert", {"id": uid(), "name": "A"}, op_id)]},
                headers=merchant)
    reuse = client.post(f"{API}/sync/operations",
                        json={"operations": [op("supplier.upsert", {"id": uid(), "name": "B"}, op_id)]},
                        headers=merchant).json()[0]
    assert reuse["status"] == "FAILED" and reuse["error_id"] == "ERR-SYNC-004"
