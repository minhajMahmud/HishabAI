from datetime import timedelta

from sqlalchemy import update

from app.core.time import utcnow
from app.models import UserSession
from app.services import auth as auth_service
from app.tests.conftest import API, PASSWORD, auth, register


def test_register_validates_and_rejects_duplicates(client):
    bad = client.post(f"{API}/auth/register", json={"full_name": "Rahim", "mobile": "0123", "password": PASSWORD})
    assert bad.status_code == 400 and bad.json()["error"]["id"] == "ERR-AUTH-004"
    weak = client.post(f"{API}/auth/register", json={"full_name": "Rahim", "mobile": "01712345678", "password": "abc12345"})
    assert weak.json()["error"]["id"] == "ERR-AUTH-010"
    tokens = register(client)
    assert tokens["user"]["mobile"] == "01712345678" and "password" not in str(tokens["user"])
    again = client.post(f"{API}/auth/register", json={"full_name": "Karim", "mobile": "01712345678", "password": PASSWORD})
    assert again.status_code == 409 and again.json()["error"]["id"] == "ERR-AUTH-005"


def test_login_success_and_uniform_failure(client):
    register(client, email="rahim@example.com")
    assert client.post(f"{API}/auth/login", json={"identifier": "RAHIM@example.com", "password": PASSWORD}).status_code == 200
    wrong = client.post(f"{API}/auth/login", json={"identifier": "01712345678", "password": "Wrong@123"})
    unknown = client.post(f"{API}/auth/login", json={"identifier": "01900000000", "password": PASSWORD})
    assert wrong.status_code == unknown.status_code == 401
    assert wrong.json() == unknown.json()  # Does not reveal which accounts exist.


def test_protected_routes_need_a_valid_token(client):
    assert client.get(f"{API}/auth/me").json()["error"]["id"] == "ERR-SEC-001"
    tokens = register(client)
    forged = tokens["access_token"][:-4] + "AAAA"
    assert client.get(f"{API}/auth/me", headers={"Authorization": f"Bearer {forged}"}).status_code == 401
    assert client.get(f"{API}/auth/me", headers=auth(tokens)).json()["full_name"] == "Rahim"


def test_logout_revokes_access_and_refresh(client):
    tokens = register(client)
    assert client.post(f"{API}/auth/logout", headers=auth(tokens)).status_code == 204
    assert client.get(f"{API}/auth/me", headers=auth(tokens)).status_code == 401
    assert client.post(f"{API}/auth/refresh", json={"refresh_token": tokens["refresh_token"]}).status_code == 401


def test_refresh_rotates_token(client):
    tokens = register(client)
    first = client.post(f"{API}/auth/refresh", json={"refresh_token": tokens["refresh_token"]})
    assert first.status_code == 200
    replay = client.post(f"{API}/auth/refresh", json={"refresh_token": tokens["refresh_token"]})
    assert replay.status_code == 401
    assert client.get(f"{API}/auth/me", headers=auth(first.json())).status_code == 200


def test_inactive_session_expires(client, session_factory):
    tokens = register(client)
    with session_factory() as db:
        db.execute(update(UserSession).values(last_seen_at=utcnow() - timedelta(minutes=31)))
        db.commit()
    response = client.get(f"{API}/auth/me", headers=auth(tokens))
    assert response.status_code == 401 and response.json()["error"]["id"] == "ERR-SEC-001"


