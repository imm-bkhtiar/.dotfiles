import curses
import json
import os
import shutil
import socket
import subprocess
import sys
import threading
import time
import unicodedata
from pathlib import Path

_HERE = Path(__file__).resolve().parent
if str(_HERE) not in sys.path:
    sys.path.insert(0, str(_HERE))

try:
    from kitty_cover import (  # pyright: ignore[reportMissingImports]
        extract_cover_cached,
        kitty_clear_cover,
        kitty_draw_cover_at,
    )

    HAS_KITTY_COVER = True
except ImportError:
    HAS_KITTY_COVER = False

    def extract_cover_cached(audio_path: Path) -> Path | None:
        return None

    def kitty_clear_cover(image_id: int | None = None) -> None:
        return None

    def kitty_draw_cover_at(
        image_path: Path,
        row: int,
        col: int,
        cols: int,
        rows: int,
        image_id: int = 1,
    ) -> bool:
        return False


MUSIC_DIRS = [
    Path.home() / "Music",
    Path("/mnt/windows/Music/Youtube"),
]

AUDIO_EXTS = {".mp3", ".flac", ".m4a", ".opus", ".ogg", ".wav"}
COVER_TMP = Path("/tmp/music-tui-cover.png")

COVER_FALLBACK_ICON = [
    "  ╭──────────╮  ",
    "  │  ♪   ♫   │  ",
    "  │    ◉     │  ",
    "  │   / \\    │  ",
    "  ╰──────────╯  ",
]

_COVER_PAIR_CACHE: dict[tuple[int, int], int] = {}
_NEXT_COVER_PAIR = 30
_MAX_COVER_PAIR = 250

CoverCell = tuple[str, int]

_BAYER4 = (
    (0, 8, 2, 10),
    (12, 4, 14, 6),
    (3, 11, 1, 9),
    (15, 7, 13, 5),
)


def get_duration_sec(path: Path) -> float:
    if not shutil.which("ffprobe"):
        return 0.0
    try:
        out = subprocess.check_output(
            [
                "ffprobe",
                "-v",
                "error",
                "-show_entries",
                "format=duration",
                "-of",
                "json",
                str(path),
            ],
            stderr=subprocess.DEVNULL,
            timeout=2.0,
        )
        data = json.loads(out.decode("utf-8", errors="ignore"))
        return float(data.get("format", {}).get("duration") or 0.0)
    except Exception:
        return 0.0


def _get_cover_pair(fg: int, bg: int) -> int:
    global _NEXT_COVER_PAIR
    key = (fg, bg)
    if key in _COVER_PAIR_CACHE:
        return _COVER_PAIR_CACHE[key]
    pair_id = _NEXT_COVER_PAIR
    _NEXT_COVER_PAIR += 1
    if _NEXT_COVER_PAIR > _MAX_COVER_PAIR:
        _NEXT_COVER_PAIR = 30
    try:
        curses.init_pair(pair_id, fg, bg)
        _COVER_PAIR_CACHE[key] = pair_id
        return pair_id
    except curses.error:
        return 0


def _dither_xterm256(r: int, g: int, b: int, x: int, y: int) -> int:
    bias = ((_BAYER4[y & 3][x & 3] + 0.5) / 16.0 - 0.5) * 48.0
    if max(r, g, b) - min(r, g, b) < 18:
        gray = max(0.0, min(255.0, (r + g + b) / 3.0 + bias))
        idx = int(gray / 256.0 * 24)
        return 232 + min(23, max(0, idx))
    ri = min(5, max(0, int((r + bias) / 256.0 * 6)))
    gi = min(5, max(0, int((g + bias) / 256.0 * 6)))
    bi = min(5, max(0, int((b + bias) / 256.0 * 6)))
    return 16 + 36 * ri + 6 * gi + bi


