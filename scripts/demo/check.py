# /// script
# requires-python = ">=3.12"
# dependencies = ["playwright==1.66.1"]
# ///
"""Uses the live demo (docs/) as a visitor would, in a headless browser of its own.

uv run --locked scripts/demo/check.py install chromium   once: Playwright's browser
uv run --locked scripts/demo/check.py                    the check; exits 3 without that browser
"""

import re
import subprocess
import sys
import threading
from concurrent.futures import ThreadPoolExecutor
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

from playwright.sync_api import Browser, Error, Page, expect, sync_playwright

DOCS = Path(__file__).parents[2] / "docs"
CLASH = "A meeting lands on your run tomorrow. Move it to 7:45 AM?"
DATE = re.compile(r"\b(20\d\d|Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)\b")
NO_BROWSER = 3
SIZES = {"desk": (1280, 800), "phone": (390, 844), "short phone": (360, 640), "small phone": (320, 568)}
# Linux and some phones have wider letters than a Mac. Verdana is on a Mac, DejaVu Sans on the Linux of CI.
WIDE = "* { font-family: Verdana, 'DejaVu Sans', sans-serif !important; }"
# What must be on screen without scrolling as each step opens.
ANSWERS = [
    ["Move", "Keep it", "Pick another time"],
    ["Move", "Indoors", "Keep"],
    ["Send"],
    ["Add to plan", "Not now", "Why"],
    ["Done"],
    ["Start today’s workout"],
]
# Every label of the day's line and every button in the phone: none of it lies under something else.
HIDDEN_LABELS = """() => {
  const labels = [...document.querySelectorAll('.piece span'), ...document.querySelectorAll('#screen .under button, #screen .bar button')];
  const page = document.querySelector('#screen .page').getBoundingClientRect();
  return labels.filter((label) => {
    if (label.closest('[inert]') || !label.checkVisibility({ opacityProperty: true })) return false;
    const text = document.createRange();
    text.selectNodeContents(label);
    const { left, right, top, bottom } = text.getBoundingClientRect();
    if (label.closest('.page') && (bottom > page.bottom || top < page.top)) return false;
    const across = [left + 1, (left + right) / 2, right - 1];
    const own = (x, y) => {
      const seen = document.elementFromPoint(x, y);
      return seen && (label.contains(seen) || seen.contains(label)) && seen.closest('.piece, button') === label.closest('.piece, button');
    };
    const down = [top + 4, (top + bottom) / 2, bottom - 4];
    return label.scrollWidth > label.clientWidth + 1 || !down.every((y) => across.every((x) => own(x, y)));
  }).map((label) => label.textContent);
}"""

# The words in the week's picture that are wider than their block, measured by the letters themselves.
CUT_WORDS = """() => [...document.querySelectorAll('#screen .days .block')].flatMap((block) => {
  const { left, right } = block.getBoundingClientRect();
  const texts = [block, ...block.querySelectorAll('*')].flatMap((element) => [...element.childNodes]).filter((node) => node.nodeType === 3);
  return texts.filter((node) => {
    const text = document.createRange();
    text.selectNodeContents(node);
    const seen = text.getBoundingClientRect();
    return seen.left < left || seen.right > right;
  }).map((node) => node.data);
})"""


class Files(SimpleHTTPRequestHandler):
    def log_message(self, format: str, *args: object) -> None:
        """Says nothing about each request."""


class Server(ThreadingHTTPServer):
    request_queue_size = 128


def button(page: Page, name: str) -> None:
    page.locator("#screen").get_by_role("button", name=name, exact=True).first.click()


def headline(page: Page, text: str | re.Pattern[str]) -> None:
    expect(page.locator("#screen .scene h2")).to_contain_text(text)


def settle(page: Page) -> None:
    """Waits for the day's line to stop moving."""
    page.evaluate(
        "Promise.all([...document.querySelectorAll('.piece')].flatMap((one) => one.getAnimations().map((move) => move.finished)))"
    )


