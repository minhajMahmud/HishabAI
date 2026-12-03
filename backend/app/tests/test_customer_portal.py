from app.services import auth as auth_service
from app.tests.conftest import API, PASSWORD, SHOP, auth, register, uid
from app.tests.test_bookkeeping import make_customer, make_product, sale


def customer_account(client, monkeypatch, mobile="01811111111", verify=True) -> dict:
    r = client.post(f"{API}/auth/register", json={"full_name": "Karim", "mobile": mobile, "password": PASSWORD,
                                                  "role": "customer"})
    assert r.status_code == 201, r.text
    headers = auth(r.json())
    assert r.json()["user"] == {**r.json()["user"], "role": "customer", "phone_verified": False}
    if verify:
        codes = []
        monkeypatch.setattr(auth_service, "deliver_verification_code", lambda u, c, s: codes.append(c))
        assert client.post(f"{API}/auth/phone-verification/request", headers=headers).status_code == 202
        ok = client.post(f"{API}/auth/phone-verification/confirm", json={"code": codes[-1]}, headers=headers)
        assert ok.json()["phone_verified"] is True
    return headers


def test_customer_sees_only_own_records_after_verification(client, merchant, monkeypatch):
    karim = make_customer(client, merchant, name="Karim", phone="01811111111", due=1000)
    other = make_customer(client, merchant, name="Rahima", phone="01922222222", due=5000)
    p = make_product(client, merchant, stock=10)
    sale(client, merchant, p["id"], 2, 6000, 2000, karim["id"])
    sale(client, merchant, p["id"], 1, 6000, 0, other["id"])
    client.post(f"{API}/payments", json={"id": uid(), "direction": "customerReceipt", "party_id": karim["id"],
                                         "amount_paisa": 3000}, headers=merchant)

    unverified = customer_account(client, monkeypatch, verify=False)
    blocked = client.get(f"{API}/customer/shops", headers=unverified)
    assert blocked.status_code == 403 and blocked.json()["error"]["id"] == "ERR-PHONE-001"
    bad = client.post(f"{API}/auth/phone-verification/confirm", json={"code": "000000"}, headers=unverified)
    assert bad.json()["error"]["id"] == "ERR-PHONE-002"

    codes = []
    monkeypatch.setattr(auth_service, "deliver_verification_code", lambda u, c, s: codes.append(c))
    client.post(f"{API}/auth/phone-verification/request", headers=unverified)
    assert codes[-1] not in client.post(f"{API}/auth/phone-verification/confirm", json={"code": codes[-1]},
                                        headers=unverified).text
    shops = client.get(f"{API}/customer/shops", headers=unverified).json()
    assert len(shops) == 1
    shop = shops[0]
    assert (shop["shop_name"], shop["customer_name"], shop["due_paisa"]) == ("Rahim Store", "Karim", 1000 + 10000 - 3000)
    summary = client.get(f"{API}/customer/shops/{shop['shop_id']}/summary", headers=unverified).json()
    assert summary["transaction_count"] == 1
    tx = summary["recent_transactions"][0]
    assert tx["total_paisa"] == 12000 and tx["items"][0]["product_name"] == "Rice"
    assert "note" not in tx  # merchant-internal notes are not exposed
    ledger = client.get(f"{API}/customer/shops/{shop['shop_id']}/ledger", headers=unverified).json()
    assert [e["kind"] for e in ledger] == ["opening", "transaction", "payment"]
    assert "description" not in ledger[0]
    assert len(client.get(f"{API}/customer/shops/{shop['shop_id']}/payments", headers=unverified).json()) == 1


def test_portal_and_owner_apis_are_separated(client, merchant, monkeypatch):
    customer = customer_account(client, monkeypatch)
    # Customers cannot use owner endpoints or create a shop.
    assert client.get(f"{API}/customers", headers=customer).json()["error"]["id"] == "ERR-SEC-002"
    assert client.post(f"{API}/shop", json={**SHOP, "mobile": "01811111111"}, headers=customer).status_code == 403
    # Owners cannot use the customer portal.
    assert client.get(f"{API}/customer/shops", headers=merchant).status_code == 403
    # A shop where this number is not a customer is indistinguishable from a missing shop.
    shop_id = client.get(f"{API}/shop", headers=merchant).json()["id"]
    assert client.get(f"{API}/customer/shops/{shop_id}/summary", headers=customer).status_code == 404
    assert client.get(f"{API}/customer/shops/{uid()}/summary", headers=customer).status_code == 404


def test_owner_registration_is_unchanged(client):
    tokens = register(client)
    assert tokens["user"]["role"] == "owner"
