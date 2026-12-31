"""Closed books (owner): nothing dated on or before the closing day can be recorded, by owner or offline sync."""
from datetime import date, datetime, timedelta

from app.tests.conftest import API, SHOP, uid
from app.tests.test_bookkeeping import make_customer, make_product

DAY = timedelta(days=1)


def _sale(client, h, product, when: datetime):
    return client.post(f"{API}/transactions", json={
        "id": uid(), "kind": "sale", "paid_paisa": 6000, "occurred_at": when.isoformat(),
        "items": [{"product_id": product, "quantity": 1, "unit_price_paisa": 6000}]}, headers=h)


def test_closed_period_refuses_back_dated_entries(client, merchant):
    p = make_product(client, merchant, stock=10)
    karim = make_customer(client, merchant, name="Karim", phone="01811111111", due=1000)
    close = date.today() - 10 * DAY
    shop = client.get(f"{API}/shop", headers=merchant).json()
    r = client.put(f"{API}/shop", json={**SHOP, "books_closed_until": close.isoformat()}, headers=merchant)
    assert r.status_code == 200 and r.json()["books_closed_until"] == close.isoformat()

    in_closed = datetime.combine(close - DAY, datetime.min.time()).replace(hour=12).astimezone()
    r = _sale(client, merchant, p["id"], in_closed)
    assert (r.status_code, r.json()["error"]["id"]) == (409, "ERR-BOOK-001")
    pay = client.post(f"{API}/payments", json={"id": uid(), "direction": "customerReceipt", "party_id": karim["id"],
                                               "amount_paisa": 500, "occurred_at": in_closed.isoformat()},
                      headers=merchant)
    assert pay.json()["error"]["id"] == "ERR-BOOK-001"
    # After the closing day it is open.
    assert _sale(client, merchant, p["id"], datetime.now().astimezone() - 2 * DAY).status_code == 201

    # Saving the profile without the field (older app) keeps the books closed.
    client.put(f"{API}/shop", json={**SHOP, "shop_name": shop["shop_name"]}, headers=merchant)
    assert client.get(f"{API}/shop", headers=merchant).json()["books_closed_until"] == close.isoformat()
    # Today or later cannot be closed; null reopens.
    bad = client.put(f"{API}/shop", json={**SHOP, "books_closed_until": date.today().isoformat()}, headers=merchant)
    assert bad.json()["error"]["id"] == "ERR-BOOK-002"
    client.put(f"{API}/shop", json={**SHOP, "books_closed_until": None}, headers=merchant)
    assert _sale(client, merchant, p["id"], in_closed).status_code == 201
