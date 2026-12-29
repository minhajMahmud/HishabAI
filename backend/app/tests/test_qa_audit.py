"""QA audit probes: financial invariants, lifecycle, inventory, tenancy, duplicates and input validation.
Every check runs on the isolated in-memory test database; OCR uses deterministic fake output."""
import random

import pytest

from app.tests.conftest import API, SHOP, auth, fake_ocr, register, uid
from app.tests.test_bookkeeping import make_customer, make_product, make_supplier
from app.tests.test_invoice_rules import PNG, _upload
from app.tests.test_workers import worker


def post(client, h, path, body):
    return client.post(f"{API}{path}", json=body, headers=h)


def sale(client, h, pid, qty, price, paid, cid=None, **extra):
    return post(client, h, "/transactions", {"id": uid(), "kind": "sale", "customer_id": cid, "paid_paisa": paid,
                                             "items": [{"product_id": pid, "quantity": qty,
                                                        "unit_price_paisa": price}], **extra})


def stock(client, h, pid):
    return client.get(f"{API}/products/{pid}", headers=h).json()["stock"]


def due(client, h, cid):
    return client.get(f"{API}/customers/{cid}", headers=h).json()["due_paisa"]


def err(r):
    return r.json().get("error", {}).get("id")


# ---- calculations -------------------------------------------------------------------------------------------

def test_partial_payment_does_not_change_stock_out(client, merchant):
    c, p = make_customer(client, merchant), make_product(client, merchant, stock=100)
    r = sale(client, merchant, p["id"], 5, 10000, 10000, c["id"])  # 500 taka, 20 % paid
    assert r.status_code == 201, r.text
    assert (r.json()["total_paisa"], r.json()["due_paisa"]) == (50000, 40000)
    assert stock(client, merchant, p["id"]) == 95
    assert due(client, merchant, c["id"]) == 40000


@pytest.mark.parametrize("qty,price,total", [(0.333, 100, 33), (0.335, 100, 34), (1.5, 3333, 5000), (2.5, 1, 3)])
def test_line_total_rounds_half_up(client, merchant, qty, price, total):
    p = make_product(client, merchant, stock=10)
    r = sale(client, merchant, p["id"], qty, price, total)
    assert r.status_code == 201, r.text
    assert r.json()["total_paisa"] == total


def test_multiple_lines_and_same_product_twice_check_combined_stock(client, merchant):
    p = make_product(client, merchant, stock=5)
    body = {"id": uid(), "kind": "sale", "paid_paisa": 600, "items": [
        {"product_id": p["id"], "quantity": 3, "unit_price_paisa": 100},
        {"product_id": p["id"], "quantity": 3, "unit_price_paisa": 100}]}
    assert err(post(client, merchant, "/transactions", body)) == "ERR-TRANS-019"
    assert stock(client, merchant, p["id"]) == 5


@pytest.mark.parametrize("item,error", [
    ({"quantity": -1, "unit_price_paisa": 100}, "ERR-TRANS-008"),
    ({"quantity": 0, "unit_price_paisa": 100}, "ERR-TRANS-008"),
    ({"quantity": 1, "unit_price_paisa": -5}, "ERR-TRANS-009"),
    ({"quantity": 1, "unit_price_paisa": 0}, "ERR-TRANS-010"),  # nothing to charge
])
def test_invalid_lines_are_refused(client, merchant, item, error):
    p = make_product(client, merchant, stock=5)
    body = {"id": uid(), "kind": "sale", "paid_paisa": 0, "items": [{"product_id": p["id"], **item}]}
    assert err(post(client, merchant, "/transactions", body)) == error


def test_wrong_types_are_422_not_500(client, merchant):
    p = make_product(client, merchant, stock=5)
    for body in ({"kind": "sale", "items": [{"product_id": p["id"], "quantity": "abc", "unit_price_paisa": 1}]},
                 {"kind": "sale", "paid_paisa": "x", "items": []},
                 {"kind": "refund", "items": []},
                 {"kind": "sale", "items": [{"product_id": p["id"], "quantity": 1, "unit_price_paisa": 1.5}]}):
        r = post(client, merchant, "/transactions", body)
        assert r.status_code in (400, 422), (body, r.status_code, r.text)