def meeting(page: Page) -> None:
    expect(page.locator("#screen .scene h2")).to_have_text(CLASH, timeout=3000)
    button(page, "Move")
    headline(page, "Saved your workout")
    expect(page.locator("#screen .scene strong")).to_contain_text("7:45")
    button(page, "Undo")
    headline(page, "Run tomorrow at 7:00 AM")
    page.get_by_role("button", name="Play again").click()
    headline(page, CLASH)
    button(page, "Keep it")
    headline(page, "Run tomorrow at 7:00 AM")


def rain(page: Page) -> None:
    headline(page, "Rain at 7 tomorrow.")
    button(page, "Indoors")
    expect(page.get_by_role("list", name="Gyms nearby").get_by_role("listitem")).to_have_count(3)
    button(page, "Move")
    headline(page, "Saved your workout")
    expect(page.locator("#screen .scene strong")).to_contain_text("1:00 PM")


def ask(page: Page) -> None:
    page.get_by_role("button", name="Find me 45 minutes to run tonight").click()
    button(page, "Confirm")
    expect(page.locator(".how")).to_contain_text("Sonnet")
    page.get_by_role("button", name="Why Friday at 7 AM?").click()
    button(page, "Done")
    field = page.get_by_label("Ask Evergreen")
    field.fill("Move Friday's run to 6 pm")
    field.press("Enter")
    button(page, "Confirm")
    expect(page.locator(".how")).to_contain_text("word matching")
    expect(page.get_by_role("list", name="On your plan")).to_contain_text("6:00 PM")


def week(page: Page) -> None:
    button(page, "Why")
    expect(page.get_by_role("dialog", name="Why this")).to_contain_text("Not true for me")
    page.keyboard.press("Escape")
    expect(page.get_by_role("dialog")).to_have_count(0)
    button(page, "Not now")
    expect(page.locator(".note")).to_contain_text("I won’t plan around")
    button(page, "Undo")
    button(page, "Add to plan")
    expect(page.locator(".added")).to_be_visible()


def memory(page: Page) -> None:
    sheet = page.get_by_role("dialog", name="What I remember")
    sheet.get_by_role("button", name="Sunday. Stop using this day").click()
    expect(sheet).to_contain_text("Stopped")
    days = sheet.get_by_label("Day to forget").get_by_role("option")
    kept = days.count()
    sheet.get_by_label("Day to forget").select_option(label="Last Monday")
    button(page, "Forget a day")
    expect(page.get_by_role("alertdialog", name="Forget last Monday?")).to_be_visible()
    button(page, "Keep")
    expect(days).to_have_count(kept)
    sheet.get_by_label("Day to forget").select_option(label="Last Monday")
    button(page, "Forget a day")
    button(page, "Forget")
    expect(days).to_have_count(kept - 1)
    button(page, "Forget everything")
    button(page, "Forget")
    expect(sheet).to_contain_text("Everything is forgotten and stays off.")
    button(page, "Remember again")
    expect(sheet).to_contain_text("You usually run at 7 AM.")


def home(page: Page) -> None:
    headline = page.locator("[data-id=headline]").first
    todays = headline.inner_text()
    button(page, "Start today’s workout")
    dialog = page.get_by_role("dialog", name="Today’s workout")
    expect(dialog.locator(".picture")).to_have_js_property("complete", True)
    finish = dialog.get_by_role("button", name="Finish")
    done = dialog.get_by_role("button", name="Done with this set")
    skip = dialog.get_by_role("button", name="Skip rest")
    while not finish.is_visible():
        done.click()
        expect(skip.or_(done).or_(finish).first).to_be_visible()
        if skip.is_visible():
            skip.click()
    finish.click()
    expect(page.locator("#screen .done")).to_be_visible()
    # Done for today: neither the headline nor the week's picture offers today's strength again.
    expect(headline).not_to_have_text(todays)
    expect(page.locator("#screen .days li.today .block")).to_have_count(0)
    # The page fits the words as it draws them, so look after it has drawn.
    page.evaluate("() => new Promise((drawn) => requestAnimationFrame(() => requestAnimationFrame(drawn)))")
    cut = page.evaluate(CUT_WORDS)
    assert not cut, f"cut off in the week's picture: {cut}"


