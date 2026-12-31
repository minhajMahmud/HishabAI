import base64

from app.tests.conftest import API, SHOP, auth, register, uid


def make_customer(client, h, name="Karim", phone="", due=0):
    r = client.post(f"{API}/customers", json={"name": name, "phone": phone, "opening_due_paisa": due}, headers=h)
    assert r.status_code == 201, r.text
    return r.json()


def make_supplier(client, h, name="Dhaka Traders"):
    r = client.post(f"{API}/suppliers", json={"name": name}, headers=h)
    assert r.status_code == 201, r.text
    return r.json()


def make_product(client, h, name="Rice", stock=10, purchase=5000, selling=6000, minimum=2):
    r = client.post(f"{API}/products", json={"name": name, "category": "grocery", "unit": "kg",
                                             "purchase_price_paisa": purchase, "selling_price_paisa": selling,
                                             "minimum_stock": minimum, "opening_stock": stock}, headers=h)
    assert r.status_code == 201, r.text
    return r.json()


def sale(client, h, product, qty, price, paid, customer=None, tid=None):
    body = {"id": tid or uid(), "kind": "sale", "customer_id": customer, "paid_paisa": paid,
            "items": [{"product_id": product, "quantity": qty, "unit_price_paisa": price}]}
    return client.post(f"{API}/transactions", json=body, headers=h)


def test_customer_crud_rules(client, merchant):
    c = make_customer(client, merchant, phone="01811111111", due=5000)
    assert c["due_paisa"] == 5000
    dup = client.post(f"{API}/customers", json={"name": "Other", "phone": "01811111111"}, headers=merchant)
    assert dup.json()["error"]["id"] == "ERR-CUST-004"
    assert [x["id"] for x in client.get(f"{API}/customers", params={"q": "kar"}, headers=merchant).json()] == [c["id"]]
    deactivate = client.put(f"{API}/customers/{c['id']}", json={"name": "Karim", "active": False}, headers=merchant)
    assert deactivate.json()["error"]["id"] == "ERR-CUST-011"
    renamed = client.put(f"{API}/customers/{c['id']}", json={"name": "Karim Uddin", "phone": "01811111111"},
                         headers=merchant)
    assert renamed.json()["name"] == "Karim Uddin" and renamed.json()["due_paisa"] == 5000


def test_product_rules_and_derived_stock(client, merchant):
    p = make_product(client, merchant, stock=3)
    assert p["stock"] == 3 and p["status"] == "normal"
    assert client.post(f"{API}/products", json={"name": "rice", "category": "g", "unit": "kg", "purchase_price_paisa": 1,
                                                "selling_price_paisa": 2}, headers=merchant).json()["error"]["id"] == "ERR-INV-003"
    assert client.post(f"{API}/products", json={"name": "Dal", "category": "g", "unit": "kg", "purchase_price_paisa": 1,
                                                "selling_price_paisa": 0}, headers=merchant).json()["error"]["id"] == "ERR-INV-009"
    # Editing a product never changes stock; only movements do.
    edited = client.put(f"{API}/products/{p['id']}", json={"name": "Rice", "category": "grocery", "unit": "kg",
                                                           "purchase_price_paisa": 5500, "selling_price_paisa": 6500,
                                                           "minimum_stock": 2, "opening_stock": 99}, headers=merchant)
    assert edited.json()["stock"] == 3
    assert len(client.get(f"{API}/products/{p['id']}/price-history", headers=merchant).json()) == 2
    no_reason = client.post(f"{API}/products/stock-adjustments", json={"product_id": p["id"], "actual_stock": 1,
                                                                       "reason": " "}, headers=merchant)
    assert no_reason.json()["error"]["id"] == "ERR-INV-014"
    negative = client.post(f"{API}/products/stock-adjustments", json={"product_id": p["id"], "quantity_change": -4,
                                                                      "reason": "damaged"}, headers=merchant)
    assert negative.json()["error"]["id"] == "ERR-INV-015"
    adj_id = uid()
    for _ in range(2):  # Replaying the same adjustment id applies it once.
        r = client.post(f"{API}/products/stock-adjustments", json={"id": adj_id, "product_id": p["id"],
                                                                   "actual_stock": 1.5, "reason": "count"}, headers=merchant)
        assert r.status_code == 201
    product = client.get(f"{API}/products/{p['id']}", headers=merchant).json()
    assert product["stock"] == 1.5 and product["status"] == "low"
    kinds = [m["kind"] for m in client.get(f"{API}/products/{p['id']}/movements", headers=merchant).json()]
    assert kinds == ["adjustment", "opening"]


