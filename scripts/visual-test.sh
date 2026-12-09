#!/usr/bin/env bash
# Visual regression tests: renders every scenario in sim/visual/scenarios with
# wow-ui-sim (real Blizzard FrameXML + EllesmereUI + this
# addon + the fixture data of the simulator test addon) and compares the
# target frame against sim/visual/baselines/<client>/<mode>/<scenario>.webp
# (lossless).
#
#   scripts/visual-test.sh            compare (exit 1 on any difference)
#   scripts/visual-test.sh --update   accept the current renders as baselines
#   scripts/visual-test.sh [--update] <scenario>...   only these scenarios
#   scripts/visual-test.sh --inventory   list the textures every surface uses
#                                        (sim/visual/texture-inventory.lua) in
#                                        .tools/visual-out/<client>/inventory.log
# --client=forever first renders the WoW Forever client (its FrameXML, its own
# simulator build and textures) instead of retail. A scenario runs on both
# clients unless a "-- clients:" line names only one.
# A "-- frame:" line picks the frame to render (the browser by default), a
# "-- delay: <ms>" line lets the client's timers run first (EllesmereUI Bags
# builds its window 0.5 s after login).
#
# Modes: bags (EUI core + Bags, the dependency: our plain look) and skin (plus
# EUI's Blizzard skin module, the look most users have). Output, diffs and an
# HTML report land in .tools/visual-out/<client>/. Needs wow-ui-sim and the
# Python venv from scripts/setup-tools.sh.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CLIENT=retail
case "${1:-}" in
  --client=retail|--client=forever) CLIENT="${1#--client=}"; shift ;;
  --client=*) echo "unknown client: ${1#--client=}" >&2; exit 2 ;;
esac
if [ "$CLIENT" = forever ]; then SIM="$ROOT/.tools/vendor/wow-ui-sim-forever"; else SIM="$ROOT/.tools/vendor/wow-ui-sim"; fi
EUI="$ROOT/.tools/vendor/EllesmereUI"
BIN="$SIM/target/release/wow-sim"
PY="$ROOT/.tools/venv/bin/python"
OUT="$ROOT/.tools/visual-out/$CLIENT"
[ -x "$BIN" ] || { echo "wow-sim ($CLIENT) not built; run scripts/setup-tools.sh" >&2; exit 2; }
[ -x "$PY" ] || { echo "Python venv missing; run scripts/setup-tools.sh" >&2; exit 2; }

