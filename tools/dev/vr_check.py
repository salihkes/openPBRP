"""Drives the exported VR check page in Chrome and checks what the game says on its console."""
import argparse
import functools
import http.server
import math
import re
import sys
import threading
import time
from pathlib import Path

from playwright.sync_api import sync_playwright

OUT = Path(__file__).resolve().parents[2] / "output" / "xr"
# The headers the game's own server sends, so the page runs under the same policy.
HEADERS = {
    "X-Content-Type-Options": "nosniff",
    "Cross-Origin-Opener-Policy": "same-origin",
    "Cross-Origin-Resource-Policy": "same-origin",
    "Permissions-Policy": "xr-spatial-tracking=(self), camera=(), microphone=(), geolocation=()",
    "Content-Security-Policy": (
        "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; connect-src 'self'; "
        "img-src 'self' data: blob:; worker-src 'self' blob:; style-src 'self' 'unsafe-inline'; "
        "frame-ancestors 'none'; base-uri 'none'; form-action 'self'"
    ),
}
SIZE = {"width": 1152, "height": 720}
GPU_ARGS = ["--use-angle=metal", "--enable-gpu", "--ignore-gpu-blocklist"]
ENTER_BUTTON = (576, 70)
LEAVE_BUTTON = (820, 70)
# Where the emulated right hand is held, in metres from the middle of the play space's floor.
HAND = (0.2, 1.3, -0.3)
# Every line the page prints for this tool starts with this.
TAG = "XRCHECK "
START_SECONDS = 120
SNAP_DEGREES = 30.0
LOOK_DOWN = -0.5
# Installs the emulated headset and lets a test hold back the browser's answer to a session.
EMULATE = """
window.xrDevice = new IWER.XRDevice(IWER.metaQuest3);
window.xrDevice.installRuntime({forceInstall: true});
window.xrDelay = 0;
(function () {
  const request = navigator.xr.requestSession.bind(navigator.xr);
  navigator.xr.requestSession = (mode, init) => new Promise(
    (resolve) => setTimeout(resolve, window.xrDelay)).then(() => request(mode, init));
}());
"""
PULSES = "window.xrHaptics ? window.xrHaptics.pulses : -1"
# Each controller button of the emulator with the name the page reports it under.
BUTTONS = [("right", "a-button", "a"), ("right", "b-button", "b"), ("left", "x-button", "x"),
           ("left", "squeeze", "lgrip"), ("left", "thumbstick", "lclick")]


class Handler(http.server.SimpleHTTPRequestHandler):
    """Serves the export with the game server's headers."""

    def end_headers(self):
        for name, value in HEADERS.items():
            self.send_header(name, value)
        super().end_headers()

    def log_message(self, *args):
        pass


def serve(folder):
    handler = functools.partial(Handler, directory=folder)
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return "http://localhost:%d/index.html" % server.server_address[1]


def unit(vector):
    length = math.sqrt(sum(v * v for v in vector))
    return [v / length for v in vector]


def look(source, target):
    """The quaternion (x, y, z, w) that turns -Z at source toward target, keeping Y up."""
    back = unit([s - t for s, t in zip(source, target, strict=True)])
    right = unit([back[2], 0.0, -back[0]])
    up = [back[1] * right[2] - back[2] * right[1], back[2] * right[0] - back[0] * right[2],
          back[0] * right[1] - back[1] * right[0]]
    w = math.sqrt(max(0.0, 1.0 + right[0] + up[1] + back[2])) / 2.0
    return ((up[2] - back[1]) / (4 * w), (back[0] - right[2]) / (4 * w),
            (right[1] - up[0]) / (4 * w), w)


def heading(gaze):
    return math.degrees(math.atan2(gaze[0], gaze[1]))


