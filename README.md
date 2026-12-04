# blarblirblur-dotfiles

Personal **Niri + Noctalia** rice, shell and app configs, kept as a
**restore kit** for when I move to a new machine.

Layout mirrors `$HOME` so restoring is a copy, not a puzzle:

| Path in repo | Lands at |
| --- | --- |
| `config/` | `~/.config/` |
| `home/` | `~/` (`.zshrc`, `.zshenv`, `.zprofile`, `.gitconfig`, `.Xresources`) |
| `share/` | `~/.local/share/` (local Noctalia plugins such as `noctalia-local-plugins/`) |
| `state/` | `~/.local/state/` (Noctalia `settings.toml`, `state.toml`, `wallpaper_shuffle.json`) |
| `themes/` | `~/.themes/` |
| `system/` | `/` — the small system layer (see `system/README.md`) |

Helper directories (`patches/`, `scripts/`) stay in the repo root and are used on demand (`scripts/install-undershell.sh`, `scripts/wallpapers.sh`).

## What's inside

- **Niri**: `config.kdl` + `noctalia.kdl`
- **Noctalia**: shell config (`config.toml`) and restorable state
- **Desktop music (`local/glassy-music` + `undershell`)**: flexible Noctalia desktop widgets (`visualizer`, `lyrics`, `player`) backed by patched GLES 3 `undershell` (`patches/undershell-glassy-music.patch` + `scripts/install-undershell.sh`) for Beautiful Lyrics styling, 3D wallpaper depth, and live Noctalia palette sync
- **Terminal / TUI**: `kitty/`, `btop/`, `fastfetch/`, `zathura/`, `starship.toml`, `fontconfig/`
- **Toolkit theming**: `gtk-3.0/`, `gtk-4.0/`, `Kvantum/`, `qt5ct/`, `qt6ct/`, `themes/Flat-Remix-*`
- **Xdg glue**: portals conf, `mimeapps.list`, `user-dirs.dirs`, `xdg-terminals.list`
- **Shell + git**: `home/.zshrc` and friends (oh-my-zsh based)
- **AI tooling**: `config/opencode/` (no `node_modules`)
- `config/systemd/user/hermes-gateway.service` (paths use the `%h` specifier)
- **System layer**: `system/` — zram/THP memory tuning, the power-policy
  daemon, battery threshold, USB automount, and their systemd units

Verified before every push: no credentials, no history, no machine state.

## Requirements

Arch / CachyOS, `base-devel`, and a Wayland-capable GPU. This setup needs
`niri` **≥ 25.08** for `background-effect` (blur), which is stable in
**26.04**; on a distro without a bleeding-edge repo install `niri-git` instead.

Fonts come from packages, never from files: `ttf-jetbrains-mono-nerd`,
`noto-fonts-emoji`, `otf-space-grotesk`.

## Install

```bash
git clone <this-repo-url> ~/dotfiles
cd ~/dotfiles
./install.sh --dry-run     # see exactly what would be touched
./install.sh               # packages, then configs (prompts before overwriting)
./install.sh --system      # same, plus system/ (asks for sudo)
```

`install.sh` prompts before overwriting when interactive; otherwise it backs
up to `~/.dotfiles-backup-<ts>` and overwrites. Flags: `--dry-run`, `--no-packages`, `--force`, `--system`.

`install.sh` never touches anything outside `$HOME`. `--system` hands that
half to `system/install-system.sh`, which backs up to
`/var/backups/dotfiles-system-<ts>/` and is dry-runnable on its own.

Package sets are curated, not a dump of `pacman -Qqe`:

- `packages/niri-core.txt` — the rice itself (official repos)
- `packages/apps.txt` — daily apps (official repos)
- `packages/aur.txt` — AUR only: `yay -S --needed - < packages/aur.txt`
- `packages/system.txt` — only needed with `--system`

## After install (manual, by design)

1. **Monitors.** Open `~/.config/niri/config.kdl` and set your output name,
   mode and scale.
2. **Display manager.** `sudo systemctl enable --now sddm`.
3. **Session services.** `systemctl --user enable --now pipewire wireplumber`,
   then re-login so portals and `xwayland-satellite` pick up the session.
4. **Wallpapers.** `./scripts/wallpapers.sh` clones the reference collection
   into `~/Pictures/Wallpapers`. Your own URLs go in
   `scripts/wallpapers.personal.txt` (gitignored), then run with `--with-personal`.
5. **Credentials — none live here.** Recreate them: `gh auth login`, a fresh
   SSH key, `opencode auth login`, and `export CONTEXT7_API_KEY=...` for the
   Context7 MCP header.
6. **Shell.** `chsh -s /usr/bin/zsh`. oh-my-zsh and the `zsh-autosuggestions`
   and `zsh-syntax-highlighting` plugins are cloned by `install.sh` automatically.
7. **Desktop music & Noctalia plugins.** If `./install.sh` was run with `--no-packages`, build and enable patched `undershell` with `./scripts/install-undershell.sh` and `systemctl --user enable --now undershell.service`. Then sync Noctalia's remote plugin catalogs: `noctalia msg plugins update official && noctalia msg plugins update community`.

### Make it yours

- Set your git identity in `~/.gitconfig.local` (`name` / `email`) — `install.sh`
  creates it from a template and it is never committed.
- Set your monitor output in `config/niri/config.kdl`.
- Make sure `codebase-memory-mcp` is on `PATH` — `config/opencode/` calls it by name.
- Point the Noctalia wallpaper directory (`config/noctalia/config.toml`) at your
  own folder if `~/Pictures/Wallpapers` is not where yours live.

## Credits

- [RanXom/glassy-niri](https://github.com/RanXom/glassy-niri) — asal ide
  blur/glass dan struktur keybind Niri yang jadi dasar `config/niri/config.kdl`.
  Repo ini adalah adaptasi untuk satu panel laptop + Noctalia v5, bukan karya
  orisinal untuk bagian tata letaknya.
- [EternalSelf-2328/undershell](https://github.com/EternalSelf-2328/undershell) — engine GLES 3 desktop widgets (`visualizer`, `lyrics`, `now_playing`, dan 3D depth mask) yang dipatch di `patches/undershell-glassy-music.patch`.

## Deliberately excluded

- Monitor outputs, wallpaper files, and Noctalia notification/clipboard history
- Credentials: `~/.ssh`, `~/.gnupg`, `~/.config/gh`, Context7 token, gh keyring
- `~/.icons` (≈660 MB — reinstall via package)
- Leftovers from the previous desktop: Hyprland, Caelsetia, illogical-impulse, KDE
- `node_modules/` anywhere; app data and caches in general

If something is missing, it was almost certainly a decision, not an oversight.
