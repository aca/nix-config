# keyremap (macOS)

Caps Lock acts as a different modifier depending on the active app.

- Caps Lock acts as left Control if the app's bundle ID contains `terminal` (case-insensitive) or appears in the `wantsControl` list in `keyremap.m`.
- In all other apps, Caps Lock acts as right Command.

Right Command and right Option swap roles in every app. When Caps Lock acts as
right Command, both Caps Lock and the physical right Option key send right Command.

`default.nix` is a Home Manager module that builds `keyremap` and starts it at login
using `launchd.agents.keyremap`.
To enable it, add `"${inputs.nix-config}/darwin/keyremap"` to `imports` in `mac.home-manager.nix`.
Remove the old nix-darwin import before switching the full Mac configuration.
To make Caps Lock act as Control in another app, add its bundle ID to the
`wantsControl` list and switch the configuration.

## How it works

macOS remaps keystrokes directly using the `UserKeyMapping` HID property, the same
one `hidutil` uses. The `keyremap` process never receives keystrokes. It only updates
the mapping when the active app changes. It requires no Accessibility or Input
Monitoring permissions, drivers, or root access.

- Each key can map only to a single key. Key combinations are unsupported.
- The mapping is global. Each update replaces the entire mapping, clearing any mappings set by other tools.
- When the mapping changes, macOS releases any remapped keys you're holding down.
- Run only one instance at a time. When either instance exits, it clears the mapping for both.

## Verification and recovery

```sh
hidutil property --matching '{"PrimaryUsagePage":1,"PrimaryUsage":6}' --get UserKeyMapping
launchctl print gui/$(id -u)/org.nixos.keyremap | grep -E 'state|pid|last exit'
hidutil property --set '{"UserKeyMapping":[]}'   # Clear any mappings left behind after kill -9
```

## Discarded approaches

Left Command retains its usual behavior. Several attempts to make it act as the Windows key ran into problems.

- Mapping it to Option conflicted with other Option mappings.
- F18 isn't a true modifier, so each key combination required its own code.
- Mapping it to Control+Option required an event tap and Accessibility permission.
- Switching between Korean and English with `TISSelectInputSource` sometimes changed only the input indicator while typing continued in the same language. Other times, it changed the character being composed.
