# Voice-to-Transaction Intelligence — Architecture Audit & Roadmap

Date: 2026-12-22. Scope: the "Amar Hisab A-to-Z Voice Intelligence" specification measured against the
current repository. Status words used below: **exists** (implemented and tested), **partial**, **missing**.

## 1. Current pipeline (what runs today)

```
Flutter VoiceTransactionScreen (record pkg; AAC on mobile, Opus/WebM on web)
  -> POST /api/v1/voice/transcriptions   (multipart, auth + "voice" permission, size limit)
  -> ai_services/transcription/whisper.py  ffmpeg decode -> 16 kHz mono -> faster-whisper (local, VAD on)
  -> backend/app/services/voice.py        draft_from_text
  -> ai_services/transaction_parser/parser.py  rules first; qwen2.5:1.5b via local Ollama only fills gaps
  -> VoiceDraftOut (one draft, never saved)
  -> VoiceReviewScreen (merchant edits/confirms)
  -> POST /api/v1/transactions            deterministic engine: items, stock, ledger in one DB transaction
```

The core safety principle of the spec already holds: **the model never writes to the database**. A voice draft is
only a suggestion; posting goes through the same validated engine as manual entry (`services/transactions.py`).

## 2. Spec part -> repository status

| Spec part | Status | Where / note |
|---|---|---|
| 1.3 Local-only AI | **exists** (fixed 2026-12-22) | Cloud STT (`recognize_google`) removed from `whisper.py`; `SpeechRecognition` dropped from requirements. Ollama is local. |
| 4 Audio formats | partial | ffmpeg decodes any format. Validation is size-only; no duration/silence/clipping check before ASR. |
| 4.4 VAD | exists | faster-whisper `vad_filter=True`. No segment timestamps exposed. |
| 5 Bangla/Banglish normalization | partial | `shared/text.py`: NFC, Bangla digits, unit splitting. No Banglish<->Bangla transliteration. |
| 6 Number intelligence | **exists** (fixed 2026-12-22) | `merge_numbers`: lakh/crore/হাজার/শ, দেড়/আড়াই/সাড়ে, `5k`, `1.5 lakh`, all Bangla 1–99, Decimal arithmetic. |
| 6.4 Decimal money | exists | Money stored as integer paisa (`BigInteger`); quantities `Numeric`. |
| 7 Intent taxonomy | partial | 6 kinds: sale, purchase, expense, customer_payment, supplier_payment, stock_adjust. No tense handling (future "দেবো" is not rejected explicitly, it only lacks a kind). |
| 8 Entity extraction | partial | party, product, qty, unit, unit price, total, paid, due. No payment method, date or provenance per field. |
| 9 Multi-transaction | **missing** | One draft per utterance. |
| 10 Conversation/corrections | **missing** | Stateless; correction of posted records exists only via manual cancel/correct (`corrects_id`). |
| 11 Entity resolution | partial | `best_match` picks the single best fuzzy match ≥ 0.82. **Does not return candidates when several names are close** (spec 11.2). |
| 12 Accounting | exists (single-entry) | Party ledger (`LedgerEntry`), payments with direction, inventory movements, append-only cancel/correct. No double-entry journal — by design; adding one would be the "second accounting engine" the spec forbids. |
| 12.7 Returns/refunds, advances, bank transfer | missing | No engine support; voice must not invent them. |
| 14 Dates | missing | Draft has no date; app uses "now". |
| 15 Payment method | partial | Engine has `CASH/BANK/MOBILE_BANKING/OTHER`; voice does not extract it (bKash/Nagad/Rocket -> MOBILE_BANKING). |
| 17 Confidence | partial | Transcript confidence (Whisper logprob) + "share of required fields present". Not field-level, not calibrated. |
| 18 Schema | exists | Pydantic `VoiceDraftOut`; LLM output is type-checked and only fills empty fields. |
| 19 Prompt injection | exists (structurally) | LLM output can only set typed fields; auth, permissions and validation are server-side. |
| 21 Draft & confirmation UI | exists | Review screen; nothing auto-posts. |
| 22 Draft persistence | missing | Drafts are not stored; AI calls are audited in `AIProcessingRecord`. |
| 25 Security | mostly exists | JWT, per-shop isolation, role permissions, rate limit, temp audio deleted immediately. |
| 26–28 Dataset & benchmarks | **missing** | No recordings, no WER/CER, no extraction metrics. No accuracy claim can be made yet. |
| DB | note | Dev uses SQLite; Docker uses PostgreSQL 16. Same Alembic migrations. |

