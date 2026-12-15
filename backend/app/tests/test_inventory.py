"""Stock states, stock ledger and stock counts."""
from app.tests.conftest import API, SHOP, auth, register, uid
from app.tests.test_bookkeeping import make_product, make_supplier, sale
from app.tests.test_workers import worker


def move(client, h, product, qty, source="sellable", target="damaged", reason="broken", move_id=None):
    return client.post(f"{API}/products/stock-moves", headers=h, json={
        "id": move_id or uid(), "product_id": product, "from_state": source, "to_state": target, "quantity": qty,
        "reason": reason})


def product(client, h, pid):
    return client.get(f"{API}/products/{pid}", headers=h).json()


def levels(client, h, pid):
    p = product(client, h, pid)
    return p["stock"], p["damaged"], p["quarantined"]


def error(response):
    return response.status_code, response.json()["error"]["id"]


def start(client, h, **body):
    return client.post(f"{API}/stock-counts", json=body, headers=h)


def counted(client, h, count_id, **quantities):
    return client.put(f"{API}/stock-counts/{count_id}/lines", headers=h, json={
        "lines": [{"product_id": p, "counted_quantity": q} for p, q in quantities.items()]})


def decide(client, h, count_id, action, note=""):
    return client.post(f"{API}/stock-counts/{count_id}/{action}", json={"note": note}, headers=h)


def submit(client, h, count_id):
    return client.post(f"{API}/stock-counts/{count_id}/submit", headers=h)


def test_damaged_stock_cannot_be_sold_and_every_move_is_explained(client, merchant):
    p = make_product(client, merchant, stock=10)["id"]
    assert move(client, merchant, p, 3).status_code == 201
    assert levels(client, merchant, p) == (7, 3, 0)
    assert error(sale(client, merchant, p, 8, 6000, 48000)) == (409, "ERR-TRANS-019")
    assert sale(client, merchant, p, 7, 6000, 42000).status_code == 201
    assert product(client, merchant, p)["status"] == "out_of_stock"  # damaged units do not count as available

    assert move(client, merchant, p, 1, "damaged", "sellable", "repaired").status_code == 201
    assert move(client, merchant, p, 1, "damaged", "quarantined", "inspect").status_code == 201
    assert move(client, merchant, p, 1, "damaged", None, "thrown away").status_code == 201
    assert levels(client, merchant, p) == (1, 0, 1)

    rows = client.get(f"{API}/products/stock-ledger", params={"product_id": p}, headers=merchant).json()
    assert {r["kind"] for r in rows} == {"opening", "damaged", "sale", "restored", "quarantined", "written_off"}
    for state, total in (("sellable", 1), ("damaged", 0), ("quarantined", 1)):
        assert sum(r["quantity_change"] for r in rows if r["state"] == state) == total
    for r in rows:
        assert r["after_quantity"] == r["before_quantity"] + r["quantity_change"] >= 0
        assert r["performed_by"] == "Rahim" and r["product_name"] == "Rice" and r["reason"]
    pair = [r for r in rows if r["kind"] == "quarantined"]
    assert len(pair) == 2 and len({r["reference_id"] for r in pair}) == 1


def test_stock_move_rules_and_idempotency(client, merchant):
    p = make_product(client, merchant, stock=5)["id"]
    assert error(move(client, merchant, p, 6)) == (409, "ERR-INV-020")
    assert error(move(client, merchant, p, 1, "damaged", "sellable")) == (409, "ERR-INV-020")
    assert error(move(client, merchant, p, 1, "sellable", "sellable")) == (400, "ERR-INV-021")
    assert error(move(client, merchant, p, 0)) == (400, "ERR-INV-013")
    assert error(move(client, merchant, p, -1)) == (400, "ERR-INV-013")
    assert error(move(client, merchant, p, 1, reason=" ")) == (400, "ERR-INV-014")
    assert error(move(client, merchant, uid(), 1)) == (404, "ERR-INV-016")
    key = uid()
    assert [move(client, merchant, p, 2, move_id=key).status_code for _ in range(2)] == [201, 200]
    assert levels(client, merchant, p) == (3, 2, 0)
    assert error(move(client, merchant, p, 1, move_id=key)) == (409, "ERR-INV-029")


def test_devices_receive_only_sellable_stock(client, merchant):
    p = make_product(client, merchant, stock=10)["id"]
    move(client, merchant, p, 4)
    snap = client.get(f"{API}/sync/snapshot", headers=merchant).json()
    assert sum(m["quantity_change"] for m in snap["inventory_movements"] if m["product_id"] == p) == 6


def test_ledger_filters_and_paging(client, merchant):
    rice = make_product(client, merchant, "Rice", stock=10)["id"]
    make_product(client, merchant, "Dal", stock=5)
    move(client, merchant, rice, 2)

    def ledger(**params):
        r = client.get(f"{API}/products/stock-ledger", params=params, headers=merchant)
        assert r.status_code == 200, r.text
        return r.json()

    assert len(ledger()) == 4
    assert len(ledger(product_id=rice)) == 3
    assert len(ledger(state="damaged")) == 1 and len(ledger(kind="opening")) == 2
    assert ledger(category="nothing") == [] and ledger(end="2020-01-01T00:00:00Z") == []
    assert len(ledger(start="2020-01-01T00:00:00Z")) == 4
    assert len(ledger(q="ric")) == 3 and ledger(q="nothing") == []
    paged = [r["id"] for offset in range(4) for r in ledger(limit=1, offset=offset)]
    assert paged == [r["id"] for r in ledger()]


