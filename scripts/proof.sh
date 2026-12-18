#!/usr/bin/env bash
# Renders MagicMap's proof scenarios (tests/proof/scenarios.lua: the small map,
# the big map with its quest log, the quest details...) to .proof/<scenario>.png
# with the library's render CLI. Without a name, every scenario and the contact
# sheet .proof/index.html.
#   bash scripts/proof.sh [scenario name...] [--tree] [--debug] [--at N] [--out DIR]
#   MM_PROOF_GROUND=0     leave the ground (the minimap tiles) out: fast, the layout alone
#   MM_PROOF_ART=DIR      the art cache (default .proof-art/)
#   MM_PROOF_ART_FETCH=0  offline: only what's cached
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
command -v luajit >/dev/null || { echo 'LuaJIT is required for UI proof.' >&2; exit 1; }
command -v magick >/dev/null || command -v convert >/dev/null \
	|| echo 'ImageMagick not found: .tga and .blp textures render as placeholders.' >&2
bash scripts/fetch-framesui.sh >/dev/null
lib="$(bash scripts/fetch-wut.sh)"
exec luajit "$lib/wowproof/cli.lua" "$@"
