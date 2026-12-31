"""Handwritten-memo lines: the written unit is kept, written and calculated totals are told apart, crossed-out
text is never a value, and lines are matched to the catalogue with the voice matcher (never a guess)."""
from ai_services.ocr.tesseract import extract_fields
from app.tests.conftest import API, fake_ocr
from app.tests.test_bookkeeping import make_product
from app.tests.test_ai import PNG


def test_written_unit_is_kept_with_bangla_digits():
    fields = extract_fields(["ডিম ৫ ডজন ১২০ ৬০০"])
    assert fields["lines"] == [{"product_name": "ডিম", "quantity": 5.0, "unit": "ডজন", "unit_price_paisa": 12000,
                                "total_paisa": 60000, "total_source": "written"}]


def test_calculated_total_is_marked_and_no_unit_is_none():
    fields = extract_fields(["Egg 140 pcs 10", "চাল 10 x 70"])
    egg, rice = fields["lines"]
    assert (egg["unit"], egg["total_paisa"], egg["total_source"]) == ("pcs", 140000, "calculated")
    assert (rice["unit"], rice["quantity"], rice["unit_price_paisa"]) == (None, 10.0, 7000)


def test_decimal_price_in_bangla_digits():
    line = extract_fields(["তেল ২ লিটার ১৮০.৫০ ৩৬১"])["lines"][0]
    assert (line["unit"], line["unit_price_paisa"], line["total_paisa"]) == ("লিটার", 18050, 36100)


def test_crossed_out_line_is_not_read_as_an_item():
    fields = extract_fields(["~~চাল 10 70 700~~", "চাল 12 70 840"])
    assert [(i["product_name"], i["quantity"]) for i in fields["lines"]] == [("চাল", 12.0)]
    assert "crossed_out_text" in fields["warnings"]


def test_wrong_line_total_is_never_replaced():
    fields = extract_fields(["আলু 5 40 250"])  # 5 x 40 = 200, not 250
    line = fields["lines"][0]
    assert (line["total_paisa"], line["expected_total_paisa"], line["total_source"]) == (25000, 20000, "written")
    assert "line_arithmetic_mismatch" in fields["warnings"]


def test_memo_lines_are_matched_to_the_catalogue(client, merchant, monkeypatch):
    egg = make_product(client, merchant, name="Egg", stock=0)
    make_product(client, merchant, name="Mug Dal", stock=0)
    make_product(client, merchant, name="Moshur Dal", stock=0)
    from app.services import invoices
    lines = ["Rahman Traders", "ডিম ৫ ডজন ১২০ ৬০০", "ডাল 2 kg 120 240", "Shampoo 3 50 150", "মোট ৯৯০"]
    monkeypatch.setattr(invoices, "ocr_image", fake_ocr(lines, 0.91))
    r = client.post(f"{API}/invoices", files={"image": ("memo.png", PNG, "image/png")}, headers=merchant)
    assert r.status_code == 201, r.text
    found = {line["product_name"]: line for line in r.json()["lines"]}
    assert found["ডিম"]["matched_product_id"] == egg["id"] and found["ডিম"]["unit"] == "ডজন"
    dal = found["ডাল"]  # two dals fit: the merchant chooses, nothing is picked
    assert dal["matched_product_id"] is None and {c["name"] for c in dal["candidates"]} == {"Mug Dal", "Moshur Dal"}
    assert found["Shampoo"]["matched_product_id"] is None and found["Shampoo"]["candidates"] == []


def test_benchmark_scores_are_exact_counts():
    from ai_services.ocr.benchmark import error_rates, item_scores
    assert error_rates(["চাল ১০ ৭০"], ["চাল 10 70"]) == (0.0, 0.0)  # Bangla digits count as the same digits
    cer, wer = error_rates(["abcd"], ["abxd"])
    assert (cer, wer) == (0.25, 1.0)
    got = extract_fields(["ডিম ৫ ডজন ১২০ ৬০০", "চাল 10 70"])["lines"]
    scores = item_scores([{"name": "ডিম", "quantity": 5, "unit": "ডজন", "unit_price": 120, "total": 600},
                          {"name": "চাল", "quantity": 10, "unit": "কেজি", "unit_price": 70, "total": 700}], got)
    assert scores == {"quantity": 1.0, "unit": 0.5, "unit_price": 1.0, "total": 1.0, "whole_line": 0.5,
                      "extra_lines": 0}


def test_vision_cells_written_one_per_line_are_rejoined_into_rows():
    """Real qwen2.5vl:3b output for docs/samples/cash_memo_sample.png (it ignored the one-row-per-line prompt)."""
    from ai_services.ocr.vision import rejoin_cells
    seen = ["রহমান ট্রেডার্স", "মেমো নং: 1045", "পণ্য", "পরিমাণ", "দর", "টাকা", "চাল", "10", "70", "700", "তেল", "5",
            "180", "900", "চিবি", "3", "130", "390", "সাব টোটাল", "1990", "ছাড়", "40", "ডেলিভারি", "50", "সর্বমোট",
            "2000", "জমা (নগদ)", "1500", "বাকি", "500", "ডিম", "৫ ডজন", "[১২০|১২৫]", "৬০০"]
    rows = rejoin_cells(seen)
    assert rows[6:9] == ["চাল 10 70 700", "তেল 5 180 900", "চিবি 3 130 390"]
    assert "সাব টোটাল 1990" in rows and "সর্বমোট 2000" in rows and rows[-1] == "ডিম ৫ ডজন [১২০|১২৫] ৬০০"
    fields = extract_fields(rows)
    assert [(i["product_name"], i["total_paisa"]) for i in fields["lines"]] == [
        ("চাল", 70000), ("তেল", 90000), ("চিবি", 39000)]  # the undecided egg price is not a value
    assert fields["total_paisa"] == 200000


