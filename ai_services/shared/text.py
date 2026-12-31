"""Text helpers shared by the parser and OCR: Bangla digits, number words, fuzzy name matching."""
import difflib
import re
import unicodedata
from decimal import Decimal

BN_DIGITS = str.maketrans("০১২৩৪৫৬৭৮৯", "0123456789")

NUMBER_WORDS = {
    "এক": 1, "একটা": 1, "একটি": 1, "দুই": 2, "দু": 2, "দুইটা": 2, "তিন": 3, "চার": 4, "পাঁচ": 5, "ছয়": 6,
    "ছয়": 6, "সাত": 7, "আট": 8, "নয়": 9, "নয়": 9, "দশ": 10, "বিশ": 20, "ত্রিশ": 30, "চল্লিশ": 40,
    "পঞ্চাশ": 50, "একশ": 100, "একশো": 100, "দুইশ": 200, "দুশো": 200, "পাঁচশ": 500, "হাজার": 1000,
    "দেড়": 1.5, "দেড়": 1.5, "আড়াই": 2.5, "আড়াই": 2.5,
    "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9,
    "ten": 10, "twenty": 20, "fifty": 50, "hundred": 100, "thousand": 1000,
}


_BN_1_99 = (
    "এক দুই তিন চার পাঁচ ছয় সাত আট নয় দশ এগারো বারো তেরো চৌদ্দ পনেরো ষোলো সতেরো আঠারো উনিশ বিশ "
    "একুশ বাইশ তেইশ চব্বিশ পঁচিশ ছাব্বিশ সাতাশ আটাশ ঊনত্রিশ ত্রিশ একত্রিশ বত্রিশ তেত্রিশ চৌত্রিশ পঁয়ত্রিশ "
    "ছত্রিশ সাঁইত্রিশ আটত্রিশ ঊনচল্লিশ চল্লিশ একচল্লিশ বিয়াল্লিশ তেতাল্লিশ চুয়াল্লিশ পঁয়তাল্লিশ ছেচল্লিশ "
    "সাতচল্লিশ আটচল্লিশ ঊনপঞ্চাশ পঞ্চাশ একান্ন বাহান্ন তিপ্পান্ন চুয়ান্ন পঞ্চান্ন ছাপ্পান্ন সাতান্ন আটান্ন ঊনষাট "
    "ষাট একষট্টি বাষট্টি তেষট্টি চৌষট্টি পঁয়ষট্টি ছেষট্টি সাতষট্টি আটষট্টি ঊনসত্তর সত্তর একাত্তর বাহাত্তর "
    "তিয়াত্তর চুয়াত্তর পঁচাত্তর ছিয়াত্তর সাতাত্তর আটাত্তর ঊনআশি আশি একাশি বিরাশি তিরাশি চুরাশি পঁচাশি "
    "ছিয়াশি সাতাশি অষ্টাশি ঊননব্বই নব্বই একানব্বই বিরানব্বই তিরানব্বই চুরানব্বই পঁচানব্বই ছিয়ানব্বই "
    "সাতানব্বই আটানব্বই নিরানব্বই"
).split()
# Spoken number words -> Decimal. Spelling variants (উন/ঊন, দু/দুই, Banglish) map to the same value.
_UNITS: dict[str, Decimal] = {w: Decimal(i) for i, w in enumerate(_BN_1_99, 1)}
_UNITS.update({w.replace("ঊন", "উন"): v for w, v in _UNITS.items() if w.startswith("ঊন")})
_UNITS.update({k: Decimal(v) for k, v in {
    "দু": 2, "ছ": 6, "এগার": 11, "বার": 12, "তের": 13, "পনের": 15, "ষোল": 16, "সতের": 17, "আঠার": 18,
    "ek": 1, "dui": 2, "du": 2, "tin": 3, "char": 4, "panch": 5, "pach": 5, "choy": 6, "chhoy": 6, "sat": 7,
    "aat": 8, "at": 8, "noy": 9, "dosh": 10, "bish": 20, "tirish": 30, "chollish": 40, "ponchash": 50,
    "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9,
    "ten": 10, "eleven": 11, "twelve": 12, "fifteen": 15, "twenty": 20, "thirty": 30, "forty": 40,
    "fifty": 50, "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90,
}.items()})
_FRACTIONS = {"দেড়": Decimal("1.5"), "আড়াই": Decimal("2.5"), "dedh": Decimal("1.5"), "der": Decimal("1.5"),
              "arai": Decimal("2.5"), "half": Decimal("0.5")}
