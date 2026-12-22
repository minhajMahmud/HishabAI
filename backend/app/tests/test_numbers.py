"""Spoken/written money and quantity phrases must collapse to the exact amount (financial safety)."""
import pytest

from ai_services.shared.text import merge_numbers, normalize, tokens
from ai_services.transaction_parser.parser import parse


def merged(text: str) -> list[str]:
    return merge_numbers(tokens(normalize(text)))


@pytest.mark.parametrize("text, expected", [
    ("১ লাখ ২৫ হাজার টাকা", "125000"),
    ("পাঁচ হাজার টাকা", "5000"),
    ("পঁচিশ হাজার টাকা", "25000"),
    ("দেড় লাখ টাকা", "150000"),
    ("আড়াই লাখ টাকা", "250000"),
    ("এক কোটি টাকা", "10000000"),
    ("এক হাজার পাঁচশ টাকা", "1500"),
    ("দুইশ টাকা", "200"),
    ("পাঁচ শো টাকা", "500"),
    ("সাড়ে তিন হাজার টাকা", "3500"),
    ("৫ হাজার ২০০ টাকা", "5200"),
    ("৫k taka", "5000"),
    ("1.5k taka", "1500"),
    ("2 lakh taka", "200000"),
    ("1.5 lakh taka", "150000"),
    ("১২,৫০০ টাকা", "12500"),
    ("নয় হাজার টাকা", "9000"),
    ("উনত্রিশ টাকা", "29"),
])
def test_amount_phrases(text, expected):
    assert merged(text)[0] == expected


def test_plain_numbers_and_negation_stay_separate():
    assert merged("দশ কেজি চাল ৭০ টাকা করে") == ["10", "কেজি", "চাল", "70", "টাকা", "করে"]
    # "নয়" here means "not": the correction must not become 5009.
    assert merged("পাঁচ হাজার নয় চার হাজার টাকা") == ["5000", "নয়", "4000", "টাকা"]
    assert merged("হাজার টাকা") == ["হাজার", "টাকা"]


@pytest.mark.parametrize("text, paisa", [
    ("১ লাখ ২৫ হাজার টাকা খরচ", 12_500_000),
    ("পঁচিশ হাজার টাকা খরচ", 2_500_000),
    ("দেড় লাখ টাকা খরচ", 15_000_000),
])
def test_parser_uses_the_whole_amount(text, paisa, monkeypatch):
    monkeypatch.setenv("OLLAMA_ENABLED", "false")
    assert parse(text, [], [], [])["total_paisa"] == paisa
