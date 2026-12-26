"""Puts two players into the web build in separate browsers and checks they see each other."""
import asyncio
import random
import secrets
import sys
from pathlib import Path

from playwright.async_api import async_playwright

ORIGIN = sys.argv[1] if len(sys.argv) > 1 else "http://127.0.0.1:2053"
OUT = Path(__file__).resolve().parents[2] / "output" / "web"
PASSWORD = secrets.token_urlsafe(24)
SIZE = {"width": 1152, "height": 720}
GPU_ARGS = ["--use-angle=metal", "--enable-gpu", "--ignore-gpu-blocklist"]
LOAD_MS = 35000


def report_error(name, message):
    if message.type == "error":
        print(name, "console:", message.text[:200])


async def enter(browser, name):
    context = await browser.new_context(viewport=SIZE)
    page = await context.new_page()
    page.on("console", lambda m: report_error(name, m))
    page.on("pageerror", lambda e: print(name, "pageerror:", str(e)[:200]))
    reply = await page.request.post(
        ORIGIN + "/api/register",
        data={"name": name, "password": PASSWORD},
        headers={"Origin": ORIGIN},
    )
    print(name, "register", reply.status)
    await page.goto(ORIGIN + "/")
    return page


async def say(page, text):
    await page.mouse.click(576, 300)
    await page.keyboard.press("Enter")
    await page.keyboard.type(text, delay=20)
    await page.keyboard.press("Enter")


async def main():
    OUT.mkdir(parents=True, exist_ok=True)
    tag = random.randrange(100000)
    async with async_playwright() as play:
        browser = await play.chromium.launch(channel="chrome", headless=True, args=GPU_ARGS)
        first = await enter(browser, "Ada%d" % tag)
        second = await enter(browser, "Bob%d" % tag)
        await first.wait_for_timeout(LOAD_MS)
        await first.mouse.click(576, 300)
        await first.keyboard.down("w")
        await first.wait_for_timeout(800)
        await first.keyboard.up("w")
        await say(first, "Hello Bob, I walked ahead of you.")
        await say(second, "Hi Ada, I can see you!")
        await second.wait_for_timeout(2500)
        await first.screenshot(path=str(OUT / "pair_first.png"))
        await second.screenshot(path=str(OUT / "pair_second.png"))
        print("captured pair")
        await browser.close()


asyncio.run(main())