# Words that adjust the next number: সাড়ে তিন = 3.5, সোয়া দুই = 2.25, পৌনে দুই = 1.75.
_ADJUST = {"সাড়ে": Decimal("0.5"), "সোয়া": Decimal("0.25"), "পৌনে": Decimal("-0.25"), "sare": Decimal("0.5")}
_HUNDRED = ("শ", "শো", "শত", "sho", "hundred")
_BIG = {"হাজার": 1000, "hajar": 1000, "hazar": 1000, "thousand": 1000, "k": 1000,
        "লাখ": 100000, "লক্ষ": 100000, "lakh": 100000, "lac": 100000, "lakhs": 100000,
        "কোটি": 10000000, "koti": 10000000, "crore": 10000000}
_COUNTERS = ("টা", "টি", "খানা")  # পাঁচটা packet -> 5
# Also ordinary words ("not", "times", English "at"/"sat"/"tin"): numbers only right before হাজার/লাখ/শ.
_AMBIGUOUS = {unicodedata.normalize("NFC", w) for w in ("নয়", "noy", "বার", "ছ", "at", "sat", "tin", "du")}


def _nfc_keys(table: dict) -> dict:
    return {unicodedata.normalize("NFC", k): v for k, v in table.items()}


_UNITS, _FRACTIONS, _ADJUST, _BIG = map(_nfc_keys, (_UNITS, _FRACTIONS, _ADJUST, _BIG))
_HUNDRED = tuple(unicodedata.normalize("NFC", h) for h in _HUNDRED)
_COUNTERS = tuple(unicodedata.normalize("NFC", c) for c in _COUNTERS)


def _small_number(token: str) -> Decimal | None:
    """One token worth < 1000: digits, a 1..99 word, দেড়/আড়াই, '<n>শ' (পাঁচশ = 500) or '<n>টা' (পাঁচটা = 5)."""
    if re.fullmatch(r"\d+(?:\.\d+)?", token):
        return Decimal(token)
    if token in _UNITS:
        return _UNITS[token]
    if token in _FRACTIONS:
        return _FRACTIONS[token]
    for suffix in _COUNTERS:
        if token.endswith(suffix) and token[: -len(suffix)] in _UNITS:
            return _UNITS[token[: -len(suffix)]]
    for suffix in sorted(_HUNDRED, key=len, reverse=True):
        head = token[: -len(suffix)]
        if token.endswith(suffix) and (head in _UNITS or head in _FRACTIONS):  # দেড়শো = 150
            return _UNITS.get(head, _FRACTIONS.get(head)) * 100
    return None


def merge_numbers(words: list[str]) -> list[str]:
    """Collapse spoken/written number phrases into one digit token, Indian system (Decimal, never float):
    '১ লাখ ২৫ হাজার' -> '125000', 'দেড় লাখ' -> '150000', '5 k' -> '5000', 'এক হাজার পাঁচশ' -> '1500'.
    Two plain numbers with no multiplier between them stay separate ('১০ ৭০' is two numbers)."""
    out: list[str] = []
    i = 0
    while i < len(words):
        total, current, last_big, used, adjust = Decimal(0), None, None, 0, Decimal(0)
        hundreds = False  # current is a spoken "<n>শো": a following 1..99 word adds to it (একশো দশ = 110)
        j = i
        while j < len(words):
            w = words[j]
            if w in _ADJUST and current is None and j + 1 < len(words) and _small_number(words[j + 1]) is not None:
                adjust = _ADJUST[w]
                j += 1
                continue
            small = _small_number(w)
            nxt = words[j + 1] if j + 1 < len(words) else ""
            if w in _AMBIGUOUS and nxt not in _BIG and nxt not in _HUNDRED:
                small = None  # "পাঁচ হাজার নয়, চার হাজার": নয় is "not" here, not 9
            if small is not None:
                if hundreds and small < 100 and not w.isdigit():
                    current += small
                    hundreds = False
                elif current is not None:
                    break  # "১০ ৭০": a second plain number starts a new phrase
                else:
                    said_hundreds = small >= 100 and not w.isdigit()
                    # সাড়ে তিনশো = 3.5 hundreds = 350, not 300.5.
                    current = small + adjust * (100 if said_hundreds else 1)
                    hundreds = said_hundreds and current % 100 == 0
                adjust = Decimal(0)
            elif w in _HUNDRED and current is not None and current < 100:
                current *= 100
                hundreds = current % 100 == 0
            elif w in _BIG and current is not None and (last_big is None or _BIG[w] < last_big):
                total += current * _BIG[w]
                current, last_big, hundreds = None, _BIG[w], False
            else:
                break
            j += 1
            used += 1
        if used == 0:
            out.append(words[i])
            i += 1
            continue
        value = total + (current or 0)
        out.append(f"{value.normalize():f}")
        i = j
    return out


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


