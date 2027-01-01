---
name: verify-omarchy-view
description: Verify the yawp Quickshell overlay and Hyprland window interactions on a live Omarchy desktop. Use after changing preview, toggle, close, or drag-to-tile behavior.
---

# Verify yawp

This project is a Quickshell overlay plugin. The user touches the overview overlay, preview tiles, Hyprland shortcuts, and the scroll-wheel close action. The verifier drives the already-running Omarchy shell through its real IPC and Hyprland global shortcut paths.

## Launch

This verifier uses the user's existing desktop session. Do not start a second Quickshell shell or a second Hyprland instance. Restart the plugin shell and wait for the live IPC health check.

```bash
omarchy restart shell
omarchy-shell shell ping
```

Ready means the command prints `ok`, the plugin is enabled in `omarchy-shell shell listPlugins`, and `hyprctl globalshortcuts` lists `omarchy-view:next`, `omarchy-view:previous`, and `omarchy-view:toggle`. Teardown is performed by the helper. It closes the three temporary windows and leaves the overview closed.

## Doctor

From the linked repository root run `.agents/skills/verify-omarchy-view/scripts/verify.sh doctor`. It checks the checkout path, live IPC, enabled plugin, clean Hyprland configuration, registered shortcuts and closed overview. Require Doctor OK.

## Drive

Read [the feature map](../../../docs/features/README.md). Run serially in an idle desktop session. The helper opens a temporary QtTest panel with the real OverviewWidget and three disposable foot clients on unused workspace 98. It also toggles the installed overlay twice. Workspace 98 must be unused and available on the focused monitor.

```bash
V=.agents/skills/verify-omarchy-view/scripts/verify.sh
"$V" keyboard  # needs wtype and empty workspaces 98 and 100
"$V" scrolling below
"$V" scrolling above
"$V" dwindle below
"$V" dwindle above
```

## Evidence

The keyboard run drives the installed overlay and records keys.log, order.json and focus.json. The printed /tmp/omarchy-view-verification-* directory retains toggle.txt, drag.log with Qt press/move coordinates and hint selection, hint.png, before.json, after.json and final-state.txt. Require the visible hint and corresponding non-overlapping tiled positions from Hyprland. Report unsupported entry points separately. This tests the actual widget in a temporary panel, with the installed shell checked separately.

## Cleanup

The exit trap stops only the test clients, restores workspace and cursor, reloads Hyprland to remove the temporary workspace rule, and deletes the scratch copy. Confirm the overview is closed and no test clients remain. Keep the proof directory.

## Helpers

The executable verify.sh above launches drag.qml using Quickshell, QtTest, the installed Omarchy Shell Commons and Ui modules, foot, jq and Hyprland Lua. Run one verifier at a time.
