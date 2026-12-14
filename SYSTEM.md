# System-level changes

Changes made outside of the dotfiles stow tree. These require manual re-application on a fresh install.

> Start at **`CLAUDE.md`** (repo root) and **`docs/`** for the full system
> overview and problem log. Deep-dive diagnosis of the recurring Hyprland/Plasma
> issues (greeter ghost, hybrid GPU, Lua-config gotchas) lives in
> **`docs/hyprland-plasma-diagnosis.md`**.

---

## `/etc/systemd/logind.conf.d/kill-sessions.conf`

```ini
[Login]
KillUserProcesses=yes
```

**Why:** Without this, logind abandons session scopes instead of killing them when a Hyprland session exits or crashes. This leaves `ksecretd` (started by `pam_kwallet5`) orphaned in a "closing" state, accumulating stale sessions and Hyprland sockets under `/run/user/1000/hypr/`.

**To reapply:**
```
sudo mkdir -p /etc/systemd/logind.conf.d
sudo tee /etc/systemd/logind.conf.d/kill-sessions.conf <<'EOF'
[Login]
KillUserProcesses=yes
EOF
sudo systemctl reload systemd-logind
```

---

## User systemd overrides — managed via `dotfiles/systemd` stow package

These are version-controlled in `dotfiles/systemd/` and applied with `stow --no-folding systemd` from the dotfiles root. **Must use `--no-folding`** — standard stow creates directory symlinks which systemd does not follow for drop-in discovery.

Full units in repo (no packaged equivalent exists): `bluetooth-unblock.service`, `power-profile-auto.service`, `espanso.service`.

> **Never run `systemctl --user disable` (or `reenable`) on a stow-symlinked unit.** systemd treats a symlinked unit file as a *linked* unit and **deletes the stow symlink**. It ate `espanso.service` once. Restow to recover, then create the `.wants/` symlink by hand:
> ```
> ln -sfn ~/dotfiles/systemd/.config/systemd/user/espanso.service \
>   ~/.config/systemd/user/default.target.wants/espanso.service
> ```
> Units whose fragment lives in `/usr/lib` (voxtype) are safe to `systemctl enable` normally.

Drop-ins in repo (symlinked to `~/.config/systemd/user/`):
- `drkonqi-coredump-launcher@.service.d/rate-limit.conf` — rate-limits KDE crash reporter to prevent runaway instances
- `app-org.kde.xwaylandvideobridge@autostart.service.d/kde-only.conf` — prevents xwaylandvideobridge autostarting under Hyprland
- `plasma-xdg-desktop-portal-kde.service.d/not-hyprland.conf` — prevents KDE portal conflicting with xdg-desktop-portal-hyprland
- `xdg-desktop-portal-hyprland.service.d/hyprland-only.conf` — prevents Hyprland portal starting in KDE sessions (mirror of the above; `portals.conf` `default=hyprland;kde;gtk` was activating it for all sessions)

> **Do NOT add `Restart=on-failure` to `wayland-wm@hyprland.desktop.service`.** It was tried and reverted. The Hyprland 0.55.4 SIGSEGVs are *shutdown* crashes (stack: `main` → `CCompositor::cleanup()` → `wl_display_destroy_clients`), triggered when special-workspace windows (zellij/jjserver) unmap during teardown. noctalia logout runs `hyprctl dispatch exit`, so logout itself hits this crash path and exits non-zero. With `Restart=on-failure`, systemd would relaunch Hyprland on logout instead of letting `OnFailure=wayland-session-shutdown.target` end the session — i.e. it breaks logout. The crash is benign for running sessions (it only fires while Hyprland is already exiting); logout still completes via the OnFailure path. Real fix is an upstream Hyprland patch (none available in the lionheartp COPR as of 0.55.4).

---

## `/etc/keyd/default.conf`

```ini
[ids]
*

[main]
capslock = overload(meta, esc)

# Right Ctrl becomes F13, a key no physical keyboard has and no application binds.
# Hyprland uses it as the bare push-to-talk key for voxtype dictation
# (hyprland/.config/hypr/modules/voxtype.lua). A bare key has no modifier, so
# there is no release-order trap: SUPER + D only stopped recording if D was
# released before SUPER.
rightcontrol = f13
```

**Why `capslock = overload(meta, esc)`:** Caps Lock acts as Meta when held and
Escape when tapped. Predates this entry; it was running untracked.

**Why remap at all:** push-to-talk needs a key with no modifier. Measured
on `SUPER + D`: the `release` bind fires only when `D` is released **before**
`SUPER`. Release `SUPER` first and it never fires, the recording runs to the 60s
`max_duration_secs`, and the next press reads as a toggle. Bare `Pause`,
`Scroll_Lock` and `F13` all failed to reach Hyprland from this keyboard (no such
physical keys), so keyd synthesises one.

**Hyprland must bind it by KEYCODE, not by name.** keyd emits Linux keycode 183
(confirmed by reading `/dev/input/event22`, the keyd virtual keyboard, raw).
Hyprland takes xkb keycodes, which are Linux + 8, so the bind is `code:191` in
`hyprland/.config/hypr/modules/voxtype.lua`. `hl.bind("F13", ...)` by name is NOT
equivalent — the US xkb layout assigns no keysym above F12.

> **Do not trust `hyprctl binds -j` for a keycode bind.** It reports `"key": ""`
> and `"keycode": 0`, which looks like a dead bind and is not. Acting on that
> reading already broke dictation once. Verify by dictating and checking
> `journalctl --user -u voxtype`, never by reading the bind table.

**To reapply:**
```
sudo tee /etc/keyd/default.conf <<'EOF'
[ids]
*

[main]
capslock = overload(meta, esc)
rightcontrol = f13
EOF
sudo keyd reload
keyd list-keys | tr ' ' '\n' | grep -x -E 'rightcontrol|f13'   # verify names
```

`keyd` is a system service (`systemctl is-active keyd`). It reads `/etc/keyd/`,
which stow cannot own, so this file has to be reapplied by hand on a fresh install.

---

## `/usr/bin/voxtype` → Vulkan engine (GPU transcription)

`/usr/bin/voxtype` is a **root-owned symlink** the RPM points at one of the engine
variants in `/usr/lib/voxtype/`. Default after install is `voxtype-onnx-avx2` (CPU).

```
/usr/bin/voxtype -> /usr/lib/voxtype/voxtype-vulkan
```

**Why:** whisper ran on the CPU (`whisper_backend_init_gpu: no GPU found`,
`use gpu = 0`). Measured on the same 17.8s clip, same model (`base.en`):
**CPU 1.05s, GPU 0.08s.** (The clip is ambient noise, so the decode pass is
trivial and the number mostly reflects the encoder, which is the part that
scales with audio length.)

**Why Vulkan and not CUDA:** the ONNX GPU variants (`voxtype-onnx-cuda-12/13`,
`migraphx`) require **AVX-512**, and Meteor Lake exposes none (`grep avx512
/proc/cpuinfo` is empty). `voxtype setup gpu --enable` refuses for that reason.
The Whisper Vulkan variant has no such requirement. Cost of the switch: the ONNX-only
engines (parakeet, moonshine, sensevoice, paraformer, dolphin, omnilingual) become
unavailable. We use whisper, so that is free.