def test_product_photo_and_supplier(client, merchant):
    other = auth(register(client, mobile="01912345678"))
    client.post(f"{API}/shop", json={**SHOP, "mobile": "01912345678"}, headers=other)
    png = base64.b64encode(b"\x89PNG\r\n\x1a\n" + b"x" * 50).decode()
    supplier = make_supplier(client, merchant)
    p = make_product(client, merchant)
    url = f"{API}/products/{p['id']}"
    base = {k: p[k] for k in ("name", "category", "unit", "purchase_price_paisa", "selling_price_paisa")}
    assert client.get(f"{url}/image", headers=merchant).status_code == 404
    saved = client.put(url, json=base | {"image": png, "image_id": "photo-1", "supplier_id": supplier["id"]},
                       headers=merchant).json()
    assert (saved["image_id"], saved["supplier_id"]) == ("photo-1", supplier["id"])
    assert client.get(f"{url}/image", headers=merchant).json() == {"image_id": "photo-1", "image": png}
    assert client.get(f"{url}/image", headers=other).status_code == 403
    # An older client that sends neither field must not wipe them.
    assert client.put(url, json=base, headers=merchant).json()["image_id"] == "photo-1"
    row = client.get(f"{API}/sync/snapshot", headers=merchant).json()["products"][0]
    assert (row["image_id"], row["supplier_id"], "image" in row) == ("photo-1", supplier["id"], False)
    history = client.get(f"{API}/sync/snapshot", headers=merchant).json()["price_history"]
    assert history and {h["product_id"] for h in history} == {row["id"]}  # the product page shows it offline
    too_big = base64.b64encode(b"\x89PNG\r\n\x1a\n" + b"x" * 400_000).decode()
    for bad in ("not base64!", base64.b64encode(b"<svg/>").decode(), too_big):
        r = client.put(url, json=base | {"image": bad}, headers=merchant)
        assert (r.status_code, r.json()["error"]["id"]) == (400, "ERR-INV-017")
    foreign = make_supplier(client, other)
    assert client.put(url, json=base | {"supplier_id": foreign["id"]}, headers=merchant).status_code == 403
    cleared = client.put(url, json=base | {"image": None, "supplier_id": None}, headers=merchant).json()
    assert (cleared["image_id"], cleared["supplier_id"]) == (None, None)


def test_product_variant_brand_and_pack(client, merchant):
    p = make_product(client, merchant, name="মিনিকেট চাল")
    url = f"{API}/products/{p['id']}"
    base = {k: p[k] for k in ("name", "category", "unit", "purchase_price_paisa", "selling_price_paisa")}
    variant = {"base_name": " চাল ", "variant": "মিনিকেট", "brand": "ACI", "pack_unit": "বস্তা", "pack_quantity": 25}
    saved = client.put(url, json=base | variant, headers=merchant).json()
    assert {k: saved[k] for k in variant} == variant | {"base_name": "চাল"}
    # An older client that sends none of the fields must not wipe them.
    assert client.put(url, json=base, headers=merchant).json()["variant"] == "মিনিকেট"
    row = client.get(f"{API}/sync/snapshot", headers=merchant).json()["products"][0]
    assert (row["base_name"], row["pack_unit"], row["pack_quantity"]) == ("চাল", "বস্তা", 25)
    # Half a pack definition (no size) is dropped rather than guessed.
    half = client.put(url, json=base | {"pack_unit": "বস্তা", "pack_quantity": 0}, headers=merchant).json()
    assert (half["pack_unit"], half["pack_quantity"]) == ("", 0)


