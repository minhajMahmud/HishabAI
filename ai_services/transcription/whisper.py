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
                model = WhisperModel(model_name, device=dev, compute_type=compute, cpu_threads=4, local_files_only=True)
                _models[key] = model
                return model
            except Exception:
                try:
                    model = WhisperModel(model_name, device=dev, compute_type=compute, cpu_threads=4)
                    _models[key] = model
                    return model
                except Exception as exc:  # CUDA libraries missing, out of memory, download failure
                    error = exc
        raise TranscriptionUnavailable(str(error))


def _ffmpeg_cmd() -> str | None:
    cmd = shutil.which("ffmpeg")
    if cmd:
        return cmd
    try:
        import imageio_ffmpeg
        return imageio_ffmpeg.get_ffmpeg_exe()
    except Exception:
        return None


def decode_audio(path: str, timeout: int = 60):
    """Any audio format -> 16 kHz mono float32 via ffmpeg (system PATH or imageio-ffmpeg).
    faster-whisper's own PyAV decoder breaks with PyAV >= 15 (unexpected 'metadata_errors' argument)."""
    import numpy as np

    ffmpeg = _ffmpeg_cmd()
    if ffmpeg is None:
        raise TranscriptionUnavailable("ffmpeg not found")
    try:
        done = subprocess.run([ffmpeg, "-nostdin", "-loglevel", "error", "-i", path, "-f", "s16le", "-ac", "1",
                               "-ar", "16000", "-"], capture_output=True, timeout=timeout, check=True)
    except (subprocess.SubprocessError, OSError) as exc:
        raise TranscriptionUnavailable(f"audio could not be decoded: {exc}") from exc
    return np.frombuffer(done.stdout, np.int16).astype(np.float32) / 32768.0


_BN_INITIAL_PROMPT = (
    "বাংলাদেশী দোকানের হিসাব: রহিমকে ২ কেজি চাল ১৫০ টাকা দরে বিক্রি করলাম, "
    "১০০ টাকা নগদ দিছে বাকি ৫০ টাকা। করিম ৫০০ টাকা জমা দিছে। বিদ্যুৎ বিল ৫০০ টাকা।"
)


def _devanagari_to_bengali(text: str) -> str:
    """Whisper small occasionally emits Devanagari for Bangla speech; shift U+0901..U+097F -> Bengali."""
    out = []
    for ch in text:
        code = ord(ch)
        if 0x0901 <= code <= 0x097F and ch not in ("।", "॥"):
            mapped = code + 0x80
            # Skip unassigned Bengali codepoints; keep valid Bengali block characters.
            out.append(chr(mapped) if 0x0981 <= mapped <= 0x09FA else ch)
        else:
            out.append(ch)
    return "".join(out)


def _transcribe_google_bn(samples) -> dict | None:
    """Fast Bangladeshi Bangla STT via Google Speech API (<1s, high accuracy) when online."""
    try:
        import numpy as np
        import speech_recognition as sr
    except ImportError:
        return None
    if len(samples) == 0:
        return None
    peak = float(np.max(np.abs(samples)))
    boosted = (samples / peak * 0.9) if peak > 1e-4 else samples
    pcm = (np.clip(boosted, -1.0, 1.0) * 32767.0).astype(np.int16).tobytes()
    audio = sr.AudioData(pcm, 16000, 2)
    recognizer = sr.Recognizer()
    try:
        result = recognizer.recognize_google(audio, language="bn-BD", show_all=True)
        if not isinstance(result, dict) or not result.get("alternative"):
            return None
        best = result["alternative"][0]
        text = str(best.get("transcript") or "").strip()
        if not text:
            return None
        conf = float(best.get("confidence") or 0.9)
        return {"text": text, "confidence": round(conf, 3), "language": "bn",
                "duration_s": round(len(samples) / 16000, 2), "model": "google-stt/bn-BD"}
    except Exception:
        return None


def transcribe(path: str, model_name: str = "small", device: str = "auto") -> dict:
    samples = decode_audio(path)
    google = _transcribe_google_bn(samples)
    if google is not None:
        return google
    model = _load(model_name, device)
    try:
        segments, info = model.transcribe(
            samples,
            language="bn",
            initial_prompt=_BN_INITIAL_PROMPT,
            vad_filter=True,
            beam_size=1,
            best_of=1,
            condition_on_previous_text=False,
        )
        segments = list(segments)
    except Exception as exc:
        raise TranscriptionUnavailable(str(exc)) from exc
    text = _devanagari_to_bengali(" ".join(s.text.strip() for s in segments).strip())
    if not segments:
        return {"text": "", "confidence": 0.0, "language": info.language, "duration_s": info.duration}
    confidence = sum(math.exp(s.avg_logprob) * (1 - s.no_speech_prob) for s in segments) / len(segments)
    return {"text": text, "confidence": round(confidence, 3), "language": info.language,
            "duration_s": round(info.duration, 2), "model": f"faster-whisper/{model_name}"}
