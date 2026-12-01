# dotfiles — system knowledge base & working agreement

This repo is the **single source of truth** for how this machine is configured
beyond the base Fedora install. Everything not part of the stock distribution
should be discoverable from here.

## ⚠️ Pending after `git pull` (Fedora desktop) — added 2026-12-01

Commits `24a37b9`, `3c66c15`, `59cf0f5` were made on the Omarchy MacBook
(branch `omarchy`, see "Other machines" below) and need applying **here**.
Do these steps, verify, log anything unexpected in `docs/problems.md`, then
**delete this whole section and commit** (`docs: applied 2026-12-01 pull steps`).

1. **`.zshrc` moved from the `home` package to a new `zsh` package.** After the
   pull, `~/.zshrc` (and possibly `~/.oh-my-zsh/custom/themes/bira-status.zsh-theme`,
   or the whole `themes` dir if stow folded it) are **dangling symlinks** into
   `home/`. New zsh shells start without the config until this is fixed.
   ```bash
   cd ~/dotfiles
   # Inspect first: only remove links that point into dotfiles/home/
   ls -l ~/.zshrc ~/.oh-my-zsh/custom/themes ~/.oh-my-zsh/custom/themes/bira-status.zsh-theme
   # remove each dangling link that targets .../dotfiles/home/... (rm the link, never -r a real dir)
   stow -n -v --no-folding zsh     # dry run: must report no conflicts
   stow --no-folding zsh
   stow -R home                    # home now only holds .bashrc, .gitconfig
   scripts/stow-audit.sh
   zsh -ic 'alias i sup'           # expect the dnf5 / dnf versions
   ```
   `.zshrc` content is unchanged for Fedora except: `i`/`sup` aliases are now
   inside `if (( $+commands[dnf5] ))`, and it sources `~/.config/zsh/omarchy.zsh`
   only if present (it is not, on Fedora — that file lives on branch `omarchy`).
2. **Zellij scratchpad is now SUPER+Z (was SUPER+S); SUPER+S is unbound.**
   Chosen so both machines share the key (Omarchy owns SUPER+S). In the Hyprland
   session: `hyprctl reload`, then check `hyprctl binds | grep -B2 -A6 zellij`
   shows key `z`, and that nothing else claims SUPER+Z. Gestures are unchanged.
3. **espanso: `keyboard_layout: { layout: us }`** in `config/default.yml`
   (it couldn't auto-detect the layout under Hyprland). `systemctl --user restart espanso`
   and check `journalctl --user -u espanso -b | grep -i layout` no longer warns.
   **Do not** switch `espanso.service` to `graphical-session.target` like the
   MacBook did — that target never starts under Hyprland here (greetd, no uwsm),
   so espanso would never start. Keep the wait-loop unit.

## Other machines

Branch **`omarchy`** = MacBook Air M2 (Asahi, Omarchy). It branches off `master`
and merges `master` back in. Shared, host-safe changes go on `master` first;
Omarchy-only packages (`hypr-omarchy`, `omarchy`, `systemd-omarchy`,
`zsh/.config/zsh/omarchy.zsh`) stay on `omarchy`. See `docs/omarchy.md` there.

## Read this before doing anything

Before diagnosing, configuring, or changing system state, read:

1. **`docs/system-overview.md`** — what this system is built from (Hyprland,
   noctalia, Plasma, greetd, hybrid GPU…), how the pieces interact, and where
   each component's config lives.
2. **`docs/problems.md`** — the running log of issues: what's **solved**, what's
   **still open**, and for each, what was tried that **worked** vs **didn't**.
   Start new work from the open problems so you don't re-tread dead ends.
3. **`SYSTEM.md`** — every change made **outside the stow tree** (`/etc`,
   system units, etc.), with full file contents and how to reapply.

`docs/README.md` is the index for all of the above plus the deep-dive writeups.

## Working agreement (please follow)

- **Log every non-distro change.** Config inside this repo → it's a stow
  package, so committing it is the record. Anything outside the repo (`/etc`,
  `/usr/lib`, system units) → record it in `SYSTEM.md` with full content + a
  reason + how to reapply. User systemd units belong in the `systemd` stow
  package, not hand-placed.
- **Log what you try, not just what works.** Update `docs/problems.md` as you
  go: failed attempts are as valuable as fixes — they stop the next session
  repeating them. Mark each problem solved / open and keep the "tried" list
  current.
- **Prefer the stow-tracked config file** over editing GUI-managed runtime
  state — but check which layer actually wins first. **Noctalia is the
  counter-example:** `~/.local/state/noctalia/settings.toml` (GUI-managed, not
  stowed) **outranks** the stowed `config.toml` per key, so mirroring a change
  into `config.toml` produces silently dead config. There, `config.toml` is only
  the **fresh-machine seed**; live changes go to `settings.toml`, and the theme
  surface is managed by `scripts/desktop-theme/{save,apply,reset}.sh`. See
  `docs/problems.md` → "noctalia config.toml precedence".
- **Verify precedence, don't assume it.** `noctalia config export merged` shows the
  effective config; `NOCTALIA_CONFIG_HOME`/`NOCTALIA_STATE_HOME` let you test
  against a throwaway dir instead of the live session.
- This machine runs **two graphical sessions at once** (Plasma on one VT,
  Hyprland on another) on a **hybrid GPU** — keep that in mind for any
  display/DRM/seat issue.

## Layout

- Top-level dirs are **GNU stow packages** (`hyprland`, `noctalia`, `kitty`,
  `zellij`, `nvim`, `systemd`, …). `stow <pkg>` symlinks them into `$HOME`.
- `docs/` — system overview, problem log, and per-issue deep dives.
- `SYSTEM.md` — out-of-tree (`/etc`) change log.
- **Not stow packages:** `docs/`, `scripts/`, and `themes/` (swappable system-wide
  looks — see `themes/README.md`). Don't `stow` these.
