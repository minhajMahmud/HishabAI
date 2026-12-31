from app.tests.conftest import API, SHOP, auth, register
from app.tests.test_bookkeeping import make_customer
from app.tests.test_customer_portal import customer_account

BKASH = {"method": "bkash", "enabled": True, "account_number": "+880 1712-345678", "account_type": "personal",
         "holder_name": "Rahim", "instructions": ""}


def _setup(client, merchant, monkeypatch, due=50000):
    karim = make_customer(client, merchant, name="Mahmud", phone="01811111111", due=due)
    customer = customer_account(client, monkeypatch)
    shop_id = client.get(f"{API}/shop", headers=merchant).json()["id"]
    return karim, customer, shop_id


def _submit(client, customer, shop_id, txn="9AB1CD2EF3", amount=20000, method="bkash"):
    return client.post(f"{API}/customer/shops/{shop_id}/payment-requests", headers=customer,
                       json={"method": method, "amount_paisa": amount, "external_txn_id": txn})


def _due(client, merchant, customer_id):
    return client.get(f"{API}/customers/{customer_id}", headers=merchant).json()["due_paisa"]


def test_payment_settings_are_owner_only_and_normalized(client, merchant, monkeypatch):
    _, customer, shop_id = _setup(client, merchant, monkeypatch)
    # No method configured yet: the customer sees none.
    assert client.get(f"{API}/customer/shops/{shop_id}/payment-methods", headers=customer).json() == []
    r = client.put(f"{API}/shop/payment-methods", json={"methods": [BKASH]}, headers=merchant)
    assert r.status_code == 200 and r.json()[0]["account_number"] == "01712345678"
    bad = client.put(f"{API}/shop/payment-methods", headers=merchant,
                     json={"methods": [{**BKASH, "account_number": "12345"}]})
    assert bad.json()["error"]["id"] == "ERR-PAYREQ-003"
    # A customer cannot change a shop's receiving number.
    assert client.put(f"{API}/shop/payment-methods", json={"methods": [BKASH]}, headers=customer).status_code == 403
    shown = client.get(f"{API}/customer/shops/{shop_id}/payment-methods", headers=customer).json()
    assert [m["method"] for m in shown] == ["bkash"]  # Nagad not set: not offered


def test_pending_payment_changes_nothing_until_the_shop_verifies_it_once(client, merchant, monkeypatch):
    karim, customer, shop_id = _setup(client, merchant, monkeypatch)
    client.put(f"{API}/shop/payment-methods", json={"methods": [BKASH]}, headers=merchant)
    assert _submit(client, customer, shop_id, method="nagad").json()["error"]["id"] == "ERR-PAYREQ-001"
    assert _submit(client, customer, shop_id, amount=60000).json()["error"]["id"] == "ERR-PAY-006"  # > due
    assert _submit(client, customer, shop_id, txn="x").json()["error"]["id"] == "ERR-PAYREQ-005"

    sent = _submit(client, customer, shop_id, txn="9ab1 cd2ef3")
    assert sent.status_code == 201 and sent.json()["status"] == "pending"
    assert sent.json()["external_txn_id"] == "9AB1CD2EF3" and sent.json()["to_number"] == "01712345678"
    # The same wallet transaction twice is one payment.
    assert _submit(client, customer, shop_id).json()["error"]["id"] == "ERR-PAYREQ-002"
    assert _due(client, merchant, karim["id"]) == 50000  # pending: the due is unchanged

    # The shop is told, and sees the request.
    kinds = {n["type"] for n in client.get(f"{API}/notifications", headers=merchant).json()}
    assert "payment_request" in kinds
    pending = client.get(f"{API}/payment-requests?status=pending", headers=merchant).json()
    assert [p["id"] for p in pending] == [sent.json()["id"]]

    request_id = sent.json()["id"]
    ok = client.post(f"{API}/payment-requests/{request_id}/verify", headers=merchant)
    assert ok.status_code == 200 and ok.json()["status"] == "verified"
    assert _due(client, merchant, karim["id"]) == 30000
    again = client.post(f"{API}/payment-requests/{request_id}/verify", headers=merchant)
    assert again.json()["error"]["id"] == "ERR-PAYREQ-004"
    payments = client.get(f"{API}/customers/{karim['id']}/payments", headers=merchant).json()
    assert len(payments) == 1 and payments[0]["method"] == "MOBILE_BANKING"
    assert payments[0]["reference"] == "bKash 9AB1CD2EF3"

    # The customer sees the outcome and the new due; the request notification is gone from the shop.
    mine = client.get(f"{API}/customer/payment-requests", headers=customer).json()
    assert mine[0]["status"] == "verified"
    notes = client.get(f"{API}/customer/reminders", headers=customer).json()
    assert notes[0]["kind"] == "payment_verified"
    linked = client.get(f"{API}/customer/shops", headers=customer).json()[0]
    assert (linked["due_paisa"], linked["total_paid_paisa"]) == (30000, 20000)
    kinds = {n["type"] for n in client.get(f"{API}/notifications", headers=merchant).json()}
    assert "payment_request" not in kinds