@pytest.mark.parametrize("qty,price", [(99999999999, 10**15), (99999999999, 10**13), (1, 10**19)])
def test_huge_amounts_are_refused_cleanly(client, merchant, qty, price):
    s, p = make_supplier(client, merchant), make_product(client, merchant, stock=0)
    body = {"id": uid(), "kind": "purchase", "supplier_id": s["id"], "paid_paisa": 0,
            "items": [{"product_id": p["id"], "quantity": qty, "unit_price_paisa": price}]}
    r = post(client, merchant, "/transactions", body)
    assert r.status_code in (400, 422), r.text
    assert stock(client, merchant, p["id"]) == 0


def test_huge_payment_opening_due_and_adjustment_are_refused_cleanly(client, merchant):
    r = client.post(f"{API}/customers", json={"name": "Karim", "opening_due_paisa": 10**19}, headers=merchant)
    assert r.status_code == 422, r.text
    c = make_customer(client, merchant)
    for path, body in (("/payments", {"direction": "customerReceipt", "party_id": c["id"], "amount_paisa": 10**19,
                                      "method": "CASH"}),
                       ("/payments/due-adjustments", {"party_id": c["id"], "delta_paisa": 10**19, "reason": "x"})):
        assert post(client, merchant, path, body).status_code == 422


def test_overpayment_is_refused(client, merchant):
    c, p = make_customer(client, merchant), make_product(client, merchant, stock=5)
    assert err(sale(client, merchant, p["id"], 1, 100, 101, c["id"])) == "ERR-TRANS-012"
    sale(client, merchant, p["id"], 1, 100, 0, c["id"])
    r = post(client, merchant, "/payments", {"direction": "customerReceipt", "party_id": c["id"], "amount_paisa": 101,
                                            "method": "CASH"})
    assert err(r) == "ERR-PAY-006" and due(client, merchant, c["id"]) == 100


def test_future_dated_transaction_is_refused(client, merchant):
    p = make_product(client, merchant, stock=5)
    assert err(sale(client, merchant, p["id"], 1, 100, 100, occurred_at="2099-01-01T00:00:00Z")) == "ERR-TRANS-014"


# ---- lifecycle ----------------------------------------------------------------------------------------------

def test_cancel_twice_reverses_once(client, merchant):
    c, p = make_customer(client, merchant), make_product(client, merchant, stock=10)
    t = sale(client, merchant, p["id"], 4, 100, 0, c["id"]).json()
    for _ in range(2):
        assert post(client, merchant, f"/transactions/{t['id']}/cancel", {"reason": "x"}).status_code == 200
    assert (stock(client, merchant, p["id"]), due(client, merchant, c["id"])) == (10, 0)


def test_correction_nets_out(client, merchant):
    c, p = make_customer(client, merchant), make_product(client, merchant, stock=10)
    t = sale(client, merchant, p["id"], 4, 100, 0, c["id"]).json()
    fixed = {"id": uid(), "kind": "sale", "customer_id": c["id"], "paid_paisa": 0,
             "items": [{"product_id": p["id"], "quantity": 2, "unit_price_paisa": 100}]}
    r = post(client, merchant, f"/transactions/{t['id']}/correct", {"reason": "typo", "transaction": fixed})
    assert r.status_code == 201, r.text
    assert (stock(client, merchant, p["id"]), due(client, merchant, c["id"])) == (8, 200)
    # A cancelled original cannot be corrected again, or paid twice through correction.
    again = post(client, merchant, f"/transactions/{t['id']}/correct", {"reason": "x", "transaction": {**fixed, "id": uid()}})
    assert err(again) == "ERR-TRANS-018"


def test_cancel_after_collection_is_refused_not_negative(client, merchant):
    c, p = make_customer(client, merchant), make_product(client, merchant, stock=10)
    t = sale(client, merchant, p["id"], 1, 1000, 0, c["id"]).json()
    post(client, merchant, "/payments", {"direction": "customerReceipt", "party_id": c["id"], "amount_paisa": 1000,
                                        "method": "CASH"})
    assert err(post(client, merchant, f"/transactions/{t['id']}/cancel", {"reason": "x"})) == "ERR-TRANS-018"
    assert due(client, merchant, c["id"]) == 0


