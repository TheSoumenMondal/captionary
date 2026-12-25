"""Exercise Sparkle with two disposable sandboxed builds and an ephemeral signing key."""
import functools
import http.server
import argparse
import os
import pathlib
import plistlib
import subprocess
import tempfile
import threading
import time
import uuid

Path = pathlib.Path
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--tamper", choices=["feed", "dmg"])
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
os.chdir(root)
subprocess.run(["make", "build"], check=True)
signer = next(root.glob(".build/artifacts/*/Sparkle/bin/sign_update"))
identifier = "com.soumen.Captionary.Smoke"
token = str(uuid.uuid4())
result = Path.home() / "Library/Containers" / identifier / "Data/tmp" / token
keys = subprocess.check_output(["swift", "-e", """
import CryptoKit
import Foundation
let key = Curve25519.Signing.PrivateKey()
print(key.rawRepresentation.base64EncodedString(), key.publicKey.rawRepresentation.base64EncodedString())
"""]).split()


def sign(path):
    return subprocess.check_output(
        [signer, "--ed-key-file", "-", "-p", path], input=keys[0] + b"\n"
    ).decode().strip()


with tempfile.TemporaryDirectory(dir=root / ".build") as tmp:
    work = Path(tmp)
    dist = work / "dist"
    dist.mkdir()
    handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=dist)
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
    base = f"http://127.0.0.1:{server.server_port}"
    threading.Thread(target=server.serve_forever, daemon=True).start()
    entitlements = work / "test.entitlements"
    entitlements.write_text(Path("Resources/Captionary.entitlements").read_text().replace(
        "com.soumen.Captionary-", identifier + "-"))
    for build in ("1", "2"):
        app = work / build / "Captionary.app"
        subprocess.run(["ditto", ".build/debug/Captionary.app", app], check=True)
        info = app / "Contents/Info.plist"
        config = plistlib.loads(info.read_bytes())
        config.pop("NSServices", None)
        config.update(CFBundleIdentifier=identifier, CFBundleVersion=build,
                      CFBundleShortVersionString=f"1.0.{build}", CaptionaryUpdateTest=token,
                      SUFeedURL=base + "/appcast.xml", SUPublicEDKey=keys[1].decode(),
                      NSAppTransportSecurity={"NSAllowsLocalNetworking": True})
        info.write_bytes(plistlib.dumps(config))
        subprocess.run(["codesign", "-f", "-s", "-", "--entitlements", entitlements, app], check=True)
    dmg = dist / "Captionary.dmg"
    subprocess.run(["hdiutil", "create", "-srcfolder", work / "2", "-fs", "HFS+",
                    "-format", "UDZO", "-volname", "Captionary Test", dmg], check=True)
    feed = dist / "appcast.xml"
    feed.write_text(f'''<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel><title>Captionary</title><sparkle:bundleIdentifier>{identifier}</sparkle:bundleIdentifier>
    <item><title>Captionary 1.0.2</title><sparkle:version>2</sparkle:version>
      <sparkle:shortVersionString>1.0.2</sparkle:shortVersionString>
      <enclosure url="{base}/{dmg.name}" sparkle:edSignature="{sign(dmg)}"
        length="{dmg.stat().st_size}" type="application/octet-stream"/>
    </item>
  </channel>
</rss>
''')
    sign(feed)
    if args.tamper == "dmg":
        data = dmg.read_bytes()
        dmg.write_bytes(bytes([data[0] ^ 1]) + data[1:])
    elif args.tamper == "feed":
        feed.write_bytes(feed.read_bytes().replace(b"<title>Captionary</title>", b"<title>Changed</title>"))
    installed = work / "1/Captionary.app"
    subprocess.run(["open", "-n", installed], check=True)
    message = ""
    for _ in range(100):
        time.sleep(0.5)
        current = result.read_text() if result.exists() else ""
        if current != message:
            print(current, flush=True)
            message = current
        if message == "Restarted and up to date" or "failed(" in message:
            break
    result.unlink(missing_ok=True)
    server.shutdown()
    if args.tamper:
        if not message.startswith("1 failed("):
            raise SystemExit(f"Expected rejection of tampered {args.tamper}: {message}")
        assert plistlib.loads((installed / "Contents/Info.plist").read_bytes())["CFBundleVersion"] == "1"
        print("Invalid signature rejected. Original installation preserved.")
        raise SystemExit(0)
    if message != "Restarted and up to date":
        raise SystemExit("Update and restart failed: " + message)
    assert plistlib.loads((installed / "Contents/Info.plist").read_bytes())["CFBundleVersion"] == "2"
    subprocess.run(["codesign", "--verify", "--deep", "--strict", installed], check=True)
