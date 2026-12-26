"""Drives the web build in Chrome against a running server: sign in, enter the world, chat."""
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
WORLD_WAIT_SECONDS = 90


async def register(page, name):
    reply = await page.request.post(
        ORIGIN + "/api/register",
        data={"name": name, "password": PASSWORD},
        headers={"Origin": ORIGIN},
    )
    print("register", reply.status)


async def shoot(page, label):
    await page.screenshot(path=str(OUT / f"{label}.png"))
    print("captured", label)


async def main():
    OUT.mkdir(parents=True, exist_ok=True)
    async with async_playwright() as play:
        browser = await play.chromium.launch(channel="chrome", headless=True, args=GPU_ARGS)
        page = await browser.new_page(viewport=SIZE)
        page.on("console", lambda m: print("console:", m.type, m.text[:300]))
        page.on("pageerror", lambda e: print("pageerror:", str(e)[:300]))
        page.on("requestfailed", lambda r: print("failed:", r.url, r.failure))
        await register(page, "Web%d" % random.randrange(100000))
        await page.goto(ORIGIN + "/")
        await page.wait_for_timeout(8000)
        await shoot(page, "1_loading")
        await page.wait_for_timeout(WORLD_WAIT_SECONDS * 1000 // 3)
        await shoot(page, "2_world")
        await page.mouse.click(576, 300)
        await page.keyboard.press("Enter")
        await page.keyboard.type("Hello from the browser!")
        await page.keyboard.press("Enter")
        await page.wait_for_timeout(2500)
        await shoot(page, "3_chat")
        await page.keyboard.down("w")
        await page.wait_for_timeout(3000)
        await page.keyboard.up("w")
        await shoot(page, "4_walked")
        await page.keyboard.press("m")
        await page.wait_for_timeout(4000)
        await shoot(page, "5_map")
        await browser.close()


asyncio.run(main())
