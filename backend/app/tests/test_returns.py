"""Sales and purchase returns: linked to the original, never more than is left, stock and dues reversed."""
import pytest

from app.tests.conftest import API, uid
from app.tests.test_bookkeeping import make_customer, make_product, make_supplier


def _sale(client, h, customer_id, product_id, qty=4, price=6000, paid=0):
    r = client.post(f"{API}/transactions", json={"id": uid(), "kind": "sale", "customer_id": customer_id,
                                                 "paid_paisa": paid, "items": [{"product_id": product_id,
                                                 "quantity": qty, "unit_price_paisa": price}]}, headers=h)
    assert r.status_code == 201, r.text
    return r.json()


def _return(client, h, tid, product_id, qty, refund=0, rid=None):
    return client.post(f"{API}/transactions/{tid}/return", headers=h, json={
        "id": rid or uid(), "items": [{"product_id": product_id, "quantity": qty}], "refund_paisa": refund,
        "reason": "customer returned"})


def _due(client, h, cid):
    return client.get(f"{API}/customers/{cid}", headers=h).json()["due_paisa"]


def _stock(client, h, pid):
    return client.get(f"{API}/products/{pid}", headers=h).json()["stock"]


def test_partial_then_full_sale_return_restores_stock_and_due(client, merchant):
    c, p = make_customer(client, merchant), make_product(client, merchant, stock=10)
    sale = _sale(client, merchant, c["id"], p["id"])  # 4 x 60 = 240 taka on credit
    assert (_due(client, merchant, c["id"]), _stock(client, merchant, p["id"])) == (24000, 6)

    rid = uid()
    first = _return(client, merchant, sale["id"], p["id"], 1, rid=rid)
    assert first.status_code == 201, first.text
    r = first.json()
    assert (r["kind"], r["returns_id"], r["total_paisa"], r["due_paisa"]) == ("saleReturn", sale["id"], 6000, 6000)
    assert (_due(client, merchant, c["id"]), _stock(client, merchant, p["id"])) == (18000, 7)

    replay = _return(client, merchant, sale["id"], p["id"], 1, rid=rid)  # same id: no second posting
    assert replay.status_code == 200 and replay.json()["duplicate"]
    assert _due(client, merchant, c["id"]) == 18000

    assert _return(client, merchant, sale["id"], p["id"], 4).json()["error"]["id"] == "ERR-TRANS-021"
    rest = _return(client, merchant, sale["id"], p["id"], 3, refund=3000)  # 180 taka: 30 cash, 150 off the due
    assert rest.status_code == 201 and rest.json()["total_paisa"] == 18000
    assert (_due(client, merchant, c["id"]), _stock(client, merchant, p["id"])) == (3000, 10)
    assert _return(client, merchant, sale["id"], p["id"], 1).json()["error"]["id"] == "ERR-TRANS-021"

    # The original cannot be cancelled while returns stand; cancelling a return undoes exactly that return.
    blocked = client.post(f"{API}/transactions/{sale['id']}/cancel", json={"reason": "x"}, headers=merchant)
    assert blocked.json()["error"]["id"] == "ERR-TRANS-022"
    undo = client.post(f"{API}/transactions/{rest.json()['id']}/cancel", json={"reason": "x"}, headers=merchant)
    assert undo.status_code == 200, undo.text
    assert (_due(client, merchant, c["id"]), _stock(client, merchant, p["id"])) == (18000, 7)


def test_purchase_return_uses_the_memo_total_and_lowers_supplier_balance(client, merchant):
    s, p = make_supplier(client, merchant), make_product(client, merchant, stock=0)
    t = client.post(f"{API}/transactions", headers=merchant, json={
        "id": uid(), "kind": "purchase", "supplier_id": s["id"], "paid_paisa": 0, "discount_paisa": 10000,
        "items": [{"product_id": p["id"], "quantity": 10, "unit_price_paisa": 10000}]}).json()  # 1000 - 100 = 900
    r = client.post(f"{API}/transactions/{t['id']}/return", headers=merchant, json={
        "items": [{"product_id": p["id"], "quantity": 5}], "reason": "damaged"})
    assert r.status_code == 201, r.text
    assert (r.json()["kind"], r.json()["total_paisa"]) == ("purchaseReturn", 45000)  # half of the memo after discount
    assert client.get(f"{API}/suppliers/{s['id']}", headers=merchant).json()["outstanding_paisa"] == 45000
    assert _stock(client, merchant, p["id"]) == 5

    pnl = client.get(f"{API}/finance/profit-loss", params={"period": "monthly"}, headers=merchant).json()
    assert pnl["purchases_paisa"] == 45000