**Device selection is NOT done here, and NOT with `VOXTYPE_VULKAN_DEVICE`.** That
variable was tried first, as a `voxtype.service.d/gpu.conf` drop-in — it is what
`voxtype setup gpu --status` tells you to use. It does not work on this machine.
`systemctl --user show voxtype -p Environment` confirmed the daemon had
`VOXTYPE_VULKAN_DEVICE=nvidia`, and whisper still logged `gpu_device = 0` and loaded
onto `Vulkan0`, the Intel Arc iGPU. The binary translates the variable into
`VK_LOADER_DRIVERS_SELECT`, and that filter did not take: ggml still enumerated both
devices. The drop-in was deleted rather than kept as dead config.

What actually works is `gpu_device = 1` in `voxtype/.config/voxtype/config.toml`
(stow package `voxtype`). Verify after any driver change:

```
journalctl --user -u voxtype | grep -E 'ggml_vulkan|Vulkan[01] total size'
```

`Vulkan1 total size` means the RTX 500 Ada. `Vulkan0` means it fell back to the iGPU,
and the index moved.

**To reapply:**
```
sudo voxtype setup onnx --disable
sudo voxtype setup gpu --enable
voxtype info variants          # confirm: Active: Whisper (Vulkan)
```

**An RPM update resets this** — the symlink is packaged. Re-run the two commands
after every `voxtype` upgrade, and check with `voxtype info variants`.

---

### `akonadi_control.service` → `/dev/null` (mask — not in stow, stow can't handle absolute symlinks)

