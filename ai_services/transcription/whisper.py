"""Bangla speech-to-text with a local faster-whisper model (ADR-009). Weights download on first use."""
import math
import shutil
import subprocess
import threading

_lock = threading.Lock()
_models: dict[str, object] = {}


class TranscriptionUnavailable(RuntimeError):
    pass


def _load(model_name: str, device: str):
    key = f"{model_name}:{device}"
    with _lock:
        if key in _models:
            return _models[key]
        try:
            from faster_whisper import WhisperModel
        except ImportError as exc:
            raise TranscriptionUnavailable("faster-whisper is not installed") from exc
        attempts = [("cuda", "float16"), ("cpu", "int8")] if device == "auto" else [
            (device, "float16" if device == "cuda" else "int8")]
        error: Exception | None = None
        for dev, compute in attempts:
            try:
                model = WhisperModel(model_name, device=dev, compute_type=compute)
                _models[key] = model
                return model
            except Exception as exc:  # CUDA libraries missing, out of memory, download failure
                error = exc
        raise TranscriptionUnavailable(str(error))


def decode_audio(path: str, timeout: int = 60):
    """Any audio format -> 16 kHz mono float32 via the system ffmpeg.
    faster-whisper's own PyAV decoder breaks with PyAV >= 15 (unexpected 'metadata_errors' argument)."""
    import numpy as np

    if shutil.which("ffmpeg") is None:
        raise TranscriptionUnavailable("ffmpeg not found")
    try:
        done = subprocess.run(["ffmpeg", "-nostdin", "-loglevel", "error", "-i", path, "-f", "s16le", "-ac", "1",
                               "-ar", "16000", "-"], capture_output=True, timeout=timeout, check=True)
    except (subprocess.SubprocessError, OSError) as exc:
        raise TranscriptionUnavailable(f"audio could not be decoded: {exc}") from exc
    return np.frombuffer(done.stdout, np.int16).astype(np.float32) / 32768.0


def transcribe(path: str, model_name: str = "small", device: str = "auto") -> dict:
    model = _load(model_name, device)
    samples = decode_audio(path)
    try:
        segments, info = model.transcribe(samples, language="bn", vad_filter=True, beam_size=5)
        segments = list(segments)
    except Exception as exc:
        raise TranscriptionUnavailable(str(exc)) from exc
    text = " ".join(s.text.strip() for s in segments).strip()
    if not segments:
        return {"text": "", "confidence": 0.0, "language": info.language, "duration_s": info.duration}
    confidence = sum(math.exp(s.avg_logprob) * (1 - s.no_speech_prob) for s in segments) / len(segments)
    return {"text": text, "confidence": round(confidence, 3), "language": info.language,
            "duration_s": round(info.duration, 2), "model": f"faster-whisper/{model_name}"}
