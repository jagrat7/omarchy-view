#!/usr/bin/env bash
set -euo pipefail
scripts=$(cd "$(dirname "$0")" && pwd)
cd "$scripts/../../../.."
[[ $(realpath ~/.config/omarchy/plugins/omarchy-view) == "$PWD" ]]
[[ $(omarchy-shell shell ping) == ok ]]
omarchy-shell shell listPlugins | jq -e 'any(.[]; .id=="omarchy-view" and .enabled)' >/dev/null
[[ -z $(hyprctl configerrors) ]]
shortcuts=$(hyprctl globalshortcuts)
for name in toggle next previous; do grep -q "^omarchy-view:$name " <<<"$shortcuts"; done
[[ $(omarchy-shell overview state) == closed ]]
echo "Doctor OK"
[[ ${1:-} != doctor ]] || exit 0
exec 9>"$XDG_RUNTIME_DIR/omarchy-view-verify.lock"
flock -n 9
proof=$(mktemp -d /tmp/omarchy-view-verification-XXXXXXXX)
echo "$proof"
scratch=$(mktemp -d)
old=$(hyprctl -j activeworkspace | jq .id)
cursor=$(hyprctl -j cursorpos | jq -r '"x=\(.x), y=\(.y)"')
pids=()
cleanup() {
    set +e
    omarchy-shell overview close
    for pid in "${pids[@]}"; do kill "$pid"; wait "$pid"; done
    hyprctl dispatch "hl.dsp.focus({workspace='$old'})"
    hyprctl dispatch "hl.dsp.cursor.move({$cursor})"
    if [[ -n ${rule:-} ]]; then hyprctl reload; fi
    rm -rf "$scratch"
    omarchy-shell overview state >"$proof/final-state.txt"
}
trap cleanup EXIT
for state in open closed; do
    hyprctl dispatch "hl.dsp.global('omarchy-view:toggle')"
    sleep .35
    omarchy-shell overview state | tee -a "$proof/toggle.txt" | grep -qx "$state"
done
hyprctl -j workspaces | jq -e 'all(.[]; .id != 98)' >/dev/null
cp -r common modules services "$scratch"
ln -s /usr/share/omarchy/shell/{Commons,Ui} "$scratch/"
cp "$scripts/drag.qml" "$scratch/shell.qml"
rule=${1:-scrolling}
export ZONE=${2:-below}
[[ $rule == scrolling || $rule == dwindle ]]
hyprctl eval "hl.workspace_rule({workspace='98',layout='$rule'})"
hyprctl dispatch "hl.dsp.focus({workspace='98'})"
sleep .35
export TEST_SCREEN=$(hyprctl -j activeworkspace | jq -er --arg l "$rule" 'select(.id==98 and .tiledLayout==$l)|.monitor')
export TEST_SRC=view-src-$$ TEST_DST=view-dst-$$
for app in "$TEST_DST" "view-other-$$" "$TEST_SRC"; do
    foot -a "$app" sleep 25 >"$proof/$app.log" 2>&1 &
    pids+=($!)
    sleep .4
done
snapshot() {
    hyprctl -j clients | jq --arg src "$TEST_SRC" --arg dst "$TEST_DST" '[.[]|select(.workspace.id==98 and (.class==$src or .class==$dst))|{class,at,size,floating}]|sort_by(.class)'
}
snapshot | tee "$proof/before.json" | jq -e 'length==2 and .[0].at[0]!=.[1].at[0]' >/dev/null
PROOF="$proof" timeout 7 quickshell -p "$scratch/shell.qml" >"$proof/drag.log" 2>&1
snapshot | tee "$proof/after.json"
test -s "$proof/hint.png"
grep "hint $ZONE true" "$proof/drag.log"
jq -e --arg zone "$ZONE" 'length==2 and all(.[]; .floating==false) and (.[0].at[0]-.[1].at[0]|fabs)<3 and
    (if $zone=="above" then reverse else . end | .[0].at[1]+.[0].size[1] <= .[1].at[1])' "$proof/after.json"
