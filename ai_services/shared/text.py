"""Text helpers shared by the parser and OCR: Bangla digits, number words, fuzzy name matching."""
import difflib
import re
import unicodedata

BN_DIGITS = str.maketrans("০১২৩৪৫৬৭৮৯", "0123456789")

NUMBER_WORDS = {
    "এক": 1, "একটা": 1, "একটি": 1, "দুই": 2, "দু": 2, "দুইটা": 2, "তিন": 3, "চার": 4, "পাঁচ": 5, "ছয়": 6,
    "ছয়": 6, "সাত": 7, "আট": 8, "নয়": 9, "নয়": 9, "দশ": 10, "বিশ": 20, "ত্রিশ": 30, "চল্লিশ": 40,
    "পঞ্চাশ": 50, "একশ": 100, "একশো": 100, "দুইশ": 200, "দুশো": 200, "পাঁচশ": 500, "হাজার": 1000,
    "দেড়": 1.5, "দেড়": 1.5, "আড়াই": 2.5, "আড়াই": 2.5,
    "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9,
    "ten": 10, "twenty": 20, "fifty": 50, "hundred": 100, "thousand": 1000,
}


def normalize(text: str) -> str:
    text = unicodedata.normalize("NFC", text).translate(BN_DIGITS).lower()
    text = re.sub(r"(?<=\d),(?=\d{3}\b)", "", text)  # 1,500 -> 1500
    text = re.sub(r"(\d)([^\d\s.,])", r"\1 \2", text)  # 2kg -> 2 kg, 150টাকা -> 150 টাকা
    return re.sub(r"[।!?;,]+", " ", text)


def tokens(text: str) -> list[str]:
    return re.findall(r"৳|\d+(?:\.\d+)?|[^\s\d৳.]+", text)


def to_number(token: str) -> float | None:
    if re.fullmatch(r"\d+(?:\.\d+)?", token):
        return float(token)
    return NUMBER_WORDS.get(token)


# Bangla case endings and English particles attached to names: রহিমকে, রহিমের, Rahim-ke.
_SUFFIXES = ("কে", "এর", "ের", "র", "রে", "দের")


def name_variants(token: str) -> set[str]:
    variants = {token}
    for suffix in _SUFFIXES:
        if token.endswith(suffix) and len(token) > len(suffix) + 1:
            variants.add(token[: -len(suffix)])
    return variants


def best_match(words: list[str], candidates: list[tuple[str, str]], threshold: float = 0.82):
    """Return (id, name, score) of the candidate whose name best matches a word window, or None."""
    best = None
    expanded = [name_variants(normalize(w)) for w in words]
    for cid, name in candidates:
        target = normalize(name).split()
        if not target:
            continue
        size = len(target)
        for i in range(len(words) - size + 1):
            for first in expanded[i]:
                window = " ".join([first, *words[i + 1 : i + size]])
                score = difflib.SequenceMatcher(None, window, " ".join(target)).ratio()
                if score >= threshold and (best is None or score > best[2]):
                    best = (cid, name, round(score, 3))
    return best
