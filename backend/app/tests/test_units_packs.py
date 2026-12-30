"""Multi-unit stock: one stock number in the base unit, sealed packs tracked on top of it, typed units kept on the
bill line, and a derived double-entry journal that always balances."""
from app.tests.conftest import API, uid
from app.tests.test_bookkeeping import make_customer, make_supplier

SACK = "বস্তা"


def _rice(client, h, sack_price=0):
    r = client.post(f"{API}/products", headers=h, json={
        "name": "Miniket Rice", "category": "grocery", "unit": "কেজি", "purchase_price_paisa": 6000,
        "selling_price_paisa": 7500, "pack_unit": SACK, "pack_quantity": 20, "pack_selling_price_paisa": sack_price})
    assert r.status_code == 201, r.text
    return r.json()


def _line(pid, qty, price, typed=None):
    line = {"product_id": pid, "quantity": qty, "unit_price_paisa": price}
    if typed:
        line |= {"entered_quantity": typed[0], "entered_unit": typed[1], "unit_factor": typed[2]}
    return line


def _post(client, h, kind, lines, paid, party=None):
    body = {"id": uid(), "kind": kind, "items": lines, "paid_paisa": paid}
    if party:
        body["supplier_id" if kind == "purchase" else "customer_id"] = party
    r = client.post(f"{API}/transactions", json=body, headers=h)
    assert r.status_code == 201, r.text
    return r.json()


def _state(client, h, pid):
    p = client.get(f"{API}/products/{pid}", headers=h).json()
    return p["stock"], p["sealed_packs"]


def test_buy_in_sacks_sell_in_sacks_kg_and_gram_open_a_sack(client, merchant):
    supplier, rice = make_supplier(client, merchant), _rice(client, merchant)
    pid = rice["id"]
    # 10 sacks x 1,200 taka = 200 kg at 60 taka/kg.
    buy = _post(client, merchant, "purchase", [_line(pid, 200, 6000, (10, SACK, 20))], 1200000, supplier["id"])
    assert buy["items"][0]["entered_unit"] == SACK
    assert (buy["items"][0]["entered_quantity"], buy["items"][0]["unit_factor"]) == (10, 20)
    assert _state(client, merchant, pid) == (200, 10)

    first = _post(client, merchant, "sale", [_line(pid, 20, 7500, (1, SACK, 20))], 150000)  # 1 sack
    assert _state(client, merchant, pid) == (180, 9)
    _post(client, merchant, "sale", [_line(pid, 5, 7500)], 37500)  # 5 kg: no loose, so a sack is opened
    assert _state(client, merchant, pid) == (175, 8)
    _post(client, merchant, "sale", [_line(pid, 2, 7500, (2000, "গ্রাম", 0.001))], 15000)  # 2000 g
    assert _state(client, merchant, pid) == (173, 8)  # 8 sealed (160 kg) + 13 kg loose

    opened = client.post(f"{API}/products/open-pack", headers=merchant, json={"id": uid(), "product_id": pid,
                                                                              "packs": 1})
    assert opened.status_code == 201, opened.text
    assert _state(client, merchant, pid) == (173, 7)  # opening changes nothing but what is sealed: 7 + 33 kg loose
    _post(client, merchant, "sale", [_line(pid, 7, 7500)], 52500)
    assert _state(client, merchant, pid) == (166, 7)  # 7 sealed + 26 kg loose: no sack opened

    # Cannot open more sacks than are sealed; cancelling the 1-sack sale puts the sack back sealed.
    too_many = client.post(f"{API}/products/open-pack", headers=merchant, json={"product_id": pid, "packs": 8})
    assert too_many.json()["error"]["id"] == "ERR-INV-015"
    cancel = client.post(f"{API}/transactions/{first['id']}/cancel", json={"reason": "x"}, headers=merchant)
    assert cancel.status_code == 200, cancel.text
    assert _state(client, merchant, pid) == (186, 8)

    history = client.get(f"{API}/products/{pid}/movements", headers=merchant).json()
    assert [h["kind"] for h in history] == ["cancellation", "sale", "packOpen", "sale", "sale", "sale", "purchase"]
    assert (history[-1]["entered_quantity"], history[-1]["entered_unit"]) == (10, SACK)
    assert (history[-1]["stock_before"], history[-1]["stock_after"]) == (0, 200)
    assert (history[2]["quantity_change"], history[2]["pack_change"]) == (0, -1)
    assert history[1]["stock_before"] == history[1]["stock_after"] + 7