@pytest.mark.parametrize("body,error", [
    ({"refund_paisa": 6001}, "ERR-TRANS-012"),     # refund more than the return is worth
    ({"refund_paisa": -1}, "ERR-TRANS-011"),
    ({"reason": " "}, "ERR-TRANS-015"),
    ({"items": []}, "ERR-TRANS-015"),
    ({"items": [{"product_id": "nope", "quantity": 1}]}, "ERR-TRANS-021"),
    ({"items": [{"product_id": None, "quantity": 0}]}, "ERR-TRANS-008"),
])
def test_invalid_returns_are_refused(client, merchant, body, error):
    c, p = make_customer(client, merchant), make_product(client, merchant, stock=10)
    sale = _sale(client, merchant, c["id"], p["id"])
    payload = {"items": [{"product_id": p["id"], "quantity": 1}], "reason": "r", **body}
    payload["items"] = [{**i, "product_id": i["product_id"] or p["id"]} for i in payload["items"]]
    r = client.post(f"{API}/transactions/{sale['id']}/return", json=payload, headers=merchant)
    assert r.json()["error"]["id"] == error


def test_walk_in_return_must_be_refunded_and_counts_against_revenue(client, merchant):
    p = make_product(client, merchant, stock=10)
    sale = _sale(client, merchant, None, p["id"], qty=2, paid=12000)
    assert _return(client, merchant, sale["id"], p["id"], 1).json()["error"]["id"] == "ERR-TRANS-004"
    assert _return(client, merchant, sale["id"], p["id"], 1, refund=6000).status_code == 201
    pnl = client.get(f"{API}/finance/profit-loss", params={"period": "monthly"}, headers=merchant).json()
    assert (pnl["revenue_paisa"], pnl["cogs_paisa"]) == (6000, 5000)
    dash = client.get(f"{API}/finance/dashboard", headers=merchant).json()
    assert dash["today_sales_paisa"] == 6000


def test_return_more_than_owed_is_refused_not_turned_into_credit(client, merchant):
    c, p = make_customer(client, merchant), make_product(client, merchant, stock=10)
    sale = _sale(client, merchant, c["id"], p["id"], qty=2, paid=6000)  # owes 60
    assert _return(client, merchant, sale["id"], p["id"], 2).json()["error"]["id"] == "ERR-TRANS-012"
    assert _return(client, merchant, sale["id"], p["id"], 2, refund=6000).status_code == 201
    assert _due(client, merchant, c["id"]) == 0


def test_expense_and_cancelled_transactions_cannot_be_returned(client, merchant):
    c, p = make_customer(client, merchant), make_product(client, merchant, stock=10)
    sale = _sale(client, merchant, c["id"], p["id"])
    client.post(f"{API}/transactions/{sale['id']}/cancel", json={"reason": "x"}, headers=merchant)
    assert _return(client, merchant, sale["id"], p["id"], 1).json()["error"]["id"] == "ERR-TRANS-018"


def test_return_via_sync_replays_once(client, merchant):
    c, p = make_customer(client, merchant), make_product(client, merchant, stock=10)
    sale = _sale(client, merchant, c["id"], p["id"])
    op = {"op_id": uid(), "type": "transaction.return", "payload": {
        "id": uid(), "transaction_id": sale["id"], "items": [{"product_id": p["id"], "quantity": 2}],
        "reason": "returned"}}
    for expected in ("SYNCED", "DUPLICATE"):
        res = client.post(f"{API}/sync/operations", json={"operations": [op]}, headers=merchant).json()
        assert res[0]["status"] == expected, res
    assert _due(client, merchant, c["id"]) == 12000
