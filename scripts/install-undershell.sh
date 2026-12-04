#!/usr/bin/env bash
# install-undershell.sh — clone upstream undershell at pinned base commit,
# apply our Beautiful Lyrics + live Noctalia palette patch, build, test, and install.
#
# Usage:
#   ./scripts/install-undershell.sh              # clone/patch/build/test/install
#   ./scripts/install-undershell.sh --dry-run    # print what would happen, touch nothing
#   ./scripts/install-undershell.sh --skip-tests # skip meson test
#
# Environment overrides:
#   UNDERSHELL_SRC=/path/to/checkout   default: ~/.local/src/undershell

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd)"
UPSTREAM_URL="https://github.com/EternalSelf-2328/undershell.git"
BASE_COMMIT="1af153f70bcf50c1c7993f1831cf949ecd24c313"
SRC_DIR="${UNDERSHELL_SRC:-$HOME/.local/src/undershell}"
PATCH_FILE="$REPO_DIR/patches/undershell-glassy-music.patch"

DRY_RUN=0
SKIP_TESTS=0

for arg in "$@"; do
  case "$arg" in
    --dry-run)    DRY_RUN=1 ;;
    --skip-tests) SKIP_TESTS=1 ;;
    -h|--help)    sed -n '2,12p' "$0"; exit 0 ;;
    *) echo "unknown flag: $arg" >&2; exit 2 ;;
  esac
done

log() { printf '%s\n' "$*"; }
run() { if (( DRY_RUN )); then log "  [dry-run] $*"; else "$@"; fi; }

[[ -f "$PATCH_FILE" ]] || { echo "patch not found: $PATCH_FILE" >&2; exit 1; }

log "==> undershell source ($SRC_DIR)"
if [[ ! -d "$SRC_DIR/.git" ]]; then
  run mkdir -p "$(dirname "$SRC_DIR")"
  run git clone "$UPSTREAM_URL" "$SRC_DIR"
  run git -C "$SRC_DIR" checkout "$BASE_COMMIT"
  run git -C "$SRC_DIR" apply "$PATCH_FILE"
else
  if git -C "$SRC_DIR" apply --reverse --check "$PATCH_FILE" >/dev/null 2>&1; then
    log "    patch already applied in $SRC_DIR"
  else
    if [[ -n "$(git -C "$SRC_DIR" status --porcelain)" ]]; then
      echo "!! $SRC_DIR has uncommitted changes that do not match $PATCH_FILE" >&2
      echo "   Clean or commit $SRC_DIR first, then re-run." >&2
      exit 1
    fi
    run git -C "$SRC_DIR" fetch origin
    run git -C "$SRC_DIR" checkout "$BASE_COMMIT"
    run git -C "$SRC_DIR" apply "$PATCH_FILE"
  fi
fi

log "==> meson setup ($SRC_DIR/build)"
MESON_ARGS=(
  "--prefix=$HOME/.local"
  "--buildtype=release"
  "-Ddev_paths=false"
  "-Dgnome_extension=false"
)
if [[ -f "$SRC_DIR/build/build.ninja" ]]; then
  run meson setup --reconfigure "$SRC_DIR/build" "$SRC_DIR" "${MESON_ARGS[@]}"
else
  run meson setup "$SRC_DIR/build" "$SRC_DIR" "${MESON_ARGS[@]}"
fi

log "==> meson compile"
run meson compile -C "$SRC_DIR/build"

if (( ! SKIP_TESTS )); then
  log "==> meson test"
  run meson test -C "$SRC_DIR/build" --print-errorlogs
fi

log "==> meson install"
run meson install -C "$SRC_DIR/build"

if command -v systemctl >/dev/null 2>&1 && systemctl --user show-environment >/dev/null 2>&1; then
  log "==> systemd user service"
  run systemctl --user daemon-reload
  run systemctl --user enable undershell.service
  if [[ -n "${WAYLAND_DISPLAY:-}" ]]; then
    run systemctl --user restart undershell.service
  fi
else
  log "!! systemd user session unavailable — enable later with:"
  log "   systemctl --user enable --now undershell.service"
fi