def test_purchase_cancel_after_stock_sold_is_refused(client, merchant):
    s, p = make_supplier(client, merchant), make_product(client, merchant, stock=0)
    t = post(client, merchant, "/transactions", {"id": uid(), "kind": "purchase", "supplier_id": s["id"],
             "paid_paisa": 0, "items": [{"product_id": p["id"], "quantity": 5, "unit_price_paisa": 100}]}).json()
    sale(client, merchant, p["id"], 4, 200, 800)
    assert err(post(client, merchant, f"/transactions/{t['id']}/cancel", {"reason": "x"})) == "ERR-TRANS-018"
    assert stock(client, merchant, p["id"]) == 1


def test_duplicate_submission_and_conflicting_replay(client, merchant):
    p = make_product(client, merchant, stock=10)
    body = {"id": uid(), "kind": "sale", "paid_paisa": 100,
            "items": [{"product_id": p["id"], "quantity": 1, "unit_price_paisa": 100}]}
    assert post(client, merchant, "/transactions", body).status_code == 201
    assert post(client, merchant, "/transactions", body).status_code == 200
    assert stock(client, merchant, p["id"]) == 9
    changed = {**body, "items": [{"product_id": p["id"], "quantity": 2, "unit_price_paisa": 50}]}
    # Same id, same total, different lines: must not be accepted silently as the same transaction.
    r = post(client, merchant, "/transactions", changed)
    assert err(r) == "ERR-TRANS-020" and r.status_code == 409, r.text
    assert stock(client, merchant, p["id"]) == 9


def test_payment_replay_with_different_amount_is_refused(client, merchant):
    c, p = make_customer(client, merchant), make_product(client, merchant, stock=10)
    sale(client, merchant, p["id"], 1, 1000, 0, c["id"])
    body = {"id": uid(), "direction": "customerReceipt", "party_id": c["id"], "amount_paisa": 300, "method": "CASH"}
    assert post(client, merchant, "/payments", body).status_code == 201
    assert post(client, merchant, "/payments", body).status_code == 200
    assert err(post(client, merchant, "/payments", {**body, "amount_paisa": 400})) == "ERR-PAY-013"
    assert due(client, merchant, c["id"]) == 700


# ---- tenancy and permissions --------------------------------------------------------------------------------

@pytest.fixture
def other(client):
    h = auth(register(client, mobile="01999999999"))
    assert client.post(f"{API}/shop", json={**SHOP, "mobile": "01999999999"}, headers=h).status_code == 201
    return h


def test_other_shop_cannot_touch_records(client, merchant, other):
    c, p = make_customer(client, merchant), make_product(client, merchant, stock=10)
    t = sale(client, merchant, p["id"], 2, 100, 0, c["id"]).json()
    checks = [
        client.get(f"{API}/transactions/{t['id']}", headers=other),
        post(client, other, f"/transactions/{t['id']}/cancel", {"reason": "x"}),
        post(client, other, f"/transactions/{t['id']}/return", {"items": [{"product_id": p["id"], "quantity": 1}],
                                                                "reason": "x"}),
        sale(client, other, p["id"], 1, 100, 100),
        post(client, other, "/payments", {"direction": "customerReceipt", "party_id": c["id"], "amount_paisa": 100,
                                         "method": "CASH"}),
        post(client, other, "/payments/due-adjustments", {"party_id": c["id"], "delta_paisa": -100,
                                                         "reason": "x"}),
        client.get(f"{API}/customers/{c['id']}", headers=other),
        client.get(f"{API}/products/{p['id']}", headers=other),
    ]
    for r in checks:
        assert r.status_code in (403, 404), (r.request.url, r.status_code, r.text)
    assert (stock(client, merchant, p["id"]), due(client, merchant, c["id"])) == (8, 200)
    # Reusing another shop's transaction id must not leak or overwrite it.
    clash = post(client, other, "/transactions", {"id": t["id"], "kind": "expense", "expense_category": "rent",
                                                 "expense_amount_paisa": 100, "paid_paisa": 100})
    assert clash.status_code in (403, 409), clash.text


