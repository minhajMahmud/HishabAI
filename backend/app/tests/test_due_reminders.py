from app.tests.conftest import API
from app.tests.test_bookkeeping import make_customer
from app.tests.test_customer_portal import customer_account


def test_shop_reminder_reaches_the_customer_portal(client, merchant, monkeypatch):
    karim = make_customer(client, merchant, name="Karim", phone="01811111111", due=1000)
    none = make_customer(client, merchant, name="Rahim", phone="01822222222", due=0)
    assert client.post(f"{API}/customers/{none['id']}/reminder", headers=merchant).json()["error"]["id"] == "ERR-NOTIF-005"

    # Sent before the customer has an account: kept, and shown once they sign up.
    first = client.post(f"{API}/customers/{karim['id']}/reminder", headers=merchant).json()
    assert first == {"due_paisa": 1000, "delivered": False}
    customer = customer_account(client, monkeypatch)
    again = client.post(f"{API}/customers/{karim['id']}/reminder", headers=merchant).json()
    assert again["delivered"] is True

    listed = client.get(f"{API}/customer/reminders", headers=customer).json()
    assert len(listed) == 1  # one unread reminder per customer, not a pile
    assert (listed[0]["amount_paisa"], listed[0]["read"]) == (1000, False)
    # Not in the shop's own notification list.
    assert all(n["type"] != "due_reminder" for n in client.get(f"{API}/notifications", headers=merchant).json())

    assert client.post(f"{API}/customer/reminders/{listed[0]['id']}/read", headers=customer).status_code == 204
    assert client.get(f"{API}/customer/reminders", headers=customer).json()[0]["read"] is True
    # Another user's reminder id cannot be read through this account, nor by the shop.
    assert client.post(f"{API}/customer/reminders/nope/read", headers=customer).status_code == 404
    assert client.post(f"{API}/notifications/{listed[0]['id']}/read", headers=merchant).status_code == 404