def test_password_reset_flow(client, monkeypatch):
    register(client)
    codes = []
    monkeypatch.setattr(auth_service, "deliver_reset_code", lambda user, code, settings: codes.append(code))
    unknown = client.post(f"{API}/auth/password-reset/request", json={"identifier": "01999999999"})
    assert unknown.json()["error"]["id"] == "ERR-AUTH-014"
    response = client.post(f"{API}/auth/password-reset/request", json={"identifier": "01712345678"})
    assert response.status_code == 202 and codes[-1] not in response.text  # Code never returned by the API.
    bad = client.post(f"{API}/auth/password-reset/confirm",
                      json={"identifier": "01712345678", "code": "000000", "new_password": "New@12345"})
    assert bad.json()["error"]["id"] == "ERR-AUTH-015"
    ok = client.post(f"{API}/auth/password-reset/confirm",
                     json={"identifier": "01712345678", "code": codes[-1], "new_password": "New@12345"})
    assert ok.status_code == 204
    assert client.post(f"{API}/auth/login", json={"identifier": "01712345678", "password": "New@12345"}).status_code == 200
    reused = client.post(f"{API}/auth/password-reset/confirm",
                         json={"identifier": "01712345678", "code": codes[-1], "new_password": "Other@12345"})
    assert reused.status_code == 400


def test_login_is_rate_limited(client):
    register(client)
    statuses = [client.post(f"{API}/auth/login", json={"identifier": "01712345678", "password": "Wrong@123"}).status_code
                for _ in range(11)]
    assert statuses[-1] == 429


def test_shop_profile(client):
    headers = auth(register(client))
    assert client.get(f"{API}/shop", headers=headers).json()["error"]["id"] == "ERR-SHOP-404"
    shop = {"shop_name": "Rahim Store", "owner_name": "Rahim", "mobile": "01712345678", "address": "Noakhali",
            "business_type": "grocery", "opening_time": "09:00", "closing_time": "08:00"}
    assert client.post(f"{API}/shop", json=shop, headers=headers).json()["error"]["id"] == "ERR-SHOP-014"
    shop["closing_time"] = "21:00"
    created = client.post(f"{API}/shop", json=shop, headers=headers)
    assert created.status_code == 201
    assert client.post(f"{API}/shop", json=shop, headers=headers).status_code == 409
    shop["shop_name"] = "Rahim General Store"
    assert client.put(f"{API}/shop", json=shop, headers=headers).json()["shop_name"] == "Rahim General Store"


def test_onboarding_makes_the_registrant_owner_of_exactly_one_shop(client):
    tokens = register(client)
    headers = auth(tokens)
    assert tokens["user"]["role"] == "owner"
    shop = {"shop_name": "Rahim Store", "owner_name": "Rahim", "mobile": "01712345678", "address": "Maijdee",
            "district": " Noakhali ", "area": "Sadar", "business_type": "grocery"}
    assert client.post(f"{API}/shop", json={**shop, "district": "x" * 61}, headers=headers).status_code == 422
    # A client cannot assign ownership to someone else: owner_user_id comes from the session, not the body.
    created = client.post(f"{API}/shop", json={**shop, "owner_user_id": "someone-else"}, headers=headers).json()
    assert created["owner_user_id"] == tokens["user"]["id"]
    assert (created["district"], created["area"]) == ("Noakhali", "Sadar")
    # A retried create (e.g. after a lost response) does not make a second shop; the client reloads GET /shop.
    retry = client.post(f"{API}/shop", json=shop, headers=headers)
    assert retry.status_code == 409 and retry.json()["error"]["id"] == "ERR-SHOP-409"
    assert client.get(f"{API}/shop", headers=headers).json()["id"] == created["id"]


def test_register_role_is_checked_by_the_server_and_login_returns_it(client):
    # Only owner (shop keeper), customer and merchant can sign up; admin and worker are never self-assigned.
    for role in ("admin", "worker", "shopkeeper"):
        body = {"full_name": "Rahim", "mobile": "01712345670", "password": PASSWORD, "role": role}
        assert client.post(f"{API}/auth/register", json=body).status_code == 422
    for mobile, role in (("01712345671", "owner"), ("01712345672", "customer"), ("01712345673", "merchant")):
        body = {"full_name": "Rahim", "mobile": mobile, "password": PASSWORD, "role": role}
        assert client.post(f"{API}/auth/register", json=body).status_code == 201
        login = client.post(f"{API}/auth/login", json={"identifier": mobile, "password": PASSWORD})
        assert login.json()["user"]["role"] == role  # the one login page routes by this