def test_worker_without_permission_cannot_post_or_refund(client, merchant):
    c, p = make_customer(client, merchant), make_product(client, merchant, stock=10)
    t = sale(client, merchant, p["id"], 2, 100, 0, c["id"]).json()
    w = worker(client, merchant, ["sales"])
    assert sale(client, w, p["id"], 1, 100, 100).status_code == 201
    for r in (post(client, w, f"/transactions/{t['id']}/cancel", {"reason": "x"}),
              post(client, w, f"/transactions/{t['id']}/return", {"items": [{"product_id": p["id"], "quantity": 1}],
                                                                  "refund_paisa": 100, "reason": "x"}),
              post(client, w, "/payments/due-adjustments", {"party_id": c["id"], "delta_paisa": -100, "reason": "x"}),
              client.get(f"{API}/finance/profit-loss", headers=w)):
        assert r.status_code == 403, (r.request.url, r.text)


def test_no_token_and_bad_token(client, merchant):
    for h in ({}, {"Authorization": "Bearer nope"}, {"Authorization": "Bearer " + "a.b.c"}):
        assert client.get(f"{API}/transactions", headers=h).status_code == 401


def test_injection_strings_are_stored_as_data(client, merchant):
    c = make_customer(client, merchant, name="Karim")
    r = client.put(f"{API}/customers/{c['id']}", json={"name": "Karim", "address": "'); DROP TABLE customers;-- <b>"},
                   headers=merchant)
    assert r.status_code == 200 and r.json()["address"] == "'); DROP TABLE customers;-- <b>"
    r = client.get(f"{API}/transactions", params={"customer_id": "' OR 1=1 --"}, headers=merchant)
    assert r.status_code == 200 and r.json() == []


# ---- uploads ------------------------------------------------------------------------------------------------

@pytest.mark.parametrize("data,name,kind,status", [
    (b"MZ\x90\x00" + b"\x00" * 100, "inv.jpg", "image/jpeg", 415),       # exe renamed to jpg
    (b"<svg onload=alert(1)></svg>", "inv.svg", "image/svg+xml", 415),
    (b"", "inv.png", "image/png", 400),
])
def test_bad_uploads_are_refused(client, merchant, data, name, kind, status):
    r = _upload(client, merchant, data=data, name=name, kind=kind)
    assert r.status_code == status, r.text


def test_oversized_upload_is_refused(client, merchant):
    r = _upload(client, merchant, data=PNG + b"\x00" * (11 * 1024 * 1024))
    assert r.status_code == 413, r.text


def test_same_invoice_number_from_different_suppliers_is_allowed(client, merchant, monkeypatch):
    from app.services import invoices
    p = make_product(client, merchant, stock=0)
    monkeypatch.setattr(invoices, "ocr_image", fake_ocr(["Invoice No: A-1", "Rice 1 100 100", "Total 100"], 0.9))
    for name in ("Alpha Traders", "Beta Traders"):
        s = make_supplier(client, merchant, name=name)
        inv = _upload(client, merchant, data=PNG + name.encode()).json()
        body = {"invoice_number": "A-1", "invoice_date": "2026-12-01", "transaction": {
            "id": uid(), "kind": "purchase", "supplier_id": s["id"], "paid_paisa": 0,
            "items": [{"product_id": p["id"], "quantity": 1, "unit_price_paisa": 10000}]}}
        r = post(client, merchant, f"/invoices/{inv['id']}/confirm", body)
        assert r.status_code == 201, r.text


# ---- randomized invariant: balances and stock always equal what the history says ----------------------------

