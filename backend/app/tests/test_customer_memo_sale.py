"""The shop's own cash memo to a customer, scanned and confirmed as a sale
(docs/architecture/customer_memo_sale_flow.md)."""
import pytest

from ai_services.ocr.classify import classify
from ai_services.ocr.tesseract import extract_fields
from app.tests.conftest import API, fake_ocr, uid
from app.tests.test_bookkeeping import make_customer, make_product, make_supplier
from app.tests.test_invoice_rules import PNG, _upload
from app.tests.test_workers import worker

# Carbon copy of a memo "Rahim Store" (the test shop) wrote for its customer Karim.
MEMO = ["Rahim Store", "মোবাইল: 01712-345678", "ক্যাশ মেমো", "মেমো নং: 2207 তারিখ: 21/12/2026",
        "ক্রেতা: করিম মিয়া মোবাইল: 01811-556677", "চাল 10 70 700", "তেল 5 180 900", "চিনি 3 130 390",
        "সাব টোটাল 1990", "ছাড় 40", "সর্বমোট 1950", "জমা (নগদ) 1000", "বাকি 950", "পূর্বের বাকি 300"]


def _setup(client, h, monkeypatch, lines=MEMO, data=PNG):
    from app.services import invoices
    monkeypatch.setattr(invoices, "ocr_image", fake_ocr(lines, 0.9))
    rice = make_product(client, h, name="চাল", stock=50)
    oil = make_product(client, h, name="তেল", stock=20)
    sugar = make_product(client, h, name="চিনি", stock=10)
    inv = _upload(client, h, data=data).json()
    return inv, (rice, oil, sugar)


def _body(products, customer_id=None, paid=100000, number="2207", **extra):
    rice, oil, sugar = products
    return {"invoice_number": number, "invoice_date": "2026-12-21", "transaction": {
        "id": uid(), "kind": "sale", "customer_id": customer_id, "paid_paisa": paid, "discount_paisa": 4000,
        "payment_method": "CASH", "items": [
            {"product_id": rice["id"], "quantity": 10, "unit_price_paisa": 7000},
            {"product_id": oil["id"], "quantity": 5, "unit_price_paisa": 18000},
            {"product_id": sugar["id"], "quantity": 3, "unit_price_paisa": 13000}], **extra}}


def _confirm(client, h, inv, body):
    return client.post(f"{API}/invoices/{inv['id']}/confirm", json=body, headers=h)


def test_extraction_reads_the_customer_and_detects_our_own_memo(client, merchant, monkeypatch):
    inv, _ = _setup(client, merchant, monkeypatch)
    assert inv["document_type"] == "SALES_INVOICE" and inv["suggested_transaction"] == "SALE"
    assert (inv["customer_name"], inv["customer_phone"]) == ("করিম মিয়া", "01811556677")
    assert (inv["subtotal_paisa"], inv["discount_paisa"], inv["total_paisa"], inv["paid_paisa"], inv["due_paisa"],
            inv["previous_due_paisa"]) == (199000, 4000, 195000, 100000, 95000, 30000)
    assert len(inv["lines"]) == 3 and "previous_balance_on_memo" in inv["warnings"]


def test_confirm_books_the_sale(client, merchant, monkeypatch):
    inv, products = _setup(client, merchant, monkeypatch)
    karim = make_customer(client, merchant, name="করিম মিয়া", due=30000)  # the old 300 is already in the khata
    r = _confirm(client, merchant, inv, _body(products, karim["id"]))
    assert r.status_code == 201, r.text
    t = r.json()
    assert (t["kind"], t["source"], t["total_paisa"], t["paid_paisa"], t["due_paisa"], t["discount_paisa"]) == (
        "sale", "ocr", 195000, 100000, 95000, 4000)
    assert t["note"].startswith("Memo 2207")
    stocks = [client.get(f"{API}/products/{p['id']}", headers=merchant).json()["stock"] for p in products]
    assert stocks == [40, 15, 7]
    assert client.get(f"{API}/customers/{karim['id']}", headers=merchant).json()["due_paisa"] == 30000 + 95000
    pnl = client.get(f"{API}/finance/profit-loss", params={"period": "monthly"}, headers=merchant).json()
    assert pnl["revenue_paisa"] == 195000
    assert client.get(f"{API}/invoices/{inv['id']}", headers=merchant).json()["status"] == "CONFIRMED"


def test_walk_in_memo_must_be_paid_in_full(client, merchant, monkeypatch):
    inv, products = _setup(client, merchant, monkeypatch)
    assert _confirm(client, merchant, inv, _body(products)).json()["error"]["id"] == "ERR-TRANS-004"
    assert _confirm(client, merchant, inv, _body(products, paid=195000)).status_code == 201


