"""Lightweight Ollama JSON client for local LLM extraction (qwen2.5:1.5b).
Fails gracefully (returns None) if Ollama is disabled, unreachable, or returns invalid JSON
so deterministic rule-based fallbacks always keep working."""
import json
import os
import urllib.error
import urllib.request


def is_enabled() -> bool:
    return os.environ.get("OLLAMA_ENABLED", "true").strip().lower() not in ("0", "false", "no", "off")


def chat_json(system_prompt: str, user_prompt: str, *, model: str | None = None,
              base_url: str | None = None, timeout: int = 6, images: list[str] | None = None) -> dict | None:
    """images: base64 strings, for a local vision model (the bytes never leave this machine)."""
    content = _chat(system_prompt, user_prompt, model=model, base_url=base_url, timeout=timeout, images=images,
                    as_json=True)
    try:
        parsed = json.loads(content) if content is not None else None
    except ValueError:
        return None
    return parsed if isinstance(parsed, dict) else None


def chat_text(system_prompt: str, user_prompt: str, *, model: str | None = None, base_url: str | None = None,
              timeout: int = 6, images: list[str] | None = None, max_tokens: int | None = None) -> str | None:
    """Plain-text answer. The small vision model reads tables far better in text than in JSON mode (measured:
    docs/architecture/handwritten_memo_report.md)."""
    return _chat(system_prompt, user_prompt, model=model, base_url=base_url, timeout=timeout, images=images,
                 as_json=False, max_tokens=max_tokens)


def _chat(system_prompt: str, user_prompt: str, *, model: str | None, base_url: str | None, timeout: int,
          images: list[str] | None, as_json: bool, max_tokens: int | None = None) -> str | None:
    if not is_enabled():
        return None
    url = (base_url or os.environ.get("OLLAMA_BASE_URL", "http://localhost:11434")).rstrip("/") + "/api/chat"
    target_model = model or os.environ.get("OLLAMA_MODEL", "qwen2.5:1.5b")
    payload = {
        "model": target_model,
        "stream": False,
        **({"format": "json"} if as_json else {}),
        "options": {"temperature": 0.1, **({"num_predict": max_tokens} if max_tokens else {})},
        "messages": [
            {"role": "system", "content": system_prompt},
            {"role": "user", "content": user_prompt, **({"images": images} if images else {})},
        ],
    }
    req = urllib.request.Request(
        url,
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            body = json.loads(resp.read().decode("utf-8"))
        return body.get("message", {}).get("content", "")
    except (urllib.error.URLError, TimeoutError, ValueError, OSError):
        return None