# Long and short i/u are one spelling choice in names: আলী = আলি, রুবী = রুবি.
_VOWEL_FOLD = str.maketrans("ীূঈঊ", "িুইউ")


def _fold(text: str) -> str:
    return text.translate(_VOWEL_FOLD)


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
                score = difflib.SequenceMatcher(None, _fold(window), _fold(" ".join(target))).ratio()
                if score >= threshold and (best is None or score > best[2]):
                    best = (cid, name, round(score, 3))
    return best


# Cross-script matching: products and customers are often saved in Banglish ("Soyabin Oil", "Fatama") while
# speech arrives in Bangla script. Both sides reduce to a consonant skeleton ("সায়াবিন" and "soyabin" -> "sybn").
_BN_SKELETON = {**dict.fromkeys("কখ", "k"), **dict.fromkeys("গঘ", "g"), **dict.fromkeys("চছ", "c"),
                **dict.fromkeys("জঝয", "j"), **dict.fromkeys("টঠতথৎ", "t"), **dict.fromkeys("ডঢদধ", "d"),
                **dict.fromkeys("ঙঞণনং", "n"), "প": "p", "ফ": "f", **dict.fromkeys("বভ", "b"), "ম": "m",
                "র": "r", "ল": "l", **dict.fromkeys("শষস", "s"), "হ": "h",
                "ঁ": "n"}  # চাঁদা is spelled "chanda" in Banglish
_NUKTA = {"য": "", "ড": "r", "ঢ": "r"}  # য়, ড়, ঢ় are a base letter plus nukta after NFC; য় is a glide like y
# Vowels for short names, where consonants alone say too little ("মিতু" ~ "Mitu"). e~i and o~u merge:
# Bangla speech and Banglish spelling swap them freely (ফাতেমা / Fatima, রুপ / Roop).
_BN_VOWELS = {**dict.fromkeys("আা", "a"), **dict.fromkeys("ইঈিীএে", "i"), **dict.fromkeys("উঊুূওো", "u"),
              "অ": "u", "ঐ": "ui", "ৈ": "ui", "ঔ": "uu", "ৌ": "uu"}
# Latin spelling -> the sound classes above. Order matters: "ch" before "c", soft c/g before hard.
_LATIN_RULES = ((r"ch", "C"), (r"c(?=[eiy])", "s"), (r"(?<!g)g(?=[ei])", "j"), (r"sh", "s"), (r"kh", "k"),
                (r"gh", "g"), (r"th", "t"), (r"dh", "d"), (r"ph", "f"), (r"bh", "b"), (r"jh", "j"), (r"ck", "k"),
                (r"q", "k"), (r"c", "k"), (r"C", "c"), (r"v", "b"), (r"w", ""), (r"z", "j"), (r"x", "ks"),
                (r"ee", "i"), (r"oo", "u"), (r"y", ""))
_LATIN_ALIASES = {"md": "mohammad", "mohd": "mohammad", "mst": "mosammat", "mrs": "mises", "mr": "mister"}
_DIGIT_WORDS = dict(zip("0123456789", "zero one two three four five six seven eight nine".split()))
# Capital letters as spoken: "ACI" is said এসিআই.
_LETTER_NAMES = dict(zip("ABCDEFGHIJKLMNOPQRSTUVWXYZ", ("e bi si di i ef ji eich ai je ke el em en o pi kiu ar es "
                                                        "ti iu bhi dablu eks oai jed").split()))
# Common goods spoken in Bangla but saved in English.
_BN_TO_EN = {"তেল": "oil", "চাল": "rice", "চিনি": "sugar", "লবণ": "salt", "লবন": "salt", "আটা": "flour",
             "ময়দা": "flour", "আলু": "potato", "পেঁয়াজ": "onion", "রসুন": "garlic", "ডিম": "egg", "দুধ": "milk",
             "সাবান": "soap", "বিস্কুট": "biscuit", "খাবার": "food", "আদা": "ginger", "হলুদ": "turmeric",
             "মরিচ": "chili", "মসলা": "spice", "চা": "tea", "পানি": "water", "মধু": "honey", "মাছ": "fish",
             "মাংস": "meat", "মুরগি": "chicken", "কলা": "banana", "ডাল": "dal", "সুজি": "suji", "সেমাই": "semai"}