def test_vision_text_answer_becomes_item_rows():
    """Shape of real qwen2.5vl:3b answers on handwritten memos: markdown table, serial column, '85P' for '85/-',
    and a row repeated in a loop."""
    from ai_services.ocr.vision import read_answer
    answer = ("SMS Enterprise\nমেমো নং 1720\n| Serial | Item Name | Quantity | Rate | Amount |\n|---|---|---|---|---|\n"
              "| 1 | Craft Pencil Bag | 30P | 85P | 2550 |\n| 2 | Pat Sharpener | 24 | 45/- | 1080 |\n"
              "20 | কার্টন | 2000 | 2000\n20 | কার্টন | 2000 | 2000\n20 | কার্টন | 2000 | 2000\nমোট | 14805")
    lines = read_answer(answer)
    assert lines.count("কার্টন 20 2000 2000") == 1  # quantity-first row, put name first, loop cut
    items = extract_fields(lines)["lines"]
    assert [(i["product_name"], i["quantity"], i["unit"], i["unit_price_paisa"], i["total_paisa"]) for i in items][:2] \
        == [("Craft Pencil Bag", 30.0, "P", 8500, 255000), ("Pat Sharpener", 24.0, None, 4500, 108000)]
    assert extract_fields(lines)["total_paisa"] == 1480500


def test_header_numbers_are_not_an_item():
    """Real vision read of a memo header: without this it became 1720 x ৳19,11,176 = ৳3.3 billion."""
    fields = extract_fields(["SMS ENTERPRISE 1720 1911176", "Glue Stick 2KG 500 1000", "Rice 1000 kg 70"])
    assert [i["product_name"] for i in fields["lines"]] == ["Glue Stick", "Rice"]  # 1000 kg with a unit is fine
    assert "number_not_item" in fields["warnings"]


def test_quantity_first_rows_and_misread_dash_are_put_right():
    """'পরিমাণ | মালের বিবরণ | দর | টাকা' memos write the quantity first; the model reads '/-' as 'F'."""
    from ai_services.ocr.vision import read_answer
    lines = read_answer("৩ | ফাইল | ৯০/- | ২৭০F\npat Shanpmx | 24 | 45F | 108F")
    items = extract_fields(lines)["lines"]
    assert [(i["product_name"], i["quantity"], i["unit_price_paisa"], i["total_paisa"]) for i in items] == [
        ("ফাইল", 3.0, 9000, 27000), ("pat Shanpmx", 24.0, 4500, 10800)]
    assert items[1]["expected_total_paisa"] == 108000  # the misread 1080 is shown beside 24 x 45, not replaced


def test_strips_are_cut_between_written_rows(tmp_path):
    import numpy as np
    from ai_services.ocr import vision
    page = np.full((600, 400), 230, np.uint8)
    for top in range(20, 580, 40):  # a written row every 40 px, 18 px tall
        page[top:top + 18, 60:340] = 30
    path = tmp_path / "page.pgm"
    path.write_bytes(b"P5\n400 600\n255\n" + page.tobytes())
    strips = vision._strips(str(path))
    assert len(strips) == 4 and sum(h for _, h in strips) == 600
    for top, _ in strips[1:]:
        assert not (page[top, 200] < 100)  # every cut falls in a gap, never through a row


def test_runs_of_unreadable_cells_collapse():
    from ai_services.ocr.vision import read_answer
    assert read_answer("2880\n" + "[?] " * 300) == ["2880", "[?]"]


def test_memo_without_a_readable_title_is_still_a_memo():
    from ai_services.ocr.classify import classify
    # Handwritten memo: the printed "Cash Memo" title was not read, but rows and column words were.
    rows = ["SMS ENTERPRISE", "বিবরণ পরিমাণ দর টাকা", "Pen 2 10 20", "মোট 20"]
    assert classify(rows, "Rahim Store", item_rows=1)["type"] == "PURCHASE_INVOICE"
    # One column word and no item rows is not enough; plain text is never called a memo.
    assert classify(["Meeting at 5", "total chaos"], "Rahim Store")["type"] == "UNKNOWN"


def test_shop_name_read_with_ocr_slips_still_marks_its_own_memo():
    from ai_services.ocr.classify import classify
    memo = ["RAHIM GENERAL STOR", "Cash Memo No 12", "Customer: Karim", "Rice 2 60 120"]
    assert classify(memo, "Rahim General Store")["type"] == "SALES_INVOICE"
    # A different shop sharing one word is not this shop: buyer line present, so the owner decides.
    other = ["KARIM GENERAL STORE", "Cash Memo No 9", "Customer: Jamal"]
    assert classify(other, "Rahim General Store")["type"] == "UNKNOWN"
    bought = ["SMS ENTERPRISE", "Cash Memo", "Customer: Rahim Genaral Store"]
    assert classify(bought, "Rahim General Store")["type"] == "PURCHASE_INVOICE"
