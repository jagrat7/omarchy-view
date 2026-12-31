# Toggle overview

The overview can be opened and dismissed with the configured toggle shortcut without changing the focused window.

## Sub-features

- `toggle-shortcut` opens and closes the overlay.
- `overview-state` reports the visible state through shell IPC.

## How to get to it (user POV)

- Press the configured Super+Shift+Tab toggle binding.
- Use the yawp toggle global shortcut from a Hyprland binding.

## Driving it with verify-omarchy-view

Preconditions: the Omarchy shell is running, the plugin is enabled, and the global `omarchy-view:toggle` shortcut is registered.

- Press the toggle through Hyprland with `hyprctl eval "hl.dispatch(hl.dsp.global('omarchy-view:toggle'))"`. `omarchy-shell overview state` becomes `open`.
- Press the same toggle again. `omarchy-shell overview state` becomes `closed`.

## Gotchas

- Do not start a second shell instance. The verifier uses the current desktop session.
- A compositor reload can temporarily remove the global shortcut while the shell restarts.
