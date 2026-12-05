#!/usr/bin/env bash
# sync_to_armgame.sh — push the Ikemen-GO "update" (engine + scripts + data)
# from the LOCAL game folder to the Arm Mac's game folder.
#
# Chat trigger:  "update main ArmMac"
#   -> run this script (optionally with --build for a fresh universal app).
#
# Guarantees:
#   * Incremental: only changed files are copied.
#   * NEVER deletes anything on the remote (no --delete).
#   * NEVER overwrites a remote file that is newer than the local one (-u).
#   * User content (chars/, stages/, font/, sound/, video/) is NOT touched, so
#     the Arm Mac's extra / newer characters, fonts etc. stay exactly as they are.
#
# The Arm Mac's game folder lives on its External_SSD, automounted here over
# SMB as /Volumes/External_SSD  (hans@MacMiniM5p.local).
#
# Usage:
#   bash sync_to_armgame.sh              # sync the current local game folder
#   bash sync_to_armgame.sh --dry-run    # show what WOULD change (no writes)
#   bash sync_to_armgame.sh --build      # build universal app, deploy locally, then sync
#
# Paths can be overridden:
#   SRC=... DST=... bash sync_to_armgame.sh

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")" && pwd -P)"
SRC="${SRC:-$REPO_ROOT/../Ikemen_GO_game}"
DST="${DST:-/Volumes/External_SSD/Games/MUGEN/Ikemen_GO_V1}"

DRY=0
BUILD=0
for arg in "$@"; do
	case "$arg" in
		--dry-run|-n) DRY=1 ;;
		--build)      BUILD=1 ;;
		*) echo "unknown option: $arg" >&2; exit 2 ;;
	esac
done

log() { printf '==> %s\n' "$*"; }

# --- optional: build a universal (works on Intel + Apple Silicon) app --------
if [[ $BUILD -eq 1 ]]; then
	log "Building universal app and deploying to the local game folder..."
	# NOTE: the prebuilt deps' .pc files carry a stale prefix from the machine
	# that built them -> pkg-config --define-prefix relocates them.
	PKG_CONFIG="pkg-config --define-prefix" bash "$REPO_ROOT/build/build_macos.sh" universal --deploy
fi

# --- sanity ------------------------------------------------------------------
[[ -d "$SRC" ]] || { echo "ERROR: local game folder not found: $SRC" >&2; exit 1; }
if [[ ! -d "$DST" ]]; then
	echo "ERROR: remote game folder not reachable: $DST" >&2
	echo "  Mount the Arm Mac's share first (Finder -> MacMiniM5p -> External_SSD)," >&2
	echo "  it should appear as /Volumes/External_SSD." >&2
	exit 1
fi
if ! mount | grep -q ' on /Volumes/External_SSD '; then
	echo "WARNING: /Volumes/External_SSD doesn't look like a mounted share." >&2
fi

log "SRC: $SRC"
log "DST: $DST"
[[ $DRY -eq 1 ]] && log "DRY-RUN (no changes will be written)"

# --- rsync -------------------------------------------------------------------
RSYNC_FLAGS=(-a -u --human-readable --itemize-changes)
[[ $DRY -eq 1 ]] && RSYNC_FLAGS+=(-n)

EXCLUDES=(
	--exclude '.DS_Store'
	--exclude '._*'
	--exclude '*.old'
	--exclude 'Screenshot.png'
	--exclude 'save/'
	--exclude 'cache/'
	--exclude 'debug/'
	# --- user content: never pushed (the Arm Mac holds the newer collection) --
	--exclude 'chars/'
	--exclude 'stages/'
	# fonts: engine-shipped and/or user-customized; the remote copy is kept
	--exclude 'font/'
	--exclude 'fonts/'
	--exclude 'sound/'
	--exclude 'video/'
	# --- the character roster lives in data/select.def and is USER content:
	#     the local (Intel) copy is a tiny dev roster; pushing it would wipe the
	#     Arm Mac's full character list. Never sync it. ----------------------
	--exclude 'data/select.def'
	# --- stale/other app bundles --------------------------------------------
	--exclude 'I.K.E.M.E.N-Go_arm.app/'
	--exclude 'I.K.E.M.E.N-Go_Intel.app/'
	--exclude 'I.K.E.M.E.N-Go_nightly.app/'
	--exclude '*.app-old-*'
)

log "Syncing (incremental, no delete, skip remote-newer)..."
set +e
rsync "${RSYNC_FLAGS[@]}" "${EXCLUDES[@]}" "$SRC/" "$DST/"
rc=$?
set -e
# rsync exit 24 == "some source files vanished during transfer" (benign)
if [[ $rc -ne 0 && $rc -ne 24 ]]; then
	echo "ERROR: rsync failed (exit $rc)" >&2
	exit $rc
fi

if [[ $DRY -eq 1 ]]; then
	log "Done (dry-run: nothing was changed)."
else
	log "Done: update pushed to the Arm Mac game folder."
fi

# --- arch sanity: an Intel-only app can't run natively on the Arm Mac --------
APPBIN="$SRC/I.K.E.M.E.N-Go.app/Contents/MacOS/Ikemen_GO_MacOS"
if [[ -f "$APPBIN" ]]; then
	archs="$(lipo -info "$APPBIN" 2>/dev/null || true)"
	if [[ "$archs" != *arm64* ]]; then
		log "WARNING: the app being pushed is NOT arm64/universal:"
		log "         $archs"
		log "         On the Arm Mac it will only run under Rosetta (or not at all),"
		log "         so the scroll feature won't be visible if you launch the"
		log "         arm-native I.K.E.M.E.N-Go_nightly.app instead."
		log "         Re-run with:  bash sync_to_armgame.sh --build   (universal app)"
	fi
fi
