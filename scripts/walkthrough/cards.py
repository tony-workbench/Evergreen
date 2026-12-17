"""The film's own pictures: the hills behind the phone, and the cards at the start, before the end and at the end."""

from pathlib import Path

import cv2
import numpy as np
from numpy.typing import NDArray
from PIL import Image, ImageDraw, ImageFont

type Picture = NDArray[np.uint8]
type Colour = tuple[int, int, int]

REPO = Path(__file__).parents[2]
# The app's colours (app/Evergreen/Design/Theme.swift and Sky.swift).
INK: Colour = (26, 34, 56)
MUTED: Colour = (86, 94, 117)
WHITE: Colour = (255, 255, 255)
PAPER: Colour = (238, 243, 247)
DARK: Colour = (16, 19, 31)
PLANNED: Colour = (168, 68, 111)
MEETING: Colour = (86, 94, 117)
DONE: Colour = (92, 171, 130)
LEFT: Colour = (225, 229, 237)
# Sky, three bands and three hills, top to bottom.
SKIES = {
    "morning": ("bfe3f5", "ddeceb", "ffe0b5", "ffc48f", "afbce0", "8593c6", "4f5d98"),
    "noon": ("a5daf4", "bce4f7", "d2edfa", "e6f5fc", "f8e2a6", "efc76f", "94631a"),
    "evening": ("cdbdeb", "edbbd0", "ffc1a1", "ffa678", "b79cd2", "8c6ab0", "5a3f84"),
    "rain": ("b3c6d7", "c0d1df", "cddbe6", "dae5ed", "a3b2c6", "788aa2", "4a5a72"),
}
# How high each band and hill is at the left, twice in the middle and at the right.
EDGES = (
    (0.62, 0.74, 0.52, 0.62),
    (0.46, 0.58, 0.36, 0.46),
    (0.30, 0.42, 0.20, 0.30),
    (0.22, 0.40, 0.12, 0.30),
    (0.12, 0.31, 0.08, 0.20),
    (0.10, 0.00, 0.16, 0.09),
)
LETTERS = "/System/Library/Fonts/SFNSRounded.ttf"
ADDRESS = "tony-workbench.github.io/Evergreen"
REPOSITORY = "github.com/tony-workbench/Evergreen"


def colour(code: str) -> Colour:
    return (int(code[0:2], 16), int(code[2:4], 16), int(code[4:6], 16))


def landscape(sky: str, width: int, height: int) -> Picture:
    first, *rest = SKIES[sky]
    picture = np.full((height, width, 3), colour(first), np.uint8)
    along = np.linspace(0, 1, 200)
    for code, (a, b, c, d) in zip(rest, EDGES, strict=True):
        edge = a * (1 - along) ** 3 + 3 * b * along * (1 - along) ** 2 + 3 * c * along**2 * (1 - along) + d * along**3
        points = np.column_stack([along * width, height * (1 - edge)])
        outline = np.vstack([points, [[width, height], [0, height]]]).astype(np.int32)
        cv2.fillPoly(picture, [outline], colour(code), cv2.LINE_AA)
    return picture


def font(size: int) -> ImageFont.FreeTypeFont:
    made = ImageFont.truetype(LETTERS, size)
    made.set_variation_by_name("Bold")
    return made


def letters(picture: Picture, lines: list[tuple[str, int, Colour, float, float, str]]) -> Picture:
    """Writes lines of (text, size, colour, x, y, anchor) on a picture."""
    image = Image.fromarray(picture)
    pen = ImageDraw.Draw(image)
    for text, size, ink, x, y, anchor in lines:
        pen.text((x, y), text, fill=ink, font=font(size), anchor=anchor)
    return np.asarray(image).copy()


def ease(share: float) -> float:
    share = min(1.0, max(0.0, share))
    return 1 - (1 - share) ** 3