_BN_TO_EN = {unicodedata.normalize("NFC", k): v for k, v in _BN_TO_EN.items()}


def _is_bangla(text: str) -> bool:
    return any("\u0980" <= ch <= "\u09ff" for ch in text)


def _latin_sounds(word: str) -> str:
    word = word.lower()
    word = _LATIN_ALIASES.get(word, word)
    word = "".join(_DIGIT_WORDS.get(ch, ch) for ch in word)  # "7 up" is said সেভেন আপ
    for pattern, key in _LATIN_RULES:
        word = re.sub(pattern, key, word)
    if len(word) > 3:
        word = re.sub(r"(?<=[^aeiou])e$", "", word)  # silent final e: Colgate is said কোলগেট
    return re.sub(r"(.)\1+", r"\1", word)  # Atta, Hossain, Maggi: a double letter is one sound


def _bangla_sounds(word: str, vowels: bool) -> str:
    out = []
    for i, ch in enumerate(word):
        after = word[i + 1] if i + 1 < len(word) else ""
        if ch == "য" and i and word[i - 1] == "\u09cd":
            continue  # য-ফলা (ক্যাট) is a vowel sound, not a consonant
        if after == "\u09bc" and ch in _NUKTA:
            out.append(_NUKTA[ch])
        else:
            out.append(_BN_SKELETON.get(ch, _BN_VOWELS.get(ch, "") if vowels else ""))
    return re.sub(r"(.)\1+", r"\1", "".join(out))


def _as_latin(word: str) -> str:
    """Goods words in English ("তেল" -> "oil") and number words as digits ("এক" -> "1", said "one" in a name)."""
    if word in _UNITS and _UNITS[word] == int(_UNITS[word]):
        return str(int(_UNITS[word]))
    return _BN_TO_EN.get(word, word)


def skeleton(word: str, alias: bool = True) -> str:
    """Consonant outline of one word in either script; vowels and vowel signs are dropped."""
    word = _as_latin(word) if alias else word
    if _is_bangla(word):
        return _bangla_sounds(word, vowels=False)
    return re.sub(r"(.)\1+", r"\1", re.sub(r"[^bcdfghjklmnprst]", "", _latin_sounds(word)))


def _sounds(word: str, alias: bool = True) -> str:
    """Consonants and vowels in order, for short names."""
    word = _as_latin(word) if alias else word
    if _is_bangla(word):
        return _bangla_sounds(word, vowels=True)
    return re.sub(r"[^a-z]", "", _latin_sounds(word).replace("e", "i").replace("o", "u"))


def _cross_script_score(window: str, target: list[str]) -> float:
    """Sound similarity, only between Bangla speech and a Latin name (same-script names already compare
    directly; skeletons there would merge রহিম and রহমান). Scaled by 0.9 so a near-miss stays below auto-pick."""
    if _is_bangla(window) == _is_bangla(" ".join(target)):
        return 0.0
    # Both readings of a Bangla goods word: "চিনি" is said "sugar" or, in Banglish, "chini".
    return max(_sound_score(window, target, True), _sound_score(window, target, False))


def _sound_score(window: str, target: list[str], alias: bool) -> float:
    def skeleton_(w): return skeleton(w, alias)
    def sounds_(w): return _sounds(w, alias)
    spoken, saved = " ".join(map(skeleton_, window.split())), " ".join(map(skeleton_, target))
    # Bangla speech often devoices a Latin d ("food" heard as ফুট), so t/d count as one sound here.
    spoken, saved = spoken.replace("d", "t"), saved.replace("d", "t")
    if len(spoken.replace(" ", "")) < 3:
        # Two consonants say little: compare with the vowels too, and only near-exact counts (মিতু = Mitu).
        said, kept = "".join(map(sounds_, window.split())), "".join(map(sounds_, target))
        if spoken.replace(" ", "") != saved.replace(" ", "") or len(said) < 3:
            return 0.0
        return 0.9 * difflib.SequenceMatcher(None, said, kept).ratio()
    # Vowels break ties between names with the same consonants: হাসান is Hasan, হোসেন is Hossain.
    vowels = difflib.SequenceMatcher(None, " ".join(map(sounds_, window.split())), " ".join(map(sounds_, target)))
    return 0.9 * difflib.SequenceMatcher(None, spoken, saved).ratio() * (0.85 + 0.15 * vowels.ratio())