def test_ledger_of_one_transaction(client, merchant):
    p = make_product(client, merchant, stock=10)["id"]
    sold = sale(client, merchant, p, 4, 6000, 24000).json()["id"]
    sale(client, merchant, p, 1, 6000, 6000)

    def rows():
        found = client.get(f"{API}/products/stock-ledger", params={"transaction_id": sold}, headers=merchant).json()
        return {(r["kind"], r["before_quantity"], r["after_quantity"]) for r in found}

    assert rows() == {("sale", 10, 6)}
    assert client.post(f"{API}/transactions/{sold}/cancel", json={"reason": "wrong"}, headers=merchant).status_code == 200
    assert rows() == {("sale", 10, 6), ("cancellation", 5, 9)}


def test_product_list_filters_sorting_and_paging(client, merchant):
    rice = make_product(client, merchant, "Rice", stock=10, purchase=5000)["id"]
    make_product(client, merchant, "Dal", stock=30, purchase=1000)
    make_product(client, merchant, "Salt", stock=0, purchase=1000)
    move(client, merchant, rice, 2)

    def names(**params):
        r = client.get(f"{API}/products", params=params, headers=merchant)
        assert r.status_code == 200, r.text
        return [p["name"] for p in r.json()]

    assert names() == ["Dal", "Rice", "Salt"]
    assert names(sort="stock_low") == ["Salt", "Rice", "Dal"]
    assert names(sort="stock_high") == ["Dal", "Rice", "Salt"]
    assert names(sort="value") == ["Rice", "Dal", "Salt"]
    assert names(held=True) == ["Rice"] and names(status="out_of_stock") == ["Salt"]
    assert names(category="nothing") == [] and names(q="da") == ["Dal"]
    assert [n for offset in range(4) for n in names(limit=1, offset=offset)] == ["Dal", "Rice", "Salt"]
    assert client.get(f"{API}/products", params={"sort": "other"}, headers=merchant).status_code >= 400


def test_summary_and_reports(client, merchant):
    p = make_product(client, merchant, stock=10, purchase=5000)["id"]
    move(client, merchant, p, 2)
    s = client.get(f"{API}/products/stock-summary", headers=merchant).json()
    assert (s["products"], s["damaged"], s["quarantined"]) == (1, 1, 0)
    assert (s["sellable_value_paisa"], s["damaged_value_paisa"]) == (40000, 10000)
    held = client.get(f"{API}/reports/held_stock", headers=merchant).json()["rows"]
    assert [(r["damaged"], r["held_value_paisa"]) for r in held] == [(2, 10000)]
    moves = client.get(f"{API}/reports/stock_movements", headers=merchant).json()["rows"]
    assert {(r["kind"], r["state"], r["quantity_in"], r["quantity_out"]) for r in moves} == {
        ("opening", "sellable", 10, 0), ("damaged", "sellable", 0, 2), ("damaged", "damaged", 2, 0)}


def test_count_changes_stock_only_after_owner_approval(client, merchant):
    rice = make_product(client, merchant, "Rice", stock=100)["id"]
    dal = make_product(client, merchant, "Dal", stock=100)["id"]
    oil = make_product(client, merchant, "Oil", stock=5)["id"]
    staff = worker(client, merchant, ["inventory"])
    count = start(client, staff).json()
    assert count["status"] == "counting" and count["products"] == 3
    assert error(submit(client, staff, count["id"])) == (400, "ERR-INV-025")
    assert error(counted(client, staff, count["id"], **{rice: -1})) == (400, "ERR-INV-013")
    assert counted(client, staff, count["id"], **{rice: 97, dal: 105}).status_code == 200
    assert submit(client, staff, count["id"]).json()["status"] == "submitted"
    assert levels(client, merchant, rice)[0] == 100
    assert decide(client, staff, count["id"], "approve").status_code == 403

    for _ in range(2):  # A repeated approval adjusts once.
        done = decide(client, merchant, count["id"], "approve", "ok")
        assert done.status_code == 200 and done.json()["status"] == "approved"
    assert [levels(client, merchant, x)[0] for x in (rice, dal, oil)] == [97, 105, 5]  # oil was not counted
    line = next(x for x in done.json()["lines"] if x["product_id"] == rice)
    assert (line["system_quantity"], line["counted_quantity"], line["variance"]) == (100, 97, -3)
    rows = client.get(f"{API}/products/stock-ledger", params={"kind": "recount"}, headers=merchant).json()
    assert {(r["before_quantity"], r["after_quantity"], r["reference_id"]) for r in rows} == {
        (100, 97, count["id"]), (100, 105, count["id"])}
    assert error(counted(client, merchant, count["id"], **{rice: 1})) == (409, "ERR-INV-024")
    assert error(decide(client, merchant, count["id"], "reject", "late")) == (409, "ERR-INV-024")


