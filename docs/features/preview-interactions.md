# Preview interactions

The overview previews let the user focus a window with a left click and close it with the scroll-wheel button.

## Sub-features

- `focus-preview` focuses the clicked preview and dismisses the overlay.
- `middle-click-close` closes the previewed window while the overview remains available.

## How to get to it (user POV)

- Open the overview and left-click a preview.
- Open the overview and press the scroll wheel on a preview.

## Driving it with verify-omarchy-view

Preconditions: the plugin is enabled and at least one normal window is visible in the overview.

- Open the overview and left-click a preview. The selected client becomes Hyprland's focused client and the overlay closes.
- Middle-click a preview. The matching client disappears from `hyprctl clients -j`.

## Gotchas

- The automated run covers shell and Hyprland health checks. Pointer-specific close behavior should be spot-checked with a physical scroll-wheel click because this session has no portable pointer injection tool.
- Middle-click is excluded from the drag MouseArea so it cannot start a drag.
