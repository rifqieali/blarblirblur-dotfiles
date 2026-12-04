#!/usr/bin/env bash
# install.sh — restore this dotfiles repo onto a new Arch/CachyOS machine.
#
# Usage:
#   ./install.sh              # full install: packages + configs (asks before overwrite)
#   ./install.sh --dry-run    # print what would happen, touch nothing
#   ./install.sh --no-packages
#   ./install.sh --force      # overwrite without asking
#   ./install.sh --system     # also apply system/ (needs sudo, touches /etc)
#
# The repo layout maps 1:1 onto $HOME:
#   config/      -> ~/.config/
#   home/        -> ~/            (dotfiles)
#   share/       -> ~/.local/share/
#   state/       -> ~/.local/state/
#   themes/      -> ~/.themes/

set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_DIR="$HOME/.dotfiles-backup-$(date +%Y%m%d-%H%M%S)"

DRY_RUN=0
INSTALL_PACKAGES=1
INSTALL_SYSTEM=0
FORCE=0

for arg in "$@"; do
  case "$arg" in
    --dry-run)     DRY_RUN=1 ;;
    --no-packages) INSTALL_PACKAGES=0 ;;
    --system)      INSTALL_SYSTEM=1 ;;
    --force)       FORCE=1 ;;
    -h|--help)     sed -n '2,22p' "$0"; exit 0 ;;
    *) echo "unknown flag: $arg" >&2; exit 2 ;;
  esac
done

log()  { printf '%s\n' "$*"; }
run()  { if (( DRY_RUN )); then log "  [dry-run] $*"; else "$@"; fi; }

# copy_tree <src> <dst> : mirror src into dst, backing up collisions first
copy_tree() {
  local src="$1" dst="$2"
  log "==> $src -> $dst"
  ( cd "$src" && find . -mindepth 1 -print0 ) | while IFS= read -r -d '' rel; do
    local s="$src/$rel" d="$dst/$rel"
    if [[ -d "$s" ]]; then
      run mkdir -p "$d"
      continue
    fi
    if [[ -e "$d" ]] && ! cmp -s "$s" "$d"; then
      if (( FORCE )); then
        :
      elif [[ -t 0 ]]; then
        read -r -p "    overwrite $d ? [y/N] " ans
        [[ "$ans" == [yY]* ]] || { log "    skipped"; continue; }
      fi
      run mkdir -p "$BACKUP_DIR/$(dirname "$rel")"
      run cp -a "$d" "$BACKUP_DIR/$rel"
    fi
    run mkdir -p "$(dirname "$d")"
    run cp -a "$s" "$d"
  done
}

# read_pkgs <file> : package names, comments and blank lines stripped out
read_pkgs() { grep -vE '^[[:space:]]*(#|$)' "$1" || true; }