def box(pen: ImageDraw.ImageDraw, place: tuple[float, float, float, float], ink: Colour, text: str) -> None:
    pen.rounded_rectangle(place, 26, fill=ink)
    pen.text(((place[0] + place[2]) / 2, (place[1] + place[3]) / 2), text, fill=WHITE, font=font(52), anchor="mm")


def need(back: Picture, at: float, starts: list[float]) -> Picture:
    """One morning as a line: the run, the meeting that drops on it, and the run beside it."""
    image = Image.fromarray(back)
    pen = ImageDraw.Draw(image)
    left, right, top, bottom = 210, 1710, 290, 640
    hour = (right - left) / 4
    pen.text((left, top - 84), "Thursday", fill=INK, font=font(64), anchor="ls")
    pen.rounded_rectangle((left, top, right, bottom), 40, fill=WHITE)
    for index, name in enumerate(["6 AM", "7", "8", "9", "10"]):
        pen.text((left + index * hour, bottom + 62), name, fill=INK, font=font(46), anchor="mm")
    lands = ease((at - starts[1] - 0.5) / 0.5)
    moved = ease((at - starts[2] - 0.7) / 0.9)
    x = left + hour * (1 + 0.75 * moved)
    shown = ease((at - 0.2) / 0.5)
    if lands > 0:
        # It comes out from under the panel's upper edge, so it never covers the day's name.
        above = image.crop((0, 0, image.width, top))
        y = top - 176 + 200 * lands
        box(pen, (left + hour * 0.75, y, left + hour * 1.75 - 6, y + 176), MEETING, "Meeting")
        image.paste(above, (0, 0))
    run = top + 176 + 60 * (1 - shown)
    box(pen, (x, run, x + hour * 2 / 3, run + 150), PLANNED, "Run")
    return np.asarray(image).copy()


def number(back: Picture, at: float, starts: list[float]) -> Picture:
    """Thirty weeks, filled in one after the other."""
    image = Image.fromarray(back)
    pen = ImageDraw.Draw(image)
    pen.rounded_rectangle((330, 100, 1590, 830), 48, fill=WHITE)
    done = min(30, max(0, int((at - 0.4) / (starts[1] + 0.9) * 30)))
    pen.text((960, 230), f"{done} of 30", fill=INK, font=font(150), anchor="mm")
    pen.text((960, 352), "test weeks pass every check", fill=MUTED, font=font(48), anchor="mm")
    for index in range(30):
        x, y = 465 + (index % 10) * 110, 480 + (index // 10) * 110
        pen.ellipse((x - 38, y - 38, x + 38, y + 38), fill=DONE if index < done else LEFT)
        if index < done:
            pen.line([(x - 16, y + 1), (x - 4, y + 14), (x + 18, y - 13)], fill=WHITE, width=9, joint="curve")
    return np.asarray(image).copy()


def end(back: Picture, at: float) -> Picture:
    image = Image.fromarray(back)
    pen = ImageDraw.Draw(image)
    pen.rounded_rectangle((330, 100, 1590, 830), 48, fill=WHITE)
    icon = Image.open(REPO / "app/Evergreen/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png").convert("RGB").resize((200, 200))
    mask = Image.new("L", (800, 800))
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, 799, 799), 180, fill=255)
    rise = round(30 * (1 - ease(at / 0.6)))
    image.paste(icon, (860, 160 + rise), mask.resize((200, 200)))
    pen.text((960, 436), "Evergreen", fill=INK, font=font(110), anchor="mm")
    pen.text((960, 582), ADDRESS, fill=INK, font=font(60), anchor="mm")
    pen.text((960, 700), REPOSITORY, fill=MUTED, font=font(46), anchor="mm")
    return np.asarray(image).copy()


def card(name: str, back: Picture, at: float, starts: list[float]) -> Picture:
    if name == "need":
        return need(back, at, starts)
    return number(back, at, starts) if name == "number" else end(back, at)