def test_rejected_or_cancelled_payment_never_reaches_the_books(client, merchant, monkeypatch):
    karim, customer, shop_id = _setup(client, merchant, monkeypatch)
    client.put(f"{API}/shop/payment-methods", json={"methods": [BKASH]}, headers=merchant)
    first = _submit(client, customer, shop_id, txn="AAA111BBB").json()["id"]
    second = _submit(client, customer, shop_id, txn="CCC222DDD").json()["id"]

    no_reason = client.post(f"{API}/payment-requests/{first}/reject", json={"reason": " "}, headers=merchant)
    assert no_reason.json()["error"]["id"] == "ERR-PAYREQ-008"
    rejected = client.post(f"{API}/payment-requests/{first}/reject", json={"reason": "Not received"}, headers=merchant)
    assert rejected.json()["status"] == "rejected"
    assert client.post(f"{API}/payment-requests/{first}/verify", headers=merchant).status_code == 409

    assert client.post(f"{API}/customer/payment-requests/{second}/cancel", headers=customer).json()["status"] == \
        "cancelled"
    assert client.post(f"{API}/payment-requests/{second}/verify", headers=merchant).status_code == 409
    assert _due(client, merchant, karim["id"]) == 50000
    mine = {r["id"]: r for r in client.get(f"{API}/customer/payment-requests", headers=customer).json()}
    assert mine[first]["rejection_reason"] == "Not received"
    assert client.get(f"{API}/customer/reminders", headers=customer).json()[0]["kind"] == "payment_rejected"


def test_another_shop_cannot_see_or_verify_the_request(client, merchant, monkeypatch):
    _, customer, shop_id = _setup(client, merchant, monkeypatch)
    client.put(f"{API}/shop/payment-methods", json={"methods": [BKASH]}, headers=merchant)
    request_id = _submit(client, customer, shop_id).json()["id"]
    other = auth(register(client, mobile="01912345678"))
    client.post(f"{API}/shop", json={**SHOP, "shop_name": "Karim Enterprise", "mobile": "01912345678"}, headers=other)
    assert client.get(f"{API}/payment-requests", headers=other).json() == []
    assert client.post(f"{API}/payment-requests/{request_id}/verify", headers=other).status_code == 404
    # An unlinked shop's payment numbers are not shown either.
    other_shop = client.get(f"{API}/shop", headers=other).json()["id"]
    assert client.get(f"{API}/customer/shops/{other_shop}/payment-methods", headers=customer).status_code == 404


def test_linked_customer_shows_the_account_name_and_keeps_the_shop_alias(client, merchant, monkeypatch):
    karim, _, _ = _setup(client, merchant, monkeypatch)
    shown = client.get(f"{API}/customers/{karim['id']}", headers=merchant).json()
    assert (shown["name"], shown["account_name"]) == ("Mahmud", "Karim")  # alias kept, account name shown
    listed = client.get(f"{API}/customers", headers=merchant).json()
    assert listed[0]["account_name"] == "Karim"
