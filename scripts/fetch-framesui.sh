#!/usr/bin/env bash
# Fetches FramesUI-1.0 (github.com/voshond/frames-ui-lib's FramesUI/ folder) at .framesui-version's commit into
# Libs/FramesUI/: the quest log's widgets. Libs/ is git-ignored; tools/check.sh, tools/install.py and
# tools/package.sh run this first, so the TOC's Libs\FramesUI files are there.
#
#   bash scripts/fetch-framesui.sh
#
# .framesui-version holds the commit's full SHA (the first word of its first non-comment line).
# FRAMES_UI_SRC  a local frames-ui-lib git repository to take the commit from instead of GitHub
# GITHUB_TOKEN / GH_TOKEN (or a logged-in gh) are used when set: they lift GitHub's anonymous rate limit.
set -euo pipefail
cd "$(dirname "$0")/.."
dest="$PWD/Libs/FramesUI"

die() { echo "fetch-framesui: $*" >&2; exit 1; }
say() { echo "fetch-framesui: $*" >&2; }

[[ -f .framesui-version ]] || die "no .framesui-version in $PWD"
sha="$(grep -v '^[[:space:]]*\(#\|$\)' .framesui-version | head -n 1 | awk '{ print $1 }')"
[[ "$sha" =~ ^[0-9a-f]{40}$ ]] || die ".framesui-version must start with a full commit SHA, got '$sha'"
if [[ "$(cat "$dest/.ref" 2>/dev/null || true)" == "$sha" ]]; then
	say "FramesUI $sha already in Libs/FramesUI"
	exit 0
fi

scratch="$(mktemp -d)"
trap 'rm -rf -- "$scratch"' EXIT
if [[ -n "${FRAMES_UI_SRC:-}" ]]; then
	git -C "$FRAMES_UI_SRC" archive --format=tar "$sha" FramesUI | tar -x -C "$scratch"
else
	secret="${GITHUB_TOKEN:-${GH_TOKEN:-}}"
	if [[ -z "$secret" ]] && command -v gh >/dev/null; then secret="$(gh auth token 2>/dev/null || true)"; fi
	url="https://codeload.github.com/voshond/frames-ui-lib/tar.gz/$sha" auth=()
	if [[ -n "$secret" ]]; then
		url="https://api.github.com/repos/voshond/frames-ui-lib/tarball/$sha"
		auth=(-H "Authorization: Bearer $secret")
	fi
	curl --fail --silent --show-error --location --retry 3 --max-time 300 "${auth[@]}" "$url" -o "$scratch/source.tar.gz"
	tar -xzf "$scratch/source.tar.gz" -C "$scratch" --strip-components=1 --wildcards '*/FramesUI'
fi
[[ -f "$scratch/FramesUI/files.txt" ]] || die "commit $sha has no FramesUI/files.txt"
printf '%s\n' "$sha" > "$scratch/FramesUI/.ref"
rm -rf -- "$dest"
mkdir -p "$(dirname "$dest")"
mv "$scratch/FramesUI" "$dest"
say "fetched FramesUI $sha into Libs/FramesUI"
