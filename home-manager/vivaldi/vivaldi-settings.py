"""Merge Home Manager settings before the main Vivaldi profile opens."""

import fcntl
import json
import os
from pathlib import Path
import sys
from tempfile import NamedTemporaryFile


def patch_json(path, update):
    try:
        data = json.loads(path.read_bytes())
    except FileNotFoundError:
        data = {}
    updated = update(data)
    if updated == data:
        return
    # Vivaldi owns the rest of this file. Replace it only after a complete write.
    with NamedTemporaryFile(dir=path.parent, delete=False, mode="w") as temp:
        try:
            json.dump(updated, temp, separators=(",", ":"))
            temp.flush()
            os.replace(temp.name, path)
        finally:
            Path(temp.name).unlink(missing_ok=True)


def merge(current, declared):
    if not isinstance(current, dict) or not isinstance(declared, dict):
        return declared
    return current | {k: merge(current.get(k), v) for k, v in declared.items()}


def merge_local_state(data, settings):
    data = merge(data, settings.get("localState", {}))
    declared = settings["experiments"]
    flags = data.get("browser", {}).get("enabled_labs_experiments", [])
    names = {flag.split("@", 1)[0] for flag in declared}
    flags = [flag for flag in flags if flag.split("@", 1)[0] not in names]
    return merge(data, {"browser": {"enabled_labs_experiments": flags + declared}})


def merge_preferences(data, settings):
    updated = merge(data, settings["preferences"])
    shortcuts = settings.get("shortcuts")
    if not shortcuts:
        return updated

    # Vivaldi stores the entire action map on the first shortcut edit. Seed it
    # from this browser's platform defaults and keep unrelated commands/gestures.
    actions = updated.get("vivaldi", {}).get("actions")
    if not actions:
        definitions = Path(os.environ["VIVALDI_PREFS_DEFINITIONS"])
        defaults = "default_mac" if sys.platform == "darwin" else "default_linux"
        actions = json.loads(definitions.read_bytes())["vivaldi"]["actions"][defaults]
    commands = actions[0].copy()
    for name, keys in shortcuts.items():
        if not keys and name not in commands:
            continue
        command = commands.get(name, {}).copy()
        if keys:
            command["shortcuts"] = keys
        else:
            command.pop("shortcuts", None)
        commands[name] = command
    return merge(updated, {"vivaldi": {"actions": [commands, *actions[1:]]}})


def merge_ad_block_state(data, declared):
    # Vivaldi discards a state file without a version and restores its defaults.
    # Seed new profiles with the format of Vivaldi 8.3; later versions migrate it.
    return merge({"version": 15} | data, declared)


def main():
    config_home = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
    try:
        settings = json.loads((config_home / "vivaldi-settings.json").read_bytes())
    except FileNotFoundError:
        return
    profile_root = Path(settings["profileRoot"])
    # Only manage the main user-data directory, including when passed explicitly.
    args = iter(sys.argv[1:])
    for arg in args:
        if arg == "--":
            break
        if arg == "--user-data-dir" or arg.startswith("--user-data-dir="):
            value = next(args, "") if arg == "--user-data-dir" else arg.split("=", 1)[1]
            if Path(value).resolve() != profile_root.resolve():
                return

    profile_root.mkdir(mode=0o700, parents=True, exist_ok=True)
    directory_fd = os.open(profile_root, os.O_RDONLY | os.O_DIRECTORY)
    try:
        fcntl.flock(directory_fd, fcntl.LOCK_EX)
        # Chromium's SingletonLock is a symlink even when its target is absent.
        if (profile_root / "SingletonLock").is_symlink():
            return
        profile = profile_root / "Default"
        profile.mkdir(mode=0o700, exist_ok=True)
        patch_json(profile / "Preferences", lambda d: merge_preferences(d, settings))
        patch_json(profile / "AdBlockState", lambda d: merge_ad_block_state(d, settings["adBlockState"]))
        patch_json(profile_root / "Local State", lambda d: merge_local_state(d, settings))
    finally:
        os.close(directory_fd)


if __name__ == "__main__":
    main()
