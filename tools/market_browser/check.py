"""Exercise the actual single-file download in an offline browser."""
from pathlib import Path
import re
from playwright.sync_api import sync_playwright

file = Path("browser-export/Market-Walk.html").resolve()
with sync_playwright() as pw:
    browser = pw.chromium.launch(channel="chrome", args=["--enable-unsafe-swiftshader"])
    page = browser.new_page(viewport={"width": 1120, "height": 700})
    page.context.set_offline(True)
    messages = []
    errors = []

    def handle(msg):
        if "WALK_" in msg.text or msg.type == "error":
            print(msg.type, msg.text[:350], flush=True)
        messages.append(msg.text)
        if "SCRIPT ERROR" in msg.text or "SHADER ERROR" in msg.text or "Parse Error" in msg.text:
            errors.append(msg.text[:250])
    page.on("console", handle)
    page.on("pageerror", lambda e: (print(str(e)[:250], flush=True), errors.append(str(e)[:250])))
    page.goto(file.as_uri(), timeout=90000)
    page.wait_for_selector("#intro", state="hidden", timeout=90000)
    page.locator("canvas").click()
    page.keyboard.press("Enter")
    page.wait_for_timeout(2300)
    page.screenshot(path="browser-export/reveal.png")
    page.keyboard.down("w")
    page.wait_for_timeout(3800)
    page.keyboard.up("w")
    page.keyboard.press("m")
    page.wait_for_timeout(2200)
    page.screenshot(path="browser-export/district.png")
    page.keyboard.press("l")
    page.wait_for_timeout(2000)
    page.screenshot(path="browser-export/dusk.png")
    page.keyboard.press("r")
    page.wait_for_timeout(1800)
    page.keyboard.press("m")
    page.wait_for_timeout(1200)
    log = "\n".join(messages)
    assert "WALK_REVEAL true" in log and "WALK_DUSK true" in log
    spots = re.findall(r"WALK_MAP true z=([0-9.]+)", log)
    assert len(spots)==2 and float(spots[0])>5.3 and abs(float(spots[1])-5)<.1, spots
    assert not errors, errors[:3]
    assert all(p.stat().st_size > 20000 for p in file.parent.glob("*.png"))
    print("PASS offline file launch, reveal, walking, overlook, dusk and return to Hearth")
    browser.close()