def build_cover_grid(audio_path: Path, cols: int = 16, rows: int = 6) -> list[list[CoverCell]]:
    if not shutil.which("ffmpeg"):
        return []
    try:
        if COVER_TMP.exists():
            COVER_TMP.unlink()
        ext = subprocess.run(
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
                str(COVER_TMP),
            ],
            timeout=2.5,
            capture_output=True,
        )
        if ext.returncode != 0 or not COVER_TMP.exists() or COVER_TMP.stat().st_size == 0:
            return []
        px_h = rows * 2
        raw = subprocess.check_output(
            [
                "ffmpeg",
                "-loglevel",
                "error",
                "-i",
                str(COVER_TMP),
                "-vf",
                f"scale={cols}:{px_h}:flags=lanczos",
                "-f",
                "rawvideo",
                "-pix_fmt",
                "rgb24",
                "-",
            ],
            stderr=subprocess.DEVNULL,
            timeout=2.5,
        )
    except Exception:
        return []

    expected = cols * px_h * 3
    if len(raw) < expected or curses.COLORS < 256:
        return []

    grid: list[list[CoverCell]] = []
    for r in range(rows):
        row_cells: list[CoverCell] = []
        top_off = (r * 2) * cols * 3
        bot_off = (r * 2 + 1) * cols * 3
        for c in range(cols):
            i_top = top_off + c * 3
            i_bot = bot_off + c * 3
            fg_idx = _dither_xterm256(raw[i_top], raw[i_top + 1], raw[i_top + 2], c, r * 2)
            bg_idx = _dither_xterm256(raw[i_bot], raw[i_bot + 1], raw[i_bot + 2], c, r * 2 + 1)
            pair_id = _get_cover_pair(fg_idx, bg_idx)
            row_cells.append(("▀", curses.color_pair(pair_id)))
        grid.append(row_cells)
    return grid


def fmt_time(sec: float) -> str:
    if sec <= 0:
        return "00:00"
    s = int(sec)
    return f"{s // 60:02d}:{s % 60:02d}"