def test_credit_sale_updates_stock_ledger_and_is_idempotent(client, merchant):
    c = make_customer(client, merchant)
    p = make_product(client, merchant, stock=10)
    tid = uid()
    first = sale(client, merchant, p["id"], 2.5, 6000, 5000, c["id"], tid)
    assert first.status_code == 201
    body = first.json()
    assert (body["total_paisa"], body["paid_paisa"], body["due_paisa"]) == (15000, 5000, 10000)
    again = sale(client, merchant, p["id"], 2.5, 6000, 5000, c["id"], tid)
    assert again.status_code == 200 and again.json()["duplicate"] is True
    conflict = sale(client, merchant, p["id"], 1, 6000, 6000, c["id"], tid)
    assert conflict.status_code == 409 and conflict.json()["error"]["id"] == "ERR-TRANS-020"
    assert client.get(f"{API}/products/{p['id']}", headers=merchant).json()["stock"] == 7.5
    assert client.get(f"{API}/customers/{c['id']}", headers=merchant).json()["due_paisa"] == 10000
    ledger = client.get(f"{API}/customers/{c['id']}/ledger", headers=merchant).json()
    assert [e["balance_paisa"] for e in ledger] == [10000]


def test_sale_validation(client, merchant):
    p = make_product(client, merchant, stock=1)
    assert sale(client, merchant, p["id"], 2, 100, 200).json()["error"]["id"] == "ERR-TRANS-019"
    assert sale(client, merchant, p["id"], 1, 100, 50).json()["error"]["id"] == "ERR-TRANS-004"  # credit w/o customer
    assert sale(client, merchant, p["id"], 1, 100, 150).json()["error"]["id"] == "ERR-TRANS-012"
    assert sale(client, merchant, p["id"], 0, 100, 0).json()["error"]["id"] == "ERR-TRANS-008"
    assert sale(client, merchant, uid(), 1, 100, 100).json()["error"]["id"] == "ERR-TRANS-003"
    # Failed attempts change nothing.
    assert client.get(f"{API}/products/{p['id']}", headers=merchant).json()["stock"] == 1
    assert client.get(f"{API}/transactions", headers=merchant).json() == []


def test_purchase_updates_stock_price_and_supplier(client, merchant):
    s = make_supplier(client, merchant)
    p = make_product(client, merchant, stock=0)
    r = client.post(f"{API}/transactions", json={
        "id": uid(), "kind": "purchase", "supplier_id": s["id"], "paid_paisa": 20000, "payment_method": "BANK",
        "items": [{"product_id": p["id"], "quantity": 10, "unit_price_paisa": 5200, "selling_price_paisa": 6200}]},
        headers=merchant)
    assert r.status_code == 201
    product = client.get(f"{API}/products/{p['id']}", headers=merchant).json()
    assert (product["stock"], product["purchase_price_paisa"], product["selling_price_paisa"]) == (10, 5200, 6200)
    assert client.get(f"{API}/suppliers/{s['id']}", headers=merchant).json()["outstanding_paisa"] == 32000
    pay = client.post(f"{API}/payments", json={"id": uid(), "direction": "supplierPayment", "party_id": s["id"],
                                              "amount_paisa": 40000}, headers=merchant)
    assert pay.json()["error"]["id"] == "ERR-PAY-007"
    pay = client.post(f"{API}/payments", json={"id": uid(), "direction": "supplierPayment", "party_id": s["id"],
                                              "amount_paisa": 12000}, headers=merchant)
    assert pay.status_code == 201 and pay.json()["balance_after_paisa"] == 20000
    assert len(client.get(f"{API}/suppliers/{s['id']}/purchases", headers=merchant).json()) == 1


