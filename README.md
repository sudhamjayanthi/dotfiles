# dotfiles

Backup of desktop, shell, editor, and Apple Silicon (14" M1 Pro / J314) Linux configuration from Fedora Linux Asahi Remix 42 (kernel `6.19.14-400.asahi.fc42.aarch64+16k`), structured so an agent (e.g. `agy`) can restore or adapt it onto a fresh Fedora Asahi or Omarchy/Arch install.


## Nothing OS Skin Showcase

- **Waybar** — Dual-pill notch-split bar (`•  ••  •••  ••••  •••••`) in `Nothing Font (5x7)` with `#D71921` accents.
- **wlogout** — Active dark graphite (`#1B1D1F`) overlay with custom 11×11 dot-matrix SVG icons (`.config/wlogout/icons/`, subtle ghost-dot grid, `#D71921` power glyph, white hover variants). Fixed GTK3 CSS (removed invalid `transform`, corrected font name to `"Nothing Font (5x7)"`).

| Before (stock apps + sharp Hyprland) | After (Nothing OS frosted-glass preview) |
| :---: | :---: |
| ![Before showcase](screenshots/01-before-showcase.png) | ![Nothing OS showcase](screenshots/02-nothing-showcase.png) |

![wlogout Nothing OS dot-matrix overlay](screenshots/04-wlogout-dotted.png)

## Layout

- `.config/` — Hyprland, Waybar (including pre-notch-split backup), Kitty, Kanshi, wlogout, nwg-panel, i3, Neovim, btop, neofetch, GTK-3 bookmarks, OpenCode (`cli.json`, `package.json`, `bun.lock`), Cursor (`settings.json`), `mimeapps.list`, `monitors.xml`, `pavucontrol.ini`, `rygel.conf`, `user-dirs.dirs`, and wallpaper (`background`).
- `home/` — `.bashrc`, `.bash_profile`, `.bash_logout`, `.profile`, `.gitconfig`, `.Xresources`, `.xintrc`.
- `.fonts/` — Custom font files (67 MB: `AppleColorEmoji.ttf`, `DroidSansMNerdFont*`, `NotoSans*`, `nothing-font.ttf`).
- `codex/` — `config.toml` (no auth/history/sessions).
- `screenshots/` — Before/after Nothing OS skin & `wlogout` showcase images.
- `scripts/` — Asahi battery scripts and playbook (`asahi-battery-audit.sh`, `ultra-battery-toggle.sh`, `update-asahi-kernel.sh`, `asahi-battery-ultra-playbook.md`).
- `system/` — Reference snapshots only: `grub.default`, `kernel-cmdline`, `proc-cmdline.txt`, `fonts-list.txt`, and `rpm-packages.txt`.

## Intentionally Excluded

No secrets, tokens, auth files, keyrings, browser profiles, caches, `autokey` phrases, or `opencode/service.json` (contains a password) are included.

## Notes for Restoring on a Fresh Install

1. **Copy user configs** (`.config/*` → `~/.config/`, `home/*` → `~/`, `codex/config.toml` → `~/.codex/`, `scripts/*` → `~/code/`). Adapt paths if username changes from `sdm`.
2. **Do NOT blindly copy `system/grub.default` or `system/kernel-cmdline`:**
   - They are from Fedora Asahi 42 with a specific root UUID.
   - To enable the **notch** on kernel 6.18.10+ / 6.19+, use **`appledrm.show_notch=1`** (NOT the old `apple_dcp.show_notch=1`). On a 14" M1 Pro, full panel height is `3024x1964` (top 74 px / 37 px logical at 2× is the notch area).
   - Do **not** re-add `module_blacklist=macsmc_power initcall_blacklist=macsmc_power_driver_init` on newer kernels that fix the macOS SMC firmware mismatch.
3. **Fonts:** Copy `.fonts/*` → `~/.local/share/fonts/` (or `~/.fonts/`) and run `fc-cache -fv`. (`system/fonts-list.txt` lists them.)
4. **Packages:** Use `system/rpm-packages.txt` as a reference checklist when reinstalling apps (note: the original Fedora 42 snapshot had duplicate RPM versions from an interrupted upgrade).
