"""Registry of the AI models this server runs, and a CLI to check, fetch and test them.

    python -m ai_services.models check    # are the pinned models on this server? exit 1 if not
    python -m ai_services.models pull     # fetch only what is missing, then check again
    python -m ai_services.models smoke    # one real inference per model

Inference never downloads: Ollama only serves models already pulled, and production runs Whisper with
HF_HUB_OFFLINE=1. Only `pull` fetches (docs/deployment/model_storage_and_registry.md).
"""
import json
import os
import shutil
import subprocess
import sys
import urllib.error
import urllib.request

# Pinned to what was tested on the dev PC on 2026-12-30. Change a pin only after testing the new version.
MODELS = [
    {"id": "llm-text", "runtime": "ollama", "env": "OLLAMA_MODEL", "name": "qwen2.5:1.5b",
     "digest": "65ec06548149", "size": 986_061_892, "used_by": "voice parsing, invoice field extraction"},
    {"id": "llm-vision", "runtime": "ollama", "env": "OCR_VISION_MODEL", "name": "qwen2.5vl:3b",
     "digest": "fb90415cde1e", "size": 3_200_627_168, "used_by": "handwritten and unclear memo reading"},
    {"id": "whisper", "runtime": "faster-whisper", "env": "WHISPER_MODEL",
     "name": "SayedShaun/bengali-whisper-medium-ct2", "revision": "32da13b97a574b1265c90cced9c90b440fe4b557",
     "files": {"config.json": 1399, "model.bin": 774_731_149, "preprocessor_config.json": 339,
               "tokenizer.json": 1_763_578, "vocabulary.json": 1_599_725},
     "size": 778_096_190, "used_by": "Bangla speech to text"},
    {"id": "tesseract", "runtime": "system", "env": "TESSERACT_CMD", "name": "tesseract", "languages": ["ben", "eng"],
     "used_by": "printed memo OCR (installed by the OS package manager, not by pull)"},
]


def _name(entry: dict) -> str:
    return os.environ.get(entry["env"]) or entry["name"]


def _ollama(path: str, body: dict | None = None, timeout: float = 5):
    url = os.environ.get("OLLAMA_BASE_URL", "http://localhost:11434").rstrip("/") + path
    data = json.dumps(body).encode() if body is not None else None
    with urllib.request.urlopen(urllib.request.Request(url, data=data), timeout=timeout) as response:
        return json.load(response)


def status(entry: dict) -> dict:
    """{id, name, status: ready|missing|changed|unreachable|unpinned, detail}: a live check, never assumed."""
    name, out = _name(entry), {"id": entry["id"], "name": _name(entry)}
    pinned = name == entry["name"]
    if entry["runtime"] == "ollama":
        try:
            tags = {m["name"]: m["digest"] for m in _ollama("/api/tags")["models"]}
        except (OSError, ValueError, KeyError) as exc:
            return out | {"status": "unreachable", "detail": f"Ollama: {type(exc).__name__}"}
        digest = tags.get(name) or tags.get(f"{name}:latest")
        if digest is None:
            return out | {"status": "missing", "detail": "not pulled"}
        if pinned and not digest.startswith(entry["digest"]):
            return out | {"status": "changed", "detail": f"digest {digest[:12]}, pinned {entry['digest']}"}
        return out | {"status": "ready" if pinned else "unpinned", "detail": digest[:12]}
    if entry["runtime"] == "faster-whisper":
        try:
            from huggingface_hub import snapshot_download
            folder = snapshot_download(name, revision=_revision(entry), local_files_only=True)
        except Exception as exc:  # not in the cache, or huggingface_hub missing
            return out | {"status": "missing", "detail": type(exc).__name__}
        if pinned:
            for file, size in entry["files"].items():
                path = os.path.join(folder, file)
                if not os.path.isfile(path) or os.path.getsize(path) != size:
                    return out | {"status": "changed", "detail": f"{file} missing or wrong size"}
        return out | {"status": "ready" if pinned else "unpinned", "detail": folder}
    command = shutil.which(name)
    if command is None:
        return out | {"status": "missing", "detail": "not installed"}
    try:
        found = subprocess.run([command, "--list-langs"], capture_output=True, text=True, timeout=10).stdout.split()
    except (OSError, subprocess.SubprocessError) as exc:
        return out | {"status": "missing", "detail": type(exc).__name__}
    lacking = [lang for lang in entry["languages"] if lang not in found]
    return out | ({"status": "missing", "detail": "language data missing: " + ", ".join(lacking)} if lacking
                  else {"status": "ready", "detail": "+".join(entry["languages"])})


def _revision(entry: dict) -> str | None:
    return (os.environ.get("WHISPER_REVISION") or entry["revision"]) if _name(entry) == entry["name"] else None


def check_all() -> list[dict]:
    return [status(entry) for entry in MODELS]


def pull(entry: dict) -> dict:
    """Fetch the model if it is missing; a model already present is never fetched again (works offline)."""
    if status(entry)["status"] in ("ready", "unpinned") or entry["runtime"] == "system":
        return status(entry)
    if entry["runtime"] == "ollama":
        _ollama("/api/pull", {"model": _name(entry), "stream": False}, timeout=7200)  # Ollama resumes partial pulls
    else:
        from huggingface_hub import snapshot_download
        # Downloads to *.incomplete files, resumes them, and moves each file into place only when complete.
        snapshot_download(_name(entry), revision=_revision(entry),
                          allow_patterns=list(entry["files"]) if _name(entry) == entry["name"] else None)
    return status(entry)


def smoke(entry: dict) -> dict:
    """One real inference with the model (no mocks)."""
    out = {"id": entry["id"]}
    if (found := status(entry))["status"] not in ("ready", "unpinned"):
        return out | {"ok": False, "detail": f"{found['status']}: run pull first"}  # loading it would download
    try:
        if entry["runtime"] == "ollama":
            reply = _ollama("/api/chat", {"model": _name(entry), "stream": False, "options": {"num_predict": 8},
                                          "messages": [{"role": "user", "content": "Reply with: OK"}]}, timeout=600)
            return out | {"ok": bool(reply.get("message", {}).get("content", "").strip()),
                          "detail": reply["message"]["content"].strip()[:40]}
        if entry["runtime"] == "faster-whisper":
            import numpy as np
            from ai_services.transcription.whisper import _load
            segments, _ = _load(_name(entry), os.environ.get("WHISPER_DEVICE", "auto")).transcribe(
                np.zeros(16000, np.float32), language="bn")
            list(segments)  # the work happens while iterating
            return out | {"ok": True, "detail": "1 s of silence transcribed"}
        return out | {"ok": status(entry)["status"] == "ready", "detail": "binary and language data present"}
    except Exception as exc:
        return out | {"ok": False, "detail": f"{type(exc).__name__}: {str(exc)[:120]}"}


def main(argv: list[str]) -> int:
    action = argv[0] if argv else "check"
    if action not in ("check", "pull", "smoke"):
        print(__doc__)
        return 2
    run = {"check": status, "pull": pull, "smoke": smoke}[action]
    results = []
    for entry in MODELS:
        try:
            results.append(run(entry))
        except (OSError, urllib.error.URLError, RuntimeError, ValueError) as exc:
            results.append({"id": entry["id"], "status": "failed", "detail": f"{type(exc).__name__}: {exc}"[:200]})
        print(json.dumps(results[-1], ensure_ascii=False), flush=True)
    good = all(r.get("ok", r.get("status") in ("ready", "unpinned")) for r in results)
    return 0 if good else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
