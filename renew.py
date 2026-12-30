#!/usr/bin/python3
"""Local Xcode renewal experiment for a single trusted, paired iPhone."""
import datetime as dt
import fcntl
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import subprocess as sp
import sys

ROOT = Path(__file__).resolve().parent
DATA = ROOT / ".local"
STATE = DATA / "installed.json"
LABEL = "local.slopesense.renew"
AGENT = Path.home() / "Library/LaunchAgents" / (LABEL + ".plist")
DOMAIN = "gui/" + str(os.getuid())
DAY = 86400

def run(*args, timeout=120):
    p = sp.run(args, stdout=sp.PIPE, stderr=sp.PIPE, timeout=timeout)
    if p.returncode:
        output = (p.stdout + p.stderr).decode(errors="replace")
        errors = [line for line in output.splitlines() if "error:" in line.lower()]
        raise ValueError("\n".join(errors[-4:]) or output[-1300:] or "Command failed")
    return p.stdout

def stamp(t):
    return dt.datetime.fromtimestamp(t).astimezone().strftime("%Y-%m-%d %H:%M %Z")

def now():
    return dt.datetime.now().timestamp()

def digest():
    h = hashlib.sha256()
    files = [ROOT / "SlopeSense.xcodeproj/project.pbxproj"]
    files.extend(sorted((ROOT / "SlopeSense").rglob("*")))
    for file in files:
        if file.is_file() and not file.name.startswith("."):
            h.update(str(file.relative_to(ROOT)).encode())
            h.update(file.read_bytes())
    return h.hexdigest()

def validate(info, profile, udid, old, clock):
    bundle = info["CFBundleIdentifier"]
    team = profile["TeamIdentifier"][0]
    name = profile["Entitlements"]["application-identifier"]
    prefix = profile["ApplicationIdentifierPrefix"][0]
    if name not in (prefix + "." + bundle, prefix + ".*"):
        raise ValueError("Unexpected signing identifier")
    if udid.lower() not in [d.lower() for d in profile["ProvisionedDevices"]]:
        raise ValueError("Profile does not include the selected iPhone")
    expiry = profile["ExpirationDate"].replace(tzinfo=dt.timezone.utc).timestamp()
    if expiry <= clock:
        raise ValueError("Xcode supplied an expired profile")
    if old and (bundle, team, udid) != (old["bundle"], old["team"], old["udid"]):
        raise ValueError("App, team or phone changed. Stopped before install.")
    return dict(bundle=bundle, team=team, udid=udid, expiry=expiry)

def build(udid, old):
    derived = DATA / "build"
    run("/usr/bin/xcodebuild", "-project", ROOT/"SlopeSense.xcodeproj",
        "-scheme", "SlopeSense", "-configuration", "Release",
        "-destination", "platform=iOS,id=" + udid, "-destination-timeout", "25",
        "-derivedDataPath", derived, "-allowProvisioningUpdates",
        "clean", "build", timeout=480)
    app = derived/"Build/Products/Release-iphoneos/SlopeSense.app"
    run("/usr/bin/codesign", "--verify", "--strict", app)
    profile = plistlib.loads(run("/usr/bin/security", "cms", "-D", "-i",
                                app/"embedded.mobileprovision"))
    info = plistlib.loads((app/"Info.plist").read_bytes())
    return app, validate(info, profile, udid, old, now())

def install(udid, app):
    run("/usr/bin/xcrun", "devicectl", "device", "install", "app",
        "--device", udid, "--timeout", "90", app)

def renew(old, udid, manual=False):
    if old and not manual and old["expiry"] > now() + DAY*3:
        return "No action needed. Last installed profile expires " + stamp(old["expiry"])
    source = digest()
    if old and not manual and source != old["source"]:
        raise ValueError("Project changed. Review it and run the install command manually.")
    app, record = build(udid, old)
    if digest() != source:
        raise ValueError("Source changed during build. Retry.")
    if old and record["expiry"] <= old["expiry"]:
        if not manual or record["expiry"] < old["expiry"]:
            raise ValueError("Expiry did not advance. Skipped installation. Last expiry " +
                             stamp(old["expiry"]) + ". Try Run in Xcode if close to expiry.")
    install(udid, app)
    record["source"] = source
    temp = STATE.with_suffix(".tmp")
    temp.write_text(json.dumps(record))
    temp.replace(STATE)
    return "Installed. Signed build expires " + stamp(record["expiry"])

def agent():
    return dict(Label=LABEL, ProgramArguments=["/usr/bin/python3", str(ROOT/"renew.py"), "auto"],
                StartInterval=21600, RunAtLoad=True,
                StandardOutPath=str(DATA/"check.log"), StandardErrorPath=str(DATA/"check.log"))

def main(command):
    old = json.loads(STATE.read_text()) if STATE.exists() else None
    if command == "status":
        return ("Last install by this tool expires " + stamp(old["expiry"]) if old else
                "No recorded install.") + (" Schedule file present." if AGENT.exists() else " Schedule off.")
    if command == "disable":
        if AGENT.exists():
            if plistlib.loads(AGENT.read_bytes())["ProgramArguments"] != agent()["ProgramArguments"]:
                raise ValueError("Schedule belongs to another copy.")
            if sp.run(["/bin/launchctl","print",DOMAIN+"/"+LABEL],capture_output=True).returncode == 0:
                run("/bin/launchctl","bootout",DOMAIN+"/"+LABEL)
            AGENT.unlink()
        return "Schedule off."
    if command == "install":
        udid = old["udid"] if old else input("Paste the paired iPhone UDID from Xcode: ").strip()
        if not re.fullmatch(r"[0-9A-Fa-f]{8}-[0-9A-Fa-f]{16}|[0-9A-Fa-f]{40}", udid):
            raise ValueError("Use the hardware UDID from Xcode, not the device name.")
        return renew(old, udid, manual=True)
    if not old:
        raise ValueError("First run the install command. See README.md.")
    if command in ("check","auto"):
        return renew(old, old["udid"])
    if command == "enable":
        AGENT.parent.mkdir(parents=True,exist_ok=True)
        with AGENT.open("xb") as out:
            plistlib.dump(agent(),out)
        try:
            run("/bin/launchctl","bootstrap",DOMAIN,AGENT)
        except Exception:
            AGENT.unlink()
            raise
        return "Checks scheduled every six hours while logged in. See .local/check.log."
    raise ValueError("Use install, status, check, enable or disable.")

if __name__ == "__main__":
    os.umask(0o077)
    DATA.mkdir(exist_ok=True)
    command = sys.argv[1] if len(sys.argv)>1 else "status"
    with (DATA/"lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            sys.exit("Another check is running.")
        try:
            print(stamp(now()),main(command))
        except Exception as exc:
            print(stamp(now()),"Check failed:",exc,file=sys.stderr)
            if command == "auto":
                sp.run(["/usr/bin/osascript","-e",'display notification "Check the renewal log or run SlopeSense from Xcode." with title "SlopeSense needs attention"'])
            sys.exit(1)