class MpvAudioPlayer:
    """Backend audio berbasis mpv + JSON IPC (volume live tanpa restart)."""

    def __init__(self) -> None:
        self.proc: subprocess.Popen | None = None
        self.sock_path = Path(f"/tmp/music-tui-mpv-{os.getpid()}.sock")
        self._lock = threading.Lock()
        self._stop_event = threading.Event()
        self._current_path: Path | None = None
        self._position: float = 0.0
        self._duration: float = 0.0
        self._paused: bool = False
        self._volume: int = 100
        self._manual_stop: bool = False
        self._has_started_track: bool = False
        self._on_track_end = None
        self._start_daemon()
        self._play_token: int = 0
        self._active_token: int = 0

    def set_on_track_end(self, callback) -> None:
        self._on_track_end = callback

    def _start_daemon(self) -> None:
        if not shutil.which("mpv"):
            return
        self.sock_path.unlink(missing_ok=True)
        cmd = [
            "mpv",
            "--no-video",
            "--idle=yes",
            "--really-quiet",
            "--audio-display=no",
            "--no-resume-playback",
            f"--volume={self._volume}",
            f"--input-ipc-server={self.sock_path}",
        ]
        self.proc = subprocess.Popen(
            cmd,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        for _ in range(30):
            if self.sock_path.exists():
                break
            time.sleep(0.05)
        threading.Thread(target=self._event_loop, daemon=True).start()

    def _send_cmd(self, command: list, expect_reply: bool = False) -> dict | None:
        if not self.sock_path.exists():
            return None
        payload = (json.dumps({"command": command}) + "\n").encode("utf-8")
        try:
            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
                s.settimeout(0.35)
                s.connect(str(self.sock_path))
                s.sendall(payload)
                if not expect_reply:
                    return None
                buf = b""
                while b"\n" not in buf:
                    chunk = s.recv(4096)
                    if not chunk:
                        break
                    buf += chunk
                for line in buf.splitlines():
                    try:
                        msg = json.loads(line.decode("utf-8", errors="ignore"))
                        if "data" in msg:
                            return msg
                    except Exception:
                        continue
        except OSError:
            return None
        return None

    def _event_loop(self) -> None:
        while not self._stop_event.is_set():
            if not self.sock_path.exists():
                time.sleep(0.2)
                continue
            try:
                with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
                    s.settimeout(1.0)
                    s.connect(str(self.sock_path))
                    buf = b""
                    while not self._stop_event.is_set():
                        try:
                            chunk = s.recv(4096)
                        except socket.timeout:
                            continue
                        if not chunk:
                            break
                        buf += chunk
                        while b"\n" in buf:
                            raw_line, buf = buf.split(b"\n", 1)
                            try:
                                evt = json.loads(raw_line.decode("utf-8", errors="ignore"))
                            except Exception:
                                continue
                            if evt.get("event") == "end-file":
                                reason = evt.get("reason")
                                with self._lock:
                                    manual = self._manual_stop
                                    started = self._has_started_track
                                if started and not manual and reason in ("eof", 0):
                                    cb = self._on_track_end
                                    if cb is not None:
                                        cb()

            except OSError:
                time.sleep(0.25)

    def position(self) -> float:
        res = self._send_cmd(["get_property", "time-pos"], expect_reply=True)
        if res and isinstance(res.get("data"), (int, float)):
            pos = float(res["data"])
            with self._lock:
                self._position = pos
            return pos
        with self._lock:
            return self._position

    def duration(self) -> float:
        res = self._send_cmd(["get_property", "duration"], expect_reply=True)
        if res and isinstance(res.get("data"), (int, float)):
            dur = float(res["data"])
            with self._lock:
                self._duration = dur
            return dur
        with self._lock:
            return self._duration

    def is_paused(self) -> bool:
        res = self._send_cmd(["get_property", "pause"], expect_reply=True)
        if res and isinstance(res.get("data"), bool):
            with self._lock:
                self._paused = res["data"]
            return res["data"]
        with self._lock:
            return self._paused

    def play_file(self, path: Path) -> None:
        with self._lock:
            self._current_path = path
            self._position = 0.0
            self._duration = 0.0
            self._paused = False
            self._manual_stop = True
            self._has_started_track = True
            self._play_token += 1
            token = self._play_token
        self._send_cmd(["loadfile", str(path), "replace"])
        self._send_cmd(["set_property", "pause", False])
        self._send_cmd(["set_property", "volume", self._volume])
        with self._lock:
            self._active_token = token
            self._manual_stop = False

    def toggle_pause(self) -> bool:
        with self._lock:
            next_state = not self._paused
            self._paused = next_state
        self._send_cmd(["set_property", "pause", next_state])
        return next_state

    def seek(self, delta_sec: float) -> None:
        self._send_cmd(["seek", delta_sec, "relative"])

    def set_volume(self, vol: int) -> int:
        vol = max(0, min(100, vol))
        with self._lock:
            self._volume = vol
        self._send_cmd(["set_property", "volume", vol])
        return vol

    def stop(self) -> None:
        self._stop_event.set()
        with self._lock:
            self._manual_stop = True
        self._send_cmd(["quit"])
        if self.proc is not None and self.proc.poll() is None:
            try:
                self.proc.wait(timeout=0.5)
            except subprocess.TimeoutExpired:
                self.proc.kill()
        self.sock_path.unlink(missing_ok=True)


def build_library(dirs: list[Path]) -> tuple[list[tuple[str, Path | None]], dict[str, list[Path]]]:
    playlists: dict[str, list[Path]] = {"All Tracks": []}
    sidebar: list[tuple[str, Path | None]] = [("All Tracks", None)]

    for base in dirs:
        if not base.exists():
            continue
        base_key = f"[{base.name}] All"
        playlists[base_key] = []
        sidebar.append((base_key, base))

        try:
            subdirs = sorted([p for p in base.iterdir() if p.is_dir()], key=lambda p: p.name.lower())
        except OSError:
            subdirs = []

        for sub in subdirs:
            sub_tracks: list[Path] = []
            for root, _, files in os.walk(sub):
                for name in sorted(files):
                    p = Path(root) / name
                    if p.suffix.lower() in AUDIO_EXTS:
                        sub_tracks.append(p)
            if sub_tracks:
                key = f"{base.name}/{sub.name}"
                playlists[key] = sub_tracks
                sidebar.append((key, sub))

        for root, _, files in os.walk(base):
            for name in sorted(files):
                p = Path(root) / name
                if p.suffix.lower() in AUDIO_EXTS:
                    playlists[base_key].append(p)
                    playlists["All Tracks"].append(p)

    all_tracks: list[Path] = []
    seen: set[Path] = set()
    for key, tracks in playlists.items():
        if key == "All Tracks":
            continue
        for t in tracks:
            if t not in seen:
                seen.add(t)
                all_tracks.append(t)
    playlists["All Tracks"] = all_tracks

    return sidebar, playlists


def _hex_to_curses_rgb(hex_color: str) -> tuple[int, int, int]:
    hex_color = hex_color.lstrip("#")
    r = int(hex_color[0:2], 16)
    g = int(hex_color[2:4], 16)
    b = int(hex_color[4:6], 16)
    return (
        round(r * 1000 / 255),
        round(g * 1000 / 255),
        round(b * 1000 / 255),
    )


def init_colors() -> dict[str, int]:
    curses.start_color()
    curses.use_default_colors()

    nord_can_change = curses.can_change_color() and curses.COLORS >= 16
    if nord_can_change:
        palette = {
            10: "#2E3440",  # nord0
            12: "#4C566A",  # nord3
            13: "#D8DEE9",  # nord4
            15: "#88C0D0",  # nord8
            16: "#81A1C1",  # nord9
            17: "#A3BE8C",  # nord14
            18: "#EBCB8B",  # nord13
        }
        for idx, hex_val in palette.items():
            try:
                r, g, b = _hex_to_curses_rgb(hex_val)
                curses.init_color(idx, r, g, b)
            except curses.error:
                nord_can_change = False
                break

    if nord_can_change:
        curses.init_pair(1, 15, -1)
        curses.init_pair(2, 13, -1)
        curses.init_pair(3, 10, 16)
        curses.init_pair(4, 17, -1)
        curses.init_pair(5, 18, -1)
        curses.init_pair(6, 12, -1)
    else:
        curses.init_pair(1, curses.COLOR_CYAN, -1)
        curses.init_pair(2, curses.COLOR_WHITE, -1)
        curses.init_pair(3, curses.COLOR_BLACK, curses.COLOR_CYAN)
        curses.init_pair(4, curses.COLOR_GREEN, -1)
        curses.init_pair(5, curses.COLOR_YELLOW, -1)
        curses.init_pair(6, curses.COLOR_BLUE, -1)

    return {
        "header": curses.color_pair(1),
        "normal": curses.color_pair(2),
        "selected": curses.color_pair(3),
        "playing": curses.color_pair(4),
        "meta": curses.color_pair(5),
        "border": curses.color_pair(6),
    }


def _draw_box(
    stdscr: curses.window,
    y: int,
    x: int,
    h: int,
    w: int,
    attr: int,
    title: str = "",
) -> None:
    if h < 2 or w < 2:
        return
    try:
        stdscr.addch(y, x, curses.ACS_ULCORNER, attr)
        stdscr.addch(y, x + w - 1, curses.ACS_URCORNER, attr)
        stdscr.addch(y + h - 1, x, curses.ACS_LLCORNER, attr)
        stdscr.addch(y + h - 1, x + w - 1, curses.ACS_LRCORNER, attr)

        for cx in range(x + 1, x + w - 1):
            stdscr.addch(y, cx, curses.ACS_HLINE, attr)
            stdscr.addch(y + h - 1, cx, curses.ACS_HLINE, attr)

        for ry in range(y + 1, y + h - 1):
            stdscr.addch(ry, x, curses.ACS_VLINE, attr)
            stdscr.addch(ry, x + w - 1, curses.ACS_VLINE, attr)

        if title and w > 4:
            label = f" {title} "
            stdscr.addnstr(y, x + 2, label, w - 4, attr | curses.A_BOLD)
    except curses.error:
        pass

def _char_width(ch: str) -> int:
    if ch == "\n":
        return 0
    if unicodedata.combining(ch):
        return 0
    # Termasuk Fullwidth (F), Wide (W), dan variasi fullwidth seperti ｜ (U+FF5C)
    if unicodedata.east_asian_width(ch) in ("W", "F"):
        return 2
    return 1


def _fit_cols(text: str, max_cols: int, pad: bool = False) -> str:
    if max_cols <= 0:
        return ""
    out: list[str] = []
    used = 0
    for ch in text:
        w = _char_width(ch)
        if used + w > max_cols:
            break
        out.append(ch)
        used += w
    if pad and used < max_cols:
        out.append(" " * (max_cols - used))
    return "".join(out)


def _safe_put(
    stdscr: curses.window,
    y: int,
    x: int,
    text: str,
    max_cols: int,
    attr: int,
    pad: bool = False,
) -> None:
    h, w = stdscr.getmaxyx()
    if y < 0 or y >= h or x < 0 or x >= w - 1 or max_cols <= 0:
        return
    avail = min(max_cols, (w - 1) - x)
    if avail <= 0:
        return

    cur_x = x
    used = 0
    for ch in text:
        cw = _char_width(ch)
        if cw <= 0:
            continue
        if used + cw > avail or cur_x + cw >= w:
            break
        try:
            stdscr.addstr(y, cur_x, ch, attr)
        except curses.error:
            break
        cur_x += cw
        used += cw

    if pad and used < avail and cur_x < w - 1:
        try:
            pad_cols = min(avail - used, (w - 1) - cur_x)
            stdscr.addnstr(y, cur_x, " " * pad_cols, pad_cols, attr)
        except curses.error:
            pass


def _fit_text(text: str, max_cols: int, pad: bool = False) -> str:
    if max_cols <= 0:
        return ""
    out: list[str] = []
    used = 0
    for ch in text:
        w = _char_width(ch)
        if used + w > max_cols:
            break
        out.append(ch)
        used += w
    if pad and used < max_cols:
        out.append(" " * (max_cols - used))
    return "".join(out)


def _text_cols(text: str) -> int:
    return sum(_char_width(ch) for ch in text)


def draw_ui(
    stdscr: curses.window,
    colors: dict[str, int],
    sidebar: list[tuple[str, Path | None]],
    playlists: dict[str, list[Path]],
    focus_panel: int,
    lib_cursor: int,
    active_lib_key: str,
    track_cursor: int,
    track_scroll: int,
    playing_key: str | None,
    playing_idx: int,
    paused: bool,
    volume: int,
    repeat_one: bool,
    auto_next: bool,
    pos_sec: float,
    dur_sec: float,
    cover_grid: list[list[CoverCell]],
    cover_path: Path | None,
    cover_dirty: bool,
) -> bool:
    h, w = stdscr.getmaxyx()
    if h < 14 or w < 56:
        return cover_dirty

    stdscr.erase()

    # Top bar: tanpa volume karena sudah ada di mini player bawah
    auto_lbl = "ON" if auto_next else "OFF"
    rep_lbl = "1" if repeat_one else "OFF"
    top = f" {active_lib_key}  ·  auto:{auto_lbl}  ·  rep:{rep_lbl} "
    stdscr.addnstr(0, 0, top.ljust(w - 1), w - 1, colors["header"] | curses.A_BOLD)

    body_y = 1
    body_h = max(6, h - 2)
    sidebar_w = max(22, min(32, w // 3))
    right_x = sidebar_w
    right_w = max(20, w - sidebar_w)

    player_h = min(9, max(6, body_h // 3))
    list_h = max(4, body_h - player_h)
    if list_h + player_h > body_h:
        player_h = max(5, body_h - list_h)

    lib_attr = colors["header"] if focus_panel == 0 else colors["border"]
    track_attr = colors["header"] if focus_panel == 1 else colors["border"]
    player_attr = colors["border"]

    # 1. Kotak Library
    _draw_box(stdscr, body_y, 0, body_h, sidebar_w, lib_attr, "Library")
    lib_inner_h = max(1, body_h - 2)
    lib_scroll = max(0, min(lib_cursor - lib_inner_h // 2, max(0, len(sidebar) - lib_inner_h)))
    for i in range(lib_inner_h):
        idx = lib_scroll + i
        if idx >= len(sidebar):
            break
        key, _ = sidebar[idx]
        count = len(playlists.get(key, []))
        label = f" {key} ({count})"
        attr = colors["normal"]
        if key == active_lib_key:
            attr = colors["playing"] | curses.A_BOLD
        if focus_panel == 0 and idx == lib_cursor:
            attr = colors["selected"] | curses.A_BOLD
        _safe_put(stdscr, body_y + 1 + i, 1, label, max(0, sidebar_w - 2), attr, pad=True)

    # 2. Kotak Tracks
    _draw_box(stdscr, body_y, right_x, list_h, right_w, track_attr, "Tracks")
    track_inner_h = max(1, list_h - 2)
    tracks = playlists.get(active_lib_key, [])
    visible = tracks[track_scroll : track_scroll + track_inner_h]
    track_inner_w = max(0, right_w - 2)

    for i in range(track_inner_h):
        row_y = body_y + 1 + i
        if i >= len(visible):
            _safe_put(stdscr, row_y, right_x + 1, "", track_inner_w, colors["normal"], pad=True)
            continue

        path = visible[i]
        idx = track_scroll + i
        is_playing = active_lib_key == playing_key and idx == playing_idx
        prefix = "▶ " if is_playing else "  "
        attr = colors["playing"] if is_playing else colors["normal"]
        if focus_panel == 1 and idx == track_cursor:
            attr = colors["selected"] | curses.A_BOLD

        _safe_put(stdscr, row_y, right_x + 1, f"{prefix}{path.name}", track_inner_w, attr, pad=True)

    # Kunci ulang border kanan Tracks agar tidak pernah bolong/geser akibat wrap
    try:
        bx = right_x + right_w - 1
        if 0 <= bx < w:
            for ry in range(body_y + 1, body_y + list_h - 1):
                stdscr.addch(ry, bx, curses.ACS_VLINE, track_attr)
    except curses.error:
        pass

    # 3. Kotak Player / Now Playing
    player_y = body_y + list_h
    _draw_box(stdscr, player_y, right_x, player_h, right_w, player_attr, "Now Playing")

    p_top = player_y + 1
    p_inner_h = max(1, player_h - 2)
    p_left = right_x + 2
    p_right = right_x + right_w - 2
    p_inner_w = max(0, p_right - p_left)

    thumb_rows = min(p_inner_h, 7)
    ideal_cols = int(round(thumb_rows * 3.0))
    if p_inner_w < 22:
        thumb_cols = 0
    else:
        thumb_cols = max(8, min(ideal_cols, p_inner_w // 2))

    info_x = p_left + (thumb_cols + 2 if thumb_cols > 0 else 0)
    info_w = max(0, p_right - info_x)

    # Bersihkan area info dulu supaya sisa wrap/teks lama tidak nyangkut
    for r in range(p_inner_h):
        _safe_put(stdscr, p_top + r, info_x, "", info_w, colors["normal"], pad=True)

    if thumb_cols > 0 and (not HAS_KITTY_COVER or cover_path is None):
        if cover_grid:
            for r, row_cells in enumerate(cover_grid[:thumb_rows]):
                for c, (ch, attr) in enumerate(row_cells[:thumb_cols]):
                    if p_left + c >= info_x - 1:
                        break
                    try:
                        stdscr.addstr(p_top + r, p_left + c, ch, attr)
                    except curses.error:
                        pass
        else:
            for r, line in enumerate(COVER_FALLBACK_ICON[:thumb_rows]):
                _safe_put(stdscr, p_top + r, p_left, line, thumb_cols, colors["meta"], pad=False)

    vol_bar_w = 6
    vol_fill = int(round((volume / 100.0) * vol_bar_w))
    vol_txt = f"vol {'▮' * vol_fill}{'▯' * (vol_bar_w - vol_fill)} {volume:3d}%"
    vol_w = _text_cols(vol_txt)

    if playing_key and 0 <= playing_idx < len(playlists.get(playing_key, [])):
        track = playlists[playing_key][playing_idx]
        state_lbl = "PAUSED" if paused else "PLAYING"
        state_attr = colors["meta"] if paused else colors["playing"]

        _safe_put(stdscr, p_top, info_x, state_lbl, min(8, info_w), state_attr | curses.A_BOLD)
        if info_w >= vol_w + 9:
            vol_x = max(info_x, p_right - vol_w)
            _safe_put(stdscr, p_top, vol_x, vol_txt, min(vol_w, p_right - vol_x), colors["header"])

        if p_inner_h >= 2:
            _safe_put(
                stdscr,
                p_top + 1,
                info_x,
                track.stem,
                info_w,
                colors["normal"] | curses.A_BOLD,
                pad=True,
            )
        if p_inner_h >= 3:
            _safe_put(stdscr, p_top + 2, info_x, playing_key, info_w, colors["border"], pad=True)
        if p_inner_h >= 5:
            time_part = f"{fmt_time(pos_sec)} / {fmt_time(dur_sec)}"
            bar_w = max(4, info_w - len(time_part) - 3)
            ratio = max(0.0, min(1.0, (pos_sec / dur_sec) if dur_sec > 0 else 0.0))
            filled = int(round(ratio * bar_w))
            bar = "─" * filled + "●" + "─" * max(0, bar_w - filled)
            prog_line = f"[{bar[:bar_w]}] {time_part}"
            _safe_put(stdscr, p_top + 4, info_x, prog_line, info_w, colors["header"], pad=True)
    else:
        _safe_put(stdscr, p_top, info_x, "IDLE", min(4, info_w), colors["border"])
        if info_w >= vol_w + 6:
            vol_x = max(info_x, p_right - vol_w)
            _safe_put(stdscr, p_top, vol_x, vol_txt, min(vol_w, p_right - vol_x), colors["header"])
        if p_inner_h >= 2:
            _safe_put(stdscr, p_top + 1, info_x, "Press Enter To Play", info_w, colors["normal"], pad=True)
        if p_inner_h >= 5:
            _safe_put(stdscr, p_top + 4, info_x, "[────────────] 00:00 / 00:00", info_w, colors["border"], pad=True)

    # Kunci ulang border kanan Now Playing
    try:
        bx = right_x + right_w - 1
        if 0 <= bx < w:
            for ry in range(player_y + 1, player_y + player_h - 1):
                stdscr.addch(ry, bx, curses.ACS_VLINE, player_attr)
    except curses.error:
        pass

    footer = " [ h/l ] panel  [ j/k ] move  [ Enter ] play  [ Space ] pause  [ H/L ] ±10s  [ +/- ] vol [ a ]auto  [ r ] single  [ q ] quit "
    stdscr.addnstr(h - 1, 0, footer.ljust(w - 1), w - 1, colors["border"])
    stdscr.refresh()

    next_dirty = cover_dirty
    if HAS_KITTY_COVER and cover_dirty and cover_path is not None and thumb_cols > 0:
        if kitty_draw_cover_at(cover_path, p_top, p_left, thumb_cols, thumb_rows, image_id=1):
            next_dirty = False
    return next_dirty


def run_tui(stdscr: curses.window) -> None:
    curses.curs_set(0)
    try:
        stdscr.scrollok(False)
        stdscr.idlok(False)
    except curses.error:
        pass

    stdscr.keypad(True)
    stdscr.timeout(200)

    colors = init_colors()
    sidebar, playlists = build_library(MUSIC_DIRS)

    focus_panel = 1
    lib_cursor = 0
    active_lib_key = sidebar[0][0] if sidebar else "All Tracks"
    track_cursor = 0
    track_scroll = 0

    playing_key: str | None = None
    playing_idx = -1
    volume = 100
    auto_next = True
    repeat_one = False
    dur_sec = 0.0
    cover_grid: list[list[CoverCell]] = []
    cover_path: Path | None = None
    cover_dirty = False

    advance_event = threading.Event()
    player = MpvAudioPlayer()
    player.set_volume(volume)
    player.set_on_track_end(lambda: advance_event.set())

    def load_meta_async(path: Path) -> None:
        def worker() -> None:
            nonlocal dur_sec, cover_grid, cover_path, cover_dirty
            d = get_duration_sec(path)
            cpath = extract_cover_cached(path) if HAS_KITTY_COVER else None
            grid = [] if cpath is not None else build_cover_grid(path, cols=16, rows=6)
            dur_sec = d
            cover_path = cpath
            cover_grid = grid
            cover_dirty = True

        threading.Thread(target=worker, daemon=True).start()

    def play_track(lib_key: str, idx: int) -> None:
        nonlocal playing_key, playing_idx, dur_sec, cover_dirty
        tracks = playlists.get(lib_key, [])
        if not tracks:
            return
        idx = idx % len(tracks)
        playing_key = lib_key
        playing_idx = idx
        dur_sec = 0.0
        cover_dirty = False
        advance_event.clear()
        path = tracks[idx]
        if HAS_KITTY_COVER:
            kitty_clear_cover(image_id=1)

        player.play_file(path)
        load_meta_async(path)

    try:
        while True:
            if advance_event.is_set():
                advance_event.clear()
                if playing_key and playlists.get(playing_key):
                    if repeat_one:
                        play_track(playing_key, playing_idx)
                    elif auto_next:
                        next_idx = (playing_idx + 1) % len(playlists[playing_key])
                        play_track(playing_key, next_idx)
                        if playing_key == active_lib_key:
                            track_cursor = next_idx 

            h, _ = stdscr.getmaxyx()
            body_h = max(6, h - 2)
            player_h = min(9, max(6, body_h // 3))
            list_h = max(4, body_h - player_h)
            if list_h + player_h > body_h:
                player_h = max(5, body_h - list_h)
            track_inner_h = max(1, list_h - 2)
            tracks = playlists.get(active_lib_key, [])

            if tracks:
                track_cursor = max(0, min(track_cursor, len(tracks) - 1))
                if track_cursor < track_scroll:
                    track_scroll = track_cursor
                elif track_cursor >= track_scroll + track_inner_h:
                    track_scroll = track_cursor - track_inner_h + 1
                track_scroll = max(0, min(track_scroll, max(0, len(tracks) - track_inner_h)))
            else:
                track_cursor = 0
                track_scroll = 0

            live_dur = player.duration()
            if live_dur > 0:
                dur_sec = live_dur

            cover_dirty = draw_ui(
                stdscr,
                colors,
                sidebar,
                playlists,
                focus_panel,
                lib_cursor,
                active_lib_key,
                track_cursor,
                track_scroll,
                playing_key,
                playing_idx,
                player.is_paused(),
                volume,
                repeat_one,
                auto_next,
                player.position(),
                dur_sec,
                cover_grid,
                cover_path,
                cover_dirty,
            )

            key = stdscr.getch()
            if key == -1:
                continue
            if key == curses.KEY_RESIZE:
                cover_dirty = True
                continue
            if key in (ord("q"), ord("Q")):
                break
            if key == 9:
                focus_panel = 1 - focus_panel
            elif key in (ord("h"), curses.KEY_LEFT):
                focus_panel = 0
            elif key in (ord("l"), curses.KEY_RIGHT):
                focus_panel = 1
            elif key in (ord("j"), curses.KEY_DOWN):
                if focus_panel == 0 and sidebar:
                    lib_cursor = min(len(sidebar) - 1, lib_cursor + 1)
                elif focus_panel == 1 and tracks:
                    track_cursor = min(len(tracks) - 1, track_cursor + 1)
            elif key in (ord("k"), curses.KEY_UP):
                if focus_panel == 0 and sidebar:
                    lib_cursor = max(0, lib_cursor - 1)
                elif focus_panel == 1 and tracks:
                    track_cursor = max(0, track_cursor - 1)
            elif key in (10, 13, curses.KEY_ENTER):
                if focus_panel == 0 and sidebar:
                    active_lib_key = sidebar[lib_cursor][0]
                    track_cursor = 0
                    track_scroll = 0
                    focus_panel = 1
                elif focus_panel == 1 and tracks:
                    play_track(active_lib_key, track_cursor)
            elif key == ord(" "):
                if playing_key is not None:
                    player.toggle_pause()
            elif key in (ord("n"), ord("N")):
                if playing_key and playlists.get(playing_key):
                    next_idx = (playing_idx + 1) % len(playlists[playing_key])
                    play_track(playing_key, next_idx)
                    if playing_key == active_lib_key:
                        track_cursor = next_idx
            elif key in (ord("p"), ord("P")):
                if playing_key and playlists.get(playing_key):
                    prev_idx = (playing_idx - 1) % len(playlists[playing_key])
                    play_track(playing_key, prev_idx)
                    if playing_key == active_lib_key:
                        track_cursor = prev_idx
            elif key == ord("L"):
                player.seek(10.0)
            elif key == ord("H"):
                player.seek(-10.0)
            elif key in (ord("+"), ord("=")):
                volume = player.set_volume(volume + 5)
            elif key == ord("-"):
                volume = player.set_volume(volume - 5)
            elif key in (ord("a"), ord("A")):
                auto_next = not auto_next
            elif key in (ord("r"), ord("R")):
                repeat_one = not repeat_one
    finally:
        kitty_clear_cover()
        player.stop()

if __name__ == "__main__":
    curses.wrapper(run_tui)

