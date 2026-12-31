"""Publish the unpacked extension at the path used by the Vivaldi launcher."""

import json
import shutil
import sys
from pathlib import Path


def read_json(path):
    try:
        return json.loads(path.read_bytes())
    except (FileNotFoundError, ValueError):
        return {}


source, profile = map(Path, sys.argv[1:])
dest = Path.home() / ".local/share/rok-chrome"
dest.mkdir(parents=True, exist_ok=True)

# Chromium resolves directory symlinks at startup and rejects content-script
# symlinks outside the extension. Keep real files here and publish the manifest last.
for pattern in ("*.js", "*.html"):
    for path in source.glob(pattern):
        shutil.copyfile(path, dest / path.name)

# Chromium caches the worker by URL and version. Bump both when the Nix
# source changes, even when the source manifest version stays the same.
worker = f"worker-{source.name}.js"
shutil.copyfile(source / "reload.js", dest / worker)
manifest = json.loads((source / "manifest.json").read_bytes())
previous = read_json(dest / "manifest.json")
build = int(previous.get("version", "0").split(".")[-1])
if previous.get("background", {}).get("service_worker") != worker:
    build = build % 65535 + 1
manifest["version"] += f".{build}"
manifest["background"]["service_worker"] = worker
manifest["permissions"].append("alarms")
tmp = dest / "manifest.tmp"
tmp.write_text(json.dumps(manifest))
tmp.replace(dest / "manifest.json")

# Vivaldi disables a reloaded unpacked extension outside developer mode.
prefs = read_json(profile / "Default/Preferences")
enabled = prefs.get("extensions", {}).get("ui", {}).get("developer_mode", False)
(dest / "reload.json").write_text(json.dumps(worker if enabled else None))
for old in dest.glob("worker-*-chrome.js"):
    if old.name != worker:
        old.unlink()
