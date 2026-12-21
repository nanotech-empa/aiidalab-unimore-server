"""Small integration test for a new single-user lab. No credential output."""
import os
import re
import sys
import time
from pathlib import Path

import requests

base = "http://127.0.0.1:" + str(int(os.environ["HTTP_PORT"]))
session = requests.Session()
session.trust_env = False


def get(path):
    response = session.get(base + path, timeout=30)
    response.raise_for_status()
    return response


def xsrf(page):
    match = re.search(r'name="_xsrf"[^>]*value="([^"]+)"', page.text)
    return match[1] if match else session.cookies.get("_xsrf", path="/hub/")


def login(name):
    token = xsrf(get("/hub/login"))
    if not token:
        raise RuntimeError("Missing login form")
    return session.post(
        base + "/hub/login",
        data={"_xsrf": token, "username": name,
              "password": Path("hub/pilot-password").read_text().strip()},
        allow_redirects=False, timeout=30,
    )


action = sys.argv[1]
if action == 'spawn' and login("unlisted").status_code != 403:
    sys.exit("Expected the hub to reject an unlisted user")
if not login("pilot").is_redirect:
    sys.exit("Pilot login failed")
if action == "stop":
    token = xsrf(get("/hub/home"))
    result = session.delete(
        base + "/hub/api/users/pilot/server",
        headers={"X-XSRFToken": token, "Referer": base + "/hub/home"}, timeout=60,
    )
    if result.status_code not in (202, 204):
        sys.exit("Stop failed")
elif action == "spawn":
    session.get(base + "/hub/spawn", timeout=120, allow_redirects=False).raise_for_status()
    print("Login and spawn accepted")
elif action == "check":
    path = "/user/pilot/apps/apps/home/start.ipynb"
    for attempt in range(60):
        page = session.get(base + path, timeout=30)
        if page.ok and page.url.startswith(base + path) and "appmode" in page.text.lower():
            print("AiiDAlab home responded in AppMode")
            break
        time.sleep(3)
    else:
        sys.exit("Home page did not become ready")
else:
    sys.exit("Unknown action")