def _shares_word_sound(words: list[str], target: list[str]) -> bool:
    """A Bangla word sounding like one word of a Latin name ("শ্যাম্পু" ~ "shampoo"): offered, never picked."""
    if not any(map(_is_bangla, words)) or _is_bangla(" ".join(target)):
        return False
    said = {skeleton(w) for w in words if _is_bangla(w)}
    return any(len(k) >= 3 and k in said for k in map(skeleton, target))


def _spelled(name: str) -> str:
    """'ACI Salt' -> 'e si ai Salt': a short all-capitals word is said letter by letter."""
    return " ".join("".join(_LETTER_NAMES[c] for c in w) if 2 <= len(w) <= 4 and w.isascii() and w.isalpha()
                    and w.isupper() else w for w in name.split())


# Score of a name that only shares a word with what was said ("ডাল" in "Mug Dal"): offered for choice,
# never picked by itself. A near miss of the whole name ("ক্যাটফোর্ড" ~ "cat food") scores 0.7.
PARTIAL = 0.6


def match_candidates(words: list[str], candidates: list[tuple[str, str]], threshold: float = 0.82):
    """Every (id, name, score) the words could refer to, best first. A full-name match scores its similarity;
    a spoken word equal to one word of a longer name ('রহিম' -> 'আব্দুর রহিম') scores PARTIAL, below every auto-pick
    threshold, so it is offered for selection but never chosen silently."""
    expanded = [name_variants(normalize(w)) for w in words]
    spoken = {v for variants in expanded for v in variants if len(v) >= 3}
    spoken |= {_BN_TO_EN[w] for w in map(normalize, words) if w in _BN_TO_EN}  # 'চাল' offers 'Test Rice'
    found = []
    for cid, name in candidates:
        target = normalize(_spelled(name)).split()
        if not target:
            continue
        size, score = len(target), 0.0
        joined = " ".join(target)
        for i in range(len(words) - size + 1):
            for first in expanded[i]:
                window = " ".join([first, *words[i + 1 : i + size]])
                score = max(score, difflib.SequenceMatcher(None, _fold(window), _fold(joined)).ratio())
                score = max(score, _cross_script_score(window, target))
        if size > 1:  # speech run together: "ডাবসিম্পু" for "Dove Shampoo", "এসিআই" for "ACI"
            for word in words:
                score = max(score, _cross_script_score(word, ["".join(target)]),
                            difflib.SequenceMatcher(None, _fold(word), _fold("".join(target))).ratio())
        for i in range(len(words) - 1):  # one name heard as two words: "মুন তাহা" for "Muntaha"
            for first in name_variants(normalize(words[i + 1])):
                pair = words[i] + first
                score = max(score, _cross_script_score(pair, ["".join(target)]),
                            difflib.SequenceMatcher(None, _fold(pair), _fold("".join(target))).ratio())
        if size == 1 and any(_BN_TO_EN.get(normalize(w)) == target[0] for w in words):
            score = max(score, 0.9)  # "ডিম" is the product saved as "Egg"
        if score >= threshold:
            found.append((cid, name, round(score, 3)))
        elif _is_bangla(" ".join(words)) != _is_bangla(joined) and score >= 0.75:
            # Bangla speech, Latin name, close but not sure ("ক্যাটফোর্ড" ~ "cat food"): offered, not picked.
            # Same-script names stay strict: রহিম is not করিম.
            found.append((cid, name, 0.7))
        elif size > 1 and (spoken & set(target) or _shares_word_sound(words, target) or _part_of(words, target)):
            found.append((cid, name, PARTIAL))
    return sorted(found, key=lambda m: -m[2])


def _part_of(words: list[str], target: list[str]) -> bool:
    """Spoken words sounding like consecutive words of a longer name ("কিউট ক্যাট" ~ "dry food Cute cat")."""
    for size in range(1, len(target)):
        for j in range(len(target) - size + 1):
            part = target[j : j + size]
            for i in range(len(words) - size + 1):
                if _cross_script_score(" ".join(words[i : i + size]), part) >= 0.82:
                    return True
    return False