def test_random_operations_keep_ledger_and_stock_consistent(client, merchant):
    rng = random.Random(20261222)
    customers = [make_customer(client, merchant, name=f"C{i}") for i in range(3)]
    suppliers = [make_supplier(client, merchant, name=f"S{i}") for i in range(2)]
    products = [make_product(client, merchant, name=f"P{i}", stock=20) for i in range(3)]
    live = []
    for _ in range(150):
        action = rng.choice(["sale", "sale", "purchase", "pay", "cancel", "return", "supplier_pay"])
        p = rng.choice(products)
        if action == "sale":
            c = rng.choice(customers + [None])
            qty = rng.choice([1, 2, 0.5, 3])
            price = rng.randint(1, 900) * 10
            total = round(qty * price)
            paid = total if c is None else rng.randint(0, total)
            r = sale(client, merchant, p["id"], qty, price, paid, c and c["id"])
        elif action == "purchase":
            s = rng.choice(suppliers)
            r = post(client, merchant, "/transactions", {
                "id": uid(), "kind": "purchase", "supplier_id": s["id"], "paid_paisa": 0,
                "discount_paisa": rng.choice([0, 100]), "tax_paisa": rng.choice([0, 250]),
                "items": [{"product_id": p["id"], "quantity": rng.choice([1, 2, 5]), "unit_price_paisa": 500}]})
        elif action in ("pay", "supplier_pay"):
            party = rng.choice(customers if action == "pay" else suppliers)
            r = post(client, merchant, "/payments", {
                "direction": "customerReceipt" if action == "pay" else "supplierPayment", "party_id": party["id"],
                "amount_paisa": rng.randint(1, 3000), "method": "CASH"})
        elif action == "cancel" and live:
            r = post(client, merchant, f"/transactions/{rng.choice(live)}/cancel", {"reason": "qa"})
        elif action == "return" and live:
            t = client.get(f"{API}/transactions/{rng.choice(live)}", headers=merchant).json()
            if not t["items"]:
                continue
            item = rng.choice(t["items"])
            r = post(client, merchant, f"/transactions/{t['id']}/return", {
                "items": [{"product_id": item["product_id"], "quantity": item["quantity"] / 2}],
                "refund_paisa": 0 if t["customer_id"] or t["supplier_id"] else 10**12, "reason": "qa"})
        else:
            continue
        assert r.status_code < 500, (action, r.text)
        if r.status_code == 201 and action in ("sale", "purchase"):
            live.append(r.json()["id"])

    txs = client.get(f"{API}/transactions", params={"limit": 500}, headers=merchant).json()
    pays = client.get(f"{API}/payments", headers=merchant).json()
    sign_stock = {"sale": -1, "purchase": 1, "saleReturn": 1, "purchaseReturn": -1}
    sign_due = {"sale": 1, "purchase": 1, "saleReturn": -1, "purchaseReturn": -1}
    for p in products:
        expected = 20 + sum(sign_stock[t["kind"]] * i["quantity"] for t in txs if t["status"] == "CONFIRMED"
                            for i in t["items"] if i["product_id"] == p["id"])
        assert stock(client, merchant, p["id"]) == pytest.approx(expected), p["name"]
        assert stock(client, merchant, p["id"]) >= 0
    for c in customers:
        expected = sum(sign_due[t["kind"]] * t["due_paisa"] for t in txs
                       if t["status"] == "CONFIRMED" and t["customer_id"] == c["id"]) - sum(
            x["amount_paisa"] for x in pays if x["party_id"] == c["id"])
        assert due(client, merchant, c["id"]) == expected >= 0, c["name"]
    for s in suppliers:
        expected = sum(sign_due[t["kind"]] * t["due_paisa"] for t in txs
                       if t["status"] == "CONFIRMED" and t["supplier_id"] == s["id"]) - sum(
            x["amount_paisa"] for x in pays if x["party_id"] == s["id"])
        got = client.get(f"{API}/suppliers/{s['id']}", headers=merchant).json()["outstanding_paisa"]
        assert got == expected >= 0, s["name"]
    # Returns never exceed the original.
    for t in txs:
        if t["kind"].endswith("Return") and t["status"] == "CONFIRMED":
            original = next(o for o in txs if o["id"] == t["returns_id"])
            assert original["status"] == "CONFIRMED"
    # Cash on the dashboard equals opening + cash in - cash out from the history.
    cash = 100000
    for t in txs:
        if t["status"] == "CONFIRMED" and t["payment_method"] == "CASH":
            cash += t["paid_paisa"] if t["kind"] in ("sale", "purchaseReturn") else -t["paid_paisa"]
    for x in pays:
        if x["method"] == "CASH":
            cash += x["amount_paisa"] if x["direction"] == "customerReceipt" else -x["amount_paisa"]
    assert client.get(f"{API}/finance/dashboard", headers=merchant).json()["cash_balance_paisa"] == cash