**Why:** Disables Akonadi (KDE's PIM data broker). Not used outside of KDE apps.

**To reapply:**
```
ln -s /dev/null ~/.config/systemd/user/akonadi_control.service
```

---

## Display manager: greetd + tuigreet (replaces plasma-login-manager) — fixes the greeter ghost

**Root cause of the ghost** (full detail in `hyprland-plasma-diagnosis.md` Issue 1): the
Plasma login manager's `kwin_wayland` greeter leaves its framebuffer on a hardware overlay
plane when handing off to Hyprland; Hyprland/aquamarine on this Intel i915 never disables
the inherited plane, so the dead greeter image stays composited over the desktop. This is
an upstream aquamarine+i915 plane-state bug — no Hyprland command clears it.

**Proper fix: stop running a compositor-based greeter at all.** `tuigreet` runs directly
on the console TTY (no Wayland compositor → no overlay plane to leak). plasma-login-manager
is disabled (not removed — re-enableable for fallback). An earlier VT-switch workaround
(scratch `getty@tty8` + sudoers + an autostart script) was **removed** when this replaced it.

### Packages
```
sudo dnf install -y greetd tuigreet
```

### `/etc/greetd/config.toml`
```toml
[terminal]
vt = 1

[default_session]
command = "tuigreet --remember --remember-user-session --asterisks --time --time-format '%a %d %b   %H:%M' --greeting 'Welcome back, Johan' --sessions /usr/share/wayland-sessions --window-padding 2 --container-padding 2 --prompt-padding 1 --power-shutdown 'systemctl poweroff' --power-reboot 'systemctl reboot' --theme 'border=blue;title=lightblue;greet=lightcyan;prompt=lightmagenta;time=lightblue;action=blue;button=magenta;text=white;input=lightcyan'"
user = "greetd"
```
`--remember` pre-fills the last user; `--remember-user-session` remembers the last DE per
user. Session picker lists everything in `/usr/share/wayland-sessions` (Hyprland, Hyprland
uwsm-managed, Plasma) — pick "Hyprland (uwsm-managed)" to keep the uwsm setup.

### Supporting setup
```
# cache dir for --remember* (must be owned by the greeter user)
sudo mkdir -p /var/cache/tuigreet && sudo chown greetd:greetd /var/cache/tuigreet && sudo chmod 0755 /var/cache/tuigreet
# greeter user needs vt/input access
sudo usermod -aG video,input greetd
# switch the display manager
sudo systemctl disable plasmalogin
sudo systemctl enable greetd
# recovery console (so a greetd failure can't lock you out — Ctrl+Alt+F2)
sudo systemctl enable getty@tty2
```

> **Superseded 2026-09-23:** `command` now starts `/usr/local/bin/tuigreet-themed`
> instead of `tuigreet`. See "greetd: noctalia colors on the tuigreet greeter" below.

### Recovery if greetd fails to start on boot
Switch to tty2 (Ctrl+Alt+F2), log in, then revert:
`sudo systemctl disable greetd && sudo systemctl enable plasmalogin && sudo reboot`
(plasmalogin is still installed; the ghost returns but you get a graphical login back.)

---

## `/etc/libinput/local-overrides.quirks`

```
# Local libinput quirk override.
#
# Reason: the ACPI Lid Switch (PNP0C0D) on this laptop spuriously reports
# CLOSED whenever libinput re-adds the device — which happens on every VT
# switch / seat re-activation. Hyprland (via aquamarine) reacts by disabling
# the internal eDP-1 panel, so switching to the Hyprland TTY left the laptop
# screen powered off ("dead"). Marking the lid switch write_open tells libinput
# the switch is unreliable and to force the open state, preventing the bogus
# eDP blanking.
#
# Device: Bus=0019(host) Vendor=0000 Product=0005 Name="Lid Switch"
#         Phys=PNP0C0D/button/input0

[NWU Lid Switch Unreliable]
MatchName=Lid Switch
MatchVendor=0x0000
MatchProduct=0x0005
AttrLidSwitchReliability=write_open
```

**Why:** Switching to the Hyprland TTY repeatedly left the internal laptop
panel (eDP-1) powered off. The compositor was healthy and the modeset
succeeded (`Restoring crtc 149 … 1920x1080@60`), but the Lid Switch
(`PNP0C0D`) was re-added by libinput on every VT switch and read as *closed*
despite ACPI reporting `open`, so aquamarine disabled eDP-1 right after
enabling it (`drm: Disabling output eDP-1`). `write_open` marks the switch
unreliable so libinput forces the open state.

**Correction 2026-11-20:** the first version had `MatchBus=host`. libinput
does not accept `host` as a `MatchBus` value, so the file failed to parse.
A parse failure makes libinput drop **all** quirks, including the stock files in
`/usr/share/libinput`. From 25 June to 20 November no quirk applied (lid,
touchpad, keyboard). Hyprland logged `Failed to load the device quirks`.
The `MatchBus` line is now removed. `sudo libinput debug-events --verbose`
now shows `Lid Switch: will write switch open events` and no quirk error.

**To reapply:**
```
sudo install -D -m 0644 <this-file> /etc/libinput/local-overrides.quirks
```
Takes effect when the lid switch device is next added (next VT switch or
reboot); no rebuild needed. If `write_open` proves insufficient, the stronger
option is a udev rule setting `LIBINPUT_IGNORE_DEVICE=1` on the Lid Switch.

---

## `/usr/share/noctalia/assets/templates/hyprland/hyprland.lua` — inactive border color

> **SUPERSEDED 2026-10-20.** `hyprland/.config/hypr/modules/borders.lua` now sets
> `inactive_border = primary` after `apply_theme()`, inside the stow tree. The
> patch below is no longer needed and does not need reapplying after a noctalia
> update. The package file is still patched today. Leaving it is harmless, or
> return it to stock with `sudo dnf reinstall noctalia`.

Package file from `noctalia` (matugen-style template noctalia renders into
`~/.config/hypr/noctalia.lua`, symlinked from this repo's `hyprland` stow
package). Not part of the stow tree, so a package update will overwrite it
back to stock.

**Change:** line 13, `inactive_border` set to `primary` instead of `surface`:
```lua
general = {
    col = {
        active_border = primary,
        inactive_border = primary,
    },
},
```

**Why:** Cosmetic preference — inactive window borders should use the accent
(`primary`) color instead of the neutral `surface` color.

**To reapply** (e.g. after a noctalia package update resets the file):
```
sudo sed -i 's/inactive_border = surface,/inactive_border = primary,/' \
  /usr/share/noctalia/assets/templates/hyprland/hyprland.lua
```
Then re-render the templates for the current palette:
```
noctalia msg templates-apply
```

---

## noctalia package source — Fedora `noctalia` from `updates` (versionlock removed)

**Current state (2026-10-03).** `noctalia-5.2.0-1.fc44` from Fedora `updates`.
`/etc/dnf/versionlock.toml` is empty (`packages = []`). No noctalia lock is active.

**History.** From 2026-09-05 to 2026-10-03, `/etc/dnf/versionlock.toml` held
`noctalia-git` (copr lionheartp/Hyprland) at `5.0.1^1.f95e95c`, the upstream
v5.0.1 release commit. At that time no repo shipped a stable build of v5.0.1
(Fedora `updates` had 5.0.0~beta.10). The lock stopped `dnf upgrade` from
moving onto later git snapshots. The lock covered `noctalia-git`,
`noctalia-git-bash-completion` and `noctalia-git-zsh-completion`.

**Why it was removed.** On 2026-10-03 Fedora `updates` shipped stable
`noctalia` 5.2.0, which was the exit condition for the lock. Repo state on that date:

| Repo | Package | Version |
|---|---|---|
| updates (Fedora) | `noctalia` | 5.2.0 ← installed |
| terra | `noctalia` | 5.0.0~beta.9 (stale) |
| terra | `noctalia-nightly` | 5.2.1^20261003git.6368599 |
| copr lionheartp/Hyprland | `noctalia-git` | 5.2.1^3.064476d |

**What was done:**
```
sudo dnf versionlock delete noctalia-git noctalia-git-bash-completion noctalia-git-zsh-completion
sudo dnf swap -y noctalia-git noctalia
```
DNF removed the two `noctalia-git-*-completion` packages as unused dependencies.
The Fedora `noctalia` package ships the bash and zsh completions itself.
DNF selects `updates` over terra because 5.2.0 is the higher version.

**The swap reset the border patch.** The `noctalia` install overwrote
`/usr/share/noctalia/assets/templates/hyprland/hyprland.lua` back to stock
(`inactive_border = surface`). Reapplied on 2026-10-03 with the sed command in
the section above, then `noctalia msg templates-apply`. Any future noctalia
package install or upgrade does the same. (Since 2026-10-20 this no longer
matters: modules/borders.lua overrides the colour. See that section.)

**File content** (`/etc/dnf/versionlock.toml`):
```toml
packages = []
version = "1.0"
```

---

## hyprpm build toolchain — `cmake`, `gcc-c++`, `hyprland-devel`

`hyprpm` compiles plugins from source against your exact Hyprland version, so it
needs a full C++ toolchain plus Hyprland's own build dependencies. A stock
install has neither, and `hyprpm update` fails with:
```
✖ Missing dependency: cmake
✖ Missing dependency: g++
✖ Could not update. Dependencies not satisfied. Hyprpm requires:
  cmake, cpio, pkg-config, git, g++, gcc
```
(`cpio`, `pkg-config`, `git` and `gcc` were already present.)

**Change (2026-07-27, dnf transaction 81):**
```
sudo dnf install -y cmake gcc-c++ hyprland-devel
```
93 packages, ~392 MiB installed. `hyprland-devel` comes from the **same COPR as
the running Hyprland** (`copr:lionheartp:Hyprland`, 0.56.0-1.fc44) — version
must match, so pin it to whatever `hyprland` itself is at.

Note `hyprpm` does *not* actually consume `hyprland-devel`'s headers: it clones
hyprwm/Hyprland at the running commit and builds its own header set. The reason
to install it anyway is that it drags in the whole `-devel` dependency closure
that build needs (`wayland-devel`, `aquamarine-devel`, `hyprutils-devel`,
`hyprlang-devel`, `hyprgraphics-devel`, `tomlplusplus-devel`, `glaze-devel`, …).
It is a shorter, version-pinned stand-in for `dnf builddep hyprland`.

**To undo:** `sudo dnf history undo 81`

### hyprpm state store lives in `/var/cache/hyprpm/$USER/`, not `~/.local/share`

This Fedora/COPR build patches the state path. Worth knowing because every
upstream doc and issue thread says `~/.local/share/hyprpm`:
```
/var/cache/hyprpm/jj/
├── headersRoot/          # Hyprland headers hyprpm built for itself
├── state.toml            # hash = <hl-commit>_aq_<ver>_hu_<ver>_...
└── HyprGlass/
    ├── hyprglass.so
    └── state.toml
```
Root-owned, outside the stow tree, and **not** backed up by this repo — after a
reinstall, plugins must be re-added with `hyprpm add`. The `hash` in `state.toml`
pins the Hyprland commit plus aquamarine/hyprutils/hyprgraphics/hyprcursor/
hyprlang ABI versions, which is why a Hyprland update requires
`hyprpm update` before plugins will load again.

**A package rebuild of the same Hyprland commit also breaks plugins.** On
2026-08-30 Fedora shipped `hyprland-0.56.2-2` against a newer aquamarine. The
commit hash did not change, so plain `hyprpm update` kept stale headers and
hyprglass failed with `Version mismatch`. Fix (2026-09-22): `hyprpm update -f`
(forces a header and plugin rebuild). See `docs/problems.md` → "hyprglass:
`Version mismatch`".

### Plugins added

- **HyprGlass** (`https://github.com/hyprnux/hyprglass`) — "liquid glass" visual
  effects: frosted blur, edge refraction, chromatic aberration, specular
  highlights. Configured in Lua via `hl.plugin.hyprglass`, so it belongs behind
  an `if hl.plugin.hyprglass then` guard in the `hyprland` stow package.
  **Added but deliberately left disabled** — see `docs/problems.md` for this
  machine's history of Hyprland crashes on a hybrid GPU; a heavy per-window
  shader plugin is a plausible new instability source, so enable it knowingly:
  ```
  hyprpm enable hyprglass
  hyprpm disable hyprglass    # if things get unstable
  ```

---

## Tailscale — `--accept-routes` must stay OFF on this laptop

```
sudo tailscale set --accept-routes=false
```

Verify with `tailscale debug prefs | grep RouteAll` — must be `false`.

**Why:** This laptop is the ethernet gateway for the Proxmox box: it *is*
`10.42.0.1` and NATs `10.42.0.0/24` out over WiFi. Another tailnet node
advertises that same subnet as a route. With `--accept-routes` on, Tailscale
installs `10.42.0.0/24 dev tailscale0` into **routing table 52**, which policy
rule 5270 consults *before* the `main` table (rule 32766). Return traffic for
the NAT therefore leaves via `tailscale0` instead of `enp0s31f6`, and the
Proxmox box loses all internet access while still being pingable on the LAN —
a confusing split failure that also made AdGuard answer local rewrites while
timing out on every upstream query.

This cost a long debugging session on 2026-07-31. **Do not turn it back on**
while this machine is acting as the gateway. If a tailnet route is genuinely
needed, use `--accept-routes` with an exclusion for `10.42.0.0/24`, or move the
gateway role off the laptop.

---

## `/etc/systemd/resolved.conf` — REVERTED, kept as a record

Stock Fedora file; the `[Resolve]` section has no uncommented keys. A backup of
the modified version is at `/etc/systemd/resolved.conf.bak-<date>`.

**What was changed and undone (2026-08-01):** a global `DNS=10.42.0.192` line
was added to point the laptop at the LAN AdGuard instance.

**Why it was reverted:**
1. It was inert. `resolvectl status` showed the default-route link
   (`wlp0s20f3`) using its DHCP-provided `1.1.1.1`; link-level DNS wins over
   the global setting, so no query ever reached AdGuard.
2. It points at a host that is powered down overnight, so had it taken effect
   it would have broken name resolution every night.
3. Policy: this laptop is a workstation. Homelab services get configured on the
   server, not by editing `/etc` here.

**To reapply** (only if AdGuard should genuinely be the laptop's resolver — set
it per-link, not globally, and ensure a fallback):
```
sudo resolvectl dns wlp0s20f3 10.42.0.192 1.1.1.1
```

---

## Komodo — nothing installed at system level on this laptop

Recorded so the absence is deliberate rather than assumed. The Komodo sandbox
that ran here during development (Core, Mongo, Periphery, plus a test Prowlarr)
was **containers only** — no systemd units, no `/etc/komodo`, no host packages.
All of it was removed on 2026-08-01: containers, the `komodo_keys` /
`komodo_mongo-data` / `komodo_mongo-config` volumes, the images, and the
root-owned `/mnt/docker-data` tree.

**Policy going forward:** Komodo runs on `pve-prod` (VM 110, formerly named `app-prod`), not here. Container
testing on this laptop is fine, but nothing homelab-related should write to
`/etc`, install systemd units, or create root-owned directories outside
`/home`. The `~/server` git repo is just source — it changes nothing on this
machine.

---

## Desktop font — `~/.config/kdeglobals` (Qt/KDE) + three font packages

The monospace font is set on four layers. Three are in the repo; the Qt one is
not, and neither are the font packages.

**In the repo (no action needed on a fresh machine):**

| layer | file |
|---|---|
| kitty | `kitty/.config/kitty/kitty.conf` |
| noctalia bar + shell | `themes/paper_bw/noctalia.toml` (applied into state `settings.toml`) |
| GTK 3 / GTK 4 | `gtk/.config/gtk-{3,4}.0/settings.ini` — **the `gtk` stow package**, added 2026-08-04 |

**Out of tree — reapply by hand:**

```
sudo dnf install zedmono-nerd-fonts commitmono-nerd-fonts victormono-nerd-fonts
sudo dnf install google-roboto-fonts
```

`commitmono` and `victormono` were the two rejected candidates; keep them or
drop them, nothing references them. `zedmono-nerd-fonts` is the one in use.

`google-roboto-fonts` (added 2026-09-07) is proportional, not monospace, so
`scripts/desktop-font.sh` does not touch it and no layer above names it. It is
installed for applications that ask for Roboto by name. It gives 12 faces:
Thin, Light, Regular, Medium, Bold, Black, each roman and italic. The related
packages, none installed, are `google-roboto-condensed-fonts`,
`google-roboto-slab-fonts`, `google-roboto-mono-fonts`, and
`robotomono-nerd-fonts`.

Then the Qt/KDE half, in `~/.config/kdeglobals` under `[General]` and
`[WM]`:

```ini
fixed=ZedMono Nerd Font Mono,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1,,0,0
font=ZedMono Nerd Font Propo,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1,,0,0
menuFont=ZedMono Nerd Font Propo,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1,,0,0
smallestReadableFont=ZedMono Nerd Font Propo,8,-1,5,400,0,0,0,0,0,0,0,0,0,0,1,,0,0
toolBarFont=ZedMono Nerd Font Propo,9,-1,5,400,0,0,0,0,0,0,0,0,0,0,1,,0,0
activeFont=ZedMono Nerd Font Propo,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1,,0,0
```

Or just run `scripts/desktop-font.sh zedmono`, which writes all four layers.

**Why `kdeglobals` is not a stow package.** KConfig saves by writing a temp file
and renaming it over the target. A rename replaces a symlink with a regular
file, so the first time anything in Plasma's settings is touched, a stowed
`kdeglobals` would silently stop being managed — the exact failure
`scripts/stow-audit.sh` exists to catch.

**Watch the GTK files for the same thing.** `~/.config/gtk-{3,4}.0/settings.ini`
carry `gtk-modules=colorreload-gtk-module:window-decorations-gtk-module`, which
means kde-gtk-config wrote them. They were stable from 2026-06-26 to
2026-08-04 despite Plasma running daily, so stowing them is a reasonable bet —
but if a Plasma appearance change ever detaches them, `stow-audit.sh` will say
so, and the answer is to move them here alongside `kdeglobals`.

---

## NetworkManager profiles for `enp0s31f6` — `pe-share` deleted, `room-lan` added

**Changed 2026-08-16.** Both files live in
`/etc/NetworkManager/system-connections/` and are root-owned `0600`, so they are
outside the stow tree.

### `pe-share` — DELETED 2026-09-29

`/etc/NetworkManager/system-connections/pe-share.nmconnection` no longer
exists. Removed with `nmcli con delete pe-share`.

**Why autoconnect OFF was not enough.** At 17:57:37 and 17:57:42 on
2026-09-29, Noctalia (the shell bar, uid 1000) activated `pe-share` by hand,
right after a Wi-Fi reconnect. The profile claimed `10.42.0.1/24` on the
unplugged port, with a `linkdown` route at metric 100. On jjlink, all traffic
to the gateway `10.42.0.1` and to AdGuard `10.42.0.12` went to the dead port.
DNS timed out and jjlink had no internet. A profile that is visible in the
network menu can be started with one click, so the only safe state is no
profile at all.

**If a relay is ever needed again,** make it on a subnet that nothing else
uses. NetworkManager's `shared` default is `10.42.0.1/24`, so never use the
default:
```
nmcli con add type ethernet ifname enp0s31f6 con-name relay-share \
  connection.autoconnect no ipv4.method shared ipv4.addresses 192.168.77.1/24
```

The record from 2026-08-16 follows, kept for history.

#### (history) `pe-share` — `autoconnect` turned OFF

```ini
[connection]
id=pe-share
uuid=1f943cb0-0b58-4517-8d24-fe8f7c295022
type=ethernet
autoconnect=false
interface-name=enp0s31f6
timestamp=1786913050

[ethernet]

[ipv4]
method=shared

[ipv6]
addr-gen-mode=default
method=auto

[proxy]
```

**Why.** `ipv4.method=shared` makes this laptop **`10.42.0.1`** and starts a
dnsmasq serving DHCP on `10.42.0.10–10.42.0.254`. That is the same address as
the TP-Link AX1500 room router, and the same subnet it serves. With the cable
plugged in, the laptop became a second gateway **and** a second DHCP server on
a live LAN carrying pve, pve-prod and two LXCs.

It auto-activated on carrier at 22:43 on 2026-08-16 and ran for about two
minutes before being stopped. It had also fired earlier the same day, 20:42:52
to 20:44:08, while the laptop simultaneously held a `10.42.0.145` lease from
jjlink — two interfaces on one subnet.

`pe-share` dates from the laptop-relay era in `docs/homelab.md` §7, when this
laptop really was `10.42.0.1`. The R720xd now sits behind the room router
instead, so the profile is obsolete and actively harmful. Kept rather than
deleted because the relay is still a useful fallback for bootstrapping a box
with no network.

(Superseded 2026-09-29: the profile is deleted. See above.)

### `room-lan` — added, deliberately has no default route

```ini
[connection]
id=room-lan
uuid=cacafd5a-ee9b-48d2-8c20-3d81223cd08a
type=ethernet
interface-name=enp0s31f6
timestamp=1786913340

[ethernet]

[ipv4]
ignore-auto-dns=true
method=auto
never-default=true
route-metric=2000

[ipv6]
addr-gen-mode=default
ignore-auto-dns=true
method=auto
never-default=true

[proxy]
```

**Why.** The laptop normally reaches the room LAN over **jjlink Wi-Fi**; the
cable is for diagnosis only. Without a profile, NetworkManager auto-creates a
`Wired connection 1` with DHCP and a default route at metric 100. That beats
Wi-Fi (metric 600) and silently moves all internet traffic onto the cable.

`never-default=true` plus `ignore-auto-dns=true` means the port takes a
`10.42.0.x` address and nothing else. Wi-Fi keeps the default route and DNS.
Plugging in can no longer change how the laptop reaches the internet.

**To reapply:**
```
nmcli con add type ethernet ifname enp0s31f6 con-name room-lan \
  ipv4.method auto ipv6.method auto
nmcli con modify room-lan ipv4.never-default yes ipv6.never-default yes \
  ipv4.ignore-auto-dns yes ipv6.ignore-auto-dns yes ipv4.route-metric 2000
```

**To use the cable as the primary link instead** (only if the laptop-to-router
cable is replaced — the current one is faulty, see `docs/problems.md`):
```
nmcli con modify room-lan ipv4.never-default no ipv4.ignore-auto-dns no \
  ipv4.route-metric 100
nmcli con up room-lan
```

**To route only specific traffic over the cable while Wi-Fi stays default** —
the technique used to diagnose the router without losing the session:
```
sudo ip route add <target-ip>/32 via 10.42.0.1 dev enp0s31f6
# ... test ...
sudo ip route del <target-ip>/32
```

---

## Fingerprint reader — `libfprint` swapped for a third-party COPR build

**Added 2026-08-17.** The power-button reader is a **Broadcom ControlVault 3+**,
USB `0a5c:5865`, Citadel B0 CID7 chip. Stock Fedora `libfprint` covers Broadcom
IDs 5842–5845 only, so `fprintd-list` returned `No devices available` and
`/usr/lib64/libfprint-2/` did not exist. The chip needs signed firmware and a
proprietary protocol, so no open driver is possible — a vendor blob is the only
route.

### Packages

```
sudo dnf copr enable grahamwhiteuk/libfprint-tod
sudo dnf swap libfprint libfprint-tod
sudo dnf install libfprint-2-tod1-broadcom-cv3plus
```

| package | version |
|---|---|
| `libfprint-tod` | 1.94.10+tod1-1.fc44 |
| `libfprint-tod-selinux` | 1.94.10+tod1-1.fc44 (pulled in as a dependency) |
| `libfprint-2-tod1-broadcom-cv3plus` | 6.0.055.0-1.fc44 |

**`dnf swap` removes Fedora's `libfprint`.** A COPR now owns a core
authentication library. That is the real cost of this change; the COPR is not
held to Fedora quality or security rules. GPG key
`996AC07341FB669A0F38B273BACAB8B53DE8000C`.

### Files it lays down (all outside the stow tree)

```
/usr/lib64/libfprint-2/tod-1/libfprint-2-tod-1-broadcom-cv3plus.so
/usr/lib/udev/rules.d/60-libfprint-2-device-broadcom-cv3plus.rules   # matches 5864–5867
/var/lib/fprint/.broadcomCv3plusFW/                                  # Citadel firmware + key.pem
```

### Bring it up without a reboot

```
sudo udevadm control --reload-rules
sudo udevadm trigger --subsystem-match=usb --action=add
sudo systemctl restart fprintd.service
fprintd-list "$USER"
fprintd-enroll -f right-index-finger
```

### PAM — nothing was changed

`authselect current` already listed **`with-fingerprint`** on the `local`
profile before any of this. `/etc/pam.d/system-auth` line 8 is
`auth sufficient pam_fprintd.so`, line 9 is `auth sufficient pam_unix.so nullok`,
so the password path is intact and takes over whenever the finger fails. Do not
run `authselect enable-feature with-fingerprint` again.

That pre-existing feature also explains the stray `fprintd.service` starts in
the journal from before the driver existed: PAM kept calling a daemon that had
no device.

### Notes worth keeping

- Device firmware (AAI `6.0.55.0`, SBI `48`) matched the driver package exactly,
  so no firmware flash ran. A mismatch here is the known enrolment-failure mode
  upstream.
- The template is stored **on the Citadel chip**. `/var/lib/fprint/jj/broadcom-cv3plus/`
  stays an empty marker directory even after a successful enrol, despite
  `/etc/fprintd.conf` saying `type=file`. Do not read the empty directory as failure.
- Zero SELinux denials (`ausearch -m AVC`), thanks to `libfprint-tod-selinux`.
- **`sudo` cannot test this.** `/etc/sudoers.d/` carries
  `jj ALL=(ALL) NOPASSWD: ALL`, so sudo never authenticates. Use `su - jj`,
  which runs `system-auth` as a substack.

### To undo

```
sudo dnf swap libfprint-tod libfprint
sudo dnf copr disable grahamwhiteuk/libfprint-tod
```

---

## `/etc/ssh/sshd_config.d/60-keepalive.conf` — drop dead ssh sessions

```
# Drop dead ssh sessions instead of leaving them attached.
#
# Reason: closing the Termux window on the phone (over Tailscale) does not
# close the ssh transport. The `zellij attach main` client stays alive, so the
# zellij server keeps counting the phone as an extra user in the tab bar.
# sshd defaults to ClientAliveInterval 0, which sends no probes, and
# TCPKeepAlive only reacts after the kernel tcp_keepalive_time (2 hours).
#
# 30 s x 3 = sshd closes an unresponsive session after about 90 seconds.
# A network gap longer than 90 s also drops the session. That is acceptable:
# zellij keeps the session on the server, so reattach is cheap.
ClientAliveInterval 30
ClientAliveCountMax 3
```

**Why:** On 6 September 2026 the zellij `main` session showed two extra users in
tab 8. Both were real, live clients, not stale display state. `who` listed two
sessions from the phone Tailscale address `100.103.148.59` on `pts/3` and
`pts/4`. Each ran `zellij attach main`. Termux had closed its window hours
earlier, but sshd never noticed, because the stock config sends no client-alive
probes.

Stock Fedora values before the change (`sshd -T`):

```
clientaliveinterval 0
clientalivecountmax 3
tcpkeepalive yes
```

Neither `/etc/ssh/sshd_config` nor the two shipped drop-ins
(`40-redhat-crypto-policies.conf`, `50-redhat.conf`) set `ClientAlive*`, so the
new file conflicts with nothing. The prefix `60-` sorts after both.

**To reapply:**
```
sudo tee /etc/ssh/sshd_config.d/60-keepalive.conf <<'EOF'
ClientAliveInterval 30
ClientAliveCountMax 3
EOF
sudo chmod 600 /etc/ssh/sshd_config.d/60-keepalive.conf
sudo sshd -t && sudo systemctl reload sshd
sudo sshd -T | grep -i clientalive   # expect 30 and 3
```

**Clearing a session that is already stuck:** find it with `who`, then kill the
`sshd-session: jj@pts/N` process. Its root-owned `[priv]` parent exits by
itself. Do not kill the local kitty client on `tty1`.

**To undo:**
```
sudo rm /etc/ssh/sshd_config.d/60-keepalive.conf
sudo systemctl reload sshd
```

---

## Package: `zathura-pdf-mupdf` — zathura cannot open any file without it

```
sudo dnf install zathura-pdf-mupdf
```

**Why:** The Fedora `zathura` package ships the viewer shell only. Every format
lives in a separate plugin package, and none is a dependency. With no plugin,
`/usr/lib64/zathura/` does not exist and zathura opens an empty window:

```
warning: Found no plugins. Please install at least one plugin.
error: Could not determine file type.
```

`xdg-open file.pdf` therefore showed a blank window with no visible error,
because the two messages go to stderr and xdg-open discards them.

The plugin installs `/usr/lib64/zathura/libpdf-mupdf.so`. zathura loads it at
start with no configuration.

**Other plugins if a format comes up:** `zathura-djvu` (DjVu), `zathura-ps`
(PostScript), `zathura-cb` (comic book), or `zathura-plugins-all`.
`zathura-pdf-poppler` is the alternative PDF backend. Do not install both PDF
backends.

---

## greetd: password only at the greeter (fingerprint stays for su, polkit, lock screen)

**Added 2026-09-23.** A fingerprint login at tuigreet gave PAM no password.
`pam_kwallet5` then logged `Couldn't get password (it is empty)` and could not
unlock `~/.local/share/kwalletd/kdewallet.kwl`. `ksecretd` then asked for the
password a second time. No PAM setting can fix this, because the wallet is
encrypted with the password. The greetd auth stack now uses `password-auth`
(authselect file with no `pam_fprintd`) instead of `system-auth`.

**Changed line in `/etc/pam.d/greetd`** (only line 2 changed, the rest is stock):
```
auth       substack    password-auth
```
Before: `auth       substack    system-auth`. Backup: `/etc/pam.d/greetd.bak-2026-09-23`.

**To reapply:**
```
sudo sed -i 's|^auth       substack    system-auth$|auth       substack    password-auth|' /etc/pam.d/greetd
```
**To undo:** `sudo cp -a /etc/pam.d/greetd.bak-2026-09-23 /etc/pam.d/greetd`.
A `greetd` package update can replace `/etc/pam.d/greetd`. If the double prompt
comes back after an update, check line 2 first.

---

## greetd: noctalia colors on the tuigreet greeter

**Added 2026-09-23.** tuigreet runs on the bare console (VT1), which has 16
color slots. noctalia renders the template
`noctalia/.config/noctalia/templates/greetd-palette` (registered in
`user-templates.toml` as `[theme.templates.user.greetd]`) to
`/var/lib/greetd-theme/palette` on every theme change: 16 lines of `RRGGBB`,
slots 0-15. The wrapper loads the lines into VT1 with `ESC ] P<slot><rrggbb>`
and then starts tuigreet. The `--theme` string uses ANSI slot names, so it
takes the noctalia colors. The greetd user cannot read `/home/jj`, so the
palette lives outside `$HOME`. The escapes change VT1 only. tty2 keeps stock colors.

**`/usr/local/bin/tuigreet-themed`** (root:root 0755) is a copy of
`scripts/greetd/tuigreet-themed` in this repo. Edit the repo copy and reinstall.

**`/etc/greetd/config.toml`**: `command` starts with
`/usr/local/bin/tuigreet-themed` instead of `tuigreet`. All flags are unchanged.
Backup: `/etc/greetd/config.toml.bak-2026-09-23`.

**To reapply:**
```
sudo install -d -o jj -g jj -m 0755 /var/lib/greetd-theme
sudo install -o root -g root -m 0755 ~/dotfiles/scripts/greetd/tuigreet-themed /usr/local/bin/tuigreet-themed
sudo restorecon -v /var/lib/greetd-theme /usr/local/bin/tuigreet-themed
sudo sed -i 's|^command = "tuigreet |command = "/usr/local/bin/tuigreet-themed |' /etc/greetd/config.toml
noctalia msg templates-apply
```
**To undo:** `sudo cp -a /etc/greetd/config.toml.bak-2026-09-23 /etc/greetd/config.toml`.
If the palette file is missing or unreadable, the wrapper starts tuigreet with stock colors.

---

## greetd: quiet session start (no start-hyprland output on VT1)

**Added 2026-09-29.** After login, tuigreet starts the session on VT1. Before
Hyprland takes the display, `start-hyprland` and Hyprland print their startup
log on the console. Neither binary has a `--quiet` or `--silent` flag
(checked with `start-hyprland --help` and `Hyprland --help`). tuigreet now
starts every session through a wrapper. The wrapper clears the screen, hides
the cursor, and sends the session stdout and stderr to
`~/.local/state/session.log`.

**`/usr/local/bin/session-quiet`** (root:root 0755) is a copy of
`scripts/greetd/session-quiet` in this repo. Edit the repo copy and reinstall.

**`/etc/greetd/config.toml`**: `command` gets one more flag,
`--session-wrapper /usr/local/bin/session-quiet`. The wrapper applies to all
sessions in `/usr/share/wayland-sessions` (Hyprland, Hyprland uwsm, Plasma, niri).
Backup: `/etc/greetd/config.toml.bak-2026-09-29`.

**To reapply:**
```
sudo cp -a /etc/greetd/config.toml /etc/greetd/config.toml.bak-2026-09-29
sudo install -o root -g root -m 0755 ~/dotfiles/scripts/greetd/session-quiet /usr/local/bin/session-quiet
sudo restorecon -v /usr/local/bin/session-quiet
sudo sed -i 's|^command = "/usr/local/bin/tuigreet-themed |command = "/usr/local/bin/tuigreet-themed --session-wrapper /usr/local/bin/session-quiet |' /etc/greetd/config.toml
```
greetd reads `/etc/greetd/config.toml` when the daemon starts. To test, reboot, or log out of the tty1 session and run `sudo systemctl restart greetd` from tty2. A restart stops any running greetd session.
**To undo:** `sudo cp -a /etc/greetd/config.toml.bak-2026-09-29 /etc/greetd/config.toml`.

---

## `~/.config/user-dirs.dirs`: lowercase XDG folders (2026-10-21)

```ini
XDG_DESKTOP_DIR="$HOME/desktop"
XDG_DOWNLOAD_DIR="$HOME/downloads"
XDG_TEMPLATES_DIR="$HOME/templates"
XDG_PUBLICSHARE_DIR="$HOME/public"
XDG_DOCUMENTS_DIR="$HOME/documents"
XDG_MUSIC_DIR="$HOME/music"
XDG_PICTURES_DIR="$HOME/pictures"
XDG_VIDEOS_DIR="$HOME/videos"
```

**Why:** One naming rule in `~`: lowercase, words joined with hyphens. The file is not in a stow package, so a fresh install recreates the capitalized folders.

**Home layout after the 2026-10-21 reorg** (full move list in `~/home-reorg-2026-10-21.log`):
- `~/projects/` all git repos (`kit/bin/work` needs this name): `clients/`, `internal/`, `kit/`, `personal/ezstream`, `personal/sandbox`, `share2teach`
- `~/server/` homelab repo, `~/work/` NWUE job (Obsidian vault), `~/masters/` MSc
- `~/notes/` Obsidian vault (was `~/Documents/Notes`), `~/hobbies/rubiks-cubes`
- `~/.secrets/` removed 2026-12-01. Secrets now live in the login keyring (ksecretd) and the KeePassXC vault `~/Passwords.kdbx`. See `docs/problems.md` → "Secrets: login keyring and private vault"
- `~/texmf` stays: TeX finds it as the default TEXMFHOME. `~/GoogleDrive` stays: `rclone-gdrive.service` mounts it.

**To reapply:** edit the file to the content above, then run `xdg-user-dirs-update`.

---

## `/etc/yum.repos.d/anydesk.repo`: AnyDesk RPM repo (2026-10-29)

```ini
[anydesk]
name=AnyDesk RHEL - stable
baseurl=https://rpm.anydesk.com/rhel/$basearch/
gpgcheck=1
repo_gpgcheck=1
gpgkey=https://keys.anydesk.com/repos/RPM-GPG-KEY
```

**Why:** AnyDesk is not in the Fedora repos. The vendor repo gives `dnf upgrade` updates.
Installed `anydesk-8.1.0-1.x86_64`. GPG key fingerprint `06B5EA2FAE208E7CDA9761DCA2FB21D5A8772835`.

**Side effect:** the RPM `%posttrans` scriptlet creates and enables the system unit
`/etc/systemd/system/anydesk.service` (enabled in `multi-user.target`). The service runs at boot as root.

**To reapply:** write the file above with `sudo tee`, then `sudo dnf install -y anydesk`.
**To undo:** `sudo dnf remove anydesk && sudo rm /etc/yum.repos.d/anydesk.repo`.
To keep the package but stop the boot service: `sudo systemctl disable --now anydesk`.

---

## xone: Xbox Wireless Adapter driver (2026-11-12)

Packages from the Terra repo (already enabled): `akmod-xone-2:0.5.8-3.fc44`,
`xone-2:0.5.8-2.fc44`, `xone-firmware-2:0.5.8-2.fc44`.

**Why:** The USB Xbox Wireless Adapter (`045e:02e6`, "XBOX ACC", MediaTek chip) has no
in-kernel driver. Without xone, the `mt76x2u` Wi-Fi driver claims the adapter and no
controller appears. The akmod rebuilds the module for each new kernel, the same way
as `akmod-nvidia`.

**Files the packages install** (not written by hand):

`/usr/lib/modprobe.d/60-xone.conf`
```
blacklist xpad
blacklist mt76x2u
```

`/usr/lib/dracut/dracut.conf.d/60-xone-snd.conf`
```
add_drivers+=" snd-pcm snd-seq "
```

Firmware: `/usr/lib/firmware/xone_dongle_{02e6,02f9,02fe,091e}.bin`.
Kernel modules: `/lib/modules/<kernel>/extra/xone/` (`xone_dongle`, `xone_gip`, …).

**Side effects:**
- `xpad` is blacklisted. xone also drives wired Xbox One/Series controllers, so a USB
  cable still works. Older Xbox 360 wired pads, which need `xpad`, stop working.
- `mt76x2u` is blacklisted. Any MediaTek MT76x2U USB Wi-Fi dongle stops working.

**To reapply:**
```
sudo dnf install -y akmod-xone xone-firmware
sudo akmods --force --kernels "$(uname -r)" --akmod xone
sudo modprobe -r mt76x2u; sudo modprobe xone_dongle
```
Then unplug and replug the adapter.

**To undo:** `sudo dnf remove akmod-xone xone xone-firmware kmod-xone-*`, then reboot.

---

## Avahi: tailnet hosts in Network (2026-12-01)

**Why:** The file manager Network view (Luciole, Dolphin) lists DNS-SD services
that GVfs gets from Avahi. Tailscale does not carry mDNS, so tailnet hosts never
appear. This laptop publishes static `_sftp-ssh._tcp` records for them. Opening
one in Network opens `sftp://<user>@<host>-ts.local/`. The `u=` TXT record sets
the user (GVfs reads it). **Cost, accepted:** Avahi also announces these names
and their 100.x addresses on whatever LAN the laptop joins.

**`/etc/avahi/hosts`** (block appended, original saved as `/etc/avahi/hosts.bak-20261201`):
```

# ── Tailnet hosts (added 2026-12-01, see ~/dotfiles/SYSTEM.md) ──
# Tailscale does not carry mDNS. These names let the records in
# /etc/avahi/services/tailnet-*.service resolve to tailnet addresses.
100.68.211.32   jjserver-ts.local
100.91.183.47   pve-prod-ts.local
100.65.36.82    pve-ts.local
100.66.112.68   adguard-ts.local
100.92.246.108  omarchy-ts.local
```

**`/etc/avahi/services/tailnet-<host>.service`**, one file per host, root 644.
Content for jjserver (the others differ only in name and `u=`: pve-prod `u=jj`,
pve `u=root`, adguard `u=root`, omarchy no `u=` line, so the local user `jj`).
An `_smb._tcp` record for pve-prod was added and then removed the same day:
Luciole opened it through GVfs as read-only (see "pve-prod SMB automounts").
The shares are kernel automounts now:
```xml
<?xml version="1.0" standalone='no'?>
<!DOCTYPE service-group SYSTEM "avahi-service.dtd">
<!-- Tailnet host for the file manager Network view. Tailscale does not carry
     mDNS, so this laptop publishes the record itself. See ~/dotfiles/SYSTEM.md
     "Avahi: tailnet hosts in Network". -->
<service-group>
  <name>jjserver (tailnet)</name>
  <service protocol="ipv4">
    <type>_sftp-ssh._tcp</type>
    <port>22</port>
    <host-name>jjserver-ts.local</host-name>
    <txt-record>u=jjserver</txt-record>
  </service>
</service-group>
```

**Related, outside `/etc`:** `~/.ssh/config` (not stowed) has `HostKeyAlias`
blocks for `jjserver-ts.local`, `pve-prod-ts.local` and `pve-ts.local`, so ssh
reuses the keys already trusted under the old names. Backup
`~/.ssh/config.bak-20261201`. A second block maps the MagicDNS names
`jjserver.tail2d486a.ts.net` (User jjserver, HostKeyAlias 100.68.211.32) and
`pve`/`adguard.tail2d486a.ts.net` (User root) for Tailscale SSH.

**Tailscale SSH (2026-12-01):** `tailscale set --ssh` on jj-laptop, jjserver,
pve-prod, pve, adguard (LXC 100), pve-tailscale-lxc (LXC 101) and omarchy.
Live console policy has an `ssh` rule `accept`, `autogroup:member` →
`autogroup:self`, users `autogroup:nonroot` + `root`. Reviewed copy:
`~/server/tailscale/policy.hujson`. Verified: `ssh <host>.tail2d486a.ts.net
hostname` works for all five servers/devices. The S25 (Android) is client only.

**To reapply:** write the files above, then `sudo restorecon -R /etc/avahi` and
`sudo avahi-daemon --reload`. Check with `gio list network:///`.
**To undo:** `sudo rm /etc/avahi/services/tailnet-*.service`, restore
`/etc/avahi/hosts` from the backup, reload Avahi.
**If a tailnet IP changes:** edit `/etc/avahi/hosts` (`tailscale status` shows them).

---

## pve-prod SMB automounts (2026-12-01)

**Why:** pve-prod shares six folders over Samba, tailnet only
(`~/server/samba/smb.conf`). Through GVfs, Luciole treated the shares as
read-only (GVfs SMB does not report `access::can-write`) and asked for the
password per share. Kernel CIFS automounts give real folders with correct
write access and no prompts. Luciole supports systemd automounts.

**`/etc/fstab`** (block appended, original saved as `/etc/fstab.bak-20261201`):
```
# pve-prod Samba shares over the tailnet (2026-12-01). Automount on first access,
# unmount after 10 idle min. See ~/dotfiles/SYSTEM.md "pve-prod SMB automounts".
//pve-prod.tail2d486a.ts.net/<share>  /mnt/pve-prod/<share>  cifs  credentials=/etc/samba/pve-prod.cred,uid=1000,gid=1000,file_mode=0664,dir_mode=0775,vers=3.1.1,noauto,x-systemd.automount,x-systemd.idle-timeout=10min,x-systemd.mount-timeout=20s,_netdev,nofail  0 0
```
One line per share: `media`, `photos`, `photos-raw`, `documents`, `audio`,
`laptop-backups`.

**`/etc/samba/pve-prod.cred`** (root:root 600, SELinux `samba_etc_t`). The user
wrote it. Format only, the password is in KeePassXC `Samba (pve-prod)`:
```
username=jj
password=<Samba password>
domain=WORKGROUP
```

**Also:** `~/.config/gtk-3.0/bookmarks` (not stowed) has
`file:///mnt/pve-prod pve-prod`, so Luciole and GTK dialogs show it under Places.

**To reapply:** write the two files, then `sudo systemctl daemon-reload &&
sudo systemctl restart remote-fs.target`. Check: `ls /mnt/pve-prod/media`.
**If the Samba password changes:** edit `/etc/samba/pve-prod.cred` with
`sudoedit`. Mounted shares keep the old session until they unmount.
**Off the tailnet:** opening a share fails after 20 s (`x-systemd.mount-timeout`).

---

## `/etc/systemd/system/cifs-before-sleep.service` (2026-12-02)

**Why:** On 2026-12-02 a suspend hung for 39 min. NetworkManager took the Wi-Fi
down, then the kernel pre-suspend sync blocked on the pve-prod CIFS shares
(`Filesystems sync: 2327.566 seconds`). See `docs/problems.md`, "Suspend hung
39 min on CIFS sync".

**Why this design:** NetworkManager does not run `pre-down` dispatcher scripts
on suspend (Red Hat bugs 1238865, 1330694), and a unit `Before=sleep.target`
runs after the network is gone. So the unit cannot unmount cleanly. It syncs
the local filesystems itself, force-and-lazy unmounts CIFS (no network
needed), and sets `/sys/power/sync_on_suspend` to 0 so the kernel sync cannot
block. The PM maintainer suggests this switch for sync hangs. The automounts
come back on next access.

**Limits:** hibernate still syncs in the kernel (not used here). The value 0
stays set after the first sleep. The unit sets it again before every sleep.

```ini
# Stop network shares from hanging suspend. See ~/dotfiles/SYSTEM.md
# "cifs-before-sleep.service" and docs/problems.md (2026-12-02).
#
# NetworkManager takes the Wi-Fi down as soon as logind announces sleep. Then the
# kernel syncs every filesystem. A CIFS share with no network blocks that sync
# (39 min on 2026-12-02). This unit runs after NetworkManager and before the
# kernel sync, so it cannot do a clean unmount. It does three things instead:
#   1. sync the local filesystems itself,
#   2. force + lazy unmount all CIFS shares (no network needed),
#   3. turn off the kernel's own sync for this suspend (/sys/power/sync_on_suspend).
[Unit]
Description=Sync local disks and drop CIFS shares before sleep
Before=sleep.target

[Service]
Type=oneshot
TimeoutStartSec=30s
ExecStart=/bin/sh -c 'for m in $(findmnt -rn -t btrfs,ext4,xfs,vfat -o TARGET); do sync -f "$m"; done'
ExecStart=-/usr/bin/umount -a -f -l -t cifs,smb3
ExecStart=/bin/sh -c 'echo 0 > /sys/power/sync_on_suspend'

[Install]
WantedBy=sleep.target
```

**To reapply:** `sudo install -m 644 <file> /etc/systemd/system/cifs-before-sleep.service`,
then `sudo systemctl daemon-reload && sudo systemctl enable cifs-before-sleep.service`.
**To undo:** `sudo systemctl disable --now cifs-before-sleep.service`, delete the
file, `echo 1 | sudo tee /sys/power/sync_on_suspend`.

---

## KDE Connect: Galaxy S25 FE (2026-12-01)

Not an `/etc` change. Recorded here because it ties into the sidebar bookmarks.

- Paired `Galaxy S25 FE` (id `41461dfc23644df696c6936cd99201b5`). The phone
  has the laptop's tailnet IP `100.107.4.99` under **Add devices by IP**, so it
  reaches the laptop away from home. Tailscale does not carry the broadcast
  discovery.
- Phone files: `kdeconnect-cli -n "Galaxy S25 FE" --mount` mounts the phone's
  storage (sshfs, KDE Connect's own keys) at
  `/run/user/1000/41461dfc23644df696c6936cd99201b5/storage/emulated/0`.
  `~/.config/gtk-3.0/bookmarks` has that path as "Galaxy S25 FE".
  The phone app's **Filesystem expose** setting decides which folders appear.
- Verified: mount works (`fuse.sshfs`), ping to the phone works.
- `remotes-reconcile.timer` mounts the phone again within a minute after it
  comes back (see `docs/problems.md`, restic mount entry).