def test_typed_quantity_must_agree_with_stock_quantity(client, merchant):
    pid = _rice(client, merchant)["id"]
    supplier = make_supplier(client, merchant)
    bad = client.post(f"{API}/transactions", headers=merchant, json={
        "kind": "purchase", "supplier_id": supplier["id"], "paid_paisa": 0,
        "items": [_line(pid, 150, 6000, (10, SACK, 20))]})  # 10 sacks are 200 kg, not 150
    assert bad.json()["error"]["id"] == "ERR-TRANS-008"
    half = client.post(f"{API}/transactions", headers=merchant, json={
        "kind": "purchase", "supplier_id": supplier["id"], "paid_paisa": 0,
        "items": [{"product_id": pid, "quantity": 200, "unit_price_paisa": 6000, "entered_unit": SACK}]})
    assert half.json()["error"]["id"] == "ERR-TRANS-008"
    # A heavier sack (variable weight) is fine: what counts is that typed x factor = stock quantity.
    ok = _post(client, merchant, "purchase", [_line(pid, 20.2, 6000, (1, SACK, 20.2))], 0, supplier["id"])
    assert ok["items"][0]["quantity"] == 20.2 and _state(client, merchant, pid) == (20.2, 1)


def test_pack_price_is_kept_and_old_clients_still_work(client, merchant):
    rice = _rice(client, merchant, sack_price=145000)
    assert (rice["pack_selling_price_paisa"], rice["sealed_packs"]) == (145000, 0)
    supplier = make_supplier(client, merchant)
    _post(client, merchant, "purchase", [_line(rice["id"], 40, 6000)], 240000, supplier["id"])  # old client: kg only
    assert _state(client, merchant, rice["id"]) == (40, 0)  # bought loose: nothing sealed


def test_journal_balances_and_matches_profit(client, merchant):
    supplier, customer = make_supplier(client, merchant), make_customer(client, merchant)
    pid = _rice(client, merchant)["id"]
    _post(client, merchant, "purchase", [_line(pid, 200, 6000, (10, SACK, 20))], 1000000, supplier["id"])
    sale = _post(client, merchant, "sale", [_line(pid, 5, 7500)], 20000, customer["id"])  # 375 taka, 175 due
    client.post(f"{API}/payments", headers=merchant, json={"direction": "customerReceipt", "party_id": customer["id"],
                                                           "amount_paisa": 10000, "method": "MOBILE_BANKING"}).raise_for_status()
    client.post(f"{API}/transactions/{sale['id']}/return", headers=merchant, json={
        "items": [{"product_id": pid, "quantity": 1}], "refund_paisa": 0, "reason": "wet"})
    client.post(f"{API}/products/stock-adjustments", headers=merchant,
                json={"product_id": pid, "quantity_change": -2, "reason": "damaged"})

    j = client.get(f"{API}/finance/journal?period=daily", headers=merchant).json()
    assert j["balanced"] and j["total_debit_paisa"] == j["total_credit_paisa"] > 0
    accounts = {r["account"]: r["balance_paisa"] for r in j["trial_balance"]}
    pl = client.get(f"{API}/finance/profit-loss?period=daily", headers=merchant).json()
    assert accounts["cogs"] == pl["cogs_paisa"] == 4 * 6000  # 5 kg sold, 1 returned, at 60 taka
    assert -accounts["sales"] == pl["revenue_paisa"] == 37500 - 7500
    assert accounts["payable"] == -(1200000 - 1000000)
    assert accounts["stock_change"] == 2 * 6000  # 2 kg damaged at cost
    # Inventory: bought 12,000 taka, out at cost 300, back 60, damaged 120.
    assert accounts["inventory"] == 1200000 - 30000 + 6000 - 12000
    for entry in j["entries"]:
        assert sum(x["debit_paisa"] for x in entry["lines"]) == sum(x["credit_paisa"] for x in entry["lines"])


EGG_UNITS = {"whole": True, "display_unit": "ডজন", "default_sale_unit": "হালি", "units": [
    {"name": "Hali", "name_bn": "হালি", "factor": 4, "price_paisa": 5800},
    {"name": "Dozen", "name_bn": "ডজন", "factor": 12, "price_paisa": 16800},
    {"name": "Tray", "name_bn": "ট্রে", "factor": 30, "price_paisa": 42500},
    {"name": "Carton", "name_bn": "কার্টন", "factor": 360, "of": "Tray", "price_paisa": 480000}]}


