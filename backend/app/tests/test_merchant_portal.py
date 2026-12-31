"""Merchant portal: a supplier sees, read-only, the shops that saved their mobile number as a supplier."""
from app.tests.conftest import API, PASSWORD, auth, uid
from app.tests.test_bookkeeping import make_product


def merchant_account(client, mobile="01933333333") -> dict:
    r = client.post(f"{API}/auth/register", json={"full_name": "Jamal", "mobile": mobile, "password": PASSWORD,
                                                  "role": "merchant"})
    assert r.status_code == 201, r.text
    assert r.json()["user"]["role"] == "merchant"
    return auth(r.json())


def test_merchant_sees_what_shops_bought_paid_and_owe(client, merchant):
    supplier = client.post(f"{API}/suppliers", json={"name": "Jamal Traders", "phone": "01933333333"},
                           headers=merchant).json()
    other = client.post(f"{API}/suppliers", json={"name": "Other Co", "phone": "01944444444"}, headers=merchant).json()
    p = make_product(client, merchant, stock=0)
    for s in (supplier, other):
        client.post(f"{API}/transactions", json={
            "id": uid(), "kind": "purchase", "supplier_id": s["id"], "paid_paisa": 20000,
            "items": [{"product_id": p["id"], "quantity": 10, "unit_price_paisa": 5200}]}, headers=merchant)
    client.post(f"{API}/payments", json={"id": uid(), "direction": "supplierPayment", "party_id": supplier["id"],
                                         "amount_paisa": 12000}, headers=merchant)

    jamal = merchant_account(client)
    shops = client.get(f"{API}/merchant/shops", headers=jamal).json()
    assert len(shops) == 1  # only the shop's record with Jamal's number, not "Other Co"
    shop = shops[0]
    assert (shop["shop_name"], shop["customer_name"], shop["due_paisa"]) == ("Rahim Store", "Jamal Traders", 20000)
    sid = shop["shop_id"]
    summary = client.get(f"{API}/merchant/shops/{sid}/summary", headers=jamal).json()
    assert summary["transaction_count"] == 1 and summary["recent_transactions"][0]["total_paisa"] == 52000
    assert len(client.get(f"{API}/merchant/shops/{sid}/payments", headers=jamal).json()) == 1
    assert client.get(f"{API}/merchant/shops/{sid}/ledger", headers=jamal).json()[-1]["balance_paisa"] == 20000


def test_merchant_portal_is_read_only_and_separate(client, merchant):
    jamal = merchant_account(client)
    # A merchant has no shop: owner endpoints and the customer portal are closed to them.
    assert client.get(f"{API}/customers", headers=jamal).json()["error"]["id"] == "ERR-SEC-002"
    assert client.get(f"{API}/customer/shops", headers=jamal).status_code == 403
    # Another shop's id gives the same 404 as a missing one.
    assert client.get(f"{API}/merchant/shops/{uid()}/summary", headers=jamal).status_code == 404
    # Owners and customers cannot open the merchant portal.
    assert client.get(f"{API}/merchant/shops", headers=merchant).status_code == 403