class Run:
    """One visit to the page: its console, its checks and the emulated headset's controls."""

    def __init__(self, page):
        self.page = page
        self.lines = []
        self.errors = []
        self.checks = 0
        self.failures = 0
        page.on("console", lambda message: self.lines.append(message.text))
        page.on("pageerror", lambda error: self.errors.append(str(error)))

    def check(self, passed, what):
        self.checks += 1
        if not passed:
            self.failures += 1
            print("FAILED:", what)

    def wait(self, milliseconds=700):
        self.page.wait_for_timeout(milliseconds)

    def count(self, text):
        return sum(TAG + text in line for line in self.lines)

    def last(self, text):
        return [line for line in self.lines if TAG + text in line][-1]

    def said(self, text, seconds=30):
        end = time.time() + seconds
        while time.time() < end and self.count(text) == 0:
            self.wait(200)
        return self.count(text) > 0

    def frame(self, key):
        """The newest value the page reported under key, after giving it time to report."""
        self.wait()
        pattern = r" %s=(\([^)]*\)|'[^']*'|\[[^\]]*\]|\S+)" % key
        for line in reversed(self.lines):
            found = re.search(pattern, line) if TAG + "frame" in line else None
            if found:
                return found.group(1)
        return ""

    def numbers(self, key):
        return [float(v) for v in re.findall(r"-?\d+\.?\d*", self.frame(key))]

    def target(self, name):
        pattern = TAG + "target %s=([-\\d.e]+),([-\\d.e]+),([-\\d.e]+)" % re.escape(name)
        for line in reversed(self.lines):
            found = re.search(pattern, line)
            if found:
                return tuple(float(v) for v in found.groups())
        raise RuntimeError("the page never reported where %s is" % name)

    def js(self, code):
        return self.page.evaluate(code)

    def press_page(self, at):
        self.page.mouse.click(*at)

    def aim(self, name):
        turn = look(HAND, self.target(name))
        self.js("xrDevice.controllers.right.position.set(%f, %f, %f);"
                "xrDevice.controllers.right.quaternion.set(%f, %f, %f, %f);" % (*HAND, *turn))
        self.wait(400)

    def button(self, hand, name, value):
        self.js("xrDevice.controllers['%s'].updateButtonValue('%s', %f)" % (hand, name, value))
        self.wait(300)

    def tap(self, hand, name):
        self.button(hand, name, 1.0)
        self.button(hand, name, 0.0)

    def click(self, name):
        self.aim(name)
        self.tap("right", "trigger")

    def stick(self, hand, x, y):
        self.js("xrDevice.controllers['%s'].updateAxes('thumbstick', %f, %f)" % (hand, x, y))

    def nod(self, pitch):
        half = pitch / 2
        self.js("xrDevice.quaternion.set(%f, 0, 0, %f)" % (math.sin(half), math.cos(half)))
        self.wait(1200)

    def shot(self, name):
        self.page.screenshot(path=str(OUT / (name + ".png")))


def without_a_headset(run):
    run.check(run.said("interface_found=true", 5), "the web build finds the WebXR interface")
    run.check(run.count("settled available=false") == 1,
              "a desktop browser with no headset reports immersive VR as unsupported")
    run.press_page(ENTER_BUTTON)
    run.check(run.said("failed=This browser cannot show virtual reality.", 10),
              "entering anyway fails in plain words")
    run.shot("web_desktop")


def cancels_a_pending_session(run):
    run.js("window.xrDelay = 2000")
    run.press_page(ENTER_BUTTON)
    run.wait(300)
    run.press_page(LEAVE_BUTTON)
    run.wait(3500)
    run.check(run.count("entered") == 0, "leaving while the browser still decides never enters")
    run.check(run.js("!xrDevice.activeSession"), "and the late session is ended at once")
    run.js("window.xrDelay = 0")


def enters(run):
    run.press_page(ENTER_BUTTON)
    run.check(run.said("entered"), "a click on Enter VR starts an immersive session")
    run.wait(2500)
    entered = run.last("entered")
    space = entered.split("reference_space=")[1].split(" ")[0]
    run.check("use_xr=true" in entered and "quality=0" in entered,
              "drawn for the headset at low quality")
    run.check(space in ("bounded-floor", "local-floor"), "in a floor-level space: " + space)
    run.check("interface_parent=SubViewport" in entered, "with the interface on the panel")
    run.check([run.frame(key) for key in ("left", "right", "grip_pose")] == ["true"] * 3,
              "both controllers and the grip pose are tracked")
    run.check(run.frame("views") == "2", "two eyes are drawn")
    run.shot("web_vr_one_eye")
    run.js("xrDevice.stereoEnabled = true")
    run.wait(1500)
    run.shot("web_vr_two_eyes")
    run.js("xrDevice.stereoEnabled = false")