def test_short_stock_is_refused(client, merchant, monkeypatch):
    inv, products = _setup(client, merchant, monkeypatch)
    c = make_customer(client, merchant)
    body = _body(products, c["id"])
    body["transaction"]["items"][2]["quantity"] = 11  # only 10 sugar in stock
    body["transaction"]["discount_paisa"] = 0
    assert _confirm(client, merchant, inv, body).json()["error"]["id"] == "ERR-TRANS-019"
    assert client.get(f"{API}/invoices/{inv['id']}", headers=merchant).json()["status"] == "EXTRACTED"


def test_same_memo_number_cannot_be_sold_twice_but_may_after_cancel(client, merchant, monkeypatch):
    inv, products = _setup(client, merchant, monkeypatch)
    c = make_customer(client, merchant)
    first = _confirm(client, merchant, inv, _body(products, c["id"])).json()
    again = _upload(client, merchant, data=PNG + b"copy").json()
    assert "duplicate_invoice_number" in again["warnings"]
    assert _confirm(client, merchant, again, _body(products, c["id"])).json()["error"]["id"] == "ERR-OCR-013"
    client.post(f"{API}/transactions/{first['id']}/cancel", json={"reason": "wrong"}, headers=merchant)
    assert _confirm(client, merchant, again, _body(products, c["id"])).status_code == 201


def test_a_purchase_with_the_same_number_does_not_block_a_sale(client, merchant, monkeypatch):
    from app.services import invoices
    s = make_supplier(client, merchant)
    inv, products = _setup(client, merchant, monkeypatch)
    monkeypatch.setattr(invoices, "ocr_image", fake_ocr(["Dhaka Traders", "Invoice No: 2207", "চাল 1 70 70",
                                                         "Total 70"], 0.9))
    bought = _upload(client, merchant, data=PNG + b"supplier").json()
    r = client.post(f"{API}/invoices/{bought['id']}/confirm", headers=merchant, json={
        "invoice_number": "2207", "invoice_date": "2026-12-21", "transaction": {
            "id": uid(), "kind": "purchase", "supplier_id": s["id"], "paid_paisa": 0,
            "items": [{"product_id": products[0]["id"], "quantity": 1, "unit_price_paisa": 7000}]}})
    assert r.status_code == 201, r.text
    c = make_customer(client, merchant)
    assert _confirm(client, merchant, inv, _body(products, c["id"])).status_code == 201


@pytest.mark.parametrize("lines,kind,chosen,error", [
    (["Dhaka Traders", "Invoice No: 9", "চাল 1 70 70", "Total 70"], "sale", None, "ERR-OCR-016"),  # a supplier's paper
    (MEMO, "purchase", None, "ERR-OCR-016"),  # our own memo is not a purchase
    (MEMO, "expense", None, "ERR-OCR-011"),
])
def test_paper_and_kind_must_agree(client, merchant, monkeypatch, lines, kind, chosen, error):
    inv, products = _setup(client, merchant, monkeypatch, lines=lines)
    s, c = make_supplier(client, merchant), make_customer(client, merchant)
    body = _body(products, c["id"] if kind == "sale" else None, document_type=None)
    body["transaction"]["kind"] = kind
    body["transaction"].pop("document_type")
    if kind == "purchase":
        body["transaction"]["supplier_id"] = s["id"]
    assert _confirm(client, merchant, inv, body).json()["error"]["id"] == error


def test_merchant_can_settle_an_unknown_paper_as_a_sale(client, merchant, monkeypatch):
    lines = ["ক্যাশ মেমো", "মেমো নং: 31", "ক্রেতা: করিম", "চাল 1 70 70", "সর্বমোট 70"]  # no shop name printed
    inv, products = _setup(client, merchant, monkeypatch, lines=lines)
    assert inv["document_type"] == "UNKNOWN" and set(inv["document_type_candidates"]) == {"PURCHASE_INVOICE",
                                                                                          "SALES_INVOICE"}
    c = make_customer(client, merchant)
    body = {"invoice_number": "31", "invoice_date": "2026-12-21", "document_type": "SALES_INVOICE",
            "transaction": {"id": uid(), "kind": "sale", "customer_id": c["id"], "paid_paisa": 0,
                            "items": [{"product_id": products[0]["id"], "quantity": 1, "unit_price_paisa": 7000}]}}
    assert _confirm(client, merchant, inv, body).status_code == 201


