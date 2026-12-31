"""Bangla speech-to-text with a local faster-whisper model (ADR-009). Weights download on first use."""
import math
import os
import shutil
import subprocess
import threading

_lock = threading.Lock()
_models: dict[str, object] = {}


class TranscriptionUnavailable(RuntimeError):
    pass


def _load(model_name: str, device: str, download: bool = True):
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
        revision = os.environ.get("WHISPER_REVISION") or None  # pinned in ai_services/models.py
        # Half the cores: Ollama and the API share this machine.
        threads = max(4, (os.cpu_count() or 4) // 2)
        # Every device from local files first: a broken CUDA must fall to the local CPU copy, not a download.
        for local in (True, False) if download else (True,):
            for dev, compute in attempts:
                try:
                    model = WhisperModel(model_name, device=dev, compute_type=compute, cpu_threads=threads,
                                         local_files_only=local, revision=revision)
                    if dev == "cuda":  # CUDA can load yet lack cuBLAS at run time: prove it on 1 s of silence
                        import numpy as np
                        list(model.transcribe(np.zeros(16000, np.float32), beam_size=1)[0])
                    _models[key] = model
                    return model
                except Exception as exc:  # CUDA libraries missing, out of memory, files missing, download failure
                    error = exc
        raise TranscriptionUnavailable(str(error))


def warm(model_name: str, device: str = "auto") -> bool:
    """Loads a model already on disk so the first voice entry does not wait for it; never downloads."""
    try:
        _load(model_name, device, download=False)
        return True
    except TranscriptionUnavailable:
        return False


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
    except subprocess.CalledProcessError:
        raise AudioRejected("ERR-VOICE-017") from None  # not audio, or a broken file: the client's fault (422)
    except (subprocess.SubprocessError, OSError) as exc:
        raise TranscriptionUnavailable(f"audio could not be decoded: {exc}") from exc
    return np.frombuffer(done.stdout, np.int16).astype(np.float32) / 32768.0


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


class AudioRejected(Exception):
    """The audio itself is unusable (too short, silent, too long); carries the user-facing error id."""

    def __init__(self, error_id: str):
        super().__init__(error_id)
        self.error_id = error_id


MIN_SECONDS, MAX_SECONDS = 0.5, 120  # one spoken transaction; longer clips are conversations, not commands
SILENCE_PEAK = 0.01  # about -40 dBFS: nothing above this is room noise, not speech


def check_audio(samples) -> None:
    import numpy as np

    seconds = len(samples) / 16000
    if seconds < MIN_SECONDS:
        raise AudioRejected("ERR-VOICE-012")
    if seconds > MAX_SECONDS:
        raise AudioRejected("ERR-VOICE-014")
    if float(np.max(np.abs(samples))) < SILENCE_PEAK:
        raise AudioRejected("ERR-VOICE-013")


def transcribe(path: str, model_name: str = "small", device: str = "auto") -> dict:
    # Local only: shop audio never leaves this server (no cloud STT).
    samples = decode_audio(path)
    check_audio(samples)  # reject before Whisper can hallucinate text from silence
    model = _load(model_name, device)
    try:
        segments, info = model.transcribe(
            samples,
            language="bn",
            # No initial_prompt: a Bangla prompt overflows Whisper's 223-token prompt window and is cut
            # mid-character, which produced garbage. without_timestamps: the Bangla fine-tune drops the
            # first word otherwise. beam 5 stops the repeated-syllable loops beam 1 fell into.
            vad_filter=True,
            beam_size=5,
            without_timestamps=True,
            condition_on_previous_text=False,
            # Bangla speech is ~25 tokens a second; a cap well above that stops a hallucination loop running
            # to Whisper's 448-token limit (most of a 30 s wait on CPU for a 3 s clip).
            max_new_tokens=min(440, 40 + int(40 * len(samples) / 16000)),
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