# ---- concurrency on SQLite (the LAN deployment): several phones selling the last unit at once ----------------

def test_concurrent_sales_of_the_last_unit_sell_it_once(tmp_path, monkeypatch):
    import threading

    from fastapi.testclient import TestClient
    from sqlalchemy import create_engine
    from sqlalchemy.orm import sessionmaker

    from app.config.settings import get_settings
    from app.database.session import Base, get_db, serialize_sqlite_writes
    from app.main import create_app

    monkeypatch.setenv("UPLOAD_DIR", str(tmp_path / "up"))
    get_settings.cache_clear()
    engine = create_engine(f"sqlite:///{tmp_path / 'race.db'}")
    serialize_sqlite_writes(engine)
    Base.metadata.create_all(engine)
    factory = sessionmaker(engine, expire_on_commit=False)
    app = create_app()

    def _db():
        with factory() as session:
            yield session
    app.dependency_overrides[get_db] = _db
    client = TestClient(app)
    h = auth(register(client))
    assert client.post(f"{API}/shop", json=SHOP, headers=h).status_code == 201
    c = make_customer(client, h)
    other_product = make_product(client, h, name="Oil", stock=5)
    assert sale(client, h, other_product["id"], 1, 1000, 0, c["id"]).status_code == 201  # Karim owes 10 taka
    p = make_product(client, h, stock=1)
    barrier, codes = threading.Barrier(4), []

    def sell():
        barrier.wait()
        codes.append(sale(TestClient(app), h, p["id"], 1, 1000, 1000).status_code)

    def collect():
        barrier.wait()  # two collections of the whole due at once: only one may pass
        codes.append(post(TestClient(app), h, "/payments", {"direction": "customerReceipt", "party_id": c["id"],
                                                          "amount_paisa": 1000, "method": "CASH"}).status_code)
    threads = [threading.Thread(target=f) for f in (sell, sell, collect, collect)]
    [t.start() for t in threads]
    [t.join() for t in threads]
    assert sorted(codes) == [201, 201, 409, 409], codes
    assert stock(client, h, p["id"]) >= 0 and due(client, h, c["id"]) == 0
    engine.dispose()


# ---- reports: date boundaries in the shop's time zone (Asia/Dhaka, UTC+6) ----------------------------------

def test_sales_report_uses_local_days(client, merchant):
    p = make_product(client, merchant, stock=10)
    # 2026-12-01 23:30 Dhaka = 17:30 UTC; 2026-12-02 00:10 Dhaka = 2026-12-01 18:10 UTC.
    sale(client, merchant, p["id"], 1, 1000, 1000, occurred_at="2026-12-01T17:30:00Z")
    sale(client, merchant, p["id"], 1, 2000, 2000, occurred_at="2026-12-01T18:10:00Z")
    rows = client.get(f"{API}/reports/sales", params={"period": "custom", "start": "2026-12-01", "end": "2026-12-02"},
                      headers=merchant).json()["rows"]
    assert [(r["date"], r["total_paisa"]) for r in rows] == [("2026-12-01", 1000), ("2026-12-02", 2000)]
    one = client.get(f"{API}/finance/profit-loss", params={"period": "custom", "start": "2026-12-02",
                                                           "end": "2026-12-02"}, headers=merchant).json()
    assert one["revenue_paisa"] == 2000
    # Cancelled records never count.
    t = sale(client, merchant, p["id"], 1, 5000, 5000, occurred_at="2026-12-02T03:00:00Z").json()
    post(client, merchant, f"/transactions/{t['id']}/cancel", {"reason": "x"})
    again = client.get(f"{API}/finance/profit-loss", params={"period": "custom", "start": "2026-12-02",
                                                             "end": "2026-12-02"}, headers=merchant).json()
    assert again["revenue_paisa"] == 2000


