from app.tests.conftest import API, uid
from app.tests.test_bookkeeping import make_product, make_supplier, sale


def _turn_off(client, h, p):
    r = client.put(f"{API}/products/{p['id']}", json={"name": p["name"], "category": "grocery", "unit": "kg",
                                                      "purchase_price_paisa": 5000, "selling_price_paisa": 6000,
                                                      "minimum_stock": 2, "active": False}, headers=h)
    assert r.status_code == 200 and r.json()["active"] is False, r.text


def test_turned_off_product_is_not_sold_but_buying_it_turns_it_back_on(client, merchant):
    rice = make_product(client, merchant, stock=10)
    _turn_off(client, merchant, rice)
    refused = sale(client, merchant, rice["id"], 1, 6000, 6000)
    assert refused.status_code == 409 and refused.json()["error"]["id"] == "ERR-TRANS-024"

    supplier = make_supplier(client, merchant)
    bought = client.post(f"{API}/transactions", json={
        "id": uid(), "kind": "purchase", "supplier_id": supplier["id"], "paid_paisa": 25000,
        "items": [{"product_id": rice["id"], "quantity": 5, "unit_price_paisa": 5000}]}, headers=merchant)
    assert bought.status_code == 201, bought.text
    product = client.get(f"{API}/products/{rice['id']}", headers=merchant).json()
    assert product["active"] is True and float(product["stock"]) == 15
    assert sale(client, merchant, rice["id"], 1, 6000, 6000).status_code == 201


def test_voice_finds_a_turned_off_product_and_flags_it(client, merchant):
    dal = make_product(client, merchant, name="ডাল", stock=3)
    _turn_off(client, merchant, dal)
    draft = client.post(f"{API}/voice/parse", json={"text": "২ কেজি ডাল বিক্রি করলাম ২০০ টাকা"}, headers=merchant).json()
    product = draft["extracted_data"]["product"]
    assert product["id"] == dal["id"] and product["inactive"] is True
