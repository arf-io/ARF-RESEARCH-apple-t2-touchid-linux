"""Exercise the local passkey test page with Chromium's virtual CTAP2 device."""
import argparse
from functools import partial
from http.server import HTTPServer, SimpleHTTPRequestHandler
from pathlib import Path
from threading import Thread
from playwright.sync_api import sync_playwright

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--chromium", help="path to a local Chromium executable")
parser.add_argument("--prf", action="store_true", help="verify repeatable PRF results on a virtual CTAP2.1 device")
args = parser.parse_args()
handler = partial(SimpleHTTPRequestHandler, directory=str(Path(__file__).resolve().parent))
with HTTPServer(("127.0.0.1", 0), handler) as server, sync_playwright() as playwright:
    Thread(target=server.serve_forever, daemon=True).start()
    browser = playwright.chromium.launch(executable_path=args.chromium, chromium_sandbox=True)
    try:
        page = browser.new_page()
        cdp = page.context.new_cdp_session(page)
        cdp.send("WebAuthn.enable")
        cdp.send("WebAuthn.addVirtualAuthenticator", {"options": {
            "protocol": "ctap2", "ctap2Version": "ctap2_1", "hasPrf": args.prf,
            "transport": "internal", "hasResidentKey": True,
            "hasUserVerification": True, "isUserVerified": True, "automaticPresenceSimulation": True}})
        page.goto("http://localhost:{}/platform-passkey.html".format(server.server_port))
        page.get_by_role("button", name="Register test passkey").click(timeout=8000)
        page.get_by_role("button", name="Sign challenge").click(timeout=8000)
        page.wait_for_function("document.querySelector('output').textContent.startsWith('PASS.')", timeout=8000)
        if args.prf:
            assert "Sign again" in page.locator("output").inner_text()
            page.get_by_role("button", name="Sign challenge").click()
            page.wait_for_function("document.querySelector('output').textContent.includes('repeatability verified')", timeout=8000)
        else:
            assert "PRF support was not reported" in page.locator("output").inner_text()
        print("Virtual CTAP2:", page.locator("output").inner_text())
    finally:
        browser.close()
        server.shutdown()
