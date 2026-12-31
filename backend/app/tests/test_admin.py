"""Admin Portal (srs_amendment_roles.md AR-ADM): provisioned admins manage accounts and shops, every change is
audited, and admin access is separate from shop access in both directions."""
import pytest

from app.cli import create_admin
from app.core.errors import AppError
from app.tests.conftest import API, PASSWORD, auth
from app.tests.test_workers import WORKER, worker

ADMIN_MOBILE = "01999999999"


@pytest.fixture
def admin(client, session_factory) -> dict:
    with session_factory() as db:
        create_admin(db, "Platform Admin", ADMIN_MOBILE, PASSWORD)
        db.commit()
    r = client.post(f"{API}/auth/login", json={"identifier": ADMIN_MOBILE, "password": PASSWORD})
    assert r.json()["user"]["role"] == "admin"
    return auth(r.json())


def test_cli_rejects_weak_password_and_duplicates(session_factory):
    with session_factory() as db:
        with pytest.raises(AppError):
            create_admin(db, "Admin", ADMIN_MOBILE, "weak")
        create_admin(db, "Admin", ADMIN_MOBILE, PASSWORD)
        with pytest.raises(AppError):
            create_admin(db, "Admin", ADMIN_MOBILE, PASSWORD)


def test_summary_counts_real_rows(client, admin, merchant):
    worker(client, merchant, ["sales"])
    s = client.get(f"{API}/admin/summary", headers=admin).json()
    assert (s["owners"], s["workers"], s["shops_total"], s["shops_active"], s["new_owners_30d"]) == (1, 1, 1, 1, 1)
    assert s["users_total"] == 3 and len(s["shops_by_month"]) == 6 and s["shops_by_month"][-1]["count"] == 1


def test_user_search_and_detail_show_shop_association(client, admin, merchant):
    worker(client, merchant, ["sales"])
    users = client.get(f"{API}/admin/users", params={"q": "selim"}, headers=admin).json()
    assert [(u["mobile"], u["shop_role"], u["shop_name"]) for u in users] == [(WORKER, "worker", "Rahim Store")]
    assert [u["role"] for u in client.get(f"{API}/admin/users", params={"role": "owner"}, headers=admin).json()] == [
        "owner"]


def test_suspending_a_user_blocks_access_and_is_audited(client, admin, merchant):
    owner = next(u for u in client.get(f"{API}/admin/users", headers=admin).json() if u["role"] == "owner")
    path = f"{API}/admin/users/{owner['id']}/status"
    assert client.post(path, json={"active": False, "reason": " "}, headers=admin).json()["error"]["id"] == \
        "ERR-ADMIN-002"
    assert client.post(path, json={"active": False, "reason": "fraud report"}, headers=admin).json()["is_active"] is False
    assert client.get(f"{API}/customers", headers=merchant).status_code == 401
    login = client.post(f"{API}/auth/login", json={"identifier": "01712345678", "password": PASSWORD})
    assert login.json()["error"]["id"] == "ERR-AUTH-012"

    log = client.get(f"{API}/admin/audit", headers=admin).json()[0]
    assert (log["action"], log["entity_id"], log["details"]["reason"], log["actor_name"]) == (
        "admin.user.suspend", owner["id"], "fraud report", "Platform Admin")
    activity = client.get(f"{API}/admin/users/{owner['id']}/activity", headers=admin).json()
    assert {"register", "admin.user.suspend"} <= {a["action"] for a in activity}

    client.post(path, json={"active": True, "reason": "cleared"}, headers=admin)
    assert client.post(f"{API}/auth/login", json={"identifier": "01712345678", "password": PASSWORD}).status_code == 200


def test_admin_accounts_cannot_be_changed_through_the_api(client, admin):
    me = client.get(f"{API}/auth/me", headers=admin).json()
    r = client.post(f"{API}/admin/users/{me['id']}/status", json={"active": False, "reason": "x"}, headers=admin)
    assert (r.status_code, r.json()["error"]["id"]) == (403, "ERR-ADMIN-001")


