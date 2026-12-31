"""Shop workers (srs_amendment_roles.md AR-WORK, AR-PERM): the owner invites a worker with a one-time code and
chooses permissions; the server enforces them on every endpoint and in the offline sync queue."""
from app.tests.conftest import API, PASSWORD, auth, uid
from app.tests.test_bookkeeping import make_product, sale

WORKER = "01811111111"
WORKER_PASSWORD = "Selim@123"


def invite(client, owner, permissions, mobile=WORKER):
    r = client.post(f"{API}/shop/members", json={"mobile": mobile, "full_name": "Selim", "permissions": permissions},
                    headers=owner)
    assert r.status_code == 201, r.text
    return r.json()


def accept(client, code, mobile=WORKER):
    return client.post(f"{API}/auth/invitations/accept",
                       json={"mobile": mobile, "code": code, "password": WORKER_PASSWORD})


def worker(client, owner, permissions):
    """An invited worker who accepted; returns auth headers."""
    r = accept(client, invite(client, owner, permissions)["invite_code"])
    assert r.status_code == 200, r.text
    return auth(r.json())


def register_as(client, mobile, role):
    r = client.post(f"{API}/auth/register", json={"full_name": "Karim", "mobile": mobile, "password": PASSWORD,
                                                  "role": role})
    assert r.status_code == 201, r.text
    return auth(r.json())


def test_invitation_sets_the_workers_own_password(client, merchant):
    member = invite(client, merchant, ["sales"])
    assert member["status"] == "invited" and len(member["invite_code"]) == 8
    assert client.get(f"{API}/shop/members", headers=merchant).json()[0].get("invite_code") is None
    # No usable password until the invitation is accepted; a wrong code is rejected.
    assert client.post(f"{API}/auth/login", json={"identifier": WORKER, "password": WORKER_PASSWORD}).status_code == 401
    assert accept(client, "00000000").json()["error"]["id"] == "ERR-INVITE-001"

    r = accept(client, member["invite_code"])
    assert r.status_code == 200 and r.json()["user"]["role"] == "worker"
    shop = client.get(f"{API}/shop", headers=auth(r.json())).json()
    assert shop["permissions"] == ["notifications", "sales", "voice"]  # every worker has these
    assert accept(client, member["invite_code"]).json()["error"]["id"] == "ERR-INVITE-001"  # one-time
    assert client.get(f"{API}/shop/members", headers=merchant).json()[0]["status"] == "active"


def test_renewed_invitation_replaces_the_old_code(client, merchant):
    member = invite(client, merchant, ["sales"])
    renewed = client.post(f"{API}/shop/members/{member['user_id']}/invite", headers=merchant).json()
    assert accept(client, member["invite_code"]).status_code == 400
    assert accept(client, renewed["invite_code"]).status_code == 200


def test_permissions_are_enforced_server_side(client, merchant):
    headers = worker(client, merchant, ["sales", "customers"])
    product = make_product(client, merchant)["id"]
    assert client.post(f"{API}/customers", json={"name": "Karim"}, headers=headers).status_code == 201
    assert sale(client, headers, product, 1, 6000, 6000).status_code == 201
    assert client.get(f"{API}/products", headers=headers).status_code == 200  # reads stay open
    denied = [
        ("post", "/suppliers", {"name": "Dhaka Traders"}),
        ("post", "/products", {"name": "Oil", "category": "Grocery", "unit": "l", "purchase_price_paisa": 1,
                               "selling_price_paisa": 2}),
        ("post", "/transactions", {"id": uid(), "kind": "expense", "expense_category": "Rent",
                                   "expense_amount_paisa": 100}),
        ("post", "/payments", {"id": uid(), "direction": "customerReceipt", "party_id": uid(), "amount_paisa": 1}),
        ("get", "/reports/sales", None),
    ]
    # Voice drafts are open to every worker, like the owner; saving one still checks sales/purchases.
    assert client.post(f"{API}/voice/parse", json={"text": "sold rice"}, headers=headers).status_code == 200
    assert client.get(f"{API}/notifications", headers=headers).status_code == 200
    # Invoice scan needs its own grant.
    r = client.post(f"{API}/invoices", files={"image": ("a.jpg", b"x", "image/jpeg")}, headers=headers)
    assert r.status_code == 403, r.text
    code = invite(client, merchant, ["purchases", "invoices"], mobile="01733333333")["invite_code"]
    scanner = auth(accept(client, code, mobile="01733333333").json())
    r = client.post(f"{API}/invoices", files={"image": ("a.jpg", b"x", "image/jpeg")}, headers=scanner)
    assert r.status_code != 403, r.text
    for method, path, body in denied:
        r = getattr(client, method)(f"{API}{path}", headers=headers, **({"json": body} if body else {}))
        assert (r.status_code, r.json()["error"]["id"]) == (403, "ERR-SEC-002"), path

    user_id = client.get(f"{API}/shop/members", headers=merchant).json()[0]["user_id"]
    r = client.patch(f"{API}/shop/members/{user_id}", json={"permissions": ["sales", "reports"]}, headers=merchant)
    assert r.json()["permissions"] == ["sales", "reports"]
    assert client.get(f"{API}/reports/sales", headers=headers).status_code == 200
    assert client.post(f"{API}/customers", json={"name": "Rina"}, headers=headers).status_code == 403
    bad = client.patch(f"{API}/shop/members/{user_id}", json={"permissions": ["admin"]}, headers=merchant)
    assert bad.json()["error"]["id"] == "ERR-MEMBER-005"


