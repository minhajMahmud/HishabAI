"""Discount, VAT and charges on purchases: total = items - discount + tax + charges, and the supplier owes that."""
import pytest

from app.tests.conftest import API, fake_ocr, uid
from app.tests.test_bookkeeping import make_product, make_supplier
from app.tests.test_invoice_rules import _upload


def _purchase(supplier_id, product_id, **extra):
    return {"id": uid(), "kind": "purchase", "supplier_id": supplier_id, "paid_paisa": 0,
            "items": [{"product_id": product_id, "quantity": 10, "unit_price_paisa": 10000}], **extra}


def test_adjustments_change_the_total_and_the_supplier_balance_not_the_stock(client, merchant):
    s, p = make_supplier(client, merchant), make_product(client, merchant, stock=0)
    body = _purchase(s["id"], p["id"], paid_paisa=50000, discount_paisa=5000, tax_paisa=7500, charges_paisa=10000)
    r = client.post(f"{API}/transactions", json=body, headers=merchant)
    assert r.status_code == 201, r.text
    t = r.json()
    # 1000 - 50 + 75 + 100 = 1125 taka
    assert (t["total_paisa"], t["due_paisa"], t["discount_paisa"], t["tax_paisa"], t["charges_paisa"]) == (
        112500, 62500, 5000, 7500, 10000)
    assert client.get(f"{API}/suppliers/{s['id']}", headers=merchant).json()["outstanding_paisa"] == 62500
    assert client.get(f"{API}/products/{p['id']}", headers=merchant).json()["stock"] == 10

    replay = client.post(f"{API}/transactions", json=body, headers=merchant)  # same id again: no second posting
    assert replay.status_code in (200, 201) and replay.json()["id"] == t["id"]
    assert client.get(f"{API}/suppliers/{s['id']}", headers=merchant).json()["outstanding_paisa"] == 62500

    cancel = client.post(f"{API}/transactions/{t['id']}/cancel", json={"reason": "wrong memo"}, headers=merchant)
    assert cancel.status_code == 200, cancel.text
    assert client.get(f"{API}/suppliers/{s['id']}", headers=merchant).json()["outstanding_paisa"] == 0


@pytest.mark.parametrize("extra,error", [
    ({"discount_paisa": -1}, "ERR-TRANS-010"),
    ({"discount_paisa": 100000}, "ERR-TRANS-010"),   # discount wipes out the whole memo
    ({"paid_paisa": 100001, "tax_paisa": 0}, "ERR-TRANS-012"),
])
def test_invalid_adjustments_are_refused(client, merchant, extra, error):
    s, p = make_supplier(client, merchant), make_product(client, merchant, stock=0)
    r = client.post(f"{API}/transactions", json=_purchase(s["id"], p["id"], **extra), headers=merchant)
    assert r.json()["error"]["id"] == error


def test_paid_may_include_tax_and_charges(client, merchant):
    s, p = make_supplier(client, merchant), make_product(client, merchant, stock=0)
    r = client.post(f"{API}/transactions", json=_purchase(s["id"], p["id"], tax_paisa=5000, paid_paisa=105000),
                    headers=merchant)
    assert r.status_code == 201 and r.json()["due_paisa"] == 0


def test_sales_carry_adjustments_and_expenses_do_not(client, merchant):
    p = make_product(client, merchant, stock=5)
    r = client.post(f"{API}/transactions", json={"id": uid(), "kind": "sale", "paid_paisa": 9900, "discount_paisa": 100,
                                                 "items": [{"product_id": p["id"], "quantity": 1,
                                                            "unit_price_paisa": 10000}]}, headers=merchant)
    assert r.status_code == 201 and (r.json()["total_paisa"], r.json()["discount_paisa"]) == (9900, 100), r.text
    pnl = client.get(f"{API}/finance/profit-loss", params={"period": "monthly"}, headers=merchant).json()
    assert pnl["revenue_paisa"] == 9900  # revenue is net of the discount
    r = client.post(f"{API}/transactions", json={"id": uid(), "kind": "expense", "expense_category": "rent",
                                                 "expense_amount_paisa": 1000, "paid_paisa": 1000, "tax_paisa": 10},
                    headers=merchant)
    assert r.json()["error"]["id"] == "ERR-TRANS-015"


def test_invoice_confirm_posts_the_memo_total(client, merchant, monkeypatch):
    from app.services import invoices
    s, p = make_supplier(client, merchant), make_product(client, merchant, name="Rice", stock=0)
    monkeypatch.setattr(invoices, "ocr_image", fake_ocr(
        ["Dhaka Traders", "Invoice No: INV-9", "Rice 10 100 1000", "Sub Total 1000", "Discount 50", "VAT 75",
         "Delivery 100", "Grand Total 1125", "Paid 500"], 0.9))
    inv = _upload(client, merchant).json()
    assert (inv["discount_paisa"], inv["tax_paisa"], inv["charges_paisa"], inv["total_paisa"]) == (
        5000, 7500, 10000, 112500)
    assert "grand_total_mismatch" not in inv["warnings"]
    body = {"invoice_number": "INV-9", "invoice_date": "2026-12-01", "transaction": _purchase(
        s["id"], p["id"], paid_paisa=50000, discount_paisa=5000, tax_paisa=7500, charges_paisa=10000)}
    r = client.post(f"{API}/invoices/{inv['id']}/confirm", json=body, headers=merchant)
    assert r.status_code == 201 and r.json()["total_paisa"] == inv["total_paisa"]
    assert client.get(f"{API}/suppliers/{s['id']}", headers=merchant).json()["outstanding_paisa"] == 62500