def _eggs(client, h, config=EGG_UNITS):
    r = client.post(f"{API}/products", headers=h, json={
        "name": "Deshi Egg", "category": "grocery", "unit": "পিস", "purchase_price_paisa": 1200,
        "selling_price_paisa": 1500, "opening_stock": 140, "unit_config": config})
    return r


def _typed(pid, n, unit, factor, price):
    # What the app sends: stock quantity + per-stock price, and the line as typed with its own price.
    return _line(pid, n * factor, round(price / factor), (n, unit, factor)) | {"entered_price_paisa": price}


def test_egg_acceptance_custom_units_one_stock(client, merchant):
    eggs = _eggs(client, merchant)
    assert eggs.status_code == 201, eggs.text
    pid = eggs.json()["id"]
    assert eggs.json()["unit_config"]["units"][1]["factor"] == "12.000000"
    stock = lambda: client.get(f"{API}/products/{pid}", headers=merchant).json()["stock"]  # noqa: E731
    assert stock() == 140

    sale = _post(client, merchant, "sale", [_typed(pid, 1, "হালি", 4, 5800)], 5800)
    assert (stock(), sale["total_paisa"], sale["items"][0]["entered_price_paisa"]) == (136, 5800, 5800)
    _post(client, merchant, "sale", [_typed(pid, 2, "ডজন", 12, 16800)], 33600)
    assert stock() == 112
    # ৳425 a tray is not a whole paisa per egg (1416.67): the line still totals exactly ৳425.
    assert _post(client, merchant, "sale", [_typed(pid, 1, "Tray", 30, 42500)], 42500)["total_paisa"] == 42500
    assert stock() == 82
    _post(client, merchant, "sale", [_line(pid, 5, 1500)], 7500)
    assert stock() == 77

    half = {"id": uid(), "kind": "sale", "items": [_typed(pid, 0.5, "হালি", 4, 5800)], "paid_paisa": 2900}
    r = client.post(f"{API}/transactions", json=half, headers=merchant)
    assert r.status_code == 400 and r.json()["error"]["id"] == "ERR-TRANS-023"
    half_egg = {"id": uid(), "kind": "sale", "items": [_line(pid, 0.5, 1500)], "paid_paisa": 750}
    assert client.post(f"{API}/transactions", json=half_egg, headers=merchant).json()["error"]["id"] == "ERR-TRANS-023"
    assert stock() == 77

    # 1 dozen + 2 hali + 3 pieces on one bill: three lines, one stock deduction of 23.
    mixed = _post(client, merchant, "sale", [_typed(pid, 1, "ডজন", 12, 16800), _typed(pid, 2, "হালি", 4, 5800),
                                             _line(pid, 3, 1500)], 32900)
    assert (stock(), mixed["total_paisa"]) == (54, 32900)

    # The owner changes a hali to ৳60 and allows half halis: the old bill keeps what it was sold at.
    config = EGG_UNITS | {"units": [u | ({"price_paisa": 6000, "fractional": True} if u["name"] == "Hali" else {})
                                    for u in EGG_UNITS["units"]]}
    r = client.put(f"{API}/products/{pid}", headers=merchant, json={
        "name": "Deshi Egg", "category": "grocery", "unit": "পিস", "purchase_price_paisa": 1200,
        "selling_price_paisa": 1500, "unit_config": config})
    assert r.status_code == 200, r.text
    _post(client, merchant, "sale", [_typed(pid, 0.5, "হালি", 4, 6000)], 3000)
    assert stock() == 52
    old = client.get(f"{API}/transactions/{sale['id']}", headers=merchant).json()["items"][0]
    assert (old["entered_unit"], old["unit_factor"], old["entered_price_paisa"]) == ("হালি", 4, 5800)

    # Revenue in the journal = what was billed; COGS = 88 eggs at ৳12.
    j = client.get(f"{API}/finance/journal", headers=merchant, params={"period": "monthly"}).json()
    assert j["balanced"]
    sales = 5800 + 33600 + 42500 + 7500 + 32900 + 3000
    accounts = {r["account"]: r["balance_paisa"] for r in j["trial_balance"]}
    assert -accounts["sales"] == sales and accounts["cogs"] == 88 * 1200


def test_unit_names_must_be_unique_and_sized(client, merchant):
    for bad in ({"units": [{"name": "পিস", "factor": 2}]},
                {"units": [{"name": "Hali", "factor": 4}, {"name": "hali", "factor": 5}]},
                {"units": [{"name": "Box", "factor": 0}]},
                {"units": [{"name": "Box", "factor": 3, "price_paisa": -1}]},
                {"display_unit": "Crate", "units": []}):
        r = _eggs(client, merchant, bad)
        assert r.status_code == 400 and r.json()["error"]["id"] == "ERR-INV-018", (bad, r.text)