def test_payment_due_adjustment_and_history(client, merchant):
    c = make_customer(client, merchant, due=10000)
    pid = uid()
    body = {"id": pid, "direction": "customerReceipt", "party_id": c["id"], "amount_paisa": 4000, "method": "CASH"}
    assert client.post(f"{API}/payments", json=body, headers=merchant).status_code == 201
    replay = client.post(f"{API}/payments", json=body, headers=merchant)
    assert replay.status_code == 200 and replay.json()["duplicate"]
    assert client.post(f"{API}/payments", json={**body, "id": uid(), "amount_paisa": 7000},
                       headers=merchant).json()["error"]["id"] == "ERR-PAY-006"
    no_reason = client.post(f"{API}/payments/due-adjustments", json={"party_id": c["id"], "delta_paisa": -1000,
                                                                     "reason": ""}, headers=merchant)
    assert no_reason.json()["error"]["id"] == "ERR-PAY-011"
    adj = client.post(f"{API}/payments/due-adjustments", json={"id": uid(), "party_id": c["id"], "delta_paisa": -1000,
                                                               "reason": "discount"}, headers=merchant)
    assert adj.status_code == 201 and adj.json()["balance_paisa"] == 5000
    assert len(client.get(f"{API}/customers/{c['id']}/payments", headers=merchant).json()) == 1
    sources = [e["source_type"] for e in client.get(f"{API}/customers/{c['id']}/ledger", headers=merchant).json()]
    assert sources == ["opening", "payment", "adjustment"]


def test_cancel_and_correct_keep_history(client, merchant):
    c = make_customer(client, merchant)
    p = make_product(client, merchant, stock=10)
    t = sale(client, merchant, p["id"], 2, 6000, 2000, c["id"]).json()
    assert client.post(f"{API}/transactions/{t['id']}/cancel", json={"reason": ""}, headers=merchant).status_code == 400
    corrected = client.post(f"{API}/transactions/{t['id']}/correct", json={
        "reason": "wrong qty", "transaction": {"id": uid(), "kind": "sale", "customer_id": c["id"], "paid_paisa": 2000,
                                               "items": [{"product_id": p["id"], "quantity": 3, "unit_price_paisa": 6000}]}},
        headers=merchant)
    assert corrected.status_code == 201 and corrected.json()["corrects_id"] == t["id"]
    original = client.get(f"{API}/transactions/{t['id']}", headers=merchant).json()
    assert original["status"] == "CANCELLED"
    assert client.get(f"{API}/products/{p['id']}", headers=merchant).json()["stock"] == 7
    assert client.get(f"{API}/customers/{c['id']}", headers=merchant).json()["due_paisa"] == 16000
    cancelled = client.post(f"{API}/transactions/{corrected.json()['id']}/cancel", json={"reason": "returned"},
                            headers=merchant)
    assert cancelled.json()["status"] == "CANCELLED"
    assert client.get(f"{API}/products/{p['id']}", headers=merchant).json()["stock"] == 10
    assert client.get(f"{API}/customers/{c['id']}", headers=merchant).json()["due_paisa"] == 0
    assert len(client.get(f"{API}/transactions", headers=merchant).json()) == 2  # nothing deleted


def test_expense_must_be_paid_in_full(client, merchant):
    body = {"id": uid(), "kind": "expense", "expense_category": "rent", "expense_amount_paisa": 50000, "paid_paisa": 40000}
    assert client.post(f"{API}/transactions", json=body, headers=merchant).json()["error"]["id"] == "ERR-TRANS-015"
    body["paid_paisa"] = 50000
    assert client.post(f"{API}/transactions", json=body, headers=merchant).status_code == 201


