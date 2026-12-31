# Keyboard jumps

Choose a workspace with a home-row key and a window by its number.

## Sub-features

- Preview a selection, cancel, or commit an empty workspace.
- Select by spatial window number, arrows, or recent-use order.

## How to get to it (user POV)

Hold Alt+Tab, then release Tab and keep Alt down. Alternatively open the persistent overview. The selected workspace badge and window number are filled.

## Driving it with verify-omarchy-view

Use the default ten-workspace grid, directKeys enabled, wtype installed and workspaces 98 and 100 free.

- Run `.agents/skills/verify-omarchy-view/scripts/verify.sh keyboard`. Semicolon then Escape stays on 98. Semicolon then Space lands on 100. K then 2 then Enter focuses the second spatial window from order.json.
- With Alt held after Alt+Tab, press a workspace letter then a visible number. Release Alt and compare `hyprctl -j activewindow` with the badge. Repeat with Home and End to check recent-use order, and arrows to move between tiles.

## Gotchas

Window numbers stop at nine. Empty rows can be hidden until a letter selects one of their workspaces. With directKeys disabled, digits select workspaces instead.