def test_owner_only_areas_stay_closed_to_a_fully_permitted_worker(client, merchant):
    from app.models.shop import WORKER_PERMISSIONS
    headers = worker(client, merchant, list(WORKER_PERMISSIONS))
    forbidden = [
        ("get", "/shop/members", None), ("get", "/shop/activity", None), ("get", "/shop/permissions", None), ("post", "/shop/members", {"mobile": "01922222222", "full_name": "X"}),
        ("patch", f"/shop/members/{uid()}", {"permissions": []}),
        ("put", "/shop", {"shop_name": "X", "owner_name": "X", "mobile": WORKER, "address": "X",
                          "business_type": "grocery"}),
        ("post", "/payments/due-adjustments", {"party_id": uid(), "delta_paisa": -100, "reason": "x"}),
        ("get", "/admin/summary", None),
    ]
    for method, path, body in forbidden:
        r = getattr(client, method)(f"{API}{path}", headers=headers, **({"json": body} if body else {}))
        assert (r.status_code, r.json()["error"]["id"]) == (403, "ERR-SEC-002"), path


def test_finance_insights_and_corrections_need_their_own_permission(client, merchant):
    from app.models.shop import WORKER_PERMISSIONS
    granted = [p for p in WORKER_PERMISSIONS if p not in ("finance", "insights", "corrections")]
    headers = worker(client, merchant, granted)
    gated = [("get", "/finance/dashboard", None), ("get", "/finance/profit-loss", None), ("get", "/insights", None),
             ("get", "/finance/cash-flow-forecast", None), ("post", f"/transactions/{uid()}/cancel", {"reason": "x"})]
    for method, path, body in gated:
        r = getattr(client, method)(f"{API}{path}", headers=headers, **({"json": body} if body else {}))
        assert (r.status_code, r.json()["error"]["id"]) == (403, "ERR-SEC-002"), path
    user_id = client.get(f"{API}/shop/members", headers=merchant).json()[0]["user_id"]
    client.patch(f"{API}/shop/members/{user_id}", json={"permissions": granted + ["finance", "corrections"]},
                 headers=merchant)
    assert client.get(f"{API}/finance/profit-loss", headers=headers).status_code == 200
    assert client.get(f"{API}/insights", headers=headers).status_code == 403
    expense = client.post(f"{API}/transactions", headers=headers, json={
        "id": uid(), "kind": "expense", "expense_category": "rent", "expense_amount_paisa": 100, "paid_paisa": 100})
    assert expense.status_code == 201, expense.text
    expense = expense.json()
    r = client.post(f"{API}/transactions/{expense['id']}/cancel", json={"reason": "wrong entry"}, headers=headers)
    assert r.status_code == 200, r.text


def test_sync_queue_applies_the_same_permissions(client, merchant):
    headers = worker(client, merchant, ["customers"])
    cid = uid()
    ops = [
        {"op_id": uid(), "type": "customer.upsert", "payload": {"id": cid, "name": "Karim", "opening_due_paisa": 900}},
        {"op_id": uid(), "type": "product.upsert", "payload": {"id": uid(), "name": "Oil", "category": "Grocery",
                                                               "unit": "l", "purchase_price_paisa": 1,
                                                               "selling_price_paisa": 2}},
        {"op_id": uid(), "type": "due.adjust",
         "payload": {"id": uid(), "party_id": cid, "delta_paisa": -900, "reason": "write off"}},
        {"op_id": uid(), "type": "transaction.cancel", "payload": {"id": uid(), "reason": "x"}},
    ]
    results = client.post(f"{API}/sync/operations", json={"operations": ops}, headers=headers).json()
    assert [r["status"] for r in results] == ["SYNCED", "FAILED", "FAILED", "FAILED"]
    assert {r["error_id"] for r in results[1:]} == {"ERR-SEC-002"}
    assert client.get(f"{API}/customers/{cid}", headers=merchant).json()["due_paisa"] == 900


