"""One customer, many shops: every shop stays listed with its own khata; totals add up across shops."""
from app.tests.conftest import API, SHOP, auth, register, uid
from app.tests.test_bookkeeping import make_customer, make_product, sale
from app.tests.test_customer_portal import customer_account

PHONE = "01811111111"


def _shop(client, mobile, name):
    h = auth(register(client, mobile=mobile))
    assert client.post(f"{API}/shop", json={**SHOP, "shop_name": name, "mobile": mobile}, headers=h).status_code == 201
    return h


def _pay(client, h, customer_id, amount):
    r = client.post(f"{API}/payments", headers=h, json={"id": uid(), "direction": "customerReceipt",
                                                        "party_id": customer_id, "amount_paisa": amount})
    assert r.status_code in (200, 201), r.text


def test_every_shop_keeps_its_own_khata_and_totals_add_up(client, monkeypatch):
    shops = {}
    for mobile, name in (("01711111111", "Amar1 Store"), ("01722222222", "Rahman Store"),
                         ("01733333333", "Karim Store")):
        h = _shop(client, mobile, name)
        shops[name] = (h, make_customer(client, h, name=f"{name} er Mahmud", phone=PHONE),
                       make_product(client, h, stock=100))
    me = customer_account(client, monkeypatch, mobile=PHONE)

    def sell(name, total, paid):
        h, c, p = shops[name]
        assert sale(client, h, p["id"], 1, total, paid, c["id"]).status_code == 201

    sell("Amar1 Store", 100000, 0)
    _pay(client, shops["Amar1 Store"][0], shops["Amar1 Store"][1]["id"], 20000)
    sell("Rahman Store", 200000, 0)
    sell("Karim Store", 50000, 0)  # the latest credit: must not hide the others
    _pay(client, shops["Rahman Store"][0], shops["Rahman Store"][1]["id"], 50000)
    sell("Karim Store", 30000, 30000)  # cash sale: in history, adds no baki

    linked = {s["shop_name"]: s for s in client.get(f"{API}/customer/shops", headers=me).json()}
    assert set(linked) == {"Amar1 Store", "Rahman Store", "Karim Store"}
    assert {n: s["due_paisa"] for n, s in linked.items()} == {
        "Amar1 Store": 80000, "Rahman Store": 150000, "Karim Store": 50000}
    assert linked["Karim Store"]["total_purchase_paisa"] == 80000
    assert linked["Karim Store"]["total_credit_paisa"] == 50000
    assert linked["Amar1 Store"]["total_paid_paisa"] == 20000

    # Rahman cleared: still listed, zero baki, history intact. Amar1's baki untouched by it.
    _pay(client, shops["Rahman Store"][0], shops["Rahman Store"][1]["id"], 150000)
    linked = {s["shop_name"]: s for s in client.get(f"{API}/customer/shops", headers=me).json()}
    assert linked["Rahman Store"]["due_paisa"] == 0 and linked["Amar1 Store"]["due_paisa"] == 80000

    bills = client.get(f"{API}/customer/transactions", headers=me).json()
    assert len(bills) == 4 and {b["shop_name"] for b in bills} == set(linked)
    assert all(b["items"][0]["product_name"] == "Rice" for b in bills)
    amar = linked["Amar1 Store"]["shop_id"]
    only = client.get(f"{API}/customer/transactions", params={"shop_id": amar}, headers=me).json()
    assert [b["shop_name"] for b in only] == ["Amar1 Store"]

    khata = client.get(f"{API}/customer/khata", headers=me).json()
    assert [k["occurred_at"] for k in khata] == sorted(k["occurred_at"] for k in khata)
    assert khata[-1]["running_paisa"] == sum(s["due_paisa"] for s in linked.values()) == 130000
    # Each line keeps its own shop's balance.
    last_by_shop = {k["shop_name"]: k["balance_paisa"] for k in khata}
    assert last_by_shop == {n: s["due_paisa"] for n, s in linked.items()}


def test_another_customers_shop_never_shows(client, monkeypatch):
    h = _shop(client, "01711111111", "Amar1 Store")
    make_customer(client, h, name="Other", phone="01922222222", due=5000)
    me = customer_account(client, monkeypatch, mobile=PHONE)
    assert client.get(f"{API}/customer/shops", headers=me).json() == []
    assert client.get(f"{API}/customer/transactions", headers=me).json() == []
    assert client.get(f"{API}/customer/khata", headers=me).json() == []
