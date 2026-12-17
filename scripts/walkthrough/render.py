# /// script
# requires-python = ">=3.12"
# dependencies = ["numpy==2.5.5", "opencv-python-headless==5.1.0.95", "pillow==13.0.0"]
# ///
"""Makes docs/demo.mp4 from the takes that record.sh filmed: the phone, the words on the bar, the voice and the music.

    ELEVENLABS_API_KEY=... uv run --locked scripts/walkthrough/render.py <folder with the takes> <film.mp4>

film.py says what is in it. Needs ffmpeg, and a Mac for its rounded letters. Nothing above the app's own page is shown:
the phone's status bar, with the time of the recording, is painted over.
"""

import json
import re
import subprocess
import sys
from collections.abc import Iterator
from pathlib import Path

import cv2
import numpy as np
from cards import DARK, INK, SKIES, WHITE, card, landscape, letters
from film import FILM, Line, Scene, View
from numpy.typing import NDArray
from voice import say

type Picture = NDArray[np.uint8]

REPO = Path(__file__).parents[2]
FPS = 30
WIDTH, HEIGHT, BAR = 1920, 1080, 150
STAGE = HEIGHT - BAR
# The phone in points, how thick its frame is, and the pixels to a point it is kept at.
PHONE = (390, 844)
FRAME = 12
KEPT = 2.2
# The size of a picture kept, both sides even as the film format wants.
SCREEN = (round(PHONE[0] * KEPT / 2) * 2, round(PHONE[1] * KEPT / 2) * 2)
STATUS_BAR = 46
# Before a sentence, after it, and how long one picture takes to give way to the next.
BEFORE, AFTER, TURN = 0.35, 0.45, 0.4
CARD_ENDS = {"need": 1.4, "number": 1.0, "end": 2.6}
TOUCH = 0.5
LOUDNESS = "loudnorm=I=-16:TP=-1.5:LRA=11"
MUSIC = REPO / "scripts/walkthrough/music.mp3"
MUSIC_AGAIN = 88


def ffmpeg(*arguments: object) -> str:
    done = subprocess.run(["ffmpeg", "-y", "-v", "info", "-nostdin", *map(str, arguments)], capture_output=True, text=True)
    if done.returncode:
        raise SystemExit(done.stderr[-2000:])
    return done.stderr