def test_deactivated_worker_loses_access_until_reactivated(client, merchant):
    headers = worker(client, merchant, ["sales"])
    user_id = client.get(f"{API}/shop/members", headers=merchant).json()[0]["user_id"]
    r = client.patch(f"{API}/shop/members/{user_id}", json={"active": False}, headers=merchant)
    assert r.json()["status"] == "inactive"
    assert client.get(f"{API}/customers", headers=headers).status_code == 401  # sessions ended
    login = client.post(f"{API}/auth/login", json={"identifier": WORKER, "password": WORKER_PASSWORD})
    assert client.get(f"{API}/shop", headers=auth(login.json())).json()["error"]["id"] == "ERR-SHOP-404"

    client.patch(f"{API}/shop/members/{user_id}", json={"active": True}, headers=merchant)
    assert client.get(f"{API}/shop", headers=auth(login.json())).status_code == 200


def test_removed_worker_loses_access(client, merchant):
    headers = worker(client, merchant, ["sales"])
    user_id = client.get(f"{API}/shop/members", headers=merchant).json()[0]["user_id"]
    assert client.delete(f"{API}/shop/members/{user_id}", headers=merchant).status_code == 204
    assert client.get(f"{API}/customers", headers=headers).status_code == 401
    assert client.delete(f"{API}/shop/members/{user_id}", headers=merchant).status_code == 404


def test_owners_cannot_reach_other_shops_workers(client, merchant):
    member = invite(client, merchant, ["sales"])
    other = register_as(client, "01744444444", "owner")
    client.post(f"{API}/shop", json={"shop_name": "Other Store", "owner_name": "Other", "mobile": "01744444444",
                                     "address": "Feni", "business_type": "pharmacy"}, headers=other)
    path = f"{API}/shop/members/{member['user_id']}"
    assert client.patch(path, json={"active": False}, headers=other).status_code == 404
    assert client.delete(path, headers=other).status_code == 404
    assert client.post(f"{path}/invite", headers=other).status_code == 404
    r = client.post(f"{API}/shop/members", json={"mobile": WORKER, "full_name": "Selim"}, headers=other)
    assert (r.status_code, r.json()["error"]["id"]) == (409, "ERR-MEMBER-002")


def test_only_new_mobiles_or_unattached_workers_can_be_added(client, merchant):
    register_as(client, "01922222222", "customer")
    for mobile in ("01922222222", "01712345678"):  # a customer, the owner themself
        r = client.post(f"{API}/shop/members", json={"mobile": mobile, "full_name": "X"}, headers=merchant)
        assert r.json()["error"]["id"] == "ERR-MEMBER-001", mobile
    assert client.post(f"{API}/shop/members", json={"mobile": "bad", "full_name": "X"},
                       headers=merchant).json()["error"]["id"] == "ERR-AUTH-004"
    assert client.post(f"{API}/shop/members", json={"mobile": "01733333333"},
                       headers=merchant).json()["error"]["id"] == "ERR-MEMBER-003"


def test_public_registration_cannot_create_workers_or_admins(client):
    for role in ("worker", "admin", "shopkeeper"):  # merchant is a public role (supplier portal)
        r = client.post(f"{API}/auth/register", json={"full_name": "X", "mobile": "01933333333",
                                                      "password": PASSWORD, "role": role})
        assert r.status_code == 422, role


def test_customer_cannot_use_staff_endpoints(client, merchant):
    headers = register_as(client, "01922222222", "customer")
    assert client.get(f"{API}/customers", headers=headers).status_code == 403
    assert client.get(f"{API}/shop", headers=headers).status_code == 403