if (( INSTALL_PACKAGES )); then
  log "==> Packages (official repos)"
  mapfile -t core < <(read_pkgs "$REPO_DIR/packages/niri-core.txt")
  if (( ${#core[@]} )); then run sudo pacman -S --needed "${core[@]}"; fi
  mapfile -t apps < <(read_pkgs "$REPO_DIR/packages/apps.txt")
  if (( ${#apps[@]} )); then run sudo pacman -S --needed "${apps[@]}"; fi

  if (( INSTALL_SYSTEM )); then
    mapfile -t syspkgs < <(read_pkgs "$REPO_DIR/packages/system.txt")
    if (( ${#syspkgs[@]} )); then run sudo pacman -S --needed "${syspkgs[@]}"; fi
  fi

  if command -v yay >/dev/null 2>&1; then
    log "==> Packages (AUR)"
    mapfile -t aur < <(read_pkgs "$REPO_DIR/packages/aur.txt")
    if (( ${#aur[@]} )); then run yay -S --needed "${aur[@]}"; fi
  else
    log "!! yay not found — install it and then run:"
    log "   yay -S --needed - < $REPO_DIR/packages/aur.txt"
  fi
fi

log "==> oh-my-zsh + plugins"
[[ -d "$HOME/.oh-my-zsh" ]] || run git clone --depth=1 https://github.com/ohmyzsh/ohmyzsh.git "$HOME/.oh-my-zsh"
ZC="$HOME/.oh-my-zsh/custom/plugins"
[[ -d "$ZC/zsh-autosuggestions" ]] || run git clone --depth=1 https://github.com/zsh-users/zsh-autosuggestions "$ZC/zsh-autosuggestions"
[[ -d "$ZC/zsh-syntax-highlighting" ]] || run git clone --depth=1 https://github.com/zsh-users/zsh-syntax-highlighting "$ZC/zsh-syntax-highlighting"

log "==> git identity"
GCL="$HOME/.gitconfig.local"
if [[ ! -f "$GCL" ]]; then
  printf -v GCL_TEMPLATE '# Isi identitas git kamu (jangan di-commit)\n[user]\n\tname =\n\temail =\n'
  if (( DRY_RUN )); then
    log "  [dry-run] create $GCL (name/email template)"
  else
    printf '%s' "$GCL_TEMPLATE" > "$GCL"
    log "   created $GCL — fill in name/email"
  fi
fi

copy_tree "$REPO_DIR/config" "$HOME/.config"
copy_tree "$REPO_DIR/home"   "$HOME"
copy_tree "$REPO_DIR/share"  "$HOME/.local/share"
copy_tree "$REPO_DIR/state"  "$HOME/.local/state"
copy_tree "$REPO_DIR/themes" "$HOME/.themes"

SETTINGS_TOML="$HOME/.local/state/noctalia/settings.toml"
if [[ -f "$SETTINGS_TOML" ]] && grep -q 'location = "~/.local/share/noctalia-local-plugins"' "$SETTINGS_TOML"; then
  if (( DRY_RUN )); then
    log "  [dry-run] expand ~/.local/share/noctalia-local-plugins path in $SETTINGS_TOML"
  else
    sed -i "s|location = \"~/.local/share/noctalia-local-plugins\"|location = \"$HOME/.local/share/noctalia-local-plugins\"|" "$SETTINGS_TOML"
  fi
fi

if (( INSTALL_PACKAGES )); then
  if [[ ! -x "$HOME/.local/bin/undershell" ]]; then
    log "==> Building patched undershell (desktop visualizer + Beautiful Lyrics)"
    if (( DRY_RUN )); then
      "$REPO_DIR/scripts/install-undershell.sh" --dry-run
    else
      "$REPO_DIR/scripts/install-undershell.sh"
    fi
  else
    log "==> ~/.local/bin/undershell already installed (run ./scripts/install-undershell.sh to rebuild)"
  fi
fi

if (( INSTALL_SYSTEM )); then
  log "==> System layer"
  run sudo "$REPO_DIR/system/install-system.sh"
fi

if [[ -d "$BACKUP_DIR" ]]; then
  log "==> Previous files backed up to $BACKUP_DIR"
fi

cat <<'EOF'

==> Manual steps (cannot be automated)
  1. Edit ~/.config/niri/config.kdl  -> set your monitor output name/scale/mode.
  2. Enable display manager:  sudo systemctl enable --now sddm
  3. Session services:        systemctl --user enable --now pipewire wireplumber
     (a user session restart / re-login is usually needed)
  4. Wallpapers:              ./scripts/wallpapers.sh
  5. Credentials are NOT in this repo. Re-auth by hand:
       gh auth login
       ssh-keygen -t ed25519 -C "you@host"  (then add the pubkey)
       opencode auth login / context7 API key -> export CONTEXT7_API_KEY=...
  6. Default shell:           chsh -s /usr/bin/zsh
  7. Desktop music & plugins:
       ./scripts/install-undershell.sh        (if skipped above)
       systemctl --user enable --now undershell.service
       noctalia msg plugins update official && noctalia msg plugins update community
EOF