STEPS = [meeting, rain, ask, week, memory, home]


def visit(browser: Browser, address: str, size: tuple[int, int], css: str = "") -> list[str]:
    """Goes through every step at one window size and gives what went wrong on the way."""
    context = browser.new_context(viewport={"width": size[0], "height": size[1]})
    page = context.new_page()
    page.set_default_timeout(15_000)
    wrong: list[str] = []
    page.on("console", lambda message: wrong.append(message.text) if message.type in ("error", "warning") else None)
    page.on("pageerror", lambda error: wrong.append(str(error)))
    page.on("requestfailed", lambda request: wrong.append(f"failed: {request.url}"))
    page.on("request", lambda request: None if request.url.startswith(address) else wrong.append(f"went outside: {request.url}"))
    if css:
        styles = (DOCS / "demo/styles.css").read_text()
        page.route("**/styles.css*", lambda route: route.fulfill(content_type="text/css", body=f"{styles}\n{css}"))
    page.goto(address)
    page.wait_for_url("**/demo/")
    for index, step in enumerate(STEPS):
        if index:
            page.locator(".next").click()
        if index == 0:
            expect(page.locator("#screen .scene h2")).to_have_text(CLASH, timeout=3000)
            expect(page.locator(".is-free")).to_be_visible()
        settle(page)
        for answer in ANSWERS[index]:
            expect(page.locator("#screen").get_by_role("button", name=answer, exact=True).first).to_be_in_viewport(ratio=0.99)
        if hidden := page.evaluate(HIDDEN_LABELS):
            wrong.append(f"{step.__name__}: covered or cut off: {', '.join(hidden)}")
        step(page)
        if date := DATE.search(page.locator("body").inner_text()):
            wrong.append(f"{step.__name__}: shows a date, {date[0]}")
        wider = page.evaluate("[...document.querySelectorAll('html, .page, .sheet-page')].some((e) => e.scrollWidth > e.clientWidth)")
        if wider:
            wrong.append(f"{step.__name__}: wider than its place")
    steps(page)
    context.close()
    return wrong


def steps(page: Page) -> None:
    """The browser's Back and a reload keep the step; Escape closes a sheet wherever the focus is."""
    title = page.locator("#title")
    last = title.inner_text()
    page.go_back()
    expect(title).not_to_have_text(last)
    before = title.inner_text()
    page.reload()
    expect(title).to_have_text(before)
    expect(page.get_by_role("dialog", name="What I remember")).to_be_visible()
    page.locator(".next").focus()
    page.keyboard.press("Escape")
    expect(page.get_by_role("dialog")).to_have_count(0)


def visit_alone(address: str, size: tuple[int, int], css: str) -> list[str]:
    """One visit in a browser of its own, so that several can run at once."""
    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(headless=True)
        try:
            return visit(browser, address, size, css)
        except (AssertionError, Error) as error:
            return [f"{size[0]}x{size[1]}, {error}"]
        finally:
            browser.close()


def main() -> int:
    if len(sys.argv) > 1:
        return subprocess.run([sys.executable, "-m", "playwright", *sys.argv[1:]], check=False).returncode
    server = Server(("127.0.0.1", 0), partial(Files, directory=DOCS))
    threading.Thread(target=server.serve_forever, daemon=True).start()
    address = f"http://127.0.0.1:{server.server_port}/"
    visits = [(name, size, "") for name, size in SIZES.items()]
    visits += [(f"{name}, wide letters", SIZES[name], WIDE) for name in ("desk", "short phone")]
    try:
        with ThreadPoolExecutor(max_workers=3) as pool:
            results = list(pool.map(lambda one: visit_alone(address, one[1], one[2]), visits))
    except Error as error:
        if "Executable doesn't exist" not in error.message:
            raise
        print("Playwright's browser is not installed")
        return NO_BROWSER
    for (name, _, _), wrong in zip(visits, results, strict=True):
        print(f"{name}: {'; '.join(wrong) or f'{len(STEPS)} steps work'}")
    return 1 if any(results) else 0


if __name__ == "__main__":
    sys.exit(main())