def test_suspended_shop_is_closed_to_owner_and_workers(client, admin, merchant):
    headers = worker(client, merchant, ["sales"])
    shop = client.get(f"{API}/admin/shops", params={"q": "rahim"}, headers=admin).json()[0]
    assert shop["worker_count"] == 1 and "opening_cash_paisa" not in shop  # profile only, no financial data
    client.post(f"{API}/admin/shops/{shop['id']}/status", json={"active": False, "reason": "abuse"}, headers=admin)
    for h in (merchant, headers):
        r = client.get(f"{API}/customers", headers=h)
        assert (r.status_code, r.json()["error"]["id"]) == (403, "ERR-SHOP-403")
    client.post(f"{API}/admin/shops/{shop['id']}/status", json={"active": True, "reason": "resolved"}, headers=admin)
    assert client.get(f"{API}/customers", headers=headers).status_code == 200


def test_admin_and_shop_access_are_isolated(client, admin, merchant):
    assert client.get(f"{API}/customers", headers=admin).status_code == 403
    assert client.get(f"{API}/shop", headers=admin).status_code == 403
    for path in ("/admin/summary", "/admin/users", "/admin/shops", "/admin/audit"):
        r = client.get(f"{API}{path}", headers=merchant)
        assert (r.status_code, r.json()["error"]["id"]) == (403, "ERR-SEC-002"), path


def test_filters_by_status_type_and_registration_date(client, admin, merchant):
    worker(client, merchant, ["sales"])
    today = client.get(f"{API}/admin/users", headers=admin).json()[0]["created_at"][:10]
    users = lambda **p: client.get(f"{API}/admin/users", params=p, headers=admin).json()  # noqa: E731
    shops = lambda **p: client.get(f"{API}/admin/shops", params=p, headers=admin).json()  # noqa: E731
    assert len(users(registered_from=today, registered_to=today)) == 3
    assert users(registered_to="2000-01-01") == [] and users(active="false") == []
    assert len(users(limit=1, offset=1)) == 1
    kind = shops()[0]["business_type"]
    assert len(shops(business_type=kind, registered_from=today)) == 1
    assert shops(business_type="no-such-type") == [] and shops(status="suspended") == []


def test_summary_trends_shop_activity_and_health(client, admin, merchant):
    s = client.get(f"{API}/admin/summary", headers=admin).json()
    assert len(s["users_by_month"]) == 6 and s["users_by_month"][-1]["count"] == 2  # owner + admin
    shop = client.get(f"{API}/admin/shops", headers=admin).json()[0]
    client.post(f"{API}/admin/shops/{shop['id']}/status", json={"active": False, "reason": "abuse"}, headers=admin)
    actions = [a["action"] for a in client.get(f"{API}/admin/shops/{shop['id']}/activity", headers=admin).json()]
    assert actions[0] == "admin.shop.suspend" and "create" in actions

    health = client.get(f"{API}/admin/health", headers=admin).json()
    db = next(x for x in health["services"] if x["name"] == "database")
    assert db["status"] == "ok"
    assert {x["status"] for x in health["services"] if x["name"] in ("ocr", "voice")} <= {"available", "unavailable"}
    for path in ("/admin/health", f"/admin/shops/{shop['id']}/activity"):
        assert client.get(f"{API}{path}", headers=merchant).status_code == 403
        assert client.get(f"{API}{path}").status_code == 401


def test_customer_sees_that_a_shop_is_suspended(client, admin, merchant, monkeypatch):
    from app.tests.test_bookkeeping import make_customer
    from app.tests.test_customer_portal import customer_account
    make_customer(client, merchant, name="Karim", phone="01811111111", due=1000)
    customer = customer_account(client, monkeypatch)
    shop = client.get(f"{API}/shop", headers=merchant).json()
    assert client.get(f"{API}/customer/shops", headers=customer).json()[0]["shop_status"] == "active"
    client.post(f"{API}/admin/shops/{shop['id']}/status", json={"active": False, "reason": "abuse"}, headers=admin)
    # Still listed (past records stay readable), but marked suspended; the due is unchanged.
    listed = client.get(f"{API}/customer/shops", headers=customer).json()[0]
    assert (listed["shop_status"], listed["due_paisa"]) == ("suspended", 1000)
    summary = client.get(f"{API}/customer/shops/{shop['id']}/summary", headers=customer).json()
    assert summary["shop"]["shop_status"] == "suspended"