def test_dashboard_reports_and_pnl_agree(client, merchant):
    c = make_customer(client, merchant)
    p = make_product(client, merchant, stock=10, purchase=5000, selling=6000)
    sale(client, merchant, p["id"], 2, 6000, 12000)  # cash sale
    sale(client, merchant, p["id"], 1, 6000, 1000, c["id"])  # credit sale
    client.post(f"{API}/transactions", json={"id": uid(), "kind": "expense", "expense_category": "rent",
                                             "expense_amount_paisa": 3000, "paid_paisa": 3000}, headers=merchant)
    client.post(f"{API}/payments", json={"id": uid(), "direction": "customerReceipt", "party_id": c["id"],
                                         "amount_paisa": 2000}, headers=merchant)
    d = client.get(f"{API}/finance/dashboard", headers=merchant).json()
    assert d["today_sales_paisa"] == 18000 and d["credit_sales_today_paisa"] == 5000
    assert d["cash_received_today_paisa"] == 12000 + 1000 + 2000
    assert d["cash_balance_paisa"] == SHOP["opening_cash_paisa"] + 13000 - 3000 + 2000
    assert d["customer_dues_paisa"] == 3000
    sales = client.get(f"{API}/reports/sales", headers=merchant).json()["rows"]
    assert sum(r["total_paisa"] for r in sales) == d["today_sales_paisa"]
    pnl = client.get(f"{API}/finance/profit-loss", params={"period": "daily"}, headers=merchant).json()
    assert (pnl["revenue_paisa"], pnl["cogs_paisa"], pnl["expenses_paisa"]) == (18000, 15000, 3000)
    assert pnl["net_profit_paisa"] == 0
    dues = client.get(f"{API}/reports/customer_dues", headers=merchant).json()["rows"]
    assert dues == [{"customer_id": c["id"], "name": "Karim", "due_paisa": 3000}]
    bad = client.get(f"{API}/reports/sales", params={"period": "custom", "start": "2026-12-02", "end": "2026-12-01"},
                     headers=merchant)
    assert bad.json()["error"]["id"] == "ERR-REPORT-003"


def test_shop_isolation(client, merchant):
    c = make_customer(client, merchant, due=1000)
    p = make_product(client, merchant)
    other = auth(register(client, mobile="01912345678"))
    client.post(f"{API}/shop", json={**SHOP, "mobile": "01912345678"}, headers=other)
    assert client.get(f"{API}/customers", headers=other).json() == []
    assert client.get(f"{API}/customers/{c['id']}", headers=other).json()["error"]["id"] == "ERR-SEC-004"
    assert client.get(f"{API}/customers/{c['id']}/ledger", headers=other).status_code == 403
    assert sale(client, other, p["id"], 1, 100, 100).status_code == 403
    takeover = client.post(f"{API}/customers", json={"id": c["id"], "name": "Stolen"}, headers=other)
    assert takeover.status_code == 403
    pay = client.post(f"{API}/payments", json={"direction": "customerReceipt", "party_id": c["id"], "amount_paisa": 100},
                      headers=other)
    assert pay.status_code == 403
    assert client.get(f"{API}/customers/{c['id']}", headers=merchant).json()["name"] == "Karim"


def test_supplier_name_is_unique_per_shop(client, merchant):
    first = make_supplier(client, merchant, name="Karim Traders")
    for name in ("Karim Traders", "  karim   TRADERS "):  # case and extra spaces are the same name
        r = client.post(f"{API}/suppliers", json={"name": name}, headers=merchant)
        assert (r.status_code, r.json()["error"]["id"]) == (409, "ERR-SUP-006")
    # Saving the supplier itself again is not a duplicate.
    again = client.put(f"{API}/suppliers/{first['id']}", json={"name": "Karim Traders", "phone": "01911111111"},
                       headers=merchant)
    assert again.status_code == 200, again.text
    assert make_supplier(client, merchant, name="Karim Store")["name"] == "Karim Store"


def test_owner_sets_an_old_supplier_outstanding_then_pays_it(client, merchant):
    supplier = make_supplier(client, merchant)
    body = {"party_type": "supplier", "party_id": supplier["id"], "delta_paisa": 150000, "reason": "Old due"}
    r = client.post(f"{API}/payments/due-adjustments", json=body, headers=merchant)
    assert r.status_code == 201 and r.json()["balance_paisa"] == 150000
    paid = client.post(f"{API}/payments", headers=merchant, json={
        "id": uid(), "direction": "supplierPayment", "party_id": supplier["id"], "amount_paisa": 50000})
    assert paid.status_code in (200, 201), paid.text
    below_zero = client.post(f"{API}/payments/due-adjustments", headers=merchant, json={**body, "delta_paisa": -200000})
    assert below_zero.json()["error"]["id"] == "ERR-PAY-010"
