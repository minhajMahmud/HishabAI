"""Photo intake before OCR: measure quality, fix rotation, and retry on an enhanced copy only when OCR is weak.
Uses the local ffmpeg/ffprobe (already required for audio) and numpy; the uploaded original is never modified."""
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

import numpy as np

from ai_services.ocr.tesseract import OcrUnavailable, read_layout

ENHANCE_BELOW = 0.70  # mean word confidence under this -> also try the enhanced copy and keep the better read
MIN_SIDE, MIN_PIXELS = 300, 250_000
# shortcut: quality thresholds are first guesses from synthetic images; calibrate on real shop photos (roadmap #8).
DARK_MEAN, BRIGHT_MEAN, MIN_INK_SPREAD, BLUR_VARIANCE = 60, 250, 60, 40.0


def _tool(name: str) -> str:
    found = shutil.which(name)
    if found is None:
        raise OcrUnavailable(f"{name} not found")
    return found


def decode_gray(path: str, timeout: int = 60) -> np.ndarray:
    """First frame of any image ffmpeg can read (JPG/PNG/WEBP/TIFF/BMP) as an 8-bit grayscale array."""
    probe = subprocess.run([_tool("ffprobe"), "-v", "error", "-select_streams", "v:0", "-show_entries",
                            "stream=width,height", "-of", "csv=p=0:s=x", path], capture_output=True, text=True,
                           timeout=timeout)
    match = re.fullmatch(r"(\d+)x(\d+)", probe.stdout.strip().splitlines()[0] if probe.stdout.strip() else "")
    if probe.returncode != 0 or not match:
        raise OcrUnavailable("image could not be decoded")
    width, height = int(match.group(1)), int(match.group(2))
    done = subprocess.run([_tool("ffmpeg"), "-v", "error", "-i", path, "-frames:v", "1", "-f", "rawvideo",
                           "-pix_fmt", "gray", "-"], capture_output=True, timeout=timeout)
    if done.returncode != 0 or len(done.stdout) != width * height:
        raise OcrUnavailable("image could not be decoded")
    return np.frombuffer(done.stdout, np.uint8).reshape(height, width)


def quality(gray: np.ndarray) -> dict:
    """Measured, not guessed: brightness, contrast and sharpness (variance of the Laplacian at ~1000 px width)."""
    height, width = gray.shape
    step = max(1, width // 1000)
    small = gray[::step, ::step].astype(np.float32)
    laplacian = (4 * small[1:-1, 1:-1] - small[:-2, 1:-1] - small[2:, 1:-1] - small[1:-1, :-2] - small[1:-1, 2:])
    mean = float(gray.mean())
    ink, paper = np.percentile(gray, (0.2, 99.8))  # darkest marks vs paper: global std is low on a clean white page
    contrast = float(paper - ink)
    sharpness = float(laplacian.var()) if laplacian.size else 0.0
    issues = []
    if min(width, height) < MIN_SIDE or width * height < MIN_PIXELS:
        issues.append("too_small")
    if mean < DARK_MEAN:
        issues.append("too_dark")
    if contrast < MIN_INK_SPREAD:
        issues.append("low_contrast" if mean < BRIGHT_MEAN else "blank")
    if sharpness < BLUR_VARIANCE:
        issues.append("blurry")
    return {"width": width, "height": height, "mean": round(mean, 1), "contrast": round(contrast, 1),
            "sharpness": round(sharpness, 1), "issues": issues}


def rotation(path: str, cmd: str = "tesseract", timeout: int = 60) -> int:
    """Degrees Tesseract's orientation detector says the page must turn (0/90/180/270); 0 when it cannot tell."""
    try:
        done = subprocess.run([cmd if Path(cmd).is_file() else _tool(cmd), path, "stdout", "--psm", "0", "-l", "osd"],
                              capture_output=True, text=True, timeout=timeout)
    except (subprocess.SubprocessError, OSError):
        return 0
    match = re.search(r"Rotate:\s*(\d+)", done.stdout + done.stderr)
    return int(match.group(1)) % 360 if match else 0


def enhance(gray: np.ndarray) -> tuple[np.ndarray, int]:
    """Contrast stretch (2nd..98th percentile) and 2x upscale of small images. Returns (image, scale)."""
    low, high = np.percentile(gray, (2, 98))
    stretched = np.clip((gray.astype(np.float32) - low) * (255.0 / max(high - low, 1.0)), 0, 255).astype(np.uint8)
    scale = 2 if gray.shape[1] < 1200 else 1
    return (stretched.repeat(2, 0).repeat(2, 1) if scale == 2 else stretched), scale


def _write_pgm(path: Path, gray: np.ndarray) -> None:
    path.write_bytes(f"P5\n{gray.shape[1]} {gray.shape[0]}\n255\n".encode() + np.ascontiguousarray(gray).tobytes())


def unrotate_box(box: list[int], turns: int, width: int, height: int) -> list[int]:
    """Map a box from an image turned by np.rot90(original, turns) back to the original's pixels."""
    x, y, w, h = box
    for _ in range(turns % 4):  # undo one counter-clockwise quarter turn at a time
        rotated_width = height  # width of the turned image before this step is undone
        x, y, w, h = rotated_width - y - h, x, h, w
        width, height = height, width
    return [x, y, w, h]


def ocr_image(path: str, cmd: str = "tesseract", timeout: int = 120) -> dict:
    """OCR a photo with real geometry: boxes are in the original upload's pixel coordinates."""
    gray = decode_gray(path, timeout)
    measured = quality(gray)
    degrees = rotation(path, cmd, timeout)
    turns = (-degrees // 90) % 4
    upright = np.rot90(gray, turns)
    attempts = []
    with tempfile.TemporaryDirectory() as tmp:
        variants = [("original", upright, 1)]
        for name, image, scale in variants:
            target = Path(tmp) / f"{name}.pgm"
            _write_pgm(target, image)
            lines, confidence, boxes = read_layout(str(target), cmd, timeout)
            attempts.append((confidence, name, lines, boxes, scale))
            if name == "original" and confidence < ENHANCE_BELOW:
                variants.append(("enhanced", *enhance(upright)))
    confidence, variant, lines, boxes, scale = max(attempts, key=lambda a: (a[0], len(a[2])))
    height, width = gray.shape
    up_h, up_w = upright.shape
    for entry in boxes:
        if entry["box"]:
            scaled = [round(v / scale) for v in entry["box"]]
            entry["box"] = unrotate_box(scaled, turns, up_w, up_h) if turns else scaled
    return {"lines": lines, "confidence": confidence, "boxes": boxes, "width": width, "height": height,
            "preprocessing": {"rotation": degrees, "variant": variant, "quality": measured,
                              "tried": {name: conf for conf, name, *_ in attempts}}}