def test_sales_around_a_count_are_kept(client, merchant):
    p = make_product(client, merchant, stock=100)["id"]
    count = start(client, merchant).json()["id"]
    assert sale(client, merchant, p, 5, 6000, 30000).status_code == 201  # before this product is counted
    line = counted(client, merchant, count, **{p: 93}).json()["lines"][0]
    assert (line["system_quantity"], line["expected_quantity"], line["variance"]) == (100, 95, -2)
    assert sale(client, merchant, p, 10, 6000, 60000).status_code == 201  # after it, before approval
    submit(client, merchant, count)
    assert decide(client, merchant, count, "approve").status_code == 200
    assert levels(client, merchant, p)[0] == 83


def test_count_conflicts_and_rejection(client, merchant):
    assert error(start(client, merchant)) == (400, "ERR-INV-028")
    rice, dal = (make_product(client, merchant, n, stock=10)["id"] for n in ("Rice", "Dal"))
    key = uid()
    assert [start(client, merchant, id=key, product_ids=[rice]).status_code for _ in range(2)] == [201, 200]
    assert error(start(client, merchant)) == (409, "ERR-INV-023")
    assert error(counted(client, merchant, key, **{dal: 1})) == (404, "ERR-INV-016")
    counted(client, merchant, key, **{rice: 8})
    submit(client, merchant, key)
    # The same loss is also entered by hand: approving now would subtract it twice.
    assert client.post(f"{API}/products/stock-adjustments", json={"product_id": rice, "actual_stock": 8, "reason": "x"},
                       headers=merchant).status_code == 201
    assert error(decide(client, merchant, key, "approve")) == (409, "ERR-INV-026")
    assert levels(client, merchant, rice)[0] == 8
    assert error(decide(client, merchant, key, "reject")) == (400, "ERR-INV-027")
    assert decide(client, merchant, key, "reject", "recount").json()["status"] == "rejected"
    assert start(client, merchant).status_code == 201  # the shop can count again
    assert [c["status"] for c in client.get(f"{API}/stock-counts", headers=merchant).json()] == ["counting", "rejected"]


def test_approval_is_all_or_nothing(client, merchant):
    a, b = sorted(make_product(client, merchant, n, stock=10)["id"] for n in ("Rice", "Dal"))
    count = start(client, merchant).json()["id"]
    counted(client, merchant, count, **{a: 9, b: 2})
    submit(client, merchant, count)
    assert sale(client, merchant, b, 5, 6000, 30000).status_code == 201  # 5 left, the count removes 8
    assert error(decide(client, merchant, count, "approve")) == (409, "ERR-INV-015")
    assert [levels(client, merchant, x)[0] for x in (a, b)] == [10, 5]


def test_other_shops_and_unpermitted_workers_are_refused(client, merchant):
    p = make_product(client, merchant, stock=10)["id"]
    count = start(client, merchant).json()["id"]
    other = auth(register(client, mobile="01799999999"))
    assert client.post(f"{API}/shop", json={**SHOP, "mobile": "01799999999"}, headers=other).status_code == 201
    assert error(move(client, other, p, 1)) == (403, "ERR-SEC-004")
    assert client.get(f"{API}/stock-counts/{count}", headers=other).status_code == 403
    assert decide(client, other, count, "approve").status_code == 403
    assert error(start(client, other, product_ids=[p])) == (403, "ERR-SEC-004")
    assert client.get(f"{API}/products/stock-ledger", params={"product_id": p}, headers=other).json() == []
    assert client.get(f"{API}/stock-counts", headers=other).json() == []

    seller = worker(client, merchant, ["sales"])
    assert move(client, seller, p, 1).status_code == 403
    for path in ("/products/stock-ledger", "/products/stock-summary", "/stock-counts", f"/stock-counts/{count}"):
        assert client.get(f"{API}{path}", headers=seller).status_code == 403, path


def test_replayed_sale_with_other_items_is_a_conflict(client, merchant):
    rice, dal = (make_product(client, merchant, n, stock=10)["id"] for n in ("Rice", "Dal"))
    tid = uid()
    assert [sale(client, merchant, rice, 1.5, 6000, 9000, tid=tid).status_code for _ in range(2)] == [201, 200]
    assert error(sale(client, merchant, dal, 1.5, 6000, 9000, tid=tid)) == (409, "ERR-TRANS-020")


def test_cancelled_purchase_cannot_take_back_damaged_units(client, merchant):
    p = make_product(client, merchant, stock=0)["id"]
    supplier = make_supplier(client, merchant)["id"]
    tid = uid()
    assert client.post(f"{API}/transactions", headers=merchant, json={
        "id": tid, "kind": "purchase", "supplier_id": supplier, "paid_paisa": 50000,
        "items": [{"product_id": p, "quantity": 10, "unit_price_paisa": 5000}]}).status_code == 201
    move(client, merchant, p, 1)
    assert error(client.post(f"{API}/transactions/{tid}/cancel", json={"reason": "x"},
                             headers=merchant)) == (409, "ERR-TRANS-018")
