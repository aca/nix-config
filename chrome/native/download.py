#!/usr/bin/env python3
"""Read one Chrome native message and run curl in a tmux pane."""

import json
import shlex
import shutil
import struct
import subprocess
import sys
import tempfile
from pathlib import Path


def launch(url, filename, userAgent, cookie):
    root = (Path.home() / "Downloads").resolve()
    target = (root / filename).resolve()
    if not target.is_relative_to(root) or not url.startswith(("https://", "http://")):
        return False

    if any(c in userAgent + cookie for c in "\r\n\0"):
        return False

    # Chrome already resolved redirects. Never reuse the cookie on another URL.
    command = shlex.join([
        shutil.which("curl"), "-q", "-fL", "--max-redirs", "0", "--globoff", "--proto", "=http,https",
        "--user-agent", userAgent, "--header", "@-",
        "--create-dirs", "--no-clobber", "--remove-on-error", "-o", str(target), "--", url,
    ])
    # Read the private header file on stdin and unlink it before starting curl.
    with tempfile.NamedTemporaryFile(mode="w", delete=False) as headers:
        if cookie:
            headers.write(f"Cookie: {cookie}\n")
    path = shlex.quote(headers.name)
    command = f"exec < {path} && rm -f {path} && exec {command}"
    # Use POSIX quoting even when tmux's default shell is Elvish.
    pane = ["/bin/sh", "-c", command]
    try:
        for args in (["split-window", "-d", "-l", "25%"], ["new-session", "-d", "-s", "downloads"]):
            if subprocess.call(["tmux", *args, *pane], stdout=subprocess.DEVNULL) == 0:
                return True
    except OSError:
        pass
    Path(headers.name).unlink(missing_ok=True)
    return False


source = sys.stdin.buffer
(length,) = struct.unpack("=I", source.read(4))
try:
    ok = launch(**json.loads(source.read(length)))
except (OSError, ValueError, TypeError):
    ok = False
reply = json.dumps({"ok": ok}).encode()
sys.stdout.buffer.write(struct.pack("=I", len(reply)) + reply)
