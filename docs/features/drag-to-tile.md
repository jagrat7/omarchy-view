# Drag to tile

Arrange windows directly in a workspace preview.

## Sub-features

- Stack above or below another tile in scrolling and dwindle.
- Swap tiles or insert a floating window at the center.
- Move a window between workspaces.

## How to get to it (user POV)

Open View and drag a preview onto the top or bottom third of another tile in that workspace. Release when the highlighted half says Tile above or Tile below. The center shows Swap or Tile. Drop on a different workspace to move there.

## Driving it with verify-omarchy-view

Preconditions: use an idle Hyprland session with workspace 98 free.

- Run `.agents/skills/verify-omarchy-view/scripts/verify.sh scrolling below`. Inspect hint.png and check that the source is under the destination in after.json. Repeat with above and with dwindle.
- For center drops, manually drag between disposable windows and compare addresses and positions with `hyprctl -j clients`. Two tiled clients exchange positions. A floating source becomes tiled.
- For workspace moves, check that only the source changes workspace and the original workspace stays active.

## Gotchas

The automated drags cover the upper and lower zones. Other layouts retain center behavior throughout the tile. The helper reloads Hyprland after testing.
