"""What the walkthrough film says and shows, scene by scene; render.py draws it. The words are in docs/demo-script.md too."""

import re
from dataclasses import dataclass


@dataclass(frozen=True)
class View:
    """What the camera sees of the phone: the point at the top of the picture, and pixels to a point."""

    top: float
    scale: float


TOP = View(30, 1.9)


@dataclass(frozen=True)
class Line:
    """One sentence, and what is on screen while it is said."""

    says: str
    take: str = ""
    # Seconds of the take, one after the other; the last picture stays when the sentence is longer.
    pieces: tuple[tuple[float, float], ...] = ()
    start: View = TOP
    end: View = TOP
    # The words on the bar, where they are not the sentence itself.
    caption: str = ""

    @property
    def shown(self) -> str:
        return self.caption or re.sub(r"\[\w+\] ", "", self.says)


@dataclass(frozen=True)
class Scene:
    chapter: str
    sky: str
    lines: tuple[Line, ...]
    card: str = ""


FILM = (
    Scene(
        "A meeting takes the run’s time",
        "morning",
        (
            Line("[warmly] Maya runs at seven.", caption="Maya runs at 7."),
            Line("Then work puts a meeting on it."),
            Line("Evergreen finds the run a new time."),
        ),
        card="need",
    ),
    Scene(
        "The next run, and why",
        "morning",
        (
            Line("It knows her routine, and suggests the next run.", "testMeeting", ((10.6, 15.4),), View(-14, 1.35), TOP),
            Line("Ask why, and it tells you.", "testMeeting", ((15.4, 18.4),), TOP, View(385, 2.0)),
            Line("She usually runs then, and the morning is free.", "testMeeting", ((18.4, 22.0),), View(385, 2.0), View(410, 2.1)),
            Line("One tap, and it’s on the plan.", "testMeeting", ((27.6, 28.95), (29.25, 32.95)), TOP, View(170, 1.9)),
        ),
    ),
    Scene(
        "The meeting lands, and the run moves",
        "morning",
        (
            Line("Then the meeting lands.", "testMeeting", ((34.6, 37.4),), View(20, 1.7), TOP),
            Line("It has already found the next free time.", "testMeeting", ((37.4, 41.2),), TOP, View(95, 1.9)),
            Line(
                "Say yes, and the run moves to seven forty-five.",
                "testMeeting",
                ((41.2, 47.2),),
                View(95, 1.9),
                View(190, 1.9),
                caption="Say yes, and the run moves to 7:45.",
            ),
            Line("The rest of her week stays as it was.", "testMeeting", ((47.2, 49.6),), View(190, 1.9), View(215, 2.05)),
            Line("Changed your mind? Undo.", "testMeeting", ((49.6, 53.6),), View(215, 2.05), View(340, 1.9)),
        ),
    ),
    Scene(
        "Rain",
        "rain",
        (
            Line("Rain tomorrow? It finds a dry hour.", "testRain", ((11.2, 16.0),), View(20, 1.8), TOP),
            Line("Or a gym nearby.", "testIndoors", ((9.7, 12.7),), TOP, View(170, 2.0)),
        ),
    ),
    Scene(
        "Ask in a sentence",
        "evening",
        (
            Line("Or just ask.", "testAsk", ((11.5, 16.2),), View(380, 2.0), View(400, 2.1)),
            Line("Nothing changes until you confirm.", "testAsk", ((17.4, 19.6), (25.0, 28.0)), TOP, View(190, 1.9)),
        ),
    ),
    Scene(
        "A day at home",
        "noon",
        (
            Line("At home, it takes you through the workout.", "testHome", ((11.2, 17.0),), View(380, 1.9), View(40, 1.7)),
            Line("One set at a time. It even counts your rest.", "testHome", ((22.0, 26.8),), View(330, 1.9), View(170, 2.0)),
        ),
    ),
    Scene(
        "What it remembers",
        "morning",
        (
            Line("See what it remembers.", "testMemory", ((10.6, 13.4),), View(20, 1.7), View(45, 1.9)),
            Line("Tap a day, and it stops planning around it.", "testMemory", ((13.4, 17.6),), View(45, 1.9), View(60, 2.0)),
            Line("Or tell it to forget everything.", "testMemory", ((26.8, 28.4), (32.2, 33.25), (34.25, 35.6)), View(20, 1.8), TOP),
        ),
    ),
    Scene(
        "Thirty test weeks",
        "noon",
        (
            Line("We gave it thirty test weeks.", caption="We gave it 30 test weeks."),
            Line("Every plan passed every check."),
        ),
        card="number",
    ),
    Scene(
        "Try it",
        "morning",
        (Line("Try it yourself, in your browser."),),
        card="end",
    ),
)
