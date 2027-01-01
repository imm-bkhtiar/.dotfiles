import base64
import hashlib
import shutil
import subprocess
import sys
from pathlib import Path

COVER_CACHE_DIR = Path("/tmp/music-tui-covers")
_LAST_COVER_ID: int | None = None


def _write_tty(payload: str) -> bool:
    targets = [Path("/dev/tty"),]
    for path in targets:
        try:
            with path.open("w", encoding="utf-8") as fh:
                fh.write(payload)
                fh.flush()
            return True
        except OSError:
            pass
    for stream in (sys.__stdout__, sys.stdout):
        if stream is not None:
            try:
                stream.write(payload)
                stream.flush()
                return True
            except Exception:
                pass
    return False


def extract_cover_cached(audio_path: Path) -> Path | None:
    """Ekstrak cover art audio via ffmpeg dengan cache per-hash."""
    if not shutil.which("ffmpeg"):
        return None
    COVER_CACHE_DIR.mkdir(parents=True, exist_ok=True)
    try:
        st = audio_path.stat()
        key = f"{audio_path}:{st.st_size}:{st.st_mtime_ns}".encode("utf-8", errors="ignore")
    except OSError:
        key = str(audio_path).encode("utf-8", errors="ignore")
    digest = hashlib.sha1(key).hexdigest()
    out = COVER_CACHE_DIR / f"{digest}.png"
    if out.exists() and out.stat().st_size > 0:
        return out

    res = subprocess.run(
        [
            "ffmpeg",
            "-y",
            "-loglevel",
            "error",
            "-i",
            str(audio_path),
            "-map",
            "0:v:0",
            "-frames:v",
            "1",
            str(out),
        ],
        timeout=2.5,
        capture_output=True,
    )
    if res.returncode == 0 and out.exists() and out.stat().st_size > 0:
        return prepare_cover_16_9(out)
    out.unlink(missing_ok=True)
    return None


def kitty_clear_cover(image_id: int | None = None) -> None:
    global _LAST_COVER_ID
    target = image_id if image_id is not None else _LAST_COVER_ID
    if target is None:
        return
    _write_tty(f"\x1b_Ga=d,d=I,i={target},q=2\x1b\\")
    if image_id is None:
        _LAST_COVER_ID = None


def kitty_draw_cover_at(
    image_path: Path,
    row: int,
    col: int,
    cols: int,
    rows: int,
    image_id: int = 1,
) -> bool:
    """Gambar PNG/JPG asli ke koordinat sel (0-based -> 1-based CUP) pakai Kitty Graphics Protocol."""
    global _LAST_COVER_ID
    if not image_path.exists():
        return False

    try:
        data = image_path.read_bytes()
    except OSError:
        return False

    if data.startswith(b"\x89PNG\r\n\x1a\n") or data.startswith(b"\xff\xd8"):
        fmt = 100
    else:
        return False

    b64 = base64.b64encode(data).decode("ascii")
    parts: list[str] = [f"\x1b[{row + 1};{col + 1}H"]
    if _LAST_COVER_ID is not None and _LAST_COVER_ID != image_id:
        parts.append(f"\x1b_Ga=d,d=I,i={_LAST_COVER_ID},q=2\x1b\\")

    chunk_size = 4096
    total = len(b64)
    c_val = max(1, cols)
    r_val = max(1, rows)
    for off in range(0, total, chunk_size):
        chunk = b64[off : off + chunk_size]
        more = 1 if (off + chunk_size) < total else 0
        if off == 0:
            header = f"a=T,f={fmt},i={image_id},c={c_val},r={r_val},z=1,q=2,m={more}"
        else:
            header = f"q=2,m={more}"
        parts.append(f"\x1b_G{header};{chunk}\x1b\\")

    if not _write_tty("".join(parts)):
        return False
    _LAST_COVER_ID = image_id
    return True

def prepare_cover_16_9(src_img: Path, out_w: int = 640, out_h: int = 360) -> Path:
    """Pad gambar ke 16:9 dengan letterbox hitam (tanpa gepeng) dan cache per hash."""
    if not shutil.which("ffmpeg"):
        return src_img
    COVER_CACHE_DIR.mkdir(parents=True, exist_ok=True)
    try:
        st = src_img.stat()
        key = f"16x9:{src_img}:{st.st_size}:{st.st_mtime_ns}:{out_w}x{out_h}".encode(
            "utf-8", errors="ignore"
        )
    except OSError:
        key = f"16x9:{src_img}:{out_w}x{out_h}".encode("utf-8", errors="ignore")

    out = COVER_CACHE_DIR / f"{hashlib.sha1(key).hexdigest()}.png"
    if out.exists() and out.stat().st_size > 0:
        return out

    vf = (
        f"scale={out_w}:{out_h}:force_original_aspect_ratio=decrease:flags=lanczos,"
        f"pad={out_w}:{out_h}:(ow-iw)/2:(oh-ih)/2:color=black"
    )
    res = subprocess.run(
        [
            "ffmpeg", "-y", "-loglevel", "error",
            "-i", str(src_img),
            "-vf", vf,
            str(out),
        ],
        timeout=2.5,
        capture_output=True,
    )
    if res.returncode == 0 and out.exists() and out.stat().st_size > 0:
        return out
    return src_img