def test_a_scanning_worker_still_needs_the_sales_grant(client, merchant, monkeypatch):
    inv, products = _setup(client, merchant, monkeypatch)
    c = make_customer(client, merchant)
    scanner = worker(client, merchant, ["purchases", "invoices"])  # may scan, may not sell
    assert _confirm(client, scanner, inv, _body(products, c["id"])).status_code == 403


def test_return_of_an_ocr_sale_gives_back_the_discounted_value(client, merchant, monkeypatch):
    inv, products = _setup(client, merchant, monkeypatch)
    c = make_customer(client, merchant)
    t = _confirm(client, merchant, inv, _body(products, c["id"])).json()
    r = client.post(f"{API}/transactions/{t['id']}/return", headers=merchant, json={
        "items": [{"product_id": products[0]["id"], "quantity": 10}], "reason": "bad rice"})
    assert r.status_code == 201, r.text
    assert r.json()["total_paisa"] == round(70000 * 195000 / 199000)


@pytest.mark.parametrize("lines,shop,expected", [
    (["Rahim Store", "Cash Memo", "Customer: Karim"], "Rahim Store", "SALES_INVOICE"),
    (["Dhaka Traders", "Cash Memo", "Customer: Rahim Store"], "Rahim Store", "PURCHASE_INVOICE"),
    (["Cash Memo", "Customer: Karim"], "Rahim Store", "UNKNOWN"),
    (["Dhaka Traders", "Cash Memo"], "Rahim Store", "PURCHASE_INVOICE"),
])
def test_classification_by_issuer_and_buyer(lines, shop, expected):
    assert classify(lines, shop)["type"] == expected


@pytest.mark.parametrize("line,name,phone", [
    ("ক্রেতা: করিম মিয়া মোবাইল: 01811-556677", "করিম মিয়া", "01811556677"),
    ("ক্রেতার নাম: করিম তারিখ: 21/12/2026", "করিম", ""),
    ("ক্রেতা: রহিম স্টোর সময়: 11:30 am", "রহিম স্টোর", ""),
    ("Customer Name: Karim Mia", "Karim Mia", ""),
    ("Bill to: Karim Traders +8801811556677", "Karim Traders", "01811556677"),
])
def test_buyer_line_is_read(line, name, phone):
    f = extract_fields(["Rahim Store", "মোবাইল: 01712345678", line, "চাল 1 70 70"])
    assert (f["customer_name"], f["customer_phone"]) == (name, phone)
    assert len(f["lines"]) == 1  # the buyer line is never an item


def test_buyer_phone_on_the_next_line_and_header_phone_ignored():
    f = extract_fields(["Rahim Store", "Phone: 01712345678", "Customer: Karim", "Mobile: 01811-556677"])
    assert (f["customer_name"], f["customer_phone"]) == ("Karim", "01811556677")
    assert extract_fields(["Rahim Store", "Phone: 01712345678", "চাল 1 70 70"])["customer_phone"] == ""


def test_real_scan_of_the_sample_customer_memo_books_the_sale(client, merchant):
    """End to end with the real reader (Tesseract ben+eng) on docs/samples/customer_memo_sample.png."""
    import shutil
    from pathlib import Path
    if not all(shutil.which(t) for t in ("tesseract", "ffmpeg", "ffprobe")):
        pytest.skip("tesseract/ffmpeg not installed")
    sample = Path(__file__).resolve().parents[3] / "docs" / "samples" / "customer_memo_sample.png"
    from app.tests.conftest import SHOP
    r = client.put(f"{API}/shop", json={**SHOP, "shop_name": "রহিম স্টোর"}, headers=merchant)
    assert r.status_code == 200, r.text
    rice, oil, sugar = (make_product(client, merchant, name=n, stock=50) for n in ("চাল", "তেল", "চিনি"))
    karim = make_customer(client, merchant, name="করিম মিয়া", phone="01811556677", due=30000)
    inv = _upload(client, merchant, data=sample.read_bytes()).json()
    assert inv["document_type"] == "SALES_INVOICE", inv
    assert (inv["customer_name"], inv["customer_phone"], inv["invoice_number"]) == (
        "করিম মিয়া", "01811556677", "2207")
    assert [(line["quantity"], line["unit_price_paisa"]) for line in inv["lines"]] == [
        (10, 7000), (5, 18000), (3, 13000)]
    assert (inv["discount_paisa"], inv["total_paisa"], inv["paid_paisa"], inv["due_paisa"],
            inv["previous_due_paisa"]) == (4000, 195000, 100000, 95000, 30000)
    r = _confirm(client, merchant, inv, _body((rice, oil, sugar), karim["id"]))
    assert r.status_code == 201, r.text
    assert client.get(f"{API}/customers/{karim['id']}", headers=merchant).json()["due_paisa"] == 125000