def test_snapshot_gives_a_worker_the_shops_records_with_server_balances(client, merchant, session_factory):
    from datetime import timedelta

    from sqlalchemy import update

    from app.core.time import utcnow
    from app.models import InventoryMovement, LedgerEntry
    from app.tests.test_bookkeeping import make_customer

    customer = make_customer(client, merchant, due=5000)
    rice = make_product(client, merchant)["id"]
    assert sale(client, merchant, rice, 2, 6000, 2000, customer=customer["id"]).status_code == 201
    # Opening due and opening stock happened long ago: they must arrive folded into opening rows.
    with session_factory() as db:
        old = utcnow() - timedelta(days=200)
        db.execute(update(LedgerEntry).where(LedgerEntry.source_type == "opening").values(occurred_at=old))
        db.execute(update(InventoryMovement).where(InventoryMovement.kind == "opening").values(occurred_at=old))
        db.commit()

    h = worker(client, merchant, ["sales"])  # no customers/inventory permission: reading is still allowed
    snap = client.get(f"{API}/sync/snapshot", params={"days": 90}, headers=h).json()
    assert [c["id"] for c in snap["customers"]] == [customer["id"]]
    due = sum(r["delta_paisa"] for r in snap["opening_balances"] + snap["ledger_entries"]
              if r["party_id"] == customer["id"])
    stock = sum([r["quantity"] for r in snap["opening_stock"] if r["product_id"] == rice]
                + [m["quantity_change"] for m in snap["inventory_movements"] if m["product_id"] == rice])
    server_customer = client.get(f"{API}/customers/{customer['id']}", headers=merchant).json()
    assert due == server_customer["due_paisa"] == 5000 + 12000 - 2000
    assert stock == 8
    assert snap["opening_balances"] and snap["opening_stock"]  # folded, not listed in the window
    assert len(snap["transactions"]) == 1 and snap["transactions"][0]["items"][0]["product_id"] == rice

    # Other shops and non-staff accounts get nothing.
    other = register_as(client, "01922222222", "owner")
    assert client.get(f"{API}/sync/snapshot", headers=other).status_code == 404
    customer_account = register_as(client, "01933333333", "customer")
    assert client.get(f"{API}/sync/snapshot", headers=customer_account).status_code in (403, 404)


def test_owner_manages_worker_profile_and_sees_their_activity_only_in_own_shop(client, merchant):
    from app.tests.conftest import SHOP, register
    r = client.post(f"{API}/shop/members", headers=merchant, json={
        "mobile": WORKER, "full_name": "Selim", "permissions": ["customers"], "designation": "Cashier",
        "employee_code": "E-07"})
    member = r.json()
    assert (member["designation"], member["employee_code"], member["last_active_at"]) == ("Cashier", "E-07", None)
    headers = auth(accept(client, member["invite_code"]).json())
    user_id = member["user_id"]
    assert client.post(f"{API}/customers", json={"id": uid(), "name": "Rina"}, headers=headers).status_code == 201

    r = client.patch(f"{API}/shop/members/{user_id}", json={"designation": "Accountant", "employee_code": ""},
                     headers=merchant)
    assert (r.json()["designation"], r.json()["employee_code"]) == ("Accountant", None)
    listed = client.get(f"{API}/shop/members", headers=merchant).json()[0]
    assert listed["last_active_at"] is not None
    actions = [a["action"] for a in client.get(f"{API}/shop/activity", params={"user_id": user_id},
                                                headers=merchant).json()]
    assert actions == ["create", "member.accept"]
    all_actions = client.get(f"{API}/shop/activity", headers=merchant).json()
    update = next(a for a in all_actions if a["action"] == "member.update")
    assert update["actor_name"] and update["details"]["after"]["designation"] == "Accountant"
    workers = client.get(f"{API}/shop/activity", params={"workers_only": True}, headers=merchant).json()
    assert {a["user_id"] for a in workers} == {user_id}
    assert "invite_code" not in str(all_actions) and member["invite_code"] not in str(all_actions)
    assert client.get(f"{API}/shop/permissions", headers=merchant).json()[-3:] == ["corrections", "finance",
                                                                                     "insights"]

    # A worker with entries is kept for the record: removal is refused, turning access off works.
    r = client.delete(f"{API}/shop/members/{user_id}", headers=merchant)
    assert (r.status_code, r.json()["error"]["id"]) == (409, "ERR-MEMBER-007")
    assert client.patch(f"{API}/shop/members/{user_id}", json={"active": False},
                        headers=merchant).json()["status"] == "inactive"

    # Another owner cannot see or change this worker, even with the right user ID.
    other = auth(register(client, mobile="01799999999"))
    assert client.post(f"{API}/shop", json={**SHOP, "mobile": "01799999999"}, headers=other).status_code == 201
    for method, path, body in [("get", "/shop/activity", None), ("patch", f"/shop/members/{user_id}",
                                                                  {"designation": "X"}),
                               ("delete", f"/shop/members/{user_id}", None)]:
        kwargs = {"params": {"user_id": user_id}} if method == "get" else ({"json": body} if body else {})
        r = getattr(client, method)(f"{API}{path}", headers=other, **kwargs)
        assert (r.status_code, r.json()["error"]["id"]) == (404, "ERR-MEMBER-404"), path