UPDATE=() INVENTORY=0
if [ "${1:-}" = "--update" ]; then UPDATE=(--update); shift; fi
if [ "${1:-}" = "--inventory" ]; then INVENTORY=1; shift; fi
# for_client <scenario file>: whether it runs on this client.
for_client() {
  local clients
  clients="$(sed -n 's/^-- clients: *//p' "$1" | head -1)"
  [ -z "$clients" ] || [[ " $clients " == *" $CLIENT "* ]]
}
SCENARIOS=()
if [ $# -gt 0 ]; then
  for name in "$@"; do
    [ -f "$ROOT/sim/visual/scenarios/$name.lua" ] || { echo "no scenario $name" >&2; exit 2; }
    for_client "$ROOT/sim/visual/scenarios/$name.lua" && SCENARIOS+=("$name")
  done
else
  for f in "$ROOT"/sim/visual/scenarios/*.lua; do
    for_client "$f" && SCENARIOS+=("$(basename "$f" .lua)")
  done
fi

ADDONS="$SIM/Interface/AddOns"
# shellcheck source=sim-lock.sh
. "$ROOT/scripts/sim-lock.sh"
# shellcheck source=sim-addons.sh
. "$ROOT/scripts/sim-addons.sh"
sim_lock_acquire
trap 'sim_addons_clear; sim_lock_release' EXIT

rm -rf "${OUT:?}" && mkdir -p "$OUT"
export HOME="$ROOT/.tools/simhome"
# EllesmereUI's TOCs trail the live client's interface number (12.1.5:
# 120105), and wow-sim skips out-of-date addons like the client does. Ours is
# checked by scripts/check-api.py.
export WOW_SIM_LOAD_OUT_OF_DATE_ADDONS=1
export WOW_SIM_NO_SOUND=1
# Text in Blizzard's fonts (FRIZQT__, ARIALN) falls back to the first system
# font without a WoW install, a different one per operating system; EUI's
# default font stands in for them on every machine (WOW_SIM_FALLBACK_FONT).
# The simulator warns and keeps the system font when the file is missing,
# so a renamed font would only show up as renders that differ per machine.
export WOW_SIM_FALLBACK_FONT="$EUI/media/fonts/EUI Highway.ttf"
[ -f "$WOW_SIM_FALLBACK_FONT" ] || { echo "missing fallback font: $WOW_SIM_FALLBACK_FONT" >&2; exit 1; }
# Blizzard's textures (icons, atlases, frame art): the files pinned in the
# client's lock (sim/visual/blizzard-art.lock.json, blizzard-art-forever.lock.json),
# fetched from Blizzard's CDN into a minimal WoW install in .tools that holds
# only them (scripts/blizzard-art.py).
# Without CASC archives there, the simulator reads them from the install's
# extracted art tree; a real install on this machine is not used, so every
# machine renders the same textures.
ART="$("$PY" "$ROOT/scripts/blizzard-art.py" --client="$CLIENT" fetch | sed -n 's/^blizzard-art: [0-9]* files in \(.*\) ([0-9]* fetched)$/\1/p')"
[ -d "$ART/Data/data" ] || { echo "Blizzard textures missing; see scripts/blizzard-art.py" >&2; exit 2; }
export WOW_INSTALL_PATH="$ART" WOW_SIM_CASC=0
# The simulator keeps cropped atlas regions on disk under the texture path and
# region, without the file's content when it reads extracted art. Textures
# of another build would then show crops of the previous one, so the cache
# starts over whenever the art directory changes.
CROPS="$HOME/Library/Caches/wow-ui-sim/crop-cache"
if [ "$(cat "$CROPS/.art" 2>/dev/null)" != "$ART" ]; then
  rm -rf "$CROPS" && mkdir -p "$CROPS" && echo "$ART" > "$CROPS/.art"
fi
# The binary also looks next to the sources it was built from; naming the
# directory keeps a cached or copied binary on this checkout's addons.
export WOW_SIM_ADDONS_PATH="$SIM/Interface/AddOns"

sim_addons_clear
sim_addon EllesmereUIBags_Alts "$ROOT/EllesmereUIBags_Alts"
sim_addon EllesmereUIBags_Alts_SimTests "$ROOT/sim/EllesmereUIBags_Alts_SimTests"
sim_addon EllesmereUI "$EUI"
sim_addon EllesmereUIBags "$EUI/EllesmereUIBags"

if [ "$INVENTORY" = 1 ]; then
  cat "$ROOT/sim/visual/prelude.lua" "$ROOT/sim/visual/texture-inventory.lua" > "$OUT/inventory.lua"
  (cd "$SIM" && "$BIN" --no-saved-vars --exec-lua "@$OUT/inventory.lua" dump-tree \
      --filter EllesmereUIBagsAltsBrowser > "$OUT/inventory.log" 2>&1) || true
  grep -q "TEXTURE-INVENTORY" "$OUT/inventory.log" || { echo "inventory failed (see $OUT/inventory.log)" >&2; exit 1; }
  echo "texture inventory: $OUT/inventory.log"
  exit 0
fi

for mode in bags skin; do
  if [ "$mode" = "skin" ]; then
    sim_addon EllesmereUIBlizzardSkin "$EUI/EllesmereUIBlizzardSkin"
  else
    sim_addon_drop EllesmereUIBlizzardSkin
  fi
  mkdir -p "$OUT/$mode"
  for name in "${SCENARIOS[@]}"; do
    scenario="$ROOT/sim/visual/scenarios/$name.lua"
    frame="$(sed -n 's/^-- frame: *//p' "$scenario" | head -1)"
    frame="${frame:-EllesmereUIBagsAltsBrowser}"
    delay="$(sed -n 's/^-- delay: *//p' "$scenario" | head -1)"
    cat "$ROOT/sim/visual/prelude.lua" "$scenario" > "$OUT/$mode/$name.lua"
    (cd "$SIM" && "$BIN" --no-saved-vars ${delay:+--delay "$delay"} --exec-lua "@$OUT/$mode/$name.lua" screenshot --png \
        -o "$OUT/$mode/$name-full.png" -f "$frame" --dump-tree "$frame" > "$OUT/$mode/$name.log" 2>&1) || {
      echo "render failed: $mode/$name (see $OUT/$mode/$name.log)" >&2; exit 1; }
    echo "$frame" > "$OUT/$mode/$name.frame"
  done
done

"$PY" "$ROOT/scripts/visual-compare.py" ${UPDATE[@]+"${UPDATE[@]}"} "$OUT" "$ROOT/sim/visual/baselines/$CLIENT" "${SCENARIOS[@]}"