## 3. Defects found and fixed in this pass

1. **Wrong amounts (critical).** The parser read only the single word before "টাকা": `১ লাখ ২৫ হাজার টাকা খরচ`
   became a *valid, confirmable* 1,000 taka expense; `পাঁচ হাজার` -> 1,000; `দেড় লাখ` and `5k` were missed.
   Fixed by `merge_numbers` (deterministic, Decimal). Regression tests: `backend/app/tests/test_numbers.py`.
2. **Audio sent to Google.** Whenever `SpeechRecognition` was installed (always, in Docker), audio went to Google STT
   before local Whisper. Removed.
3. **Web recording failed.** Chromium cannot record AAC; web now records Opus/WebM.

## 4. Hardware profile (this machine)

12 CPU cores, 14 GB RAM (~4 GB free with the dev stack), NVIDIA RTX 3050 Laptop 4 GB VRAM, 27 GB free disk.
Fits: faster-whisper `small` (cached) or `large-v3-turbo` int8 (~1.6 GB download, ~2 GB VRAM) plus qwen2.5:1.5b
(1 GB). A 7B LLM at Q4 (~4.5 GB) would not fit alongside Whisper in 4 GB VRAM.

## 5. Roadmap (ordered by financial risk removed per unit of work)

| # | Work | Touches | Needs from you |
|---|---|---|---|
| 1 | **Done** — ambiguous party/product -> candidates, never auto-pick (`_resolve`, ERR-VOICE-011) | parser, `MatchOut`, review screen | — |
| 2 | **Done** — first-person future -> no kind, ERR-VOICE-010 | parser | — |
| 3 | **Done** — payment method -> existing enum; two methods -> ERR-VOICE-016 | parser, schema | — |
| 4 | **Done** — "বাকি দিলাম" with no payment -> paid 0, due = total | parser | — |
| 5 | **Done** — আজ/গতকাল/গত পরশু/weekdays (Asia/Dhaka); two-way or future words -> ERR-VOICE-015 | parser, schema, review screen | — |
| 6 | **Done** — < 0.5 s, > 120 s, silent (peak < -40 dBFS) rejected before Whisper | `whisper.py`, error codes | — |
| 7 | Multi-transaction segmentation -> `drafts[]` (keep old fields for compatibility) | API, Flutter review flow | API shape approval |
| 8 | Evaluation harness (WER/CER, field accuracy) + dataset spec | new `evaluation/` | Real recordings |
| 9 | ASR comparison small vs large-v3-turbo on this GPU | config | OK to download ~1.6 GB |
| 10 | Banglish transliteration for name matching | `shared/text.py` | — |

Not recommended now: double-entry journal (second engine), Redis/Celery (no measured load), fine-tuning
(no dataset), speaker diarization, persistent draft tables (stateless drafts + idempotent posting already prevent
duplicates). Returns/refunds/advances/bank transfers need accounting-engine work first and a product decision.

## 6. Known limitations

- No benchmark numbers exist. Every accuracy statement about ASR or extraction is unmeasured.
- Confidence is a completeness ratio, not a calibrated probability.
- Banglish names do not match Bangla records ("Rahim" vs "রহিম").
- A bare number without "টাকা" (e.g. "5k baki") is not treated as money; the draft asks for clarification.
