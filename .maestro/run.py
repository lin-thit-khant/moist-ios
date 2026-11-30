#!/usr/bin/env python3
"""Run the Maestro flows safely: local Supabase only, own fixtures, own simulator.

    python3 .maestro/run.py            build, create fixtures, run every flow, clean up
    python3 .maestro/run.py cleanup    remove fixtures left behind by a killed run

Only accounts ending in FIXTURE_DOMAIN are ever deleted; their rows go with them (cascade).
"""

import json
import os
import plistlib
import re
import secrets
import signal
import subprocess
import sys
import tempfile
import time
import urllib.parse
import urllib.request
from pathlib import Path

API = "http://127.0.0.1:54321"
MAIL = "http://127.0.0.1:54324"
DB_CONTAINER = "supabase_db_Moist"
FIXTURE_DOMAIN = "@maestro-fixture.invalid"
BUNDLE_ID = "me.khant.linthit.Moist"
SIMULATOR = "Rawdea Maestro"
DEVICE_TYPE = "iPhone 17"
FLOWS = Path(__file__).resolve().parent
REPO = FLOWS.parent
DERIVED = Path.home() / "Library/Developer/Xcode/DerivedData/RawdeaMaestro"
JAVA_HOME = "/opt/homebrew/opt/openjdk/libexec/openjdk.jdk/Contents/Home"


def run(*args, **kwargs):
    result = subprocess.run(args, text=True, capture_output=True, **kwargs)
    if result.returncode:
        # Arguments are not echoed: some carry keys or passwords.
        raise SystemExit(f"{args[0]} failed:\n{result.stderr.strip()[-2000:]}")
    return result.stdout


def sql(query):
    return run("docker", "exec", "-i", DB_CONTAINER, "psql", "-U", "postgres", "-d", "postgres",
               "-At", "-v", "ON_ERROR_STOP=1", "-c", query).strip()


def service_key():
    env = run("supabase", "status", "-o", "env", cwd=REPO)
    values = dict(re.findall(r'^(\w+)="(.*)"$', env, re.M))
    if values.get("API_URL") != API:
        raise SystemExit(f"Refusing to run: Supabase API is not {API}.")
    return values["SERVICE_ROLE_KEY"]


def request(url, method="GET", body=None, key=None):
    headers = {"Content-Type": "application/json"}
    if key:
        headers.update(apikey=key, Authorization=f"Bearer {key}")
    data = None if body is None else json.dumps(body).encode()
    with urllib.request.urlopen(urllib.request.Request(url, data, headers, method=method), timeout=30) as r:
        raw = r.read()
    return json.loads(raw) if raw[:1] in (b"{", b"[") else raw


def create_user(key, name, run_id):
    email = f"maestro-{run_id}-{name}{FIXTURE_DOMAIN}"
    password = "Mx1" + secrets.token_hex(10)
    user = request(f"{API}/auth/v1/admin/users", "POST",
                   {"email": email, "password": password, "email_confirm": True}, key)
    return {"id": user["id"], "email": email, "password": password}


def delete_fixtures(key, pattern):
    """Deletes fixture accounts whose email matches the SQL LIKE pattern, and their mail."""
    assert pattern.endswith(FIXTURE_DOMAIN)
    rows = sql(f"select id, email from auth.users where email like '{pattern}'")
    for row in rows.splitlines():
        user_id, email = row.split("|")
        request(f"{API}/auth/v1/admin/users/{user_id}", "DELETE", key=key)
        ids = [m["ID"] for m in mail_to(email)]
        if ids:  # An empty list would delete the whole inbox.
            request(f"{MAIL}/api/v1/messages", "DELETE", {"IDs": ids})
    left = sql(f"select count(*) from auth.users where email like '{pattern}'")
    if left != "0":
        raise SystemExit(f"Cleanup incomplete: {left} fixture accounts remain.")
    return len(rows.splitlines())


def mail_to(email):
    query = urllib.parse.quote(f'to:"{email}"')
    found = request(f"{MAIL}/api/v1/search?query={query}").get("messages") or []
    return [m for m in found if any(t["Address"] == email for t in m["To"])]


def recovery_url(email):
    for _ in range(20):
        messages = mail_to(email)
        if messages:
            text = request(f"{MAIL}/api/v1/message/{messages[0]['ID']}")["Text"]
            link = re.search(re.escape(API) + r"/auth/v1/verify\?[^\s)\"<>]+", text)
            if link:
                return link.group(0)
        time.sleep(1)
    raise SystemExit("No local recovery email arrived.")