def seconds(path: Path) -> float:
    ask = ["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(path)]
    return float(subprocess.run(ask, capture_output=True, text=True, check=True).stdout)


def ease(share: float) -> float:
    share = min(1.0, max(0.0, share))
    return share * share * (3 - 2 * share)


class Take:
    """One film from the phone: its pictures by time, and where it was tapped."""

    def __init__(self, folder: Path, name: str, work: Path) -> None:
        # The phone writes a picture only when the screen changes; a copy with every one of them can be cut anywhere.
        filmed, self.film = folder / f"{name}.mp4", work / f"{name}.mp4"
        if not self.film.exists() or self.film.stat().st_mtime < filmed.stat().st_mtime:
            steady = f"fps={FPS}:start_time=0,scale={SCREEN[0]}:{SCREEN[1]}:flags=area"
            keep = ["-an", "-c:v", "libx264", "-preset", "veryfast", "-crf", 8, "-pix_fmt", "yuv444p", "-g", FPS]
            ffmpeg("-i", filmed, "-vf", steady, *keep, self.film)
        self.taps: list[tuple[float, int, int]] = []
        started = 0.0

        def look(node: object) -> None:
            nonlocal started
            if isinstance(node, list):
                for one in node:
                    look(one)
            elif isinstance(node, dict):
                title = str(node.get("title", ""))
                if title == "kXCTAttachmentScreenRecording":
                    started = float(node["startTime"])
                if tap := re.match(r"TAP (\d+) (\d+)", title):
                    self.taps.append((float(node["startTime"]), int(tap[1]), int(tap[2])))
                look(list(node.values()))

        look(json.loads((folder / f"{name}.json").read_text()))
        self.taps = [(at - started, x, y) for at, x, y in self.taps]

    def pictures(self, start: float, end: float) -> Iterator[tuple[float, Picture]]:
        ask = ["ffmpeg", "-v", "error", "-nostdin", "-ss", str(start), "-i", str(self.film), "-t", str(end - start)]
        ask += ["-f", "rawvideo", "-pix_fmt", "rgb24", "-"]
        with subprocess.Popen(ask, stdout=subprocess.PIPE) as running:
            assert running.stdout
            for index in range(round((end - start) * FPS)):
                raw = running.stdout.read(SCREEN[0] * SCREEN[1] * 3)
                if len(raw) < SCREEN[0] * SCREEN[1] * 3:
                    break
                picture = np.frombuffer(raw, np.uint8).reshape(SCREEN[1], SCREEN[0], 3).copy()
                bar = round(STATUS_BAR * KEPT)
                picture[:bar] = picture[bar]
                yield start + index / FPS, picture


def rounded(width: int, height: int, radius: int) -> Picture:
    mask = np.zeros((height, width), np.uint8)
    cv2.rectangle(mask, (radius, 0), (width - radius, height), 255, -1)
    cv2.rectangle(mask, (0, radius), (width, height - radius), 255, -1)
    for x in (radius, width - radius - 1):
        for y in (radius, height - radius - 1):
            cv2.circle(mask, (x, y), radius, 255, -1, cv2.LINE_AA)
    return mask


BORDER = round(FRAME * KEPT)
OUTER = (SCREEN[0] + 2 * BORDER, SCREEN[1] + 2 * BORDER)
OUTLINE = rounded(*OUTER, round(56 * KEPT))
CORNER = round(44 * KEPT)
GLASS = rounded(OUTER[0] - 2 * BORDER, OUTER[1] - 2 * BORDER, CORNER)[..., None] / 255


def touch(picture: Picture, taps: list[tuple[float, int, int]], at: float) -> None:
    for start, x, y in taps:
        since = (at - start + 0.12) / TOUCH
        if 0 <= since <= 1:
            over = picture.copy()
            place = (round(x * KEPT), round(y * KEPT))
            cv2.circle(over, place, round((20 + 16 * since) * KEPT), WHITE, -1, cv2.LINE_AA)
            cv2.circle(over, place, round((20 + 16 * since) * KEPT), INK, 5, cv2.LINE_AA)
            strength = 0.55 * (1 - ease(since))
            cv2.addWeighted(over, strength, picture, 1 - strength, 0, dst=picture)


def stage(back: Picture, screen: Picture, view: View) -> Picture:
    """The phone in front of the hills, as the camera sees it."""
    body = np.full((OUTER[1], OUTER[0], 3), DARK, np.uint8)
    inside = (slice(BORDER, OUTER[1] - BORDER), slice(BORDER, OUTER[0] - BORDER))
    body[inside] = screen
    for edge in (slice(0, CORNER), slice(-CORNER, None)):
        body[inside][edge] = (screen[edge] * GLASS[edge] + np.array(DARK) * (1 - GLASS[edge])).astype(np.uint8)
    size = view.scale / KEPT
    left = (WIDTH - OUTER[0] * size) / 2
    move = np.array([[size, 0, left], [0, size, -(view.top * KEPT + BORDER) * size]], np.float32)
    drawn = cv2.warpAffine(body, move, (WIDTH, STAGE), flags=cv2.INTER_LINEAR)
    mask = cv2.warpAffine(OUTLINE, move, (WIDTH, STAGE), flags=cv2.INTER_LINEAR)[..., None] / 255
    small = cv2.GaussianBlur(cv2.resize(mask, (WIDTH // 8, STAGE // 8), interpolation=cv2.INTER_AREA), (0, 0), 3)
    shadow = cv2.resize(small, (WIDTH, STAGE))[..., None] * 0.28
    behind = back[:STAGE] * (1 - shadow)
    return (drawn * mask + behind * (1 - mask)).astype(np.uint8)


def words(text: str) -> Picture:
    bar = np.full((BAR, WIDTH, 3), INK, np.uint8)
    return letters(bar, [(text, 60, WHITE, WIDTH // 2, BAR // 2 - 2, "mm")])


def between(a: View, b: View, share: float) -> View:
    share = ease(share)
    return View(a.top + (b.top - a.top) * share, a.scale + (b.scale - a.scale) * share)


def shots(line: Line, length: float, take: Take, back: Picture) -> Iterator[Picture]:
    """The pictures behind one sentence; the camera travels while it is said, and the last one stays."""
    frames = round(length * FPS)
    index, screen = 0, None
    for piece in line.pieces:
        for at, picture in take.pictures(*piece):
            if index == frames:
                return
            touch(picture, take.taps, at)
            screen = picture
            yield stage(back, screen, between(line.start, line.end, index / (frames * 0.8)))
            index += 1
    assert screen is not None
    for still in range(index, frames):
        yield stage(back, screen, between(line.start, line.end, still / (frames * 0.8)))


def lengths(scene: Scene, spoken: list[Path]) -> list[float]:
    wanted = []
    for index, (line, voice) in enumerate(zip(scene.lines, spoken, strict=True)):
        extra = CARD_ENDS[scene.card] if scene.card and index == len(spoken) - 1 else 0
        wanted.append(max(BEFORE + seconds(voice) + AFTER + extra, sum(end - start for start, end in line.pieces)))
    return [round(one * FPS) / FPS for one in wanted]


def scene_pictures(scene: Scene, times: list[float], takes: dict[str, Take], back: Picture) -> Iterator[tuple[Picture, Line]]:
    if scene.card:
        starts = [sum(times[:index]) for index in range(len(times))]
        for frame in range(round(sum(times) * FPS)):
            at = frame / FPS
            now = max(index for index, start in enumerate(starts) if start <= at + 1e-6)
            yield card(scene.card, back, at, starts), scene.lines[now]
        return
    for line, length in zip(scene.lines, times, strict=True):
        for picture in shots(line, length, takes[line.take], back):
            yield picture, line


def runs_on(before: Line, line: Line) -> bool:
    """Whether the picture simply goes on from one sentence to the next: the same card, or the same take and camera."""
    if not before.pieces or not line.pieces:
        return before.pieces == line.pieces
    return before.take == line.take and before.pieces[-1][1] == line.pieces[0][0] and before.end == line.start


def turn(old: Picture, empty: Picture, new: Picture, share: float) -> Picture:
    """One picture into the next with nothing in between, so that two texts are never seen at once."""
    if share < 0.5:
        return cv2.addWeighted(old, 1 - 2 * share, empty, 2 * share, 0)
    return cv2.addWeighted(empty, 2 - 2 * share, new, 2 * share - 1, 0)


def pictures(times: list[list[float]], takes: dict[str, Take]) -> Iterator[Picture]:
    """Every picture of the film, with the words of its sentence on the bar."""
    steps = round(TURN * FPS)
    no_words = words("")
    line, hills = FILM[0].lines[0], landscape(FILM[0].sky, WIDTH, STAGE)
    # The film opens on the hills and an empty bar.
    shown = old = old_hills = hills
    old_bar, bar = no_words, words(line.shown)
    stage_step = bar_step = 0
    for scene, each in zip(FILM, times, strict=True):
        before_hills, hills = hills, landscape(scene.sky, WIDTH, STAGE)
        for picture, now in scene_pictures(scene, each, takes, hills):
            if now is not line:
                if now is scene.lines[0] or not runs_on(line, now):
                    old, old_hills, stage_step = shown, before_hills if now is scene.lines[0] else hills, 0
                old_bar, bar, bar_step, line = bar, words(now.shown), 0, now
            shown = picture
            if stage_step < steps:
                share = (stage_step + 0.5) / steps
                shown = turn(old, cv2.addWeighted(old_hills, 1 - share, hills, share, 0), picture, share)
            below = turn(old_bar, no_words, bar, (bar_step + 0.5) / steps) if bar_step < steps else bar
            stage_step, bar_step = stage_step + 1, bar_step + 1
            yield np.vstack([shown, below])


def sound(spoken: list[tuple[float, Path]], length: float, out: Path) -> None:
    """Every sentence at its time over a quiet bed of music, brought to one loudness."""
    inputs: list[object] = []
    mixed = []
    for index, (at, voice) in enumerate(spoken):
        inputs += ["-i", voice]
        mixed.append(f"[{index}]aresample=48000,adelay={round(at * 1000)}:all=1[v{index}]")
    count = len(spoken)
    voices = "".join(f"[v{index}]" for index in range(count))
    graph = ";".join(mixed) + f";{voices}amix={count}:normalize=0,apad,atrim=0:{length}[said]"
    graph += f";[{count}]aresample=48000,volume=-21dB,afade=t=out:st={MUSIC_AGAIN}:d=5[one]"
    graph += f";[{count + 1}]aresample=48000,volume=-21dB,afade=t=in:d=5,adelay={MUSIC_AGAIN * 1000}:all=1[two]"
    graph += f";[one][two]amix=2:normalize=0,atrim=0:{length},afade=t=in:d=1.5,afade=t=out:st={length - 2.5}:d=2.5[bed]"
    graph += ";[said][bed]amix=2:normalize=0"
    mix = out.with_suffix(".mix.wav")
    ffmpeg(*inputs, "-i", MUSIC, "-i", MUSIC, "-filter_complex", graph, "-ar", 48000, "-ac", 2, mix)
    heard = json.loads(re.findall(r"\{[^{}]*\}", ffmpeg("-i", mix, "-af", f"{LOUDNESS}:print_format=json", "-f", "null", "-"))[-1])
    measured = ":".join(f"measured_{key}={heard[name]}" for key, name in (("I", "input_i"), ("TP", "input_tp"), ("LRA", "input_lra")))
    even = f"{LOUDNESS}:{measured}:measured_thresh={heard['input_thresh']}:offset={heard['target_offset']}:linear=true"
    ffmpeg("-i", mix, "-af", even, "-ar", 48000, out)


def chapters(starts: list[float], length: float) -> str:
    marks = [";FFMETADATA1", "title=Evergreen: workouts that fit your real week"]
    for scene, start, end in zip(FILM, starts, [*starts[1:], length], strict=True):
        marks += ["[CHAPTER]", "TIMEBASE=1/1000", f"START={round(start * 1000)}", f"END={round(end * 1000)}", f"title={scene.chapter}"]
    return "\n".join(marks) + "\n"


def main() -> None:
    folder, film = Path(sys.argv[1]), Path(sys.argv[2])
    work = folder / "film"
    work.mkdir(exist_ok=True)
    voices = [[say(line.says, work) for line in scene.lines] for scene in FILM]
    times = [lengths(scene, spoken) for scene, spoken in zip(FILM, voices, strict=True)]
    takes = {name: Take(folder, name, work) for name in {line.take for scene in FILM for line in scene.lines if line.take}}

    spoken, starts, at = [], [], 0.0
    for scene, files, each in zip(FILM, voices, times, strict=True):
        starts.append(at)
        for line, file, length in zip(scene.lines, files, each, strict=True):
            spoken.append((at + BEFORE, file))
            print(f"{int(at // 60)}:{at % 60:04.1f}  {line.shown}")
            at += length
    sound(spoken, at, work / "sound.wav")
    (work / "chapters.txt").write_text(chapters(starts, at))

    ask = ["ffmpeg", "-y", "-v", "error", "-nostdin"]
    ask += ["-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{WIDTH}x{HEIGHT}", "-r", str(FPS), "-i", "-"]
    ask += ["-i", str(work / "sound.wav"), "-i", str(work / "chapters.txt"), "-map", "0:v", "-map", "1:a", "-map_metadata", "2"]
    # Small enough for GitHub to show (verify-media.sh), with the letters as sharp as they are drawn.
    ask += ["-c:v", "libx264", "-preset", "veryslow", "-crf", "23", "-tune", "animation", "-pix_fmt", "yuv420p"]
    ask += ["-c:a", "aac", "-b:a", "160k", "-movflags", "+faststart", "-t", str(at), str(film)]
    with subprocess.Popen(ask, stdin=subprocess.PIPE) as writing:
        assert writing.stdin
        for picture in pictures(times, takes):
            writing.stdin.write(picture.tobytes())
        writing.stdin.close()
    if writing.returncode:
        raise SystemExit("ffmpeg could not write the film")
    print(f"{at:.1f} seconds: {film}")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    assert set(SKIES) >= {scene.sky for scene in FILM}
    main()