def test_repack_loose_back_into_packs(client, merchant):
    supplier, rice = make_supplier(client, merchant), _rice(client, merchant)
    pid = rice["id"]
    _post(client, merchant, "purchase", [_line(pid, 200, 6000, (10, SACK, 20))], 1200000, supplier["id"])
    pack = lambda n: client.post(f"{API}/products/open-pack", headers=merchant,  # noqa: E731
                                 json={"id": uid(), "product_id": pid, "packs": n})
    assert pack(2).status_code == 201
    assert _state(client, merchant, pid) == (200, 8)  # 40 kg loose
    assert pack(-2).status_code == 201
    assert _state(client, merchant, pid) == (200, 10)
    r = pack(-1)
    assert r.status_code == 409 and r.json()["error"]["id"] == "ERR-INV-019"


def test_sacks_of_different_sizes_each_keep_their_count(client, merchant):
    sacks = {"units": [{"name": "Sack 10", "name_bn": "বস্তা ১০", "factor": 10, "sealed": True},
                       {"name": "Sack 25", "name_bn": "বস্তা ২৫", "factor": 25, "sealed": True, "price_paisa": 180000},
                       {"name": "Sack 40", "name_bn": "বস্তা ৪০", "factor": 40, "sealed": True}]}
    r = client.post(f"{API}/products", headers=merchant, json={
        "name": "Nazirshail Rice", "category": "grocery", "unit": "কেজি", "purchase_price_paisa": 6000,
        "selling_price_paisa": 7500, "unit_config": sacks, "opening_stock": 113, "opening_packs": {"বস্তা ২৫": 4}})
    assert r.status_code == 201, r.text
    pid = r.json()["id"]

    def state():
        p = client.get(f"{API}/products/{pid}", headers=merchant).json()
        return p["stock"], p["sealed_units"]

    assert state() == (113, {"Sack 25": 4})  # 100 kg in sacks + 13 kg loose
    supplier = make_supplier(client, merchant)
    _post(client, merchant, "purchase", [_line(pid, 20, 6000, (2, "বস্তা ১০", 10))], 120000, supplier["id"])
    assert state() == (133, {"Sack 25": 4, "Sack 10": 2})
    sack_sale = _post(client, merchant, "sale", [_typed(pid, 1, "বস্তা ২৫", 25, 180000)], 180000)
    assert sack_sale["total_paisa"] == 180000  # the sack's own price, not 25 x 75
    assert state() == (108, {"Sack 25": 3, "Sack 10": 2})
    # 15 kg loose with only 13 loose: the smallest sack is opened.
    _post(client, merchant, "sale", [_line(pid, 15, 7500)], 112500)
    assert state() == (93, {"Sack 25": 3, "Sack 10": 1})

    r = client.post(f"{API}/products/stock-adjustments", headers=merchant, json={
        "id": uid(), "product_id": pid, "quantity_change": 40, "reason": "found", "entered_quantity": 1,
        "entered_unit": "বস্তা ৪০"})
    assert r.status_code == 201, r.text
    assert state() == (133, {"Sack 25": 3, "Sack 10": 1, "Sack 40": 1})
    r = client.post(f"{API}/products/open-pack", headers=merchant,
                    json={"id": uid(), "product_id": pid, "packs": 1, "unit": "বস্তা ২৫"})
    assert r.status_code == 201 and r.json()["unit_packs"] == {"Sack 25": -1}, r.text
    assert state() == (133, {"Sack 25": 2, "Sack 10": 1, "Sack 40": 1})

    r = client.post(f"{API}/transactions/{sack_sale['id']}/cancel", headers=merchant, json={"reason": "mistake"})
    assert r.status_code == 200, r.text
    assert state() == (158, {"Sack 25": 3, "Sack 10": 1, "Sack 40": 1})

    bad = client.post(f"{API}/products", headers=merchant, json={
        "name": "Other Rice", "category": "grocery", "unit": "কেজি", "purchase_price_paisa": 6000,
        "selling_price_paisa": 7500, "unit_config": sacks, "opening_stock": 30, "opening_packs": {"বস্তা ২৫": 2}})
    assert bad.status_code == 400 and bad.json()["error"]["id"] == "ERR-INV-013"