def simulator():
    devices = json.loads(run("xcrun", "simctl", "list", "devices", "available", "-j"))["devices"]
    udid = next((d["udid"] for ds in devices.values() for d in ds if d["name"] == SIMULATOR), None)
    udid = udid or run("xcrun", "simctl", "create", SIMULATOR, DEVICE_TYPE).strip()
    subprocess.run(["xcrun", "simctl", "boot", udid], capture_output=True)  # fails if already booted
    run("xcrun", "simctl", "bootstatus", udid)
    return udid


def build_and_install(udid):
    DERIVED.mkdir(parents=True, exist_ok=True)
    log = DERIVED / "build.log"
    with log.open("w") as out:
        status = subprocess.run(
            ["xcodebuild", "-project", str(REPO / "Rawdea.xcodeproj"), "-scheme", "Rawdea",
             "-configuration", "Local", "-destination", f"id={udid}",
             "-derivedDataPath", str(DERIVED), "build"], stdout=out, stderr=subprocess.STDOUT).returncode
    if status:
        raise SystemExit(f"Build failed. Log: {log}")
    app = DERIVED / "Build/Products/Local-iphonesimulator/Rawdea.app"
    info = plistlib.loads((app / "Info.plist").read_bytes())
    if info.get("SUPABASE_URL") != API:
        raise SystemExit("Refusing to run: the built app does not point at local Supabase.")
    run("xcrun", "simctl", "install", udid, str(app))


def counts():
    return sql("select " + ", ".join(
        f"(select count(*) from {table} where {column} not in "
        f"(select id from auth.users where email like '%{FIXTURE_DOMAIN}'))"
        for table, column in (("auth.users", "id"), ("public.posts", "user_id"),
                              ("public.projects", "user_id"))))


def main():
    key = service_key()
    if sys.argv[1:] == ["cleanup"]:
        print(f"Removed {delete_fixtures(key, '%' + FIXTURE_DOMAIN)} fixture accounts.")
        return
    if sys.argv[1:]:
        raise SystemExit(__doc__)

    udid = simulator()
    build_and_install(udid)
    output = Path(tempfile.mkdtemp(prefix="rawdea-maestro-"))
    env = dict(os.environ, MAESTRO_CLI_NO_ANALYTICS="true")
    env.setdefault("JAVA_HOME", JAVA_HOME)

    def flow(name, **variables):
        print(f"-- {name}", flush=True)
        args = ["maestro", "--device", udid, "test", "--test-output-dir", str(output / "results"),
                "--debug-output", str(output / "debug")]
        for item in variables.items():
            args += ["-e", "=".join(item)]
        if subprocess.run(args + [str(FLOWS / f"{name}.yaml")], env=env).returncode:
            raise SystemExit(f"FAILED: {name}. Screenshots and logs: {output}")

    signal.signal(signal.SIGTERM, lambda *_: sys.exit("Interrupted."))
    run_id = secrets.token_hex(4)
    before = counts()
    try:
        author, moderator, second = (create_user(key, n, run_id) for n in ("author", "mod", "second"))
        sql(f"insert into private.rawdea_moderators (user_id) values ('{moderator['id']}')")

        def sign_in(user):
            flow("subflows/sign-in", EMAIL=user["email"], PASSWORD=user["password"])

        post = {"PROJECT_NAME": f"Maestro {run_id}",
                "POST_BODY": f"Maestro {run_id} notes a.com b.com"}

        flow("subflows/reset-app")
        flow("signup-requires-fresh-consent")
        flow("subflows/reset-app")
        sign_in(author)
        flow("hold-progress-post", **post)
        flow("sign-out-clears-session")
        sign_in(moderator)
        flow("approve-held-progress-post", **post)
        flow("sign-out-clears-session")
        sign_in(author)
        flow("check-approved-progress-post", **post)
        draft = f"draft{run_id}"
        flow("subflows/save-draft", DRAFT_TEXT=draft)
        flow("check-draft-after-account-switch", DRAFT_TEXT=draft,
             SECOND_EMAIL=second["email"], SECOND_PASSWORD=second["password"])
        flow("sign-out-clears-session")
        flow("request-password-recovery", RECOVERY_EMAIL=second["email"])
        flow("complete-password-recovery", RECOVERY_URL=recovery_url(second["email"]),
             NEW_PASSWORD="Mx2" + secrets.token_hex(10))
        print("All flows passed.")
    finally:
        removed = delete_fixtures(key, f"maestro-{run_id}-%{FIXTURE_DOMAIN}")
        after = counts()
        print(f"Cleanup: removed {removed} fixture accounts. "
              f"Other users|posts|projects before {before}, after {after}.")


if __name__ == "__main__":
    main()