def clicks_and_walks(run):
    pulses = run.js(PULSES)
    run.click("wave")
    run.check(run.frame("presses") == "1", "the laser and trigger press a button on the panel")
    run.check(run.js(PULSES) == pulses + 1, "and the click reaches the page's haptics hook")
    start = run.numbers("feet")
    run.stick("left", 0.0, -1.0)
    run.wait(1500)
    run.check(run.frame("left_stick") == "(0.0, 1.0)", "a stick pushed up reads as forward")
    run.stick("left", 0.0, 0.0)
    run.check(run.numbers("feet")[1] > start[1] + 2.0, "and walks the player where the head looks")


def turns_and_presses(run):
    before = heading(run.numbers("gaze"))
    run.stick("right", 1.0, 0.0)
    run.wait(600)
    run.stick("right", 0.0, 0.0)
    turned = heading(run.numbers("gaze")) - before
    run.check(abs(turned - SNAP_DEGREES) < 1.5,
              "the right stick snaps the view 30 degrees right: %.1f" % turned)
    for hand, name, key in BUTTONS:
        run.button(hand, name, 1.0)
        run.check(run.frame(key) == "true", "%s %s arrives under Godot's name" % (hand, name))
        run.button(hand, name, 0.0)
    run.tap("left", "y-button")
    run.check(run.frame("panel") == "false", "Y hides the panel")
    run.tap("left", "y-button")
    run.check(run.frame("panel") == "true", "and shows it again")


def types(run):
    run.click("chat")
    run.check(run.frame("keyboard") == "true", "the trigger on the chat line brings the keyboard")
    run.nod(LOOK_DOWN)
    run.click("key_h")
    run.click("key_i")
    run.shot("web_vr_keyboard")
    run.click("key_TR")
    run.wait(1200)
    run.click("key_ş")
    run.check(run.frame("chat") == "'hiş'", "the laser types in both layouts: " + run.frame("chat"))
    run.click("key_Enter")
    run.check(run.frame("said") == '["hiş"]', "and Enter sends the line")
    run.nod(0.0)


def leaves_and_returns(run):
    quality = run.last("settled").split("quality=")[1]
    run.click("leave")
    run.check(run.said("exited", 10), "a button on the panel leaves VR")
    exited = run.last("exited")
    run.check("use_xr=false" in exited and "quality=%s " % quality in exited,
              "the window and the quality setting are given back")
    run.check("interface_parent=CanvasLayer" in exited, "and the interface returns to the page")
    run.wait(1500)
    run.shot("web_after_leaving")
    run.press_page(ENTER_BUTTON)
    run.wait(3000)
    run.check(run.count("entered") == 2, "VR can be entered a second time")
    run.js("xrDevice.activeSession.end()")
    run.wait(2000)
    run.check(run.count("exited") == 2, "a session ended from the headset is noticed")
    run.press_page(ENTER_BUTTON)
    run.wait(3000)
    run.check(run.count("entered") == 3, "and VR can be entered again after that")


def with_a_headset(run):
    run.check(run.said("settled available=true", 5),
              "with a headset the browser reports immersive VR as supported")
    cancels_a_pending_session(run)
    enters(run)
    clicks_and_walks(run)
    turns_and_presses(run)
    types(run)
    leaves_and_returns(run)


def visit(page, url, emulator):
    run = Run(page)
    if emulator:
        page.add_init_script(path=emulator)
        page.add_init_script(EMULATE)
    page.goto(url)
    run.check(run.said("settled", START_SECONDS), "the game starts")
    (with_a_headset if emulator else without_a_headset)(run)
    run.check(not run.errors, "the page raised no script errors: %s" % run.errors)
    printed = [line for line in run.lines if "ERROR" in line or "WARNING" in line]
    run.check(not printed, "the engine printed no errors or warnings: %s" % printed[:3])
    return run


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("export", help="the folder holding the exported check page")
    parser.add_argument("--emulator", default="", help="a WebXR emulator script to load first")
    args = parser.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    with sync_playwright() as play:
        browser = play.chromium.launch(channel="chrome", headless=True, args=GPU_ARGS)
        run = visit(browser.new_page(viewport=SIZE), serve(args.export), args.emulator)
        browser.close()
    kind = "emulated headset" if args.emulator else "no headset"
    print("vr_check (%s): %d checks, %d failed" % (kind, run.checks, run.failures))
    sys.exit(1 if run.failures else 0)


if __name__ == "__main__":
    main()