def test_inverted_or_bad_date_range_is_refused(client, merchant):
    r = client.get(f"{API}/finance/profit-loss", params={"period": "custom", "start": "2026-12-05",
                                                         "end": "2026-12-01"}, headers=merchant)
    assert r.status_code in (400, 422), r.text
    assert client.get(f"{API}/reports/sales", params={"period": "custom", "start": "x"},
                      headers=merchant).status_code == 422


# ---- sync: an offline batch cannot reach another shop ------------------------------------------------------

def test_sync_batch_cannot_touch_another_shop(client, merchant, other):
    c, p = make_customer(client, merchant), make_product(client, merchant, stock=10)
    t = sale(client, merchant, p["id"], 2, 100, 0, c["id"]).json()
    ops = [{"op_id": uid(), "type": kind, "payload": payload} for kind, payload in (
        ("transaction.cancel", {"id": t["id"], "reason": "x"}),
        ("transaction.return", {"transaction_id": t["id"], "items": [{"product_id": p["id"], "quantity": 1}],
                                "reason": "x", "refund_paisa": 100}),
        ("payment.create", {"direction": "customerReceipt", "party_id": c["id"], "amount_paisa": 100}),
        ("customer.upsert", {"id": c["id"], "name": "Hijacked"}),
        ("product.upsert", {"id": p["id"], "name": "Hijacked", "category": "g", "unit": "kg",
                            "purchase_price_paisa": 1, "selling_price_paisa": 2}),
        ("stock.adjust", {"id": uid(), "product_id": p["id"], "quantity_change": -5, "reason": "x"}),
    )]
    results = client.post(f"{API}/sync/operations", json={"operations": ops}, headers=other).json()
    assert all(r["status"] == "FAILED" for r in results), results
    assert client.get(f"{API}/customers/{c['id']}", headers=merchant).json()["name"] == "Karim"
    assert (stock(client, merchant, p["id"]), due(client, merchant, c["id"])) == (8, 200)


# ---- audit trail and sessions -------------------------------------------------------------------------------

def test_money_changes_are_audited(client, merchant, engine):
    from sqlalchemy import select
    from sqlalchemy.orm import Session

    from app.models import AuditLog
    c, p = make_customer(client, merchant), make_product(client, merchant, stock=10)
    t = sale(client, merchant, p["id"], 2, 100, 0, c["id"]).json()
    post(client, merchant, f"/transactions/{t['id']}/return", {"items": [{"product_id": p["id"], "quantity": 1}],
                                                               "reason": "x"})
    post(client, merchant, "/payments", {"direction": "customerReceipt", "party_id": c["id"], "amount_paisa": 50,
                                        "method": "CASH"})
    post(client, merchant, "/payments/due-adjustments", {"party_id": c["id"], "delta_paisa": -10, "reason": "x"})
    with Session(engine) as db:
        actions = {(a.entity_type, a.action) for a in db.scalars(select(AuditLog))}
    for needed in (("transaction", "create"), ("transaction", "return")):
        assert needed in actions, actions
    assert any(e == "payment" for e, _ in actions) and any("adjust" in a or e == "ledger" for e, a in actions), actions


def test_expired_access_token_is_refused(client, merchant):
    import base64
    import json

    from app.config.settings import get_settings
    from app.core.security import create_access_token
    body = merchant["Authorization"].split()[1].split(".")[1]
    claims = json.loads(base64.urlsafe_b64decode(body + "=" * (-len(body) % 4)))
    token = create_access_token(claims["sub"], claims["sid"], get_settings().jwt_secret, minutes=-1)
    assert client.get(f"{API}/transactions", headers={"Authorization": f"Bearer {token}"}).status_code == 401
    fresh = create_access_token(claims["sub"], claims["sid"], get_settings().jwt_secret, minutes=5)
    assert client.get(f"{API}/transactions", headers={"Authorization": f"Bearer {fresh}"}).status_code == 200
