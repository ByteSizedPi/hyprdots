# Problem log

Running record of issues on this machine. Each entry: **status**, symptom, what
was **tried (worked / didn't)**, root cause (if known), next steps. Start new
work from the **OPEN** items and don't repeat the "didn't work" lists.

Status key: 🟥 OPEN · 🟧 MITIGATED (worked around, root cause unsolved) · 🟩 SOLVED

---

## 🟩 Loupe opens slowly, 2026-12-22

**Symptom:** Loupe needs more than 2 s to show an image. Gwenview needed 0.26 s
(one run).

**Cause (verified):** each Loupe start loads all Vulkan drivers. The NVIDIA
driver wakes the suspended GPU. Time to window with the GPU suspended:

- default: 2.65 s and 2.60 s, GPU goes to `active`
- `VK_DRIVER_FILES` = Intel only: 0.51 s and 0.57 s, GPU stays `suspended`

**Tried, did NOT work:** `GSK_RENDERER=gl` (2.36 s, the GPU still wakes).

**Tried, WORKED:** new stow package `loupe` (`stow --no-folding loupe`). Its
desktop file and D-Bus service set `VK_DRIVER_FILES` to the Intel driver. Both
start paths then needed about 0.51 s. `loupe <file>` in a terminal does not use
this setting when no Loupe process runs. The desktop file is a copy, so compare
it with `/usr/share/applications/org.gnome.Loupe.desktop` after large upgrades.

## 🟩 Images open in a Zen tab, Luciole seems to do nothing, 2026-12-22

**Symptom:** double-click an image in Luciole, and nothing seems to happen.

**Cause (verified):** `~/.config/mimeapps.list` had no default for `image/*`.
`xdg-mime` and `gio mime` then returned `app.zen_browser.zen.desktop`.
`~/.cache/luciole/luciole.log` shows a successful handoff to that handler. The
image was open as a Zen tab on workspace 1, out of view.

**Tried, WORKED:** `xdg-mime default org.kde.gwenview.desktop <types>` for every
`image/*` type in `/usr/share/applications/org.kde.gwenview.desktop`, plus
`image/heic`. `gio open` on a JPEG then opened a Gwenview window.
`~/.config/mimeapps.list` is not stowed, so repeat this on a fresh machine.
Backup: `~/.config/mimeapps.list.bak-20261222`.

**Changed later the same day:** the user found the Gwenview controls not
intuitive and chose Loupe (`sudo dnf install loupe`). Loupe is the default for
the `image/*` types in its desktop file. Gwenview keeps the others.

## 🟩 Bar shows over a fullscreen window after idle, 2026-12-17

**Symptom:** a window is fullscreen on HDMI-A-1. The screen goes dark on idle.
After a mouse move the window is still fullscreen, but the bar shows over it.
Present since the first Hyprland install, also with waybar.

**Root cause:** the AOC monitor drops its HDMI connection when DPMS turns the
output off and on. Hyprland handles this as an unplug. The bar is destroyed and
made again on reconnect. `~/.cache/noctalia/noctalia.log`, 2026-12-17:

- 19:35:36.667 idle behavior `screen-off` resumed
- 19:35:37.162 `[bar] removing instance for output 83` (disconnected)
- 19:35:37.910 `[bar] creating #0 "default" on HDMI-A-1`

Fullscreen hides only the `top` layers that exist at that time. Hyprland draws a
`top` layer that maps later over the fullscreen window, because
`layers:allow_new_top_layers_over_existing_fullscreen` is `true` by default
(`CLayerSurface::onMap`, 0.57.2). Any bar is affected, so this is not a Noctalia bug.

**Tried — WORKED:** `allow_new_top_layers_over_existing_fullscreen = false` in
`hyprland/.config/hypr/modules/behaviour.lua`. Tested with a small layer-shell
client on the `top` layer over the fullscreen window: alpha 1 with `true`,
alpha 0 with `false` (`hyprctl layers`, field `a:`). Not yet tested with a real
idle cycle.

**Repair a bar that is already over the window:** `noctalia msg bar-layer-set
overlay default HDMI-A-1`, then the same command with `top`.

**Didn't work as a repair or test:** `noctalia msg bar-hide` / `bar-show`. These
do not unmap the surface, so Hyprland does not evaluate the option again.

**Side effect:** other `top` layer surfaces that open over a fullscreen window
are now hidden. Noctalia panels (`shell.panel.floating_layer`), notifications and
OSDs use `overlay`, so they still show. Keep them on `overlay`, and keep the
panel placements on `floating`.

**Not solved:** the HDMI disconnect on each idle cycle. It also moves workspaces
between monitors, and it is the trigger for the 2026-09-22 SIGSEGV entry.

---

## 🟧 Bar: Bluetooth and mic only when active, glyph-only volume and brightness, 2026-12-01

**Goal:** show Bluetooth and the microphone only when active. Show the device
name only on hover. Remove the percentage from volume and brightness. Use 3
icons (0 %, between, 100 %) for volume and brightness.

**Done (noctalia-git 5.6.0, commit 9821cc3), in
`~/.local/state/noctalia/settings.toml`** (backup `settings.toml.bak-20261201-bar`):

```toml
# [bar.default]
center = [ "cpu", "brightness", "clock", "volume", "microphone", "ram" ]
end = [ "group:g1", "bluetooth", "network", "battery", "session" ]

[widget.bluetooth]
hide_when_no_connected_device = true   # hidden until a device connects
peek = true                            # device alias slides out on hover
show_label = true

[widget.brightness]
show_label = false

[widget.microphone]
type = "volume"
device = "input"
hide_when_inactive = true              # shown only while an app captures audio
show_label = false

[widget.volume]
show_label = false
```

Option names come from the source at that commit
(`src/shell/bar/widgets/*_widget_definition.cpp`). `noctalia config validate`
passed (6 old warnings only).

**Theme surface:** `scripts/desktop-theme/keys.conf` now excludes
`widget.{bluetooth,brightness,volume,microphone}.*`. These keys are behaviour,
so a theme switch must not strip them. `widget.bluetooth.show_label` was removed
from all 5 `themes/*/noctalia.toml` files, because `merge` refuses a theme that
sets a non-theme key. A dry-run `merge` with catppuccin kept all 9 keys.

**Limits of the built-in widgets (not solved):**
- Volume and mic: the label can only be the percentage. The device name shows
  only in the hover tooltip (`Volume` + `Device` rows). Peek cannot show it.
- Volume glyphs are fixed in `src/pipewire/audio_glyphs.cpp`: `volume-mute`
  (muted or 0 %), `volume-low` (< 40 %), `volume-high` (>= 40 %). There is no
  separate 100 % icon.
- Brightness glyphs are fixed in `brightness_widget.cpp`: `brightness-low`
  (< 40 %), `brightness-high`. Only 2 icons. `[brightness] minimum_brightness`
  is 0.1, so 0 % does not occur.
- The `glyph` option on volume replaces every non-mute glyph with one glyph. It
  cannot give 3 thresholds.
- The plugin API (`docs/plugin-api.json`) has no volume or brightness access. A
  3-threshold plugin widget would have to poll `wpctl` / `brightnessctl` and
  re-implement scroll and click.

---

## 🟩 restic mount: I/O errors after its SSH connection drops, 2026-12-01

**Symptom:** `ls ~/backups/snapshots` → `Input/output error`, while
`restic-mount.service` still reports `active`.

**Cause (inferred from timing):** Tailscale SSH was turned on for jjserver at
about 16:50. That replaced the sshd session that restic's SFTP backend used.
restic does not exit when its SSH connection dies, so `Restart=on-failure`
never fires. The same will likely happen after suspend/resume or a network
change (not yet observed).

**Tried, WORKED (manual):** `systemctl --user restart restic-mount`. The mount
reconnected through Tailscale SSH (no keys needed) and lists snapshots.

**Fix (2026-12-01): `remotes-reconcile.timer`** runs
`scripts/remotes/reconcile.sh` 30 s after login and every minute. jjserver
reachable (TCP 22 on the MagicDNS name) → start `restic-mount`, or restart it
when its `ssh jjserver -s sftp` child is gone. Unreachable → stop it, so
`~/backups` is an empty folder, not I/O errors. It also remounts the KDE
Connect phone. `restic-mount.service` lost its `[Install]` and `Restart=`, so
one mechanism owns it. `~/.ssh/config` `Host jjserver` has
`ServerAliveInterval 15` / `ServerAliveCountMax 3`, so a silently dead link
(suspend) ends the ssh child within 45 s.

**Tested:** simulated unreachable jjserver → mount stopped; real run → started;
killed the ssh child → `ls snapshots/latest/` gave I/O error → reconcile
restarted, listing OK; phone unmounted → reconcile remounted.

**Didn't work:** a file listing as the health check. `ls ~/backups/snapshots`
kept working with the link dead: restic serves the snapshot list (and cached
trees) from memory.

**Pitfall:** `systemctl --user disable` on a stowed unit removes the stow
symlink of the unit file itself (systemd treats it as a "linked" unit). Re-run
`stow systemd` after it, or remove only the `*.wants/` link.

---

## 🟧 Luciole: GVfs SMB shares are read-only, password asked per share, 2026-12-01

**Symptom:** In Luciole, `smb://pve-prod-ts.local/<share>` (from the Avahi
`_smb._tcp` record) could not create, rename or delete. Every share asked for
the password again, with no "remember" option.

**Facts (verified):** The server accepts writes: `gio mkdir`, `gio save`, `touch`
under `/run/user/1000/gvfs/` and Dolphin all worked. `gio info` on the GVfs
SMB folder reports no `access::can-write` (a local folder reports TRUE).
**Inferred:** Luciole reads `access::can-write` and treats a missing value as
read-only. Luciole's login dialog has no save option, and GVfs authenticates
each share separately.

**Tried, WORKED (workaround):** kernel CIFS automounts at
`/mnt/pve-prod/<share>` (`SYSTEM.md` → "pve-prod SMB automounts"). Write test
OK, `access::can-write: TRUE`, first mount 0.31 s. The Avahi `_smb` record was
removed so Network does not show a read-only duplicate.
**Not done:** report the missing-attribute handling to Luciole upstream.

---

## 🟩 Secrets: login keyring and private vault, 2026-12-01

**Goal:** no clear-text secrets in `~/.secrets/`. Background services read
their secrets without a prompt. Private passwords need a fingerprint.

**Design (decided 2026-12-01):**
- **Tier 1, login keyring = ksecretd** (`kdewallet`, Secret Service). PAM
  (`pam_kwallet5` in `/etc/pam.d/greetd`) unlocks it at login, in Hyprland
  too (verified: `Locked = false` on 2026-12-01, so the 14 Oct
  `pam_kwallet_init` fix works). Holds only secrets that login services need.
  The wallet key is the login password, so a fingerprint cannot unlock it.
  It needs no fingerprint, because login already unlocked it.
- **Tier 2, private vault = KeePassXC 2.8.0** (installed 2026-12-01). First
  unlock per session with the master password, then "Quick Unlock" through
  polkit. Polkit uses `system-auth`, which has `pam_fprintd`, so the
  fingerprint re-unlocks. Holds personal and infra passwords. Not the Secret
  Service provider: ksecretd keeps `org.freedesktop.secrets`.
- Rejected: gnome-keyring (second store beside ksecretd that KDE apps still
  need), KeePassXC as Secret Service (login mounts would wait for a manual
  unlock), oo7 (only `oo7-cli` in Fedora 44).

**Done:**
- `secret-tool store … service restic repo pve-prod` (from
  `~/.secrets/restic-password.txt`, compared byte-for-byte with `cmp`).
- `~/.config/rclone/rclone.conf` encrypted. Random config password in the
  keyring (`service rclone config main`). Set with
  `RCLONE_PASSWORD_CHANGE=1 rclone config encryption set --password-command …`.
  `rclone-gdrive.service` and `environment.d/rclone.conf` set
  `RCLONE_PASSWORD_COMMAND`. Clear-text config copies deleted.
- `scripts/keyring/wait-unlocked.sh`: `ExecStartPre=` for units that use
  secret-tool. It waits until a process owns `org.freedesktop.secrets` and the
  default collection is unlocked. It never calls the name before that, so it
  cannot activate a second, locked ksecretd.
- `restic-mount.service` (enabled 2026-12-01): `restic mount --no-lock` of
  `sftp:jjserver:/mnt/raid5/restic` at `~/backups`. Verified: SSH as
  `jjserver` without prompt, 6 snapshot groups listed, latest 2026-12-01
  02:01. The repo password is the one pve-prod uses (`/etc/restic/password`),
  generated 2026-08-15; the user did not remember it.
- Network view: tailnet hosts published by Avahi. See `SYSTEM.md` → "Avahi:
  tailnet hosts in Network".
- Side note: `stow environment` linked an empty, gitignored
  `environment/secrets/` to `~/secrets`. Link removed. Do not re-stow it
  without deleting that folder.

**Done 2026-12-01:** KeePassXC vault `~/Passwords.kdbx` (KDBX 4, Basic
defaults). Entries `iDRAC (pve)`, `jjserver sudo`, `restic repo pve-prod`
checked against the files with `keepassxc-cli show` (all match), then
`~/.secrets/` deleted. Note: the filesystem is btrfs, so the deleted blocks
are not overwritten; `shred` would not help on btrfs either.
**Open:** confirm that Quick Unlock takes the fingerprint after a lock. The old OAuth client in
`~/.secrets/google-rclone/` (`…dhj3b4mb…`, 1 Oct) is unused. Delete it in
the Google Cloud console too.

---

## 🟧 File manager hangs on first open of Network or GoogleDrive after login, 2026-12-01

**Symptom:** The first click on **Network** or **GoogleDrive** after boot or
login freezes the file manager long enough for the "not responding" dialog.
Later clicks are instant. Seen in Dolphin before, and in Luciole.

**Facts (verified 2026-12-01, warm session):**
- GoogleDrive is not mounted on demand. `rclone-gdrive.service` mounts it at
  login with `--vfs-refresh` and `--dir-cache-time 1000h`. On the 2026-11-23
  login the mount took 36 s to become ready (10:27:05 → 10:27:41).
- GVfs is not running at login. `gvfs-daemon.service` started only when the
  first file manager asked for it (13:10:19 on 2026-12-01). `gvfsd-network`,
  `gvfsd-dnssd` and `gvfsd-wsdd` started on the first Network open (13:16:51).
- Warm timings: `stat -f`, `ls` of `~/GoogleDrive` < 0.01 s. `gio list network:///`
  in a fresh private D-Bus (cold gvfsd) took 0.11 s. So the GIO CLI does not
  reproduce the hang. The stall is somewhere in the file manager's first GVfs
  or volume-monitor calls, or in the first 36 s while rclone is not ready.
  **Not proven** which.

**Tried:** `fm-warmup.service` (systemd stow package) runs
`scripts/fm-warmup/warmup.sh` once per login at `Nice=19`, idle CPU and IO.
The script waits for the network, starts the GVfs volume monitors, spawns the
network backends, and reads the top two levels of `~/GoogleDrive`. It logs
each step's time.

**Result, reboot 2026-12-01 14:21 (no file manager opened):**
- `network:/// (spawn)` 4.04 s. `gvfs volume monitors` 1.29 s.
- `GoogleDrive stat -f` **47.93 s**. Listing depth 2 was 0.01 s.
- rclone answers `statfs` with Drive's About (quota) API call and caches it for
  `--dir-cache-time`. Right after the warm-up, `rclone about gdrive:` took
  34.5 s. At 14:24 the same call took 1 s.
- **Inferred cause (not proven by logs):** `--vfs-refresh` lists the whole
  drive at login. rclone still uses the shared Google client_id, which has a
  small quota. Google throttles the About call behind the refresh. A file
  manager calls `statfs` on the first open (free space), so its UI thread
  waits 35-48 s and shows "not responding".
- The warm-up absorbs the slow `statfs` and the 4 s Network spawn about 70 s
  after login. A file manager opened earlier than that still stalls.

**Candidate fixes, not applied yet:**
1. Create an own Google client_id (rclone warns the shared ID stops working
   during 2026). Expected effect: more quota, so refresh and About stop
   blocking.
2. Add `--disable About` to `rclone-gdrive.service`. `statfs` then never calls
   the API. Cost: no real free-space figure for `~/GoogleDrive`.
3. Add `root_folder_id` to `~/.config/rclone/rclone.conf` (rclone `-vv`
   suggests it to speed up startup).

**Applied 2026-12-01 14:48: own Google client_id (fix 1).** Google Cloud
project `rclone`, Drive API on, consent screen External + **published** (Testing
mode expires tokens after 7 days), OAuth client type **Desktop app**. Values
written with `rclone config update gdrive client_id … client_secret …`
(backup `~/.config/rclone/rclone.conf.bak-20261201`), mount stopped, then
`rclone config reconnect gdrive:` (note the colon; without it rclone uses the
local backend and says "doesn't support reconnect"). Answer **n** to "Shared
Drive". Results right after the mount started, with `--vfs-refresh` running:
- the shared-client_id warning is gone from the log
- mount ready in 1.1 s (was 36 s on 2026-11-23)
- `rclone about gdrive:` 1.0 s (was 34.5 s), `stat -f ~/GoogleDrive` 0.39 s
  (was 47.93 s)
**Confirmed on reboot 2026-12-01 14:52** (`journalctl --user -u fm-warmup -b`):
- `GoogleDrive stat -f` 0.36 s (was 47.93 s). **GoogleDrive part SOLVED.**
- `GoogleDrive depth 2` 15.38 s (was 0.01 s). Expected: the earlier 48 s wait
  had let `--vfs-refresh` fill the cache first. One folder open lists one
  directory, so a file manager should not stall on this.
- `network:/// (spawn)` 7.05 s (was 4.04 s). Still the cold GVfs network
  backend start. The warm-up absorbs it about 25 s after login. A Network
  click before that can still stall. **Network part stays MITIGATED.**

**Next step:** After the next login, run `journalctl --user -u fm-warmup -b`.
If a step took seconds there, that step is the cold cost. If all steps are fast
and the file manager still hangs, the stall is inside the file manager.

---

## 🟩 Folders opened in kitty instead of a file manager, 2026-12-01

**Symptom:** Apps (for example Zen) could not open a folder in a file manager.

**Cause (verified):** `~/.config/mimeapps.list` had no default for
`inode/directory`. The system list in `/usr/share/applications/mimeinfo.cache`
names `kitty-open.desktop` first (`kitty +open %U`), so kitty won.

**Tried, WORKED:** `xdg-mime default org.kde.dolphin.desktop inode/directory`.
This command writes the line into `~/.config/mimeapps.list` (not stowed).
Later the same day the user chose Luciole instead:
`xdg-mime default dev.noctalia.luciole.desktop inode/directory`.

**Luciole theming (SOLVED 2026-12-01):** Luciole reads
`~/.config/luciole/colors.toml`. Noctalia's built-in `luciole` template writes
that file. `noctalia-5.4.1` (Fedora `updates`) does not ship the template.
Fix: `sudo dnf swap noctalia noctalia-git` (copr `lionheartp/Hyprland`,
5.6.0^21.9821cc3), add `"luciole"` to `builtin_ids` in
`~/.local/state/noctalia/settings.toml` (backup `settings.toml.bak-20261201`),
restart Noctalia. Noctalia then wrote `colors.toml`. Luciole Color Scheme must
stay **Auto** (no `color_scheme` key). Swap back to `noctalia` when Fedora ships
5.6. Note: Hyprland's Lua config rejects `hyprctl dispatch exec ...`. Use
`hyprctl dispatch 'hl.dsp.exec_cmd("noctalia --daemon")'`.

**Note:** Dolphin also owns `org.freedesktop.FileManager1` on D-Bus. The file
open/save dialog is a different path: the portal (KDE in Plasma, GTK in
Hyprland). The portal path was not changed.

---

## 🟥 Suspend hung 39 min on CIFS sync, Hyprland died, 2026-12-02

**Symptom:** Lid closed 13:52. At 14:26 the lid opened to a live desktop with
no Wi-Fi. At 14:29:07 Hyprland died (blank screen, cursor top left). greetd
started a new session.

**Timeline (verified in the journal):**
- 13:52:55 logind starts suspend. NetworkManager goes to sleep and takes
  `wlp0s20f3` down. Tailscale loses all links.
- 13:52:56 kernel `PM: suspend entry (s2idle)`, then the kernel syncs
  filesystems. The CIFS mounts at `/mnt/pve-prod/*` use Tailscale, so the sync
  blocks ("sends on sock ... stuck for 15 seconds").
- `systemd-suspend.service.d/nvidia-suspend-nofreeze.conf` (package
  `xorg-x11-drv-nvidia-power`) sets `SYSTEMD_SLEEP_FREEZE_USER_SESSIONS=false`.
  User space kept running, so the desktop looked awake while NetworkManager
  stayed asleep.
- 14:29:07 Hyprland exits with no coredump and no error in `hyprland.log`.
  The last log lines are a modeset on HDMI-A-1 and two "Cannot commit when a
  page-flip is awaiting". Cause of the exit: NOT known.
- 14:29:08 `xdg-desktop-portal-hyprland` SIGSEGV in its destructor
  (`CPortalManager::~CPortalManager`). This is a result of the compositor exit,
  not a cause. kwalletd6, kded6, kdeconnect, kmtpd5,
  plasma-kactivitymanagerd and xdg-desktop-portal-gtk exit for the same reason.
- 14:31:40 user runs `sudo ip link set wlp0s20f3 up`.
- 14:31:44 kernel `Filesystems sync: 2327.566 seconds`. The machine then
  really suspends and resumes at 14:32:00. NetworkManager wakes and connects.

**Not related:** the 2026-12-02 `hyprland-portals.conf` change.

**Research (2026-12-02):** NetworkManager does not run `pre-down` dispatcher
scripts on suspend (Red Hat bugs 1238865, 1330694). A `system-sleep` hook or a
`Before=sleep.target` unit runs after the network is down, so a clean unmount
is not possible there. The kernel has `/sys/power/sync_on_suspend` to skip the
pre-suspend sync.

**Fix (written, test pending):** `/etc/systemd/system/cifs-before-sleep.service`
(full content in `SYSTEM.md`). It syncs local filesystems, runs
`umount -a -f -l -t cifs,smb3`, and sets `sync_on_suspend` to 0.

---

## 🟩 Zen downloads and file dialogs failed in Hyprland, 2026-12-02

**Symptom:** In Hyprland, Zen download links did nothing. Upload buttons and
"Save as" opened no file dialog. The fault existed for weeks.

**Cause (verified):** `~/.config/xdg-desktop-portal/portals.conf` had
`default=hyprland;kde;gtk` for all desktops. `hyprland.portal` has no
`FileChooser`, so xdg-desktop-portal picked `kde`. The
`plasma-xdg-desktop-portal-kde.service.d/not-hyprland.conf` drop-in skips the
KDE backend in Hyprland, so every call failed ("Could not activate remote peer
'org.freedesktop.impl.portal.desktop.kde': unit failed", 299 times in 30 days).
xdg-desktop-portal does not fall back to `gtk` after the failure. Zen has
`browser.download.useDownloadDir=false`, so every download needs the dialog and
every download failed.

**Tried, WORKED:** New stow package `xdg-desktop-portal` holds `portals.conf`
(moved in, unchanged) and a new `hyprland-portals.conf` with
`default=hyprland;gtk`, `FileChooser=gtk`, `Settings=gtk`. xdg-desktop-portal
reads `<desktop>-portals.conf` before `portals.conf`, so KDE sessions do not
change. `systemctl --user restart xdg-desktop-portal`, then a Settings
`ReadOne` call returned a value with no KDE error in the log. The user
confirmed downloads and uploads work in Zen after a restart.

**Changed 2026-12-22, WORKED (user confirmed in Zen):** The user wanted Luciole
dialogs, not GTK dialogs. `hyprland-portals.conf` now has `FileChooser=luciole`.
`luciole-nightly` ships the backend (`luciole.portal`, FileChooser only). After
`systemctl --user restart xdg-desktop-portal`, D-Bus started
`luciole --file-chooser-service` and its FileChooser interface answered.
Plasma keeps the KDE dialog. **To go back:** set `FileChooser=gtk` and restart
`xdg-desktop-portal`.

---

## 🟧 Zen "older version" warning after the 1.26b upgrade, 2026-12-14

**Symptom:** After `dnf upgrade` (2026-12-14 10:37 SAST, `zen-browser`
1.25.1b → 1.26b), Zen showed "Using an older version of Zen Browser can corrupt
bookmarks and browsing history" and offered to create a new profile.

**Cause (verified):** The copr package moved the install back from
`/usr/lib64/zen` to `/opt/zen`. The 1.25 build wrote
`LastVersion=161.0_20261130033836` (a Firefox-style app version) into
`xen9lela.Default (release)/compatibility.ini`. 1.26b reports app version
`1.26b`, which compares as older than `161.0`, so Zen called it a downgrade.
It is not a real downgrade: 1.26b is built on Gecko 162.0 (`platform.ini`
`Milestone=162.0`), newer than 161.

**Also found:** `profiles.ini` had an empty second profile
`vynyqvzb.Default Profile` (one file, `times.json`, from 2026-06-15) marked
`Default=1`. `about:profiles` showed it as the default. `installs.ini` already
locked both install IDs to `xen9lela`, so Zen never used it.

**Tried, WORKED (user confirmed 2026-12-14):** Close Zen (it was waiting at the
dialog, PID 2741, no child processes). Back up to `~/zen-backup-20261214/`.
Delete `compatibility.ini` from `xen9lela` (Zen writes a new one at start).
Delete `vynyqvzb.Default Profile`. Rewrite `profiles.ini` with `xen9lela` as
the only profile and `Default=1`. Keep both `[Install…]` sections: 6977862F is
`/opt/zen`, AAC64D43 is `/usr/lib64/zen`. If the package moves again, the
lock still points to `xen9lela`.

**Next time:** If Zen shows the downgrade warning after an upgrade, compare
`compatibility.ini` `LastVersion` with `/opt/zen/platform.ini` `Milestone`
before you accept anything. Do not create a new profile.

---

## 🟧 Zen opened an empty new profile after the 1.25 upgrade, 2026-12-01

**Symptom:** After `dnf upgrade` (2026-12-01 00:46 SAST, `zen-browser`
1.24.3b → 1.25, copr `sneexy/zen-browser`), Zen showed the first-run screen
with no tabs and no settings.

**Cause (partly verified):** Zen 1.25 registered as a new install, ID
`AAC64D4349925A73`, next to the old ID `6977862FCA5BE2EF`. Zen created a new
profile `~/.zen/bah55ysb.Default (release)-1` and locked the new install to it.
The real profile `~/.zen/xen9lela.Default (release)` (1.7 GB) was not changed.
Firefox-based browsers calculate the install ID from the install directory, so
the package probably moved its install path. **Not verified:** the old path
(the 1.24.3b package is gone). The new path is `/usr/lib64/zen/`.

**Tried, WORKED:** Close Zen. In `~/.zen/profiles.ini` and
`~/.zen/installs.ini`, change every `Default=bah55ysb.Default (release)-1` to
`Default=xen9lela.Default (release)`. Start Zen. The `lock` symlink in
`xen9lela` then pointed to the new Zen PID. The user confirmed tabs and
settings came back (2026-12-01).

**Next time:** If a Zen upgrade shows the first-run screen, check
`~/.zen/installs.ini` for a new install ID before you do anything else. Do not
use the new profile. After the old tabs are confirmed, close Zen, delete the
new profile directory, and remove its `[ProfileN]` section from
`profiles.ini`. Done for `bah55ysb` on 2026-12-01.

---

## 🟩 Links opened in Firefox, not Zen, after the 1.25 upgrade, 2026-12-01

**Symptom:** `xdg-settings get default-web-browser` returned
`org.mozilla.firefox.desktop`. Links opened in Firefox.

**Cause (verified):** `~/.config/mimeapps.list` named `zen-browser.desktop` for
http, https, chrome, html and xhtml. The Zen 1.25 package does not ship that
file. The package ships `/usr/share/applications/app.zen_browser.zen.desktop`.
xdg skipped the missing entry and used Firefox.

**Tried, WORKED:**
`xdg-settings set default-web-browser app.zen_browser.zen.desktop`, then
`sed -i 's/=zen-browser\.desktop/=app.zen_browser.zen.desktop/g' ~/.config/mimeapps.list`.
`xdg-mime query default x-scheme-handler/https` and `text/html` now return
`app.zen_browser.zen.desktop`. `~/.config/mimeapps.list` is not stowed.

**Next time:** After a browser upgrade, if links open in the wrong browser,
compare the names in `~/.config/mimeapps.list` with
`ls /usr/share/applications`.

---

## 🟩 Links opened in Firefox again after the 1.26b upgrade, 2026-12-14

**Symptom:** `xdg-settings get default-web-browser` returned
`org.mozilla.firefox.desktop` again.

**Cause (verified):** The COPR package `zen-browser-1.26b-1.fc44` (installed
2026-12-14 10:37) ships `/usr/share/applications/zen-browser.desktop` again
and removes `app.zen_browser.zen.desktop`. `~/.config/mimeapps.list` named the
removed file, so xdg used Firefox. This is the second rename (see the 1.25
entry above).

**Tried, WORKED:** Added a desktop file that dotfiles owns:
`zen/.local/share/applications/zen.desktop` (stowed, `NoDisplay=true`,
`Exec=/usr/bin/zen-browser %u`). Pointed `~/.config/mimeapps.list` at
`zen.desktop` with sed and ran
`xdg-settings set default-web-browser zen.desktop`. `xdg-mime` and `gio mime`
return `zen.desktop` for http, https and text/html. Backup:
`~/.config/mimeapps.list.bak-20261214`. A package rename cannot break
`zen.desktop`. Only a change to `/usr/bin/zen-browser` can break it.

---

## 🟩 `hyprctl deprecated-config` flags `on_created_empty` (3 rules), 2026-11-23

**Symptom:** Hyprland 0.57.2 `hyprctl deprecated-config` printed one warning
for each of the 3 scratchpad workspace rules (zellij, youtube, beeper):
"use a Lua handler for the "workspace.created" event that checks the
workspace's .is_empty field".

**Fix:** `hyprland/.config/hypr/modules/scratchpads.lua` now has a
`launch_on_create` table (workspace name → command) and one
`hl.on("workspace.created", ...)` handler. The handler runs `hl.exec_cmd`
when `ws.is_empty` is true. The workspace rules keep only `workspace` (and
`layout` for zellij).

**Verified:** `hyprctl deprecated-config` prints "All good!".
`hyprctl configerrors` is empty. `hyprctl workspaces` shows the name as
`special:zellij`, so the table keys match. **Not yet verified:** a first
summon after a fresh login actually launches each app.

---

## 🟧 Zellij: Ctrl+y needs two presses after a move-mode break-pane, 2026-11-19

**Symptom:** Ctrl+y enters move mode. `[` or `]` (BreakPaneLeft/Right) moves the
pane to the next tab and the status bar shows normal mode. The next Ctrl+y does
nothing. A second Ctrl+y enters move mode.

**Found:** `zellij/.config/zellij/config.kdl` bound move-mode entry to Ctrl+y
(`shared_except "locked" "move"`) but move-mode exit to Ctrl+h. So Ctrl+y did
nothing while in move mode. Every other mode toggles on its own key.

**Tried:** changed the move-mode exit bind from Ctrl+h to Ctrl+y, so Ctrl+y
toggles. Not yet confirmed that this removes the double press.

**2026-11-29:** `config.kdl` no longer uses `clear-defaults=true`. The keybinds
block is now zellij defaults plus a short override list (Ctrl y move mode,
move-mode `[` `]`, tmux mode removed). A pty test in a throwaway session showed
Ctrl y enters MOVE and a second Ctrl y returns to NORMAL. The break-pane double
press is not retested.

**Not verified:** why the first Ctrl+y is lost. Two hypotheses (zellij 0.45.1):
(a) the client stays in move mode after BreakPane* and the new tab's status bar
shows a stale "normal". (b) the client is in normal mode, the first Ctrl+y
works, but the status bar does not redraw. Test: after `]`, press `h`. If the
pane moves, (a) is correct.

## 🟧 Portal 2: squashed menus and mouse offset, 2026-11-11

**Symptom:** the image looked warped. Menu buttons only reacted to clicks
beside the button.

**Setup:** Portal 2 (AppID 620) is the **native Linux** build (OpenGL, Soldier
runtime), not Proton. Steam is the Flatpak. The game window is XWayland,
fullscreen on HDMI-A-1, 1920x1080.

**Cause (verified):**
`~/.var/app/com.valvesoftware.Steam/.local/share/Steam/steamapps/common/Portal 2/update/cfg/video.txt`
had `setting.defaultres "3840"` × `defaultresheight "1080"`. XWayland reports
one 3840x1080 X screen (eDP-1 + HDMI-A-1 side by side). The game picked the
full X screen width. It renders 3840 px into a 1920 px window, so the image is
squashed 2:1 horizontally and mouse coordinates no longer match the buttons.

**Tried, did NOT work:** set the resolution to 1920x1080 in Options → Video.
`video.txt` then showed 1920x1080. The Hyprland window and the X11 window
(python-xlib) were both 1920x1080 at 1920,0. The image was still wrong:
a `grim -o HDMI-A-1` screenshot showed a cropped, zoomed picture, with the
pause menu pushed down and right. Do not edit `video.txt` while the game
runs. The game rewrites `video.txt` on exit.

**Fix (user confirmed "seems good", 2026-11-16):** 1920x1080 plus a full
restart of the game. After the fix, `video.txt` (written 2026-11-12 14:44)
still has `setting.fullscreen "1"` and `nowindowborder "0"`. `localconfig.vdf`
has no launch options. So exclusive fullscreen at 1920x1080 works. The
zoomed picture was most likely a stale mode from changing the resolution
while the game ran (inferred, not verified).

**If the problem comes back:** use Display Mode "Windowed (no border)" at
1920x1080, or the launch options `-windowed -noborder -w 1920 -h 1080`.
The resolution can go back to 3840x1080 if `video.txt` is deleted, because
the game then picks the full XWayland screen width again.

**Came back, 2026-12-22:** `video.txt` was recreated with 3840x1080 on the first
launch after a 233 MB game update.

- **Tried, did NOT work:** launch options `-w 1920 -h 1080` with `video.txt` still
  at 3840x1080, exclusive fullscreen. The image was correct, the mouse was not.
- **Tried, did NOT work:** `video.txt` at 1920x1080, exclusive fullscreen, full
  restart, with the same launch options. The image was stretched 2:1 and the user
  saw glitches on mouse movement. Hyprland had the window on workspace 1 (eDP-1)
  but at position 1920,0 (HDMI-A-1). So the November fix is not reliable.
- **Tried, image correct:** borderless. `video.txt` has `setting.fullscreen "0"`,
  `setting.nowindowborder "1"`, 1920x1080. The rule `portal2-external-fullscreen`
  in `hyprland/.config/hypr/rules/windows.lua` opens the game on HDMI-A-1 and makes
  it fullscreen. **Open:** the user has not confirmed the mouse yet.
- **GPU:** without launch options, OpenGL in the Steam Flatpak uses the Intel GPU.
  The launch options are now `__NV_PRIME_RENDER_OFFLOAD=1
  __GLX_VENDOR_LIBRARY_NAME=nvidia %command% -w 1920 -h 1080`. `nvidia-smi` shows
  `portal2_linux` on the RTX 500.
- `video.txt` is outside this repo. A game update or a GPU change can reset it.

---

## 🟩 Workspace switch by keybind had no slide animation, 2026-11-09

**Symptom:** the 3-finger swipe slid between workspaces. SUPER+5 from
workspace 4 (or SUPER+ALT+L) did not slide.

**Cause:** `theme/appearance.lua` disabled the `workspaces`,
`workspacesIn` and `workspacesOut` leaves. The swipe gesture moves the
workspaces with the fingers, so the swipe still looked animated.

**Fix (verified with `hyprctl animations`):** enable the three leaves with
`style = "slide"`, speed 4, bezier `easeOutQuint`.

**Tried earlier, did NOT work:** `style = "fade"`. The cross-fade showed the
windows of both workspaces at once.

---

## 🟩 Scrolling layout removed, back to dwindle, 2026-11-01

**Decision:** the scrolling layout (global since 2026-10-07) annoyed the user in
daily use. `general.layout` is `dwindle` again in `modules/behaviour.lua`.
Dwindle is the layout that ran before scrolling, because the `master` line was
commented out at that time. `hyprland.lua` no longer loads `modules/scrollfill.lua`.
The file stays in the tree. The other "Scrolling layout" entries in this log do
not apply until scrolling comes back.

---

## 🟧 Failed user units at every login (espanso, rclone-gdrive, imsettings-start), 2026-10-26

**Symptom:** Plasma login at 11:40:53 showed a stream of "Failed unit detected"
notifications, and the user reported a slow start. `systemd-analyze --user` measured 5.8 s to
`plasma-workspace.target` and 8.3 s to the end of user-manager startup. The
journal shows no long wait in that login. **The slow start is not explained.**

**Causes and fixes (all in the `systemd` stow package, verified live):**
- `espanso.service` (`WantedBy=default.target`) starts before the compositor
  exports `WAYLAND_DISPLAY`. espanso panics with `NoCompositor`
  (`espanso-detect/src/evdev/sync/wayland.rs:42`), and `Restart=on-failure`
  starts it again 3 s later. Same pattern under Hyprland (11:20:11). Fix:
  `ExecStart` waits up to 30 s for `WAYLAND_DISPLAY` in
  `systemctl --user show-environment` and its socket, then execs espanso.
- `rclone-gdrive.service` exits 143 on SIGTERM, so every logout marked it
  failed. Fix: `SuccessExitStatus=143`.
- `app-imsettings\x2dstart@autostart.service` (from
  `/etc/xdg/autostart/imsettings-start.desktop`) exits 1 on KDE: "Current
  desktop isn't supported by IMSettings". Fix: drop-in `not-kde.conf` with an
  `ExecCondition`. The unit now shows "skipped", not "failed".

**Stow gotcha:** a NEW drop-in directory gets stowed as a directory symlink,
and systemd did not load the drop-in through it (`DropInPaths` did not list
it). Fix: `mkdir` the real directory in `~/.config/systemd/user/`, then
`stow -R systemd` so stow links the file inside it.

**The notifications:** `fumon.service` (systemd package, `/usr/lib/systemd/user/`)
sends one "Failed unit detected" notification per failed user unit.

**imsettings, second source (not fixed yet):** `/etc/X11/xinit/xinitrc.d/50-xinput.sh`
runs at login, and `/usr/share/dbus-1/services/com.redhat.imsettings.service`
has `Exec=/bin/false`. Every D-Bus call to imsettings before its daemon is up
makes one failed `dbus-:1.2-com.redhat.imsettings@N.service`: 14 at this login.
No input method is in use (`imsettings-info` = `none.conf`). Proposed fix:
`sudo dnf remove imsettings` (removes 6 packages: imsettings, -libs,
-gsettings, -plasma, im-chooser, im-chooser-common; ibus stays).

**The 20 s freeze (OPEN):** the desktop showed, but no panel and no SUPER for
about 20 s. plasmashell started at 11:40:56.7 and was blocked until 11:41:22.9.
Evidence: at 11:41:22 kdeconnectd ("Could not query capabilities from
notifications server") and imsettings-daemon (libnotify) both got answers from
the notification server, which plasmashell hosts. plasmashell logged its portal
registration at the same time, 26 s after start. xdg-desktop-portal was up at
11:40:59.7 and 10 other KDE processes registered at once. A 25 s gap = the
default D-Bus call timeout, so the guess is a D-Bus call that got no answer
(possibly plasmashell -> portal -> a backend -> plasmashell). NOT proven.
- Tried: `systemctl --user restart plasma-plasmashell` with `busctl --user monitor`
  running. No call took over 1 s. The freeze happens only at login.
- Suspect, not proven: `~/.config/xdg-desktop-portal/portals.conf` (not stowed)
  has `default=hyprland;kde;gtk` for ALL desktops. Under KDE the portal tries the
  Hyprland backend first (4 skipped activations at 11:40:59).
- Next step: capture the bus and `eu-stack -p <plasmashell>` during a real login.

**Not fixed, seen in the Hyprland session before (11:20 to 11:40):**
- 30+ "Dependency failed for xdg-desktop-portal.service". The unit has
  `Requisite=graphical-session.target`, which Hyprland never starts here.
  Every portal activation fails (ksecretd logged it). Apps that wait on the
  portal can stall in Hyprland. Next step: start `graphical-session.target`
  from Hyprland, or a drop-in that removes the `Requisite`.
- Hyprland SIGSEGV at 11:40:40 (coredump PID 1881) ended that session.

---

## 🟥 Scrolling layout: a dragged window stacks vertically on drop

**Symptom (2026-10-20):** SUPER + left-drag a tiled window onto another window,
and it lands in that window's column, one above the other.

**Cause (read in the v0.56.2 source):** `ScrollingAlgorithm.cpp`, `newTarget()`.
A drop on the outer 30% at either side of the target window makes a new column.
A drop on the middle 40% adds the window to the target's column, above or below
by cursor height. `RANGE_THRESHOLD = 0.3` is hardcoded. No config option.

**Status: no fix in place.** The workaround below was REMOVED the same day: the
window visibly stacks first and then jumps, which looked worse than the stack.
A real fix needs the drop rule changed upstream (or an option for it). Until
then: drop on the outer 30% of a window, or move columns with the keyboard
(SUPER+SHIFT+H/L, SUPER+CTRL+H/L).

**Tried:** `modules/nostack.lua`. A 250 ms timer checks whether the focused
window shares its column (same x and width) with another tiled window, and sends
`layout expel`. Tested: `consume` stacked Dolphin onto Obsidian (2 x 511 px high),
and the module restored two 950 px columns within 1 s. Side effect: stacked
columns are impossible on scrolling workspaces. Remove the module to allow them.

---

## 🟧 Recolour the Noctalia bar while a special workspace shows — not feasible on 5.3

**Goal (2026-10-20):** the bar stays visible over special workspaces (bar-hide was
glitchy). Special windows get a `tertiary` border, and the bar accent switches to
the same `tertiary` while a special workspace is focused.

**Outcome:** the tertiary border was built (user template `hyprland-palette` +
rule in `modules/specialbar.lua`) and REMOVED the same day: not liked. Special
windows now look like all others (pink border). The bar part was never wired.

**Tried:**
- Noctalia IPC: no command for bar or widget colours (`noctalia msg --help`, 5.3.0).
- Editing `[bar.default] border/color` in `~/.local/state/noctalia/settings.toml`:
  Noctalia picks it up live (border changed within 2 s). BUT every edit makes
  Noctalia reload its WHOLE config. It recreates the bar surfaces and re-runs every
  theme template (log: ghostty template hook ran at 14:16:31). Far too heavy for
  a toggle. A script (`bar-accent.py`, swap primary<->tertiary with a stash) was
  written, then deleted unused.

**Incident, same test:** restoring `settings.toml` with `cat backup > file`
truncated the file first. Noctalia read it mid-write and saved its own state over
it: 397 lines became 66. Restored from the backup with `cp` to a temp file + `mv`
(atomic). The surface churn also left a stale 127 px reserved area on top of
eDP-1 (bar drawn at y=131). `noctalia msg bar-hide/bar-show` did not clear it.
`hyprctl reload` did.

**Worse damage, found later the same day:** the 66-line file had no enabled
template list, so Noctalia ran the UNDO hook of every builtin template, and the
apply hooks after the restore did not fully reverse that:
- `hyprland.lua`: `require("noctalia").apply_theme()` deleted (the hyprland
  undo.sh removes it). The apply hook did not add it back. Hyprland ran on its
  default white/grey borders until the line was restored by hand.
- `kitty.conf`, `alacritty.toml`, `btop.conf`: the palette include was removed,
  then appended at the END of the file. In kitty and alacritty that put it after
  `theme-extra`, changing which file wins. The alacritty undo also deleted a
  comment line mentioning `noctalia.toml`. Fixed with `git checkout --`.
- niri `config.kdl`: include removed and re-appended in the same place.
- Theme files (kitty, btop, alacritty, gtk, qt, kde, niri) were deleted and
  regenerated at 14:16.
After any Noctalia settings mishap: `git status` the dotfiles and check
`hyprland.lua` for the apply_theme line.

**Rule:** never write `settings.toml` in place while Noctalia runs. Write a temp
file in the same dir and `mv` it over.

**Open:** a bar accent switch needs Noctalia support (IPC or a runtime colour
override). A feature request upstream is the next step.

---

## 🟥 Session restore on Hyprland with hyprwake (trial 2026-10-20, REMOVED same day)

**Removed 2026-10-20 at the user's request.** The real-reboot test below was never
run, so this entry records no verdict on hyprwake itself. Removed: the autostart
lines in `modules/autostart.lua` (reverted), the `hyprwake` stow package
(unstowed and deleted), `~/.cargo/bin/hyprwake` (`cargo uninstall`), and
`~/.local/state/hyprwake` + `~/.local/share/hyprwake` (log and saved sessions).
Session restore is still unsolved. The notes below stay for a future attempt.

**Goal:** after a reboot, reopen the windows on their workspaces. Do NOT start
the scratchpad apps a second time or put them on normal workspaces.

**Native support:** none. Hyprland 0.56.2 and niri v26.04 do not implement
`xdg-session-management-v1` (checked both source trees on 2026-10-20).

**Chosen:** hyprwake v0.2.0 (github.com/rumen-cholakov/hyprwake), built with
`cargo install --locked --git ... --tag v0.2.0` into `~/.cargo/bin`. Compared
with hypr-session-restore, hyprflow, hyprsession, omarchy-session and
hyprland-session-saver. Picked for `ignore_classes`, the populated-desktop and
empty-save guards, and a launch per process instead of per window.

**Setup:**
- Config: `hyprwake/.config/hyprwake/config.toml` (stow package).
  `ignore_classes` lists `zellij-local`, `zen-ytmusic`, `Beeper`. The filter
  applies at capture (`src/capture.rs:66`), so those windows are never saved.
  The list REPLACES the built-in list, so the built-ins are copied into it.
- `use_uwsm = false`: Hyprland starts from greetd, not uwsm.
- Zen: `binary = "zen-browser"` (the wrapper sets `MOZ_ENABLE_WAYLAND`).
- Obsidian (Flatpak): `/proc` shows `/app/obsidian ...` as ONE argv string, a
  path that exists only in the sandbox. `binary` points at
  `/var/lib/flatpak/exports/bin/md.obsidian.Obsidian`.
- Start: `modules/autostart.lua` runs `restore --max-age 7d`, then
  `exec hyprwake watch --replace`, in one chain. The watcher starts only after
  the restore exits.

**Rejected:** `hyprwake install`. Its watcher unit is
`WantedBy=graphical-session.target`, which is inactive under Hyprland here and
active under Plasma.

**Tested 2026-10-20:**
- `restore --dry-run` lists zen (ws 1), Obsidian and kitty (ws 2). No special
  workspace.
- A test kitty on ws 3: save, close, `restore --missing-only`. hyprwake
  launched 1 window on ws 3 and left the other windows and all 3 scratchpads
  alone.

**Still to verify:** a real logout or reboot. After that, check:
`hyprwake diff`, `~/.local/state/hyprwake/hyprwake.log`, and that each
scratchpad appears only on its SUPER+S / SUPER+Y / SUPER+B toggle.

## 🟥 Scrolling layout: full-width column in the middle is 4 px narrower

**Symptom (2026-10-20):** a column at width 1.0 in the middle of the strip does
not look full screen. A column at an end, or the only column, does.

**Measured (HDMI-A-1, 1920 px, gaps_in 2, gaps_out 4, border 2):**
- Only column (ws 1): x 6, w 1908. Edge margin 6 px on both sides.
- Middle column (ws 2, kitty): x 1928, w 1904. Edge margin 8 px on both sides.
- End column (from the source, not measured): 6 px on the outer side, 8 px on
  the inner side.

**Cause (Hyprland 0.56.2 `ScrollingAlgorithm.cpp`, `targetBoxWithGaps`):** the
column box is the work area (gaps_out already removed). Hyprland then subtracts
gaps_in from each side that has a neighbour column (`COL_NOT_LEFT`,
`COL_NOT_RIGHT`). A middle column loses 2 × gaps_in, an end column 1 ×, a lone
column 0. `MAX_COLUMN_WIDTH = 1.F`, so a width above 1.0 cannot compensate.

**Options:** `gaps_in = 0` makes every full-width column identical, but tiled
windows then touch (only the 2 px borders between them). Otherwise accept the
2 px per side. No upstream issue checked yet.

## 🟩 Scrolling layout: hover sometimes moves the view, sometimes not

**Symptom (2026-10-20):** a hover onto a window that overflows the screen
sometimes scrolled the view to fit the window and sometimes did not. The user
saw a left/right asymmetry.

**Root cause (from Hyprland 0.56.2 source, `ScrollingAlgorithm.cpp`
`focusOnInput()`):** hover (`follow_mouse = 1`) is soft input. For soft input
the layout moves the view only when the visible part of the window is at least
`scrolling:follow_min_visible` × monitor width (default 0.4 = 768 px at
1920 px). The check is the same on both sides. The apparent asymmetry came from
mixed column widths and different overflow amounts. A column narrower than
768 px can never pass the check.

**Fix (wanted: hover never moves the view):** `follow_min_visible = 1.0` in
`hyprland/.config/hypr/modules/behaviour.lua`. Gaps keep every column narrower
than the monitor, so a soft focus never passes. Keybind, click and new-window
focus are hard input and skip the check.

**Rejected:** `follow_focus = false`. It also stops the view following on click
release and on the `focuswindow` dispatch.

## 🟧 Scrolling layout: wallpaper shows after shrinking the last column

**Symptom (2026-10-20):** on a scrolling workspace, scroll to the last column and
shrink it with the mouse. The column gets smaller but the view does not move, so
the wallpaper shows on the right. Panning left and back closes the gap.
Measured on workspace 2, HDMI-A-1: last window ended at x 2559 of 3840.

**Cause:** Hyprland 0.56.2 moves the scrolling view only on focus or scroll
events. A mouse resize does not move it. No upstream issue found.

**Tried:**
- `colresize` (SUPER+R) — no gap. Hyprland corrects the view after this message.
- `hl.dsp.window.resize({x=-300, relative=true})` — reproduces the gap (300 px).
- `layout move +200` — shifts the windows 200 px right. Usable as the fix.
- `layout move -200` with a gap on the right — does nothing.
- Lua resize event — none exists (see the `hl.on` list in this file).

**Fix:** `hyprland/.config/hypr/modules/scrollfill.lua`. `settle()` sends
`move +/-<gap>` to close the gap, and `fit expand` when all columns together are
narrower than the screen. Runs on window open/close/active, workspace active,
and a 300 ms repeating timer (for mouse resizes). Tested 2026-10-20: the gap
closed within 0.9 s, and `colresize all 0.2` was refilled.

**Also found:** the Zen "shrinks when a second window opens" behaviour is
`scrolling.fullscreen_on_one_column = true` (default). A single column is drawn
full width, and drops back to `column_width` 0.5 when a second column appears.
A `scrolling_width` window rule sets a per-app start width. Left as is by choice.

**Watch for:** the timer may shift the view during a mouse drag. If it fights the
drag, raise the interval.

---

## 🟩 Show the playing track next to the bar audio visualizer

**2026-10-07, noctalia 5.2.1.** The `audio_visualizer` bar widget has no text
option. Its only settings (from the `AudioVisualizerWidget::Options` symbols in
`/usr/bin/noctalia`) are `bands`, `width`, `color1`, `color2`, `mirrored`,
`reversed`, `centered`, `showWhenIdle` (C++ field names, not TOML keys). Text cannot go inside it without a
plugin widget.

**Worked:** add the built-in `media` widget directly after it, in
`~/.local/state/noctalia/settings.toml` (not `config.toml`, see the precedence
entry):

```toml
[bar.default]
start = [ "workspaces", "audio_visualizer", "media" ]

[widget.media]
color = "tertiary"
hide_album_art = true
hide_when_no_media = true
max_length = 260
min_length = 0
title_scroll = "on_hover"
```

`noctalia config export merged` showed both values live 2 seconds after the
edit. No theme file in `themes/` sets `bar.default.start`, so a theme apply
does not remove the `media` entry.

---

## 🟧 dnf skips `glaze-devel` 9.0.0 (terra) — `hyprland-devel` needs `glaze-static`

**2026-09-29.** `sudo dnf upgrade --refresh --assumeno` showed one conflict and
nothing else to do (dnf transaction 125 earlier the same day had already
applied 46 changes):

```
Problem: installed package hyprland-devel-0.56.2-3.fc44.x86_64 requires glaze-static, but none of the providers can be installed
  - cannot install both glaze-devel-9.0.0-1.fc44.x86_64 from terra and glaze-devel-8.4.0-1.fc44.noarch from @System
Skipping packages with conflicts:
 glaze-devel x86_64 9.0.0-1.fc44 terra
```

**Cause (from `dnf repoquery --provides`).** `hyprland-devel` from
`copr:lionheartp:Hyprland` requires `glaze-static`. The COPR `glaze-devel`
8.4.0 provides `glaze-static`. The terra `glaze-devel` 9.0.0 does not. dnf
keeps 8.4.0 and skips 9.0.0 on every upgrade. `hyprland-devel` is on the
system only for the hyprpm plugin build (see `SYSTEM.md`, dnf transaction 81).

**Impact:** none. The skip is harmless and the rest of the upgrade runs.

### Options (not applied)
- Leave it. dnf skips `glaze-devel` 9.0.0 automatically.
- Silence it: add `excludepkgs=glaze*` to `/etc/yum.repos.d/terra.repo` (log in `SYSTEM.md`).
- Wait for the COPR to rebuild `hyprland-devel` against glaze 9.

## 🟧 tuigreet: fingerprint login, then a second password prompt

**2026-09-23.** After the fingerprint login at tuigreet, a password prompt came
up inside the session.

**Root cause (from the journal, 22 Sep 19:16 login).** The audit line shows
`op=PAM:authentication grantors=pam_fprintd`, so the fingerprint alone logged
in. `pam_kwallet5` logged `Couldn't get password (it is empty)`. `ksecretd`
started with the wallet locked and asked for the password when an app wanted a
secret. The second prompt is the KWallet unlock, not a second login.
Inference: I did not see the prompt on screen.

### Tried — WORKED (not yet verified at a real login)
- `/etc/pam.d/greetd` auth now uses `password-auth` (no `pam_fprintd`). The
  greeter takes the password one time and the wallet unlocks. `su`, polkit and
  the noctalia lock screen still use `system-auth`, so they still take the
  fingerprint. Details in `SYSTEM.md`.

### Rejected
- Empty wallet password: no prompt, but secrets sit unencrypted on disk.
- Any PAM trick that keeps fingerprint at the greeter: the wallet key is the
  password, so a fingerprint cannot unlock the wallet.

**To verify:** log out, log in at tuigreet with the password, confirm no
KWallet prompt, and confirm the journal no longer shows `Couldn't get password`.

### 2026-10-14: second cause, Hyprland never ran `pam_kwallet_init`
Symptom: the notification "There have been repeated failed attempts to gain
access to a wallet". The greetd fix works. The 11 Oct 19:51 login shows
`grantors=pam_unix` and no `Couldn't get password`.

Evidence (I ran these checks):
- `ksecretd --pam-login 10 11` (PID 2195, started 11 Oct 19:51) had no D-Bus
  connection. It only held the `kwallet5.socket` listener.
- Okular started at 14 Oct 10:38:24. D-Bus then activated a second `ksecretd`
  and `kwalletd6`. The second `ksecretd` owned `org.freedesktop.secrets`, and
  `kdewallet` was locked (`isOpen` = false).
- `/etc/xdg/autostart/pam_kwallet_init.desktop` has `X-systemd-skip=true`.
  Plasma runs it from its own autostart. Hyprland does not run it.
- `pam_kwallet_init` pipes `env` into `$PAM_KWALLET5_LOGIN` with `socat`.
  Without that step, the PAM `ksecretd` never joins the bus.

Fix (not yet verified at a real login): `hyprland/.config/hypr/modules/autostart.lua`
runs `/usr/libexec/pam_kwallet_init` on `hyprland.start`, before noctalia.

**To verify:** after the next Hyprland login, `busctl --user status
org.freedesktop.secrets` must show the `ksecretd --pam-login` PID, and
`isOpen kdewallet` must return true.

Open: I did not identify which app made the repeated attempts. Okular is the
first wallet client in the 10:38 journal window.

Also on 2026-09-23: tuigreet now takes noctalia colors (template
`greetd-palette` + wrapper `/usr/local/bin/tuigreet-themed`). See `SYSTEM.md`.
If the greeter shows stock colors, check `ausearch -m avc -ts boot | grep greetd`
(SELinux `xdm_t` reading `var_lib_t`) before anything else.

---

## 🟩 hyprglass: `Version mismatch` after a same-commit Hyprland rebuild

**Symptom (2026-09-22):** `hyprpm reload -n` prints `✔ Loaded hyprglass`, but
`hyprctl plugin list` shows `no plugins loaded`. A direct load shows the real
error:
```
$ hyprctl plugin load /var/cache/hyprpm/jj/HyprGlass/hyprglass.so
Plugin ... could not be loaded: plugin crashed/threw in main: Version mismatch
```
**Do not trust the `hyprpm reload` output.** It reports success when
`PLUGIN_INIT` throws.

**Root cause:** Fedora shipped `hyprland-0.56.2-2` on 2026-08-30. The package
has the same git commit (`efb5099`) but links against `aquamarine` 0.15 and
`hyprutils` 0.14.1. The hyprpm headers in
`/var/cache/hyprpm/jj/headersRoot/.../src/version.h` dated from 2026-08-09 and
still said `AQUAMARINE_VERSION "0.14.0"`. hyprglass compares the `_aq_…` ABI
suffix of `__hyprland_api_get_hash()` (running) against
`__hyprland_api_get_client_hash()` (compiled from those headers), so the
`_aq_0.14` vs `_aq_0.15` difference made it throw. `state.toml` already
said `_aq_0.15`, so a plain `hyprpm update` saw "up to date" and did not
rebuild the headers.

### Tried — WORKED
- `hyprpm update -f`. It re-cloned Hyprland at the running commit, rebuilt the
  headers (`version.h` now says aq 0.15.0, hu 0.14.1) and rebuilt hyprglass.
  After `hyprctl reload config-only`: `hyprglass 1.0.0` is loaded and
  `plugin:hyprglass:enabled` reads `int: 0, set: true` (catppuccin theme,
  `hyprglass = off`), which is correct.

**Next time a plugin does not load:** run `hyprctl plugin load <path to .so>`
first to see the real error. If it is `Version mismatch`, compare
`hyprctl version -j | grep abiHash` against `headersRoot/.../version.h` and run
`hyprpm update -f`.

---

## 🟩 `noctalia config validate` warns on 4 keys — they are legacy names, not dead keys

**Symptom (2026-09-05, after the move to noctalia 5.0.1):**

```
WARN  settings.toml:342:11: widget.cpu.display: unknown setting
WARN  settings.toml:343:14: widget.cpu.show_label: unknown setting
WARN  settings.toml:350:11: widget.ram.display: unknown setting
WARN  settings.toml:372:11: widget.widget_2.capsule: unknown setting
```

The same four keys sit in `themes/noctalia/noctalia.toml` and
`themes/catppuccin/noctalia.toml`, so every theme apply re-seeds them.

**The first three are renames, and 5.0.1 migrates them at load.** The rename
rules are compiled into `/usr/bin/noctalia`. `strings` on the binary finds
them:

```
show_icon is now show_glyph
show_label is now show_value
display is now visualization and show_value
show_glyph, show_value, and visualization cannot all be disabled
```

**Why the validator warns anyway.** It is a validator limitation, not dead
config. `[widget.cpu]` in `settings.toml` declares no `type`, so the validator
cannot resolve which widget schema to check against. Add the type and the same
keys pass:

```
$ printf '[widget.cpu]\ndisplay = "text"\n' > p.toml && noctalia config validate p.toml
WARN  p.toml: widget.cpu.display: unknown setting

$ printf '[widget.cpu]\ntype = "sysmon"\nstat = "cpu_usage"\ndisplay = "text"\n' > p.toml && noctalia config validate p.toml
✓ Config is valid
```

`noctalia config export full` shows the running shell resolving
`widget.cpu` to `type = "sysmon"`, `stat = "cpu_usage"` from built-in defaults.
The shell applies those defaults; the validator does not.

**The fourth warning has a different cause.** `widget.widget_2` is a plugin
widget (`type = "jj/theme-switcher:widget"`). Its `plugin.toml` declares two
settings, `repo` and `confirm_apply`, and no `capsule`. The validator checks
plugin-widget keys against that declared list, so a generic bar key like
`capsule` warns. `widget.clock.capsule` is a builtin and does not warn.

**Not fixed, on purpose.** Modernising the theme files would silence the
warnings, but the old key pair is self-contradictory and the new value cannot
be derived without deciding how the bar should look:

* `display = "text"` maps to `visualization = "none"` + `show_value = true`.
* `show_label = false` maps to `show_value = false`.

Both rules target `show_value` and disagree. Which one 5.0.1 applies first was
not measured. Decide the wanted appearance first, then write the new keys
directly rather than converting the old ones.

**Do not read the warning as "this setting does nothing."** The CPU and RAM
widgets render correctly on 5.0.1 with the legacy keys in place.

---

## 🟩 `sudo dnf upgrade` printed 238 "errors" — they are cosmetic rpm warnings

**Symptom (2026-09-04):** `sudo dnf upgrade` scrolled a long wall of lines that
look like failures:

```
WARNING [rpm] file /lib/modules/7.1.7-200.fc44.x86_64/kernel/drivers/... : remove failed: No such file or directory
```

**Not a problem.** Verified:

1. `sudo dnf history info 111` reports `Status : Ok` (329 packages, 10:15).
2. That transaction removed the 7.1.7 kernel: `kernel`, `kernel-core`,
   `kernel-devel`, `kernel-modules`, `kernel-modules-core`,
   `kernel-modules-extra`, and `kmod-nvidia-7.1.7-...`.
3. `/lib/modules/7.1.7-200.fc44.x86_64` does not exist.
4. `sudo grep -iE '\[(error|critical)\]|error:|WARNING|failed' /var/log/dnf5.log`
   returns 238 lines, all of the pattern above, and **zero** lines of any other
   kind.
5. `sudo dnf upgrade --assumeno` afterwards reported `Nothing to do.`

**Cause (inferred, not verified).** The kernel scriptlets delete the whole
`/lib/modules/<version>` tree first. rpm then tries to unlink the 238
subdirectories it owns and finds them already gone. The count scales with how
many module subdirectories the kernel package owns, so it looks alarming.

**How to check next time.** Do not read the scrollback. Run:

```
sudo dnf history info $(sudo dnf history list | sed -n 2p | awk '{print $1}')   # Status line
sudo grep -iE '\[(error|critical)\]|error:|failed' /var/log/dnf5.log \
  | grep -v 'remove failed: No such file or directory' | tail -40
```

An empty second command means the upgrade was clean.

**Unrelated finding at the time.** An `akmods` build of
`kmod-nvidia-7.1.12-200.fc44.x86_64` was still running and held the dnf lock
("Waiting for a lock on the system repository"). Wait for it rather than using
`--skip-file-locks`.

---

## 🟩 Monitor profiles never applied / eDP-1 stuck at scale 1.5

**Symptom:** the AOC came up at 60Hz on a 144Hz panel, and eDP-1 sat at scale
1.50. The log only ever said `[monitors] no profile matched the connected
monitors`. The profiles had never applied at all — Hyprland's built-in defaults
were doing all the work.

**Root cause.** `hl.monitor()` called at **config-parse time registers a
persistent rule**, and Hyprland applies rules at output connect and on hotplug,
natively ([wiki](https://wiki.hypr.land/Configuring/Basics/Monitors/),
[Lua API](https://alejandrominaya.github.io/hyprland-lua-docs/)). The old
361-line engine only ever called `hl.monitor()` from **deferred timers**, i.e.
always after enumeration — permanently missing the one moment when `scale` is
honoured. Auto-scale then won the initial connect and picked 1.5.

**Second realisation: there were no profiles.** Every monitor's spec was
identical in every profile that named it — no spec depended on what else was
plugged in. "Laptop only" is not a profile, it is what happens when nothing
else is connected. The `ws` and `exec` profile features were never used.

**Fix (2026-07-18) — the engine was deleted, not repaired.**
`hyprland/.config/hypr/modules/monitors.lua` is now a short list of declarative
`hl.monitor()` calls (eDP-1, AOC, Samsung, Hisense TV, catch-all `output = ""`
kept last). `monitor-profiles.lua` is deleted. **`scale = 1` explicitly, never
`"auto"`** — auto-scale choosing 1.5 was the entire original bug.

**✅ CONFIRMED on a cold login, 2026-07-18:** `eDP-1 scale=1.0 pos=0x0 @60` +
`HDMI-A-1 scale=1.0 pos=1920x0 @144`, correct at first connect, no cycling and
no visible glitch.

**Settled a side question:** noctalia had been dying on boot. The old engine's
recovery cycle destroyed eDP-1's output ~1s after `autostart.lua` launched it.
No cycle → no crash, so that was the cause, not a noctalia bug.

### Superseded — do not rebuild any of this
Roughly six iterations of machinery existed before the rewrite: a retry timer
loop, `verify_scale`, a disable/enable cycle to force a reconnect, `suppress_events`,
split-tick timing, and a per-output chain guard. **All of it was compensation
for applying rules too late, and all of it is gone.** `~/.local/state/hypr-monitors.log`
is obsolete and no longer written. Full history is in `git log` for
`modules/monitors.lua` if a genuinely conditional layout is ever needed.

Two real Hyprland behaviours were learned along the way and are still true, but
you should never need them now: forcing a scale change on a *live* output takes
a disable then a re-enable, and those two calls must land in **separate
event-loop turns** or Hyprland coalesces them into a no-op.

### Hyprland Lua config gotchas (learned here — save yourself the time)
- **`hyprctl reload` DOES re-execute the Lua config** (verified 2026-07-17:
  edited code took effect live). An earlier note claimed the opposite; it was
  wrong. Handlers do not appear to duplicate across reloads.
- **Monitor rule `scale` only applies at output (re)connect.** On a live output
  every path silently no-ops — `hl.monitor`, `wlr-randr`, and the monitor
  userdata is read-only. Declare scale at parse time and the problem does not
  arise. Mode, refresh and position apply live just fine.
- **Re-enabling a disabled monitor requires an explicit `disabled = false`** —
  a plain `hl.monitor{output=…, mode=…}` will NOT wake it.
- **Lua `print()` stops reaching hyprland.log almost immediately.** Only prints
  made *before* the early "Disabling stdout logs!" line land; everything from
  timer callbacks and event handlers is silently dropped. **A session with zero
  `[…]` log lines proves nothing.** If you need output from Lua, `io.open()` a
  file and write to it.
- **`hyprctl keyword` doesn't work** with the Lua parser ("keyword can't work
  with non-legacy parsers. Use eval."). Use `hyprctl eval '<lua>'`.
- **`hyprctl eval` discards return values** (prints only `ok`) and its `print()`
  does not reach the log.
- **`hl.get_monitors()` returns `HL.Monitor` userdata**, not plain tables —
  `pairs(m)` errors. Read fields directly (`m.name`, `m.description`).
- **Valid `hl.on` events** (full list, from an error message): `hyprland.start,
  config.reloaded, workspace.active, monitor.layout_changed, hyprland.shutdown,
  workspace.move_to_monitor, monitor.removed, monitor.added, keybinds.submap,
  layer.opened, window.open, window.open_early, window.urgent, monitor.focused,
  window.close, layer.closed, window.destroy, screenshare.state, workspace.removed,
  workspace.created, window.kill, window.active, window.pin, window.title,
  window.fullscreen, window.class, window.update_rules, window.move_to_workspace`
- **`hyprland.start` does NOT reliably fire** for monitors already present at
  enumeration, and `monitor.added` does not fire for them either. Anything that
  depends on either event will silently never run on a cold login.
- **`hl.timer` signature:** `hl.timer(fn, { timeout = <ms>, type = "oneshot"|"repeat" })`.
- **Monitor positions are LOGICAL pixels, so scale changes the math.** At
  auto-scale 1.5 eDP-1's logical width is **1280**, not 1920, so placing the
  neighbour at `1920x0` leaves a 640px gap and content overflows off-screen.
  Rule of thumb: `next_x = previous_width / previous_scale`.
- **`hyprctl monitors` does not reflect a scale change immediately.** Re-read
  after a second before concluding a call failed.
- **Explicit modes beat `"preferred"`.** `preferred` picks 48Hz on eDP-1 and
  60Hz on the AOC. Pin the refresh rate.
- **Hyprland range-checks option values and rejects the whole key.** Example
  (2026-11-03): `decoration.blur.vibrancy = 9` gave "value 9 is more than the
  maximum of 1.00" in `hyprctl configerrors`. Hyprland kept the default 0.1696.
  The other keys in the same `hl.config` table still applied. Fix: removed the
  key from `modules/specialbar.lua`, `themes/noctalia` and `themes/comicmono`.
  Check `hyprctl configerrors` after every config edit.

---

## 🟩 `hyprctl` fails inside zellij after a re-login (stale instance signature)

**Symptom:** in any zellij pane, `hyprctl` dies with
`HYPRLAND_INSTANCE_SIGNATURE was not set! (Is Hyprland running?)` — or worse,
silently talks to a dead socket. Fine in a fresh kitty window outside zellij.
Appears after every logout/login and has been surfacing for a long time.

**Cause (confirmed 2026-07-18):** the zellij *server* is persistent
(`session_serialization true` in `config.kdl`, deliberately — it's what
resurrects the `main` session across reboots, since Hyprland has no session
restore of its own). That server outlives the graphical session and keeps the
environment frozen from whenever it first started; every pane inherits it. So
after a re-login the signature names a **dead compositor**. Verified directly:
```
/proc/<zellij-server>/environ → HYPRLAND_INSTANCE_SIGNATURE=..._1784358228_...  (dead)
live instance                 → ..._1784358968_...
```
**Only that one var actually matters.** Also checked: `WAYLAND_DISPLAY`
(`wayland-1`) is recreated with the same name each session and
`DBUS_SESSION_BUS_ADDRESS` is the per-user bus, so both stay valid — GUI apps
launched from a pane work fine. `XDG_SESSION_ID` does go stale (2 vs 5) but
nothing here reads it.

**Fix:** `.zshrc` derives the signature instead of inheriting it — the live
instance is the dir under `$XDG_RUNTIME_DIR/hypr/` holding `hyprland.lock`
(dead instances leave the socket dir but no lock). Run at shell init (new panes)
*and* on `precmd` (panes already open across the logout, whose shell still holds
the stale value). Verified: stale inherited value gets overwritten and `hyprctl`
then works; hook registers; no errors when there's no Hyprland (ssh to
jjserver).

**Rejected approaches:** `systemctl --user import-environment` (updates the
systemd user manager — no effect on an already-running zellij server, wrong
layer); restarting the zellij server on login (fixes env, destroys the
persistence this is all for); wrapping `hyprctl` (too narrow — misses
hyprpicker and scripts). Zellij has no equivalent of tmux `update-environment`.

**Known limits:** can't fix an already-running long-lived process inside a pane
— you cannot rewrite another process's environment; shell-level is the ceiling.
And if two *Hyprland* instances ever ran at once, both would hold locks and the
newest wins, which may not be the current tty's.

## 🟥 Hyprland session died silently after ~4 min; re-login landed in Plasma unnoticed
**Symptom (2026-07-17):** "noctalia GUI gone, keybinds dead, eDP-1 scale looks
wrong, but Hyprland feels responsive" — **the session wasn't Hyprland at all.**
`startplasma-wayland`/`kwin_wayland`/`plasmashell` were running on tty1; there
was no Hyprland process. The zellij session survived the compositor swap and
kept the old Hyprland env (`XDG_CURRENT_DESKTOP=Hyprland`,
`WAYLAND_DISPLAY=wayland-1`), which makes the terminal *look* like Hyprland.

**Timeline (journal):**
- 07:00:16 — previous Hyprland session (session-2) SIGTERM'd by systemd;
  greeter comes up. Zen browser SIGSEGV'd when its compositor vanished, and
  `drkonqi-coredump-launcher` itself crash-looped (~30 SIGABRT coredumps in
  ~10s — KDE's crash handler crashing on the crash).
- 07:00:36 — logged into **Hyprland** (noctalia SecretAgent registered).
- 07:04:35 — Hyprland vanished **silently**: no coredump, no OOM-kill, its log
  ends mid cursor/input activity with no shutdown messages. Zen logged
  "Wayland compositor unavailable (hyprland)".
- 07:04:36–50 — greeter again; this login started **Plasma** on tty1
  (greeter default / mis-selection), which the user took to be Hyprland with
  noctalia crashed.

**Diagnosis cues for next time:** `pgrep Hyprland` / `loginctl list-sessions`
first; don't trust the terminal env inside zellij — it outlives compositors.
Plasma-session tells: no noctalia bar, Hyprland keybinds dead, KDE cursor/
font rendering ("scale issues") on eDP-1. Plasma's kscreen state was actually
sane (eDP-1 1920x1080@60 scale 1, AOC @144 at 1920,0).

**Addendum:** during that 07:00–07:04 Hyprland session, noctalia was frozen
07:00:43→07:02:38 by the DNS outage (see the idle entry's root-cause note) —
so "no bars, keybinds dead" was real in that session too, with a different
cause than the Plasma mix-up that followed.

**Open question — why did Hyprland exit?** No crash artifacts at 07:04:35.
Candidates: the known dual-session seat/DRM contention (see tty1 entry), a
Hyprland 0.55.4 bug, or an exit dispatch. **Next steps:** after the next
Hyprland death, immediately check `coredumpctl list`, the tail of
`/run/user/1000/hypr/<HIS>/hyprland.log`, and `journalctl -k` around the
timestamp; consider running Hyprland-only (no Plasma VT) to rule out
contention. Note noctalia was NOT the culprit today — it dies *with* the
session, it didn't kill it.

---

## 🟩 Special-workspace slide stutters on laptop panel when undocked
**Symptom:** undocked (external removed, `laptop` profile active), toggling a
special workspace (`SUPER+S` zellij / `SUPER+A` jjserver) makes the vertical
slide in/out stutter — "low-fps game" choppy. Only the **special** workspace;
normal workspace switches are fine. Smooth again the moment the dock/external is
reconnected.

**Root cause — hybrid-GPU throughput cliff (NOT refresh rate, NOT monitor
config):** this is an Intel Arc iGPU (`i915`, card1) + NVIDIA RTX 500 Ada dGPU
(`nvidia`, card0) laptop. The dock's DisplayPort outputs are wired to the dGPU,
so **docked → dGPU is `D0`/active** with lots of render headroom. **Undocked →**
nothing needs the dGPU, runtime PM (`D3 Enabled (fine-grained)`) puts it to
sleep, and all rendering falls to the **iGPU**. The special-workspace animation
is uniquely expensive — full-screen blur (`decoration:blur size=10 passes=3
special=true`, ui.lua:27-33) re-computed every frame over a *sliding* overlay
(`specialWorkspace* style="slidevert"`, ui.lua:64-66), with `misc:vfr=false`
(ui.lua:92) forcing full-rate render. Every other transition is a cheap `fade`,
so only the special workspace falls off the cliff on the weaker iGPU.

**Diagnosis path:** first (wrongly) blamed refresh rate — the panel exposes a
`1920x1080@47.99` mode and the fallback used `mode="preferred"`, which can pick
48Hz. Pinned the fallback to `1920x1080@60` (kept — good hygiene) but the
stutter persisted, which ruled refresh out. `misc:vrr=0` throughout, so not VRR.
The docked/undocked correlation + dGPU `D0`↔`D3` transition is the tell.

**Fix available but DECLINED (2026-07-15, cosmetic, user chose to leave it):**
set `decoration:blur:special = false` in ui.lua — removes exactly the expensive
per-frame re-blur of the sliding overlay, keeps blur on everything else. Cheaper
alternatives: lower blur `passes`/`size`, or change the special animation from
`slidevert` to `fade`. None applied — the quirk is undocked-only and purely
visual on one animation.

**Update (2026-11-01):** `decoration.blur.special = true` is now on, in
`modules/specialbar.lua`, with `dim_special = 0`, `size = 10`, `passes = 3`,
`xray = true` and `vibrancy = 9` (default blur size 8, passes 1 was rejected as
not the expected look): the user chose a blurred special
workspace background instead of solid black. This setup is the expensive path that
this entry describes, so expect the stutter undocked. If the stutter matters, use
the cheaper alternatives above.

**Lesson:** don't use `mode="preferred"` for panels exposing a low-refresh mode
(pin the refresh — done). And on this hybrid-GPU box, heavy per-frame effects
(blur-on-slide) can stutter undocked once the dGPU sleeps; keep the priciest
animations off the special/overlay path if smoothness undocked ever matters.

---

## 🟥 tty1 Hyprland panel physically dead (while Plasma on tty2)
**Symptom:** switching to the Hyprland VT leaves the laptop panel powered off
("dead, not even black"). Hyprland is alive (numlock LED tracks its config; IPC
responsive).

**Deep dive:** [hyprland-tty1-dead-screen.md](hyprland-tty1-dead-screen.md).

**Tried — did NOT fix:** `hyprctl reload`, `force_renderer_reload`, `dpms off/on`
cycles, explicit `hl.monitor{}` re-modeset, killing noctalia, the libinput lid
quirk + a live eDP "holder". In every case Hyprland reported eDP
`disabled:false` + `dpmsStatus:0` (on) + a successful modeset, yet the panel
stayed dark.

**Key fact / contradiction:** the eDP holder logged **0 re-enables** over ~6 min
— Hyprland's state said "enabled + on" the whole time while the panel was dead.
So the failure is **below** Hyprland's reported state (actual DRM scanout not
reaching the panel).

**Leading hypothesis (untested):** **seat / DRM-master contention** from running
Plasma + Hyprland at once on a **hybrid Intel+NVIDIA GPU**. Evidence: 228×
`Session inactive` + repeated `[libseat] Enabling seat` in the log; earlier
`atomic drm request: failed to commit: Invalid argument (EINVAL)`.

**Ruled out:** session lock (zero ext-session-lock events; `solitaryBlockedBy:
session lock` is a static label), backlight (max), empty workspace/wallpaper.

**Next steps:** reproduce with **only one** graphical session (no Plasma) to
test the contention theory; capture root `dmesg`/i915 DRM errors during a VT
switch; check whether the atomic EINVAL recurs on eDP-only.

---

## 🟧 noctalia idle stranded the session
**Symptom:** after ~10–15 min idle the Hyprland session locked, then the screen
turned off, then became unrecoverable.

**Root cause (known):** noctalia idle behaviours all enabled —
`lock`@600s, `screen-off`@660s, `lock-and-suspend`@900s — and **noctalia
crash-loops** on this box. A crash mid-sequence leaves it locked + screen-off
with nothing left to recover it. (Compounded by the lid/seat display bug above.)

**Fix applied (2026-06-25):** all three idle behaviours set `enabled = false`,
in both the live `~/.local/state/noctalia/settings.toml` (effective now) and the
stowed `noctalia/.config/noctalia/config.toml` (tracked override).

**⚠️ That fix was PARTLY INERT — found 2026-07-27.** `config.toml` does **not**
override `settings.toml`; it's a fallback *underneath* it (see the precedence
problem below). `settings.toml` had `screen-off.enabled = true` the whole time, so
the `config.toml` block never suppressed it — **screen-off@660s was live**, not
disabled. `lock` and `lock-and-suspend` were genuinely off, but only because
`settings.toml` also said so.

**Current, deliberate state (2026-07-27):** `screen-off` **enabled** @660s;
`lock` and `lock-and-suspend` **off**. This is the wanted behaviour — the screen
blanks and any input recovers it, with no lock screen to get stranded behind. The
redundant `enabled = false` lines were removed from `config.toml`, which now seeds
only `screen-off` (noctalia's stock default is *all* idle off, so a fresh machine
would never blank without it).

**Root cause of the crashes found (2026-07-17):** noctalia keeps its own log —
**`~/.cache/noctalia/noctalia.log`** (+ rotated `.log.1`) — and it shows the
mechanism. When DNS is broken/unreachable, noctalia's HTTP client (telemetry
ping, community palettes/templates, weather, ECB rates) **blocks the main
poll loop for ~115 s** (`[WRN] [main] poll source 20HttpClientPollSource
dispatch took 115026.2ms`). A Wayland client that stops reading events that
long gets its connection killed by the compositor → noctalia dies with
`fatal: failed to flush Wayland display before poll: Broken pipe` (06:34:11)
or `fatal: failed to read Wayland events: display_error=104` (16 Jul 17:28).
During the freeze the shell is alive but fully unresponsive — no bar, no
menus, IPC keybinds dead — which is exactly what a "crash" looks like from
the outside. **This is an upstream noctalia bug** (network I/O must not run
on / block the Wayland-facing loop) — worth reporting with those log lines.
Meanwhile: if noctalia "crashes", check DNS first, and check its own log
before blaming Hyprland.

**Still open:** whether every historical crash-loop was this (the pid:-1
leaked-surface crash-looping may be a separate defect). → MITIGATED, not
solved.

**Only `lock` and `lock-and-suspend` are the risky ones** — those are what
stranded the session. `screen-off` is deliberately on and is recoverable by
any keypress. Verified live 2026-08-16 in `~/.local/state/noctalia/settings.toml`:
`lock.enabled = false`, `lock-and-suspend.enabled = false`,
`screen-off.enabled = true` @660s. Do not re-enable the two lock behaviours
until noctalia stops crash-looping. (An earlier note here said to keep
`screen_off` off as well; that contradicted the deliberate state above and was
wrong.)

**Worked, also useful:** `noctalia msg caffeine-enable` inhibits idle live;
killing noctalia clears its leaked lock/corner surfaces.

---

## 🟩 noctalia `config.toml` precedence is the reverse of what we assumed
**Symptom:** settings written to the stowed `noctalia/.config/noctalia/config.toml`
appeared to have no effect. Documented as an "override merged over" the live
settings; it isn't.

**Measured (2026-07-27)** with sandboxed `NOCTALIA_CONFIG_HOME` /
`NOCTALIA_STATE_HOME` + `noctalia config export merged`:

| `state/settings.toml` | `config/config.toml` | effective |
| --- | --- | --- |
| `2.0` | `9.0` | **2.0** |
| *(key absent)* | `9.0` | **9.0** |

So: **`settings.toml` wins per key; `config.toml` only fills keys it omits.**
`config.toml` is a fallback layer *underneath* the GUI-managed state — i.e. a
**fresh-machine seed**, not a live override. Any key the Settings UI has ever
written is permanently masked from `config.toml`.

**Consequences:** the 2026-06-25 idle fix above was partly inert. The old advice in
`CLAUDE.md`/`system-overview.md` to "mirror runtime changes into the stowed
`config.toml`" produces silently dead config — corrected in both.

**Also tested (don't re-try):**
- Extra `*.toml` files in `~/.config/noctalia/` are **not** merged — only
  `config.toml` and `user-templates.toml` are read. A drop-in `theme.toml` does
  nothing.
- Flat dotted keys (`bar.default.border_width = 2.0`) and inline-table arrays
  both validate and round-trip exactly (536 keys, 0 drift) — this is what the
  `themes/` tooling emits.

**Fix:** `themes/` + `scripts/desktop-theme/{save,apply,reset}.sh` write the theme surface
**into `settings.toml`**, preserving non-theme keys. See themes/README.md.

---

## 🟩 Launcher settings silently inert — legacy `shell.panel.launcher_*` names
**Symptom (found 2026-07-27):** `noctalia config validate` reported three
`unknown setting` warnings, and the launcher didn't match its configuration.

**Cause:** the keys were renamed upstream. `settings.toml` still carried the old
`shell.panel.launcher_*` names, which noctalia parses but ignores, so the real
`shell.launcher.*` keys sat at their defaults — the **opposite** of what was set:

| stale key (ignored) | set to | real key | was actually |
| --- | --- | --- | --- |
| `shell.panel.launcher_app_grid` | `true` | `shell.launcher.app_grid` | `false` |
| `shell.panel.launcher_categories` | `false` | `shell.launcher.categories` | `true` |
| `shell.panel.launcher_session_search` | `true` | *(removed from schema)* | n/a |

**Fix:** migrated to `shell.launcher.{app_grid,categories}` preserving the original
intent (grid on, categories off); dropped `launcher_session_search`. Validate is now
clean (0 warnings). Added `shell.launcher.*` appearance keys to
`scripts/desktop-theme/keys.conf` so they travel with a theme.

**Lesson:** `noctalia config validate` warnings are not cosmetic — an
`unknown setting` means that setting is doing nothing. Run it after any
config_version bump.

---

## 🟧 Lid switch disables internal panel on VT switch
**Symptom:** log shows, on each VT switch, `New device Lid Switch` →
`Restoring crtc … 1920x1080@60` → `drm: Disabling output eDP-1`, despite ACPI
reporting the lid **open**.

**Fix applied:** `/etc/libinput/local-overrides.quirks` marks the Lid Switch
`AttrLidSwitchReliability=write_open` (logged in [../SYSTEM.md](../SYSTEM.md)).

**Correction 2026-11-20:** the quirk **never applied** before this date. The
file had `MatchBus=host`, which libinput rejects. libinput then dropped every
quirk file (stock ones too). Hyprland logged `[libinput] Failed to load the
device quirks …` at each start. Removed the `MatchBus` line. Verified with
`sudo timeout 2 libinput debug-events --verbose`: no quirk error, and
`Lid Switch: will write switch open events`. Any earlier test of this quirk
against the dead tty1 screen is **invalid** and needs a repeat.
**Lesson:** after any quirk edit, run the verify command above. A bad key or
value fails the whole quirk database silently, not only the one section.

**Uncertain:** likely **not** the real cause of the dead screen — the holder
showed eDP staying `enabled` while still dark (see the OPEN item). May be a
secondary effect of the seat flapping. Keep the quirk (harmless); revisit. If
the lid ever needs fully ignoring, use a udev `LIBINPUT_IGNORE_DEVICE=1` rule.

---

## 🟩 xdg-desktop-portal-hyprland running in KDE sessions
**Symptom:** `xdg-desktop-portal-hyprland` starts at KDE login and stays
running alongside `xdg-desktop-portal-kde`. Caused spurious ScreenCast/
Screenshot portal conflicts; contributed to instability.

**Root cause:** `~/.config/xdg-desktop-portal/portals.conf` had
`default=hyprland;kde;gtk`, making the Hyprland portal the first choice for
all sessions including KDE. The existing `plasma-xdg-desktop-portal-kde.service.d/not-hyprland.conf`
drop-in prevented the reverse (KDE portal in Hyprland) but there was no
equivalent for the Hyprland portal in KDE.

**Fix applied (2026-06-26):** Added
`systemd/.config/systemd/user/xdg-desktop-portal-hyprland.service.d/hyprland-only.conf`
(stow-tracked) with `ExecCondition=sh -c '[ "$XDG_CURRENT_DESKTOP" = "Hyprland" ]'`.
Mirrors the pattern already used for xwaylandvideobridge and the KDE portal.
Note: portals.conf `default=hyprland;kde;gtk` is left as-is — the ExecCondition
is the gate; portals.conf having hyprland listed is still needed so Hyprland
sessions actually activate the hyprland portal.

**Correction (2026-12-02):** `kde` in `portals.conf` was NOT harmless. In
Hyprland it caught every FileChooser and Settings call, and the KDE backend is
blocked there. Fixed with `hyprland-portals.conf`. See "Zen downloads and file
dialogs failed in Hyprland".

---

## 🟧 KDE logout hangs — plasma-shutdown stuck waiting for ksmserver
**Symptom:** clicking Log Out in KDE shows the confirmation dialog; after
confirming, nothing happens. `plasma-shutdown` process starts and remains stuck
in poll() indefinitely (confirmed >20 min).

**Root cause (suspected):** ksmserver opens a connection to PulseAudio/PipeWire
at logout time (observed via socket inspection) — likely to play the logout
notification sound — and never gets a response. ksmserver blocks; plasma-shutdown
blocks waiting for ksmserver. `ksmserver-logout-greeter` also crashed twice in
the previous session (SIGABRT, no crash files left), possibly the same hang
manifesting differently.

**Workaround:** `loginctl terminate-session $(loginctl | awk '/jj/{print $1}')`

**Not tried yet:** disable the KDE logout sound (System Settings → Notifications
→ Applications → System Notifications → Logout event → set to silent). This is
the most likely fix if the PulseAudio hypothesis is correct.

**Not Hyprland-related.** Happens in KDE-only sessions.

---

## 🟧 KDE plasmashell / kactivitymanagerd SIGBUS crashes
**Symptom:** plasmashell crashes with SIGBUS (signal 7) in
`KSycocaDictPrivate::offsetForKey` (KRunner WebshortcutRunner plugin reading
the KSycoca binary cache). kactivitymanagerd crashes with SIGBUS in
`walIndexTryHdr` (SQLite WAL index shared-memory access). Both recover
(restart) but cause visible shell disruption.

**Root cause:**
- *KSycoca SIGBUS:* the sycoca cache file was truncated/replaced by
  `kbuildsycoca6` while plasmashell had it mmap'd — classic race. Trigger was
  Kvantum Manager (theme change) running just before the crash (16:14:16 →
  crash 16:14:37). Rebuilt sycoca (2026-06-26): `rm ~/.cache/ksycoca6*; kbuildsycoca6`.
- *SQLite WAL SIGBUS:* the `-shm` WAL index file becomes corrupt/truncated
  after a cascade crash, and the next process instance gets SIGBUS reading it.
  The warning "Database can not be opened in WAL mode — whether your filesystem
  supports shared memory" is logged on every Plasma start; home is btrfs+zstd
  which can have mmap edge cases. kactivitymanagerd self-recovered after
  deleting/recreating its WAL files post-crash.

**If it recurs:** `rm ~/.cache/ksycoca6* && kbuildsycoca6` for the KSycoca
crash. For kactivitymanagerd: `systemctl --user stop org.kde.ActivityManager`
then delete `~/.local/share/kactivitymanagerd/resources/database*` and restart.

**Not Hyprland-related.** The cascade was triggered by a theme change, not
anything cross-compositor.

---

## 🟩 zellij resurrection: "Waiting to run: claude" → "Command not found"
**Symptom:** zellij persists sessions (`session_serialization true`) and after
a resurrection, a pane that was running `claude` shows `Waiting to run:
claude` (intended — same as any other app). Pressing Enter, though, prints
`Command not found: claude`, even though typing `claude` manually in that same
pane immediately afterward works fine.

**Root cause — confirmed by reading `/proc/<pid>/environ` of the running
zellij server:** `PATH=/usr/local/bin:/usr/bin`, no `~/.local/bin`. `claude`
lives at `~/.local/bin/claude`, which only ever gets onto `PATH` via line 2 of
`.zshrc` — i.e. only once a real interactive zsh starts and sources it. The
zellij **server** was never started by an interactive shell (it's spawned via
the Hyprland `exec-once`/kitty chain), so it kept whatever bare PATH it
inherited at launch, for its entire lifetime. When resurrection runs the
captured command on Enter, it execs the literal binary name directly using
the *server's* environment, not a fresh login shell — so anything living only
in `~/.local/bin` or `~/bin` fails, while anything in `/usr/local/bin` or
`/usr/bin` resolves fine. Pressing Esc (or typing manually afterward) gets you
a real interactive shell, `.zshrc` runs, `PATH` gains the prepend, and it
works — hence "worked when I typed it right after."

Compounds with an open upstream zellij bug where resurrected panes always
start suspended ("Waiting to run") regardless of config —
[zellij#4754](https://github.com/zellij-org/zellij/issues/4754), similar to
[#4413](https://github.com/zellij-org/zellij/issues/4413) and
[#4129](https://github.com/zellij-org/zellij/issues/4129). That part isn't
fixable locally; the command-not-found part is.

**Fix (2026-07-27):** added `~/.config/environment.d/dotfiles-path.conf` (stow
package `environment`, see system-overview.md → "Session environment / PATH")
prepending `~/.local/bin:~/bin` to `PATH` at the systemd --user session level,
so it reaches the zellij server (and anything else long-lived spawned in the
session) instead of only interactive shells. **Requires a fresh
login/reboot** to take effect — already-running zellij servers keep their old
env until restarted.

**Regression (2026-09-22):** the bug came back. The session was the plain
"Hyprland" greetd entry (`/usr/bin/start-hyprland`), not "Hyprland
(uwsm-managed)". Only uwsm applies environment.d to the compositor, so the
chain greetd → start-hyprland → Hyprland → kitty → zellij server kept
`PATH=/usr/local/bin:/usr/bin`. tuigreet `--remember-user-session` then keeps
picking the plain entry. **Fix:** `hypr/modules/environment.lua` now prepends
`~/.local/bin` and `~/bin` with `hl.env("PATH", ...)` (no duplicates), so both
sessions give children the same PATH. Verified after `hyprctl reload`: a
child started with `hl.dsp.exec_cmd` gets
`/home/jj/.local/bin:/home/jj/bin:/usr/local/bin:/usr/bin`. A zellij server
that is already running keeps its old PATH until it restarts.

**Claude panes no longer need the PATH fix (2026-12-01):** inside zellij, the
`claude()` function in `home/.zshrc` starts claude through
`~/.claude/bin/claude-pane KEY` (stow package `claude`). Zellij saves and
resurrects that absolute path, not `claude`. The wrapper finds the claude
binary itself (PATH, then `~/.local/bin`, `~/.claude/local`,
`~/.npm-global/bin`), so a bare server PATH does not matter. The wrapper also
resumes the same claude session per pane (see "claude-pane: resume the same
session per zellij pane" below). The environment.d file and the
`environment.lua` PATH prepend stay for other `~/.local/bin` tools.
`dotfiles-path.conf` now uses `${HOME}`, not `/home/jj` (checked with the
environment-d generator).

**Separately, still open (not fixed by the above):** resize-induced duplicate
prompt lines / scrollback corruption with the two-line `bira` prompt. Confirmed
upstream zellij bug, not kitty- or Alacritty-specific — reproduces with
Kitty + zsh/Powerlevel10k too, and the reporter confirmed the *same* resize
works fine in Kitty without zellij, isolating it to zellij's own VT/redraw
handling. [zellij#321](https://github.com/zellij-org/zellij/issues/321),
[#3675](https://github.com/zellij-org/zellij/issues/3675),
[#36](https://github.com/zellij-org/zellij/issues/36). No known workaround;
nothing to do here but wait on upstream.

---

## 🟧 noctalia can't turn Bluetooth *on* (only manage it once it's already up)
*Mechanism fully identified and fixed; the original trigger is bounded to one
overnight window but not retro-provable — hence MITIGATED, not SOLVED.*
**Symptom:** with Bluetooth off, noctalia's Bluetooth toggle does nothing — it
can't bring the radio up at all. Once it's up by some other means, noctalia
manages devices and toggles on/off normally. Asymmetric: it can power *down* but
never *instantiate*.

**Root cause — two layers of rfkill, and noctalia only reaches the upper one.**
```
dell-bluetooth   <- platform killswitch, dell_laptop driver (ACPI/SMBIOS)
      |             cuts POWER to the BT radio on the USB bus
      v
    hci0         <- per-adapter rfkill; only EXISTS when the radio has power
      |
      v
   BlueZ /org/bluez/hci0   <- the only thing noctalia talks to
```
While `dell-bluetooth` is soft-blocked the radio is unpowered, so no `hci0`
device is created, so **`/org/bluez/hci0` does not exist**. Verified: with the
block on, `rfkill list` shows no `hci0` entry, `bluetoothctl list` is empty, and
`busctl tree org.bluez` returns a bare `/org/bluez` with no children.

noctalia toggles Bluetooth the way bluedevil / gnome-bluetooth / waybar do — by
setting `Powered` on `org.bluez.Adapter1` at `/org/bluez/hci0`. With no adapter
object there is no property to set. Nothing in the desktop layer can fix this;
the platform killswitch is below BlueZ entirely.

**Not a permissions problem.** `/dev/rfkill` carries a logind uaccess ACL giving
`jj` `rw` while our session is active on seat0 — `rfkill block/unblock bluetooth`
round-trips fine *unprivileged*. noctalia could implement this; it just doesn't.

**Also corrupts boot.** `systemd-rfkill` restores the saved block mid-firmware-
download, so a blocked boot logs alarming Intel errors that are a *symptom*, not
a separate fault (`-19` = `ENODEV`, device yanked out from under the loader):
```
09:42:07 systemd-rfkill.service starting...        <- restores block=1
09:42:07 hci0: Found device firmware: intel/ibt-0180-0041.sfi
09:42:07 hci0: Failed to send firmware data (-19)
09:42:07 hci0: FW download error recovery failed (-19)
```
It persists across reboots via `/var/lib/systemd/rfkill/platform-dell-laptop:bluetooth`.

**noctalia cannot recover from this, proven via its own IPC.** With the platform
switch blocked:
```
$ noctalia msg bluetooth-status   -> off
$ noctalia msg bluetooth-enable   -> error: bluetooth adapter unavailable
```
noctalia 5.0.0 *does* ship rfkill-unblock code (`strings` shows `setPowered:
rfkill unblock failed ({}), trying BlueZ Powered anyway`, `setRfkillSoftBlocked`,
`applyRfkillState`) — but that code is **gated behind an adapter already
existing**. It bails at the `adapter unavailable` check before ever reaching the
unblock. Ordering bug; worth filing upstream. That gate is the whole reason a
recoverable rfkill state became a one-way trap from the UI.

**Ruled out as the cause (don't re-investigate these):**
- **noctalia's own disable.** `noctalia msg bluetooth-disable` only sets BlueZ
  `Powered=false`; verified both rfkill switches stay clear and `hci0` stays
  present. It does *not* touch the platform switch. Exonerated.
- **Plasma / bluedevil.** Not logged into Plasma for 10+ days, and BT was working
  Jul 20 — well after the last Plasma session. Exonerated.
- **Own config.** `grep -rn rfkill` across the whole repo returns only this unit;
  no Hyprland bind or script touches rfkill or airplane mode. Exonerated.
- **`systemctl start bluetooth`** is *not* what revives it, despite seeming to.
  `bluetooth.service` had been active 7h with zero adapters. bluetoothd starting
  cannot clear a platform killswitch.

**Timeline.** Last verified working: **2026-07-20 20:18**, wireplumber streaming
audio to paired device `88:C6:26:EE:5F:0B` over `/org/bluez/hci0`. Dead from boot
`-7` (**2026-07-21 08:16**) onward — 6 boots with no adapter at all. Journal only
goes back to Jul 11, and the Jul 20→21 shutdown has no system-phase records (its
journal ends at user-manager `exit.target`), so the original trigger is **not
retro-provable** — only bounded to that overnight window.

**Leading hypothesis for the origin (unproven).** Every shutdown that *does* have
records (boots -4, -3, -2, -1) shows the kernel emitting an rfkill state change
**~1s after `systemd-rfkill`'s watcher was already torn down**:
```
22:01:41 systemd-rfkill.socket: Deactivated successfully.
22:01:41 Closed systemd-rfkill.socket ... /dev/rfkill Watch.
22:01:42 sys-devices-virtual-misc-rfkill.device: Failed to enqueue SYSTEMD_WANTS
         job, ignoring: Transaction for systemd-rfkill.socket/start is destructive
```
So the `dell_laptop` driver asserts the killswitch as part of radio power-down on
every poweroff. Normally that lands too late to be persisted — but the teardown
and the event are ~1s apart, so a shutdown where the event wins the race would
have `systemd-rfkill` save `soft=1`, poisoning every subsequent boot. Not caught
in the act; would need a reboot with the state file watched to confirm.

**The "Dell wireless Fn key" angle.** `dell_rbtn` is loaded but has **no active
input device** (refcount 0). The device that carries an rfkill handler is
`Dell WMI hotkeys` — `/dev/input/event18`, `H: Handlers=kbd event18 rfkill`. So a
Dell WMI hotkey *can* toggle rfkill, making an accidental press a live candidate,
but there is no evidence one was pressed. To test: run `rfkill event` and press
the airplane/radio key. (`evtest` is not installed on this machine.)

**Fix (2026-07-27):** `bluetooth-unblock.service` in the `systemd` stow package —
`Type=oneshot` running `rfkill unblock bluetooth`, `WantedBy=default.target`.
Deliberately *not* `graphical-session.target` (same reasoning as
`power-profile-auto.service`: two graphical sessions at once, and this only
touches `/dev/rfkill`). `ExecStartPre` waits up to 30s for `/dev/rfkill` to
become writable, because the uaccess ACL can land *after* the user manager
reaches `default.target`.

**Verified on hardware:** blocked bluetooth → `bluetoothctl list` empty and
`org.bluez` not even activatable → started the unit → `hci0` rfkill entry back,
controller `A0:D3:65:F5:10:67` present, `/org/bluez/hci0` and its paired-device
child back on the bus. Note this only runs at login, so deliberately blocking BT
mid-session for battery still works and is respected until next login.

Login-time is the right layer *because* the persisted-block mechanism is a
boot-time restore — the unit is idempotent and doesn't depend on ever identifying
every possible blocker. Remaining gap: a block asserted **mid-session** (e.g. the
WMI hotkey) still needs a manual `rfkill unblock bluetooth` until next login.

**Holding well — checked 2026-08-16 (three weeks on):**
```
rfkill list bluetooth   -> dell-bluetooth soft:no hard:no ; hci0 soft:no hard:no
bluetoothctl list       -> Controller A0:D3:65:F5:10:67 jj-laptop [default]
bluetooth-unblock.service -> enabled, active
/var/lib/systemd/rfkill/platform-dell-laptop:bluetooth -> 0
```
The persisted state file reads `0`, so the shutdown race has not re-triggered
since the unit went in. That is not proof the race cannot happen — the unit
clears the block at login either way — only that it has not recurred.

**Still open / next steps if it recurs:**
1. File the noctalia gating bug (rfkill unblock unreachable when no adapter exists).
2. If it recurs often, consider masking `systemd-rfkill` — but that also drops
   wifi rfkill persistence, so prefer the unit.

---

## 🟩 hyprglass: plugin never loads at startup, and its config never applies
> **Re-enabled 2026-07-28 (second attempt) and verified toggling.** The earlier
> parking was triggered by glass looking wrong on non-glass themes; the actual cause
> was found on re-setup — `themes/liquidglass/hypr/layers.lua` had been overwritten
> with the full 5-rule `_base` set, so the four namespaces glass.lua claims were
> being blurred twice. Fixed by restoring the 1-rule version. Toggling itself was
> never broken: verified across repeated on/off cycles and both directions of
> `apply.sh`, plus an extra reload while off to confirm it stays off.
>
> **The failure mode to remember:** `save.sh` captures the LIVE `layers.lua`. Saving
> liquidglass while a non-glass theme's rules are installed silently pulls the full
> rule set into the glass theme, and the only symptom is that glass looks muddy. If
> that happens, count the `layer_rule` calls in `themes/liquidglass/hypr/layers.lua`
> — 5 means clobbered, 1 is correct.
**Symptom:** `hyprpm enable hyprglass` made glass appear, but nothing loads the
plugin at session start — it was live only because `hyprpm` had been run by hand.
Separately, `hypr/plugins/hyprglass.lua` was never `require`d, so even while
loaded, none of its config was in effect.

**Context (2026-07-28):** investigated while designing per-theme plugin support —
hyprglass should be ON only for a (not yet built) liquid-glass theme, OFF for
comicmono/paper_bw. Hyprland 0.56.0, hyprglass 1.0.0.

### Tried — DIDN'T work
- **`hl.plugin.load("<abs path to .so>")` in the Lua config.** Documented on the
  wiki as the way to register a plugin, but on 0.56.0 it **fails silently**:
  from a cold (unloaded) state it returns success (`load_ok=true, err=nil`) while
  `hl.plugin.<name>` stays `nil` in the same parse, the guarded config block is
  skipped, and `hyprctl plugin list` still shows `no plugins loaded` after the
  parse, after a second `hyprctl reload`, and minutes later. Same from
  `hyprctl repl` at runtime. **The return value is not trustworthy — don't use
  this call to gate anything.**
  One non-reproducible success (plugin appeared after a reload following a
  repl-registered load); three subsequent attempts failed. Not understood.
  *Caveat:* only tested via `hyprctl reload`, never a real compositor start —
  it may work on the initial parse at launch. Untested because restarting
  Hyprland here risks the tty1 dead-panel issue (see below).
- **`hyprctl keyword plugin:hyprglass:*`** — dead under the Lua parser, as
  already noted in the Lua gotchas section above.

### Tried — WORKED
- **`hyprpm reload -n`** loads it reliably, every time.
- **`hyprctl plugin unload <so>`** is clean — three unload/load cycles, no crash.
  Safe to iterate on glass settings this way.
- **Per-theme enable/disable via config fragment.** `hg.config({ enabled = false,
  default_preset = "subtle" })` at parse time gave `enabled: int:0 set:true` and
  `default_preset: str:subtle set:true`, and held across a further reload.

### Two behaviours that drive the design
1. **`hyprctl reload` keeps plugins loaded but resets all their options to
   defaults.** Verified: set `enabled=false` → `int:0 set:true`; after reload →
   `int:1 set:false`, same plugin handle. Because hyprglass defaults to
   `enabled = true`, **a theme that says nothing about hyprglass gets glass with
   default settings.** So the theme tooling must *always* emit an explicit
   fragment (real config, or a disable stub) — this is load-bearing, not defensive.
2. **`hyprpm reload -n` runs after config parse**, so on a cold start the
   `if hl.plugin.hyprglass` guard is skipped and no theme glass config applies —
   landing in exactly the default-on state above. Autostart therefore has to load
   *then* re-parse:
   `hyprpm reload && hyprctl reload config-only`
   (`config-only` avoids re-running monitor reload — see the monitor entry above.)
   (2026-10-26: dropped `-n`. `-n` is `--notify`, which shows a Hyprland
   overlay toast on every successful load. hyprpm still notifies on
   warnings/errors without it.)

### hyprglass vs Hyprland layer blur — they do NOT deconflict
`manage_window_blur` (default on) auto-sets `noblur` on glassed **windows**.
There is **no layer equivalent**: `hkRenderLayer` (`src/main.cpp`) composites glass
and never touches Hyprland's layer blur, so a `layer_rule{ blur = true }` on a
glassed namespace runs both — two blur passes, wrong result. Layer rules must
therefore be **theme-owned**: dropped for namespaces a glass theme claims.

### hyprglass namespace matching is EXACT — no regex
`shouldGlassLayer` uses `unordered_set::contains(ns)`; per-namespace presets use
`map::find(ns)`. Hyprland's `layer_rule` takes a regex, hyprglass does not, so
patterns that work in `windowrules.lua` will silently match nothing in `hg.layer()`.
**An empty whitelist glasses everything** (`if (include.empty()) return true;`) —
including the wallpaper layer.

### Live noctalia layer namespaces (measured 2026-07-28)
| namespace | source |
|---|---|
| `noctalia-bar-default` | the bar — suffix is the **bar name**, so renaming/adding a bar silently breaks an exact-match whitelist |
| `noctalia-panel` | **all** panels — launcher, control-center, wallpaper and session are indistinguishable at the namespace level |
| `noctalia-notification` | notifications |
| `noctalia-osd` | OSDs |
| `noctalia-screen-corner` | screen corners |
| `noctalia-wallpaper` | wallpaper — must never be glassed |
| `noctalia-desktop-widget-<widget>-<16 hex>` | desktop widgets — **per-instance IDs, cannot be exact-matched** |

Consequence: a whitelist can cover bar/panel/notification/osd/screen-corner but
**not** desktop widgets. To include those the only route is the inverse — empty
whitelist (glass all) plus `exclude` on `noctalia-wallpaper`, which is stable.

Also: `windowrules.lua` has a rule for `^noctalia-attached-panel$`, which never
appeared in any capture — likely dead.

### Fix in place (2026-07-28)
Implemented in the `refactor(hyprland)` commit:
- `modules/plugins.lua` runs `hyprpm reload && hyprctl reload config-only` on
  `hyprland.start` — load, then re-parse so theme glass config actually applies.
- `themes/<name>/manifest.conf` carries `hyprglass = on|off`;
  `themes/<name>/hypr/glass.lua` carries the config.
- `apply.sh` always writes `theme/glass.lua`, using an explicit disable stub when
  off. Verified live: stub gives `enabled: int:0 set:true` and survives reloads.
- Layer rules moved to `theme/layers.lua` so a glass theme can cede namespaces.

**✅ VERIFIED on a live session, 2026-08-16.** The autostart chain works
end-to-end:
```
hyprctl plugin list                       -> hyprglass 1.0.0, handle 555e6e2b4ce0
hyprctl getoption plugin:hyprglass:enabled-> int: 0   set: true
themes/active                             -> noctalia  (manifest: hyprglass = off)
```
`set: true` with the plugin loaded is the whole design working: `hyprpm reload -n
&& hyprctl reload config-only` loaded it, and the theme's explicit **disable
stub** then applied. Without the stub this would read `set: false` and glass
would default on. Also confirmed `themes/liquidglass/hypr/layers.lua` still has
**1** `layer_rule` (5 would mean clobbered — see the note at the top).

**Still open — one item:** does `hl.plugin.load` behave differently on the
initial startup parse? If it works there it is the tidier path and
`modules/plugins.lua` could drop the re-parse. Untested because restarting
Hyprland risks the tty1 dead-panel issue above. Low value — the current chain
is verified working.

**`noctalia-attached-panel` is very likely dead.** It has never appeared in any
layer capture, including a live one on 2026-08-16. Not proven, since a
namespace only shows while its surface exists — but nothing has ever produced
it. Its layer rule was dropped in the restructure with no ill effect.

---

## 🟩 kitty.conf is not stowed — live config drifted from the repo
**Symptom:** found 2026-07-28 while wiring per-theme app overlays. Every other file
in `~/.config/kitty/` is a symlink into this repo (`ssh.conf`, `jjserver.conf`,
`dank-*.conf`, `themes/`), but **`kitty.conf` itself is a real file**. There's a
`kitty.conf.bak` next to it from 2026-06-15, which is the fingerprint of something
rewriting the config in place — almost certainly `kitten themes`, which replaces
`kitty.conf` (symlink and all) and leaves a `.bak`. The `BEGIN_KITTY_THEME` markers
that were in the repo copy are its signature.

**What drifted.** Only two differences, but both matter:

| | repo (`HEAD`) | live |
| --- | --- | --- |
| palette include | `include current-theme.conf` | `include themes/noctalia.conf` |
| `map ctrl+shift+t no_op` | present | **missing** |

- The **live** file is right about the palette: `themes/noctalia.conf` is rewritten
  by Noctalia on every theme change (timestamped today), while
  `current-theme.conf` has been stale since 2026-07-20 and nothing updates it.
- The **repo** file is right about the keybind: `map ctrl+shift+t no_op` stops
  kitty's OS-level tabs stacking on top of zellij's tabs. That fix is **not in
  effect right now**.

**Fixed in the repo (2026-07-28):** `kitty/.config/kitty/kitty.conf` now has the
correct `themes/noctalia.conf` include, keeps the keybind, and gains
`include theme-extra.conf` for per-theme settings (see `scripts/desktop-theme/apps.conf`).

**Resolved 2026-07-28.** Checked first that the repo copy was a strict superset of
the live one — it had the two lines above and the live file had nothing the repo
lacked — then:

```bash
rm ~/.config/kitty/kitty.conf ~/.config/kitty/kitty.conf.bak
stow -R kitty
```

`~/.config/kitty/kitty.conf` is a symlink into the repo again, the `ctrl+shift+t`
fix is live, and `include theme-extra.conf` now actually loads the per-theme
overlay. Both deleted files were backed up first.

Leftover, harmless: `~/.config/kitty/current-theme.conf` is still on disk but
nothing includes it any more. Delete it whenever.

**Avoid re-breaking it:** don't run `kitten themes` — it rewrites `kitty.conf` and
will clobber the symlink again. Palette changes go through Noctalia.

**Worth auditing:** other packages may have the same silent un-stowing. A quick
check is to look for real files sitting among symlinks in each `~/.config/<app>`.

---

## 🟩 Noctalia appends `require("noctalia")` to hyprland.lua if it isn't there
**Symptom:** after the 2026-07-28 re-login, `hyprland.lua` had grown a stray
`-- For Noctalia Color templates` / `require("noctalia").apply_theme()` at the end —
a duplicate, since `theme/init.lua` already called it. File mtime matched the login
to the second.

**Cause:** `/usr/share/noctalia/assets/templates/hyprland/apply.sh` (a builtin
template post_hook) does exactly this:

```bash
if ! grep -qF 'require("noctalia")' "$lua_config_file"; then
  printf '\n%s\n' "$include_line" >>"$lua_config_file"
fi
```

It greps **`hyprland.lua` only** — not the rest of the config tree. The modular
restructure had moved that call into `theme/init.lua`, so the string vanished from
the file Noctalia checks and it helpfully put one back.

**Fix:** the call lives in `hyprland.lua` again, as the last line (where it has to
be anyway — the palette must override earlier border colours), with a comment saying
why it can't move. `theme/init.lua` documents the exception rather than making the
call. Verified: running the post_hook by hand no longer appends.

**Rule of thumb:** the literal string `require("noctalia")` must stay in
`hyprland.lua`. Splitting the config further is fine; moving *that line* is not.

---

## 🟩 save.sh "Permission denied", and it silently clobbered a theme
**Symptom (2026-07-28):** the Noctalia theme-switcher panel's **Update** button
reported `Permission denied`. From a shell:
`save.sh: line 103: /NOTES.md: Permission denied`.

**Cause: a shell variable clash I introduced.** `save.sh` sets `dest="$themes/$name"`
at the top, and the per-app overlay loop added later read into the *same* name:

```bash
while IFS=$'\t' read -r app dest reload; do   # <-- clobbers $dest
```

Process substitution (`< <(apps_list)`) runs the loop in the current shell, not a
subshell, so `$dest` really was overwritten — and the final failing `read` clears
its variables, leaving `dest=""`. Everything after the loop then wrote to `/`:
`"$dest/NOTES.md"` → `/NOTES.md` → denied. Fixed by renaming the loop variables to
`app_dest` / `app_reload` in apply.sh, reset.sh and save.sh. (`common.sh`'s own loop
was already safe — it declares `local app dest reload`.)

**The damage was worse than the error suggested.** `save.sh` wrote its outputs
one-by-one directly into `themes/<name>/`, so dying part-way left a *half-updated*
theme. During the confusion `themes/liquidglass` ended up overwritten with a
non-glass look — `hyprglass = on` flipped to `off`, `apps/kitty.conf` deleted,
`hypr/layers.lua` replaced with the long base version. Recovered with
`git checkout -- themes/liquidglass`; the lesson is that **committing a theme is
what makes it recoverable.**

**Hardening:** `save.sh` now builds the whole theme in a staging dir
(`themes/.<name>.staging.XXXXXX`, seeded from the existing theme so NOTES.md and an
off-state glass.lua survive) and only swaps it into place once every write has
succeeded. A mid-run failure now leaves the theme byte-for-byte untouched — tested
by making the target unwritable mid-save.

**Also worth knowing:** `bar.*` is a theme key, so **which widgets are on your bar
travels with the theme.** Adding the theme-switcher widget and saving `comicmono`
captured it into that theme only; applying a different theme will remove it until
that theme is re-saved too. Deliberate (widget layout is part of a look) but easy to
trip over — see `keys.conf`.

---

## 🟩 liquidglass dimmed video and images, not just chrome

**Symptom:** on `liquidglass`, YouTube video (and any photo, PDF or map) rendered
washed out, as if a haze sat over it. Terminals looked right; it was specifically
content that should have been opaque.

**Cause:** `decoration:active_opacity` / `inactive_opacity` were `0.85` in
`themes/liquidglass/hypr/appearance.lua`. Hyprland's opacity applies to the **entire
window surface** and it has no concept of "chrome" vs "content" — so buying glass
behind a terminal background that way necessarily dims video at the same rate.

The confusing part is that it looked like a hyprglass problem and wasn't. hyprglass
draws its slab *behind* the window, so glass genuinely does require a translucent
window — which is why the 0.85 was there and why the comments in both
`appearance.lua` and `glass.lua` presented it as mandatory. It isn't: the requirement
is that the window be translucent **where you want glass**, and Hyprland is the wrong
layer to express that.

**Fix (2026-08-02):** push the alpha down into the apps, which know which pixels are
chrome, and pin Hyprland at `1.0`.

| layer | before | after |
| --- | --- | --- |
| `decoration:active_opacity` / `inactive_opacity` | 0.85 | **1.0** |
| kitty `background_opacity` | 0.62 | 0.53 |
| alacritty `[window] opacity` | 0.62 | 0.53 |
| Zen `noctalia-transparency.css` `:root` tint | 80% | 68% |

The app values are the old ones **multiplied by 0.85**, so the look is unchanged —
only content stopped being dimmed. Zen needed nothing structural: `dotfiles/zen/`
already made *only* the chrome panes transparent and left web content alone, so the
browser now shows glass around a full-contrast video.

`appearance.lua` gained a `translucent = {}` table at the bottom — a per-class
`opacity … override` opt-in for apps that can't do their own alpha and would
otherwise get no glass at all. Empty by default. Anything that displays content does
**not** belong in it; that just re-creates this bug per-app.

**Worth knowing:**
- "This window has no glass" is now the expected result for an opaque app, not a
  fault. Check whether the app is translucent before touching any glass setting.
- The stale comment in `glass.lua` claimed appearance.lua kept opacity at
  `0.88 / 0.80`; it had been 0.85/0.85 for some time. Both files' comments were
  rewritten to describe where translucency actually comes from.
- Zen's tint sits **behind** web content, so raising it can never fix washed-out
  video — if video ever looks hazy again, look for a surface-wide alpha
  (Hyprland opacity, or a `windowrule opacity`), not at the CSS.

---

## 🟩 Four layers set a font, and they disagreed

**Found 2026-08-04.** The terminal, the noctalia bar, and every GTK/Qt window
were on three different families: kitty and noctalia on CaskaydiaCove, GTK and
Qt on Hurmit, and fontconfig's generic `monospace` still falling through to Noto
Sans Mono, untouched. Nothing had ever set all of them together.

Settled on **ZedMono Nerd Font** everywhere, chosen by cycling three candidates
live rather than from a specimen sheet. `scripts/desktop-font.sh <id>` writes all
four layers in one command; `--show` reports what each is on, `--list` what is
installed.

**Two traps found while building it, both silent:**

- **`fc-match` never fails.** Asked for style `BoldItalic` it answers with
  Regular, because fontconfig spells the style `Bold Italic`. kitty's
  `font_features` is keyed by PostScript name, so all four lines ended up naming
  the regular face and ligatures quietly stopped applying to bold and italic.
  The script reads names from `fc-list` per family instead, and the suffixes are
  genuinely not predictable: `CommitMonoNFM` has no suffix at all, `FiraCode`
  abbreviates Regular to `FiraCodeNFM-Reg`, `VictorMonoNFM-Regular` spells it
  out.
- **`sed -i` breaks a stow symlink.** It writes a temp file and renames it over
  the target. The moment `gtk/.config/gtk-{3,4}.0/settings.ini` became a stow
  package, the script's own GTK writer would have un-managed it on the next run.
  Fixed with `sed -i --follow-symlinks`. Same failure mode as the yazi/zen
  templates and `kitty.conf` above — third occurrence, so treat any
  temp-file-plus-rename writer aimed at a stowed path as a bug.

**Not solved, deliberately:** `~/.config/kdeglobals` stays out of the stow tree,
because KConfig also saves by rename and would detach it the first time a Plasma
setting changed. Its font keys are recorded in `SYSTEM.md` instead. The GTK
files were stowed despite carrying kde-gtk-config's `gtk-modules` line, on the
evidence that Plasma had not rewritten them in six weeks — `stow-audit.sh` is
the tripwire if that turns out to be wrong.

**The font is a theme key, so it had to be banked three times.** `bar.*` and
`shell.font_family` match `scripts/desktop-theme/keys.conf`, which means the font
travels with the theme — but kitty's font lives in `kitty.conf` and does not.
Banking into `paper_bw` alone left a trap: switching to `comicmono` or
`liquidglass` would put the bar back on CaskaydiaCove while the terminal stayed
on ZedMono. All three themes now carry `ZedMono Nerd Font Propo` / `ZedMono Nerd
Font`, each verified by merging it against the live `settings.toml` and running
`noctalia config validate` in a sandbox.

**So a new theme starts with the wrong font.** `save.sh` snapshots whatever is
live, so a theme banked while ZedMono is applied inherits it — but a theme copied
from an older one, or hand-written, will not. If the font stops being something
you want per-theme, the fix is to drop `bar.*.font_family` and
`shell.font_family` from `keys.conf` so they stay machine config, and let
`desktop-font.sh` be the only writer.

---

## 🟩 jjlink internet crawled — duplicate IP on the router WAN, plus wrong MTU

**Symptom (2026-08-16).** Internet over `jjlink` was unusable on the laptop and
the phone. Downloads landed anywhere between 0.65 Mbit/s and 89 Mbit/s with no
pattern. The line is ~85 Mbit/s fibre.

**Two independent faults, both introduced during a router config session
earlier the same day.**

### Root cause 1 — duplicate `10.0.0.107` on the house LAN

The TP-Link AX1500's WAN port and an unidentified device both held
`10.0.0.107`. Measured at the same moment from two hosts:

```
laptop   (Wi-Fi, 17 Mozart)  10.0.0.107 = 24:2f:d0:d1:b6:e1   <- TP-Link WAN
jjserver (wired to Nokia)    10.0.0.107 = ba:e0:5e:bf:eb:ee   <- something else
```

Six samples each, both stable. Each host had locked onto whichever answered
its ARP first. Return traffic for the room router's NAT therefore reached the
wrong device roughly half the time.

**Fix:** set the AX1500 WAN to a **static** address outside the Nokia's DHCP
pool. `10.0.0.240`, mask `255.255.255.0`, gateway `10.0.0.254`, DNS `1.1.1.1`.
The Nokia's pool hands out `.100`–`.119`; `.240` and `.250` were free.

### Root cause 2 — MTU 1500 against a 1492 PPPoE path

The Nokia runs PPPoE, so the path MTU is 1492. The AX1500 was passing 1500.
Large packets died silently while small ones passed, which is why TCP connects
completed in 19 ms and then stalled.

```
ping -M do -s 1472 1.1.1.1  ->  From 10.0.0.254: Frag needed and DF set (mtu = 1492)
```

**Fix:** set the AX1500 WAN MTU to **1492**.

### Result

Measured from pve-prod (wired) immediately after the fix:

```
                       before            after
ping loss, pve-prod    48.9 – 57.8%      0%   (60 packets)
TCP, 12x 10 MB         5 dead, 1 slow    9/9 at 9.7–10.4 MB/s
                       6 at ~10 MB/s     (10–12 were Cloudflare HTTP 429)
```

**Confirmed from the laptop on jjlink Wi-Fi**, which is the path that was
originally reported broken:

```
link   jjlink 5 GHz, -42 dBm, rx 1200.9 Mbit/s (chose 5 GHz unaided)
ping   0% loss, 40 packets, 16.3 ms
LAN    185 / 395 / 330 Mbit/s to pve-prod
WAN    11.42  11.42  11.30  11.32  11.25  11.35 MB/s   (CacheFly, 20 MB x6)
```

Six consecutive runs at ~90 Mbit/s with 1.5% spread — full line rate. Before
the fix the same path gave 0.34 MB/s and 75% ping loss.

**Two measurement artefacts to recognise, not faults:** `speed.cloudflare.com`
starts returning **HTTP 429** to the whole household public IP after repeated
testing, and a single stream to a European endpoint (OVH) is distance-limited
to ~1.5 MB/s regardless of local health. Use `http://cachefly.cachefly.net/100mb.test`
with `-r 0-19999999` as the fallback throughput endpoint.

### Dead ends — do not re-tread

- **The roof cable.** Suspected first and cleared. jjserver reached the room
  router's WAN across it with 0–1.1% loss at full line rate.
- **The 2.4 GHz radio.** A single sample per band gave 2.4 GHz 0.65 Mbit/s and
  5 GHz 89 Mbit/s, which looked like a band-scoped limit. It was sampling
  noise. NetworkManager used the **same** cloned MAC (`stable-ssid`) on both
  bands one minute apart, so nothing device-scoped could differ.
- **A leftover guest-network bandwidth cap.** The AX1500 has no bandwidth
  control feature at all, only QoS prioritisation. QoS was off throughout.
- **2.4 GHz channel width and channel 6 congestion.** Disproved by a 113 Mbit/s
  LAN transfer over the same association that gave 0.65 Mbit/s to the internet.
- **ICMP loss figures generally.** The router deprioritises ICMP to its own
  addresses. `ping` to a router management IP is not a valid loss test here.

### Method note — the actual lesson

Every wrong conclusion above came from **one sample per condition** against a
fault that failed about half the time at random. Nothing was reliable until
tests were run as 12 repeated samples, and until the two ends were measured
**simultaneously** rather than in sequence. Do that first next time.

### Topology (supersedes `docs/homelab.md` §7, which is stale)

```
fibre -> Nokia 10.0.0.254 (ISP-managed, SSID "17 Mozart", PPPoE, MTU 1492)
           |- eth -> jjserver 10.0.0.101
           `- eth [roof cable] -> TP-Link AX1500
                                  WAN 10.0.0.240 static
                                  LAN 10.42.0.1, SSID jjlink (2.4 + 5 GHz)
                                    |- eth -> pve 10.42.0.10
                                    |- eth -> pve-prod 10.42.0.11
                                    |- LXC  10.42.0.12 (DNS/AdGuard), 10.42.0.13
                                    `- wifi -> laptop, phone
```

`docs/homelab.md` still says AdGuard is `10.42.0.192` and that this laptop is
`10.42.0.1`. Both are wrong. AdGuard moved to `10.42.0.12`; the laptop relay
was replaced by the AX1500. See `SYSTEM.md` → NetworkManager profiles.

### Still open

- **Laptop-to-router ethernet cable is faulty.** It failed gigabit negotiation
  four times and settled at 100 Mbit/s; `carrier_changes` reached 10.
  ```
  22:51:36 NIC Link is Up 1000 Mbps Full Duplex
  22:51:37 NIC Link is Down          (x4)
  22:51:54 NIC Link is Up 100 Mbps Full Duplex
  ```
  Not a cause of the above — pve-prod on a different cable showed the identical
  50% loss. Costs nothing today since the line is ~85 Mbit/s. The laptop
  normally uses jjlink Wi-Fi anyway; the cable was only for diagnosis.
- **pve's own tailscale daemon** has not returned since the router reboot.
  pve-prod runs on that host and is fine, so only the daemon is down.

---

## 🟨 "jjlink has no internet" (2026-10-03) — laptop side is clean, the WAN is slow

**Symptom.** jjlink felt like it had no internet. The suspicion was the old
ethernet relay profile again, because that was the cause on 2026-09-29.

**Laptop side: verified clean on 2026-10-03.**

- `pe-share` does not exist. `/etc/NetworkManager/conf.d/` and
  `dnsmasq-shared.d/` are empty. Tailscale `RouteAll` is `false`.
- During the 19:04–19:20 jjlink session, NetworkManager set jjlink as the
  default for routing and DNS (`10.42.0.12, 10.42.0.1`). No other interface
  held a route.
- Noctalia (pid 1896, uid 1000) tried to start `room-lan` at 19:04:02 and
  19:04:10, right after Wi-Fi dropped. Both failed with "no carrier".
  `room-lan` is `never-default` with no DNS, so it cannot take traffic even
  if it starts.
- What did fail in that window: tailscaled's DERP TCP read timed out at
  19:06:33, and systemd-resolved dropped `10.42.0.12` to a degraded feature
  set at 19:08:28. Both are symptoms of a slow WAN, not of local routing.

**Live A/B test, run 2026-10-03 ~19:30, same laptop, same minute:**

```
                     jjlink (AX1500)         17 Mozart (Nokia direct)
route / DNS          correct                 correct
gw / Nokia ping      1.1 / 1.9 ms, 0% loss   -
1.1.1.1 ping x20     322 ms avg, 0% loss     276 ms avg, 5% loss
MTU                  1464 DF ok, 1472 fails  -   (1492 path, as fixed in Aug)
DNS @.12 / @.1 / @1.1.1.1   5/5 each         -
TCP 2 MB x8          0.58–2.8 MB/s           0.48–1.05 MB/s
HTTPS google x3      200, ~1.1 s             200, ~2.2 s
```

Baseline from August on jjlink: 16 ms ping, ~11.4 MB/s. Both paths are now
equally degraded, so the fault is at or above the Nokia. jjlink itself is
not the cause.

**Lead, not confirmed.** High latency together with low throughput points
to one device saturating the line. The pve host showed ~15.5 MB/s summed
across all its interfaces (bridge traffic counts more than once, so the
real WAN share is unknown). jjserver was idle. The per-guest split on pve
was not measured.

**Next step.** On pve, find which guest is moving traffic
(`cat /proc/net/dev` twice, 5 s apart, and compare `tap*`/`veth*`). If it is
a downloader, cap it. If nothing on the LAN is busy, the ISP line is at fault.

---

## 🟩 Fingerprint reader dead — Broadcom CV3+ has no in-tree driver

**Solved 2026-08-17.** The power-button reader had never worked. `fprintd` and
`libfprint` were both installed, `authselect` already had `with-fingerprint`
enabled, and `fprintd-list` still answered `No devices available`. The daemon
was starting on every PAM call and finding nothing, which is what all those
`fprintd.service` lines in the journal were.

**Root cause.** The reader is `0a5c:5865`, a **Broadcom ControlVault 3+**.
Fedora's `libfprint` ships Broadcom support for IDs 5842–5845 only. There was
no `/usr/lib64/libfprint-2/` directory at all, because stock Fedora builds
`libfprint` without TOD (Touch OEM Driver) support. The CV3+ Citadel chip wants
signed firmware and speaks a proprietary encrypted protocol, so an open driver
cannot exist for it. A vendor blob loaded through TOD is the only path.

**Fix.** Swap `libfprint` for the TOD-enabled build from the
`grahamwhiteuk/libfprint-tod` COPR and add the CV3+ blob. Exact packages,
versions, file paths and the undo command are in `SYSTEM.md` → "Fingerprint
reader". Enrolled `right-index-finger`; `fprintd-verify` and `su - jj` both
pass.

### Things that would have cost time

- **No reboot needed**, despite what every guide says. `udevadm control
  --reload-rules`, `udevadm trigger --subsystem-match=usb --action=add`, then
  `systemctl restart fprintd` was enough — the device appeared immediately.
- **An empty print directory is not a failure.** After a successful enrol,
  `/var/lib/fprint/jj/broadcom-cv3plus/` is still empty and
  `/etc/fprintd.conf` still says `[storage] type=file`. The template lives on
  the Citadel chip. Trust `fprintd-list`, not `ls`.
- **`sudo` is useless as a test here.** `/etc/sudoers.d/` has
  `jj ALL=(ALL) NOPASSWD: ALL`, so it never authenticates and always looks like
  a pass. `su - jj` is the real test: `/etc/pam.d/su` pulls in `system-auth` as
  a substack.
- **Don't touch `authselect`.** `with-fingerprint` was already enabled on the
  `local` profile. Enabling it "again" is a no-op at best.
- **Check the firmware versions in the journal before blaming the driver.**
  `fprintd` prints `Current AAI Version` and `SBI Version` on startup. Ours
  (`6.0.55.0` / `48`) matched the package exactly. Upstream's known enrolment
  failure is a mismatch between the on-chip firmware and the blob, and the
  driver will flash the chip to fix it.

### Cost of the fix — read before updating

`dnf swap libfprint libfprint-tod` hands ownership of a **core authentication
library** to a personal COPR that is explicitly outside Fedora's quality and
security process. CV3+ is marked *experimental* by its maintainer, and the only
hardware he tested is not this laptop. If a Fedora update ever fights the COPR,
the recovery is `sudo dnf swap libfprint-tod libfprint` — the password path
keeps working throughout, because `pam_fprintd` is `sufficient` and falls
through to `pam_unix`.

### Not solved — the reader is useless for WebAuthn

Wanting the reader for Authentik logins is what started this, and that part does
not work. **Linux has no platform authenticator.** No browser exposes `fprintd`
to WebAuthn, so the fingerprint cannot back a passkey the way Windows Hello or
Touch ID does. Findings from the search on 2026-08-17:

- **Firefox on Linux supports USB security keys only** — no phone, no QR, no
  hybrid transport. Its "insert and touch your security key" dialog is the whole
  feature set. This is still true in Firefox 153.
- **Chromium on Linux does offer "Use a phone or tablet"** (QR + Bluetooth), and
  that is what got a passkey enrolled in Authentik. Several Fedora users report
  the phone is never found after scanning; it worked here first try.
- In Authentik, **Authenticator attachment must be *No preference* or
  *Cross-platform***. Setting it to *Platform* hides the phone option and puts
  you back at the security-key-only dialog.
- The one route that would use this reader for WebAuthn is a TPM-backed virtual
  FIDO2 token gated on `fprintd` (`mc256/tpm-fido2-thinkpad-linux`: a daemon on
  `/dev/uhid`, keys sealed to the TPM). **Shelved, not tried.** This machine
  meets every requirement (TPM 2.0 STMicro at `/dev/tpmrm0`, `/dev/uhid`
  present, `uhid` built into the kernel, `60-fido-id.rules` already shipped) but
  the project is small, was tested on a ThinkPad with a Synaptics reader, and
  its fingerprint gate is enforced in **userspace, not by the TPM** — which
  means nothing on a box where `jj` is passwordless root anyway.

---

## 🟩 SUPER + swipe to swap the two monitors' workspaces

**Goal (2026-08-22):** a SUPER-held 3-finger horizontal swipe on the touchpad
should exchange the workspaces on eDP-1 and HDMI-A-1. Config lives in
`hyprland/.config/hypr/modules/input.lua`.

**The dispatcher is `hl.dsp.workspace.swap_monitors`** — the Lua name for
`swapactiveworkspaces`. It is not in the LSP stubs by that name, so grepping
`/usr/share/hypr/stubs/hl.meta.lua` for "swapactive" finds nothing. Look under
`HL.DspWorkspaceNamespace` instead.

**Tried, didn't work:**

- `hl.dsp.workspace.swap_monitors("current", "+1")` — two positional strings.
  `hl.workspace.swap_monitors: expected a table { monitor1, monitor2 }`.
- `hl.dsp.workspace.swap_monitors({ "current", "+1" })` — positional table.
  `'monitor1' is required` / `'monitor2' is required`, then `Monitor not found`.
- `action = { ["end"] = fn }` — rejected with `hl.gesture: action callback
  table must define at least one of start, update, end, or finish`. **The error
  message is wrong.** `end` is listed but not accepted. Measured on 0.56.2 by
  registering one gesture per candidate key: `start`, `update` and `finish`
  pass; `end`, `on_end`, `gesture_end`, `done` and `complete` all fail.

**Worked:**

```lua
hl.dsp.workspace.swap_monitors({ monitor1 = "current", monitor2 = "+1" })
```

Named keys. `"current"` is the focused monitor, `"+1"` the next by monitor id.

**Gesture shadowing — order matters.** Hyprland keeps the **first** gesture
registered for a finger count plus direction and refuses later ones:
`hl.gesture: Gesture will be overshadowed by a previous gesture. Previous
HORIZONTAL shadows new HORIZONTAL`. So the modded gesture is declared **before**
the plain `action = "workspace"` one in `input.lua`.

**`mods` is part of a gesture's identity.** Registering `mods = "SUPER"` and
plain 3-finger horizontal together produces **no** shadow error, so a differing
`mods` makes them distinct gestures. The plain workspace swipe therefore does
not also fire while SUPER is held.

**One finger is not possible (2026-09-23).** The wiki's gesture table limits
`fingers` to **[2 - 9]**, and libinput reports a 1-finger touchpad motion as
pointer movement, not a swipe. A request for a 1-finger gesture becomes a
2-finger one at best.

**A dismiss gesture must NOT use the built-in `special` action (2026-09-29).**
That action toggles, so a swipe down with nothing showing pulls the scratchpad
UP. SUPER + 3-finger down therefore uses a Lua `finish` callback that returns
early unless `hl.get_active_special_workspace()` is `special:zellij`.

**`hl.get_active_special_workspace()` reads the FOCUSED monitor, and the name
keeps the `special:` prefix.** Measured on 0.56.2 with zellij showing on the
focused DP-1: no-arg, `"current"` and `"DP-1"` all returned `special:zellij`.
It returns nil when the focused monitor shows no special workspace, even if
another monitor shows one. Test method: toggle the workspace on, confirm with
`hyprctl monitors -j`, then read it with `hyprctl eval` writing to a file
(`print` from eval reaches nothing).

**Toggling a named special workspace needs no Lua callback.** The built-in
action does it: `action = "special", workspace_name = "zellij"` (bare name, no
`special:` prefix). `input.lua` now has SUPER + 3-finger swipe up for the zellij
scratchpad.

**Verifying a Lua config edit:** Hyprland auto-reloads on file change, but the
reload is not written to `hyprland.log`. `hyprctl configerrors` is the check —
it printed the `["end"]` failure with the exact file and line, and prints
nothing now. `hyprctl gestures` does not exist (`unknown request`).

---

## See also (existing deep dives)
- 🟧/🟩 **Greeter ghost + hybrid-GPU + Lua gotchas** —
  [hyprland-plasma-diagnosis.md](hyprland-plasma-diagnosis.md). Read first when
  revisiting greeter/login or Plasma↔Hyprland interactions.
- **"Dwindle layout crash on shutdown" was a misdiagnosis** (removed 2026-11-03).
  Dwindle does not crash Hyprland on exit. Do not switch to `master` to avoid it.

---

## 🟩 cliamp played nothing from YouTube Music

**Symptom:** cliamp v1.63.2 would not stream YouTube Music. Time was being spent
in the Google Cloud Console OAuth screens, which is the wrong place to look —
Google was only one of three separate faults, and the least important one.

**Three faults, found in this order.**

**1. OAuth was never completed, and never needed to be.** `~/.config/cliamp/config.toml`
had `[ytmusic]` with a `client_id` and `client_secret`, so the Google Cloud half
was already done. But `~/.config/cliamp/ytmusic_credentials.json` did not exist,
so the consent step had never finished. cliamp's own docs
([docs/youtube-music.md](https://github.com/bjarneo/cliamp/blob/main/docs/youtube-music.md))
say `cookies_from` **skips OAuth entirely**. YouTube Music already runs on this
machine as a Chromium web app on the `Default` profile, so those cookies are
signed in and Google Cloud is not involved at all. Added to `[ytmusic]`:

```toml
cookies_from = "chromium"
```

> **2026-10-07:** the `special:youtube` scratchpad moved from the Chromium web
> app to a separate Zen profile (`~/.zen/ytmusic`, see `zen/README.md`).
> `cookies_from = "chromium"` still reads the Chromium `Default` profile. That
> works only while the Chromium Google sign-in stays valid. If cliamp stops
> streaming, check that sign-in first. yt-dlp also accepts
> `firefox:/home/jj/.zen/ytmusic` as a cookie source, but nobody has tested it
> with cliamp.

**2. yt-dlp could not resolve any audio format.** cliamp streams by shelling out
to `yt-dlp` (confirmed by `strings` on the binary: `--cookies-from-browser`,
`-f`, `bestaudio`). Run by hand, yt-dlp 2026.08.19 failed:

```
WARNING: Signature solving failed: Some formats may be missing.
WARNING: Only images are available for download.
ERROR: Requested format is not available.
```

YouTube signs media URLs with a JavaScript challenge, and yt-dlp must execute
that JavaScript to see any audio stream. Two things were missing:

* **A usable JS runtime.** Deno is yt-dlp's default and is not installed. Node
  22.23.1 **is** installed, but Node is only used when `--js-runtimes node` is
  passed.
* **The challenge solver script.** Fedora's `yt-dlp+default` rpm is installed and
  does **not** pull it in — `import yt_dlp_ejs` fails in the system python3.

**3. cliamp passes neither flag.** cliamp only ever passes `-f bestaudio`, so the
flags had to become yt-dlp defaults or every track would fail. That is what the
new **`yt-dlp` stow package** is for: `yt-dlp/.config/yt-dlp/config` sets
`--js-runtimes node` and `--remote-components ejs:github`.

### Tried — DIDN'T work
* `yt-dlp -f bestaudio --cookies-from-browser chromium <url>` with no other
  flags. Cookie decryption succeeded (Chromium was running at the time and it
  still worked), but only image formats resolved.
* Adding `--js-runtimes node` alone. The message sharpened to
  `Remote component challenge solver script (node) was skipped`, but still no
  audio. The runtime was never the whole problem.

### Tried — WORKED
* `--js-runtimes node --remote-components ejs:github` together resolved a real
  stream: `Aphex Twin - Xtal (HQ) | 128.476 kbps | opus`.
* The same two flags moved into `~/.config/yt-dlp/config`, then yt-dlp run with
  **no** runtime flags: same result. This is what makes cliamp work.
* End to end, 2026-09-03: `cliamp --daemon --provider ytmusic --vol -30`, then
  `cliamp queue <music.youtube.com url>` and `cliamp play`. Status went
  `stopped` → `playing`, position advanced 5 → 21 of 294 seconds.

### Still to do
`--remote-components ejs:github` makes yt-dlp **download the solver script from
GitHub at run time**. It works, but a signed package is better. The terra repo
(already enabled) has it:

```
sudo dnf install python3-yt-dlp-ejs
```

Install that, then delete the `--remote-components` line from
`yt-dlp/.config/yt-dlp/config`. The comment in that file says the same.

### Note for the next YouTube breakage
This whole failure mode is **not cliamp's**. It hits anything that shells out to
yt-dlp, and YouTube changes the challenge often. If audio stops again, test
`yt-dlp -f bestaudio --simulate <url>` by hand FIRST. If that fails, the fix is a
yt-dlp update or an ejs update, not a cliamp setting.

---

## 🟩 zellij tab shows extra users after the phone disconnects

**Symptom (2026-09-06):** The zellij `main` session showed two extra users in
tab 8. The phone (Termux over Tailscale) had closed its windows earlier.

**Root cause:** The users were real, not stale display state. Closing the Termux
window does not close the ssh transport. sshd kept both sessions open, so both
`zellij attach main` clients stayed attached and the server kept counting them.

`who` showed the evidence:

```
jj  pts/3  2026-09-06 17:17 (100.103.148.59)
jj  pts/4  2026-09-06 17:11 (100.103.148.59)
```

`100.103.148.59` is the phone Tailscale address. `ps` showed one
`zellij attach main` process per pts.

Stock Fedora sshd sets `ClientAliveInterval 0`, so sshd sends no liveness
probes. `TCPKeepAlive yes` alone does not help, because the kernel
`tcp_keepalive_time` default is 2 hours.

### Tried — WORKED

1. Killed the two `sshd-session: jj@pts/N` processes. Both zellij clients
   disappeared and `who` dropped back to `seat0` and `tty1`.
2. Added `/etc/ssh/sshd_config.d/60-keepalive.conf` with
   `ClientAliveInterval 30` and `ClientAliveCountMax 3`, then reloaded sshd.
   `sshd -T` confirms `clientaliveinterval 30`. sshd now closes an
   unresponsive session after about 90 seconds.

Full file content and reapply steps are in `SYSTEM.md`.

### Notes

- `kill` on the root-owned `sshd-session: jj [priv]` parent returns
  "operation not permitted" as user `jj`. Ignore the error. The parent exits by
  itself once its child dies.
- Do not kill PID for `kitty -- zellij attach main --create` on `tty1`. That is
  the local client.
- zellij has no command to detach another client. Killing the transport that
  carries the client is the way.

## 🟩 Jellyfin 12.1 showed one audiobook as many (pve-prod, 2026-09-21)

**Symptom.** The Audiobooks library (`/data/media/audiobooks`) showed 32
items for 5 books. Jellyfin 12.1.0 lists each file of a chapter-split book
as its own AudioBook item.

**Cause.** Multi-file audiobook merging is Jellyfin PR #17362, still open and
unmerged on 2026-09-15. The press about the "Jellyfin 12 audiobook overhaul"
does not apply to 12.1.0.

### Tried — WORKED
- Merge each split book into ONE file with embedded chapters, using
  `jellyfin-ffmpeg` inside the jellyfin container as `-u 1000:1000`:
  - MP3 parts: concat demuxer, `-c copy`, ffmetadata chapters,
    `-id3v2_version 3`. No re-encode. ffmpeg prints non-monotonic DTS
    warnings at each join. Those are harmless.
  - AAC `.m4a` parts: the same, into `.m4b` with `-f mp4`. No re-encode.
- Layout: `audiobooks/<Author>/<Title> (<Year>)/<Title>.<ext>` plus
  `cover.jpg`. After a rescan: 4 items, Artemis 17 chapters, Animal Farm 10.

### Notes
- Media copies were full copies of `torrents/audiobooks` (link count 1),
  not hardlinks. The torrents were removed from qBittorrent. The old files
  are staged in `/mnt/data/recyclebin/audiobooks-cleanup-2026-09-21`.
- The Martian's embedded cover is a TIFF tagged as PNG. ffmpeg cannot decode
  or extract it. The merged file carries no cover.
- Homepage's Jellyfin widget needs `version: 2` on Jellyfin 12 (the v1 widget
  calls removed `/emby/` paths and gets 404). Fixed in the server repo,
  commit 9af120a.

## 🟩 Arrested Development: 15 episodes never arrive (pve-prod, 2026-09-21)

**Symptom.** Sonarr series 13 had S03 2/13 and S05 12/16 episodes. History showed
a loop of grab → `downloadFailed` "Manually marked as failed". 29 releases for the
series were on the blocklist.

**Cause, 3 parts.**
1. The indexers overstate the seeders. The NTb 720p NF episode torrents showed 33 to 40
   seeders in the search results. The trackers reported 0 or 1, and qBittorrent found 0 peers in 5 minutes.
2. Decluttarr then removes the torrent (`remove_metadata_missing` / `remove_stalled`,
   3 strikes) and marks it failed, and Sonarr blocklists the release.
3. qBittorrent `max_active_downloads = 3` with `dont_count_slow_torrents = false`.
   Two 1% movie torrents held two slots, so new grabs sat in `queuedDL` and could
   not even fetch metadata.

### Tried — DIDN'T work
- Unblocklist the 4 NTb S05 episode releases and search again. Sonarr grabbed them, but they were
  dead (0 peers). Removed them from the queue and blocklisted them again.

### Tried — WORKED (S05)
- qBittorrent: `dont_count_slow_torrents = true` (Web UI state, not in the server repo).
- Manual grab of `Arrested.Development.S05.COMPLETE.1080p.WEB.x264-STRiFE[TGx]`
  (330 seeders according to the indexer, real peers 8). Sonarr rejects this pack automatically because the
  existing episodes score higher (CF 1775 vs 0). On import, Sonarr keeps the better files
  and imports only the missing episodes.

### Tried — WORKED (S03)
- No approved release existed. The only well-seeded packs were 1080p BluRay x265
  (CF -9995 from the TRaSH `x265 (HD)` penalty, also under the size minimum).
  The user chose a manual grab of the 247-seeder x265 REPACK pack (Knaben). It downloaded in about 20 minutes, and
  Sonarr imported E01-E04, E06-E08 and E10-E13. S03 is 13/13.
- The pack then went to `importBlocked` because E05 and E09 already exist
  ("Not an upgrade"). Decluttarr's `remove_failed_imports` patterns match that
  message, so decluttarr will probably mark the pack failed and blocklist it, as it did the S05 pack
  at 15:01. The episodes are already imported, so no data is lost.

---

## 🟥 Hyprland SIGSEGV on HDMI-A-1 disconnect, restarted in safe mode (2026-09-22)

**Symptom:** at 07:37:19 Hyprland 0.56.2 (session up since 17 Sep) died.
`start-hyprland` restarted it with `--safe-mode`, so the Lua config, noctalia and
the keybinds did not load. Zen SIGSEGV'd at 07:37:25 when its compositor went away.

**Evidence:**
- Crash report: `~/.cache/hyprland/hyprlandCrashReport4127.txt`. Log tail shows
  `drm: Connector HDMI-A-1 disconnected`, then `Cannot commit a disconnected
  output`, then a CRTC recheck, then the crash.
- `coredumpctl info 4127` stack: `CDRMOutput::scheduleFrame` lambda (libaquamarine.so.14)
  <- `CBackend::dispatchIdle` <- `aquamarineFDWrite`. The idle callback touched a
  destroyed `CDRMOutput` (use-after-free).
- Aquamarine 0.15.0. Upstream tracks the same class of bug: the dispatchIdle
  batch cannot cancel an event for an output that was just removed
  ([aquamarine#361](https://github.com/hyprwm/aquamarine/issues/361),
  [#383](https://github.com/hyprwm/aquamarine/issues/383),
  [#386](https://github.com/hyprwm/aquamarine/issues/386)).

**Not the cause:** the config. Safe mode is `start-hyprland`'s reaction to any crash.

**Recovery:** click "Load config" in the safe-mode dialog, or exit (SUPER+M) and
log in again. The zellij server runs outside Hyprland and survives either path.

**Next steps:** watch for an aquamarine release after 0.15.0 that fixes the
dispatchIdle UAF. Until then, expect a crash risk on every HDMI unplug.

### Follow-up, 2026-09-22 — rules relaxed so this does not recur
- Recyclarr (server repo 1785956): `x265 (HD)` set to 0 in both profiles (was -10000).
  Bluray-720p and Bluray-1080p minimums lowered to the WEB minimum (Sonarr 10 and 15, Radarr
  12.5). The x265 score alone was not enough, because the S03 x265 packs also failed
  the 50.4 MB/min Bluray-1080p minimum. Verified with `recyclarr sync --preview`.
- Recyclarr: the -10000 comes from the TRaSH guide PROFILE, not only from the
  Golden Rule group. An explicit `custom_formats` score wins ("first value wins").
- Decluttarr (server repo 86e6045): removed the "Not an upgrade" and "Not a Custom
  Format upgrade" patterns. `remove_failed_imports` has `blocklist = True`
  hard-coded, so narrowing the patterns is the only way to stop the blocklisting.
- qBittorrent `max_active_downloads` 3 → 6: NOT done. The permission check blocked the API
  call. Change it by hand in the Web UI (Options > BitTorrent > Torrent Queueing).
- Side note: on 2026-09-22 the LAN path to pve-prod (10.42.0.11:22) timed out while
  the tailnet path (`pve-prod-ts`) worked. Cause not checked.

## 🟩 Zen Internet did not theme the YouTube Music web app profile

**Symptom (2026-10-07):** the `~/.zen/ytmusic` profile (the `special:youtube`
scratchpad, see `zen/README.md`) showed stock YouTube Music. Zen Internet was
installed, enabled, and had the same settings as the main profile.

**Cause:** the Zen Internet UUID in the ytmusic profile was changed to the main
profile UUID, so that the copied IndexedDB settings would match. The startup
cache (`~/.cache/zen/ytmusic/startupCache/webext.sc.lz4`) still held the old
UUID in the generated background page. The background script loaded from
`moz-extension://<old uuid>/background.js`, the load failed, and
`backgroundState` stayed `stopped`. Without the background script, no page
gets any style.

**Fix:** stop the profile, delete `~/.cache/zen/ytmusic/startupCache`, start it.

**Tried, did NOT work:**
* Copying the Transparent Zen mod and its prefs. The mod is needed for the
  transparent look, but it was not the cause.
* `extensions.webextensions.background-delayed-startup = false`, on the theory
  that the page loaded before the extension listened. A page reload over BiDi
  still gave no style, so the race theory was wrong. Pref removed.
* `extensions.activeThemeID` in `user.js` to activate the Catppuccin theme.
  The theme stayed inactive. It was enabled through the add-on manager instead.

**How it was found:** WebDriver BiDi (`--remote-debugging-port 9223
--remote-allow-system-access`), then `Services.console.getMessageArray()` in
the chrome context showed "Loading failed for the <script> with source
moz-extension://88183f85-…/background.js".

## 🟥 Jellyfin Desktop: mouse-wheel scrolling is not smooth (2026-11-09)

**Symptom:** the Flathub app `org.jellyfin.JellyfinDesktop` 2.0.0 shows the
same web client as the browser, but each wheel notch jumps the page. Chrome
and Firefox animate the scroll.

**Cause (verified in source):** the app renders the web client in a Qt
WebEngine `WebEngineView`. Qt WebEngine has the setting
`QWebEngineSettings::ScrollAnimatorEnabled`, default `false`. Upstream
`src/ui/webview.qml` sets `errorPageEnabled`, `localContentCanAccess*`,
`allowRunningInsecureContent` and `playbackRequiresUserGesture`, but not
`scrollAnimatorEnabled`. So the scroll animation stays off.

**Tried, did NOT work:**
* `QTWEBENGINE_CHROMIUM_FLAGS=--enable-smooth-scrolling` (via
  `flatpak run --env=…`). The main process got the variable (checked in
  `/proc/<pid>/environ`). The scroll was not smooth. Qt WebEngine writes the
  scroll-animator preference from its own setting, so the Chromium switch has
  no effect.

**Possible fixes (not done):**
* Add `settings.scrollAnimatorEnabled: true` to `src/ui/webview.qml` and build
  the Flathub manifest locally with `flatpak-builder`.
* Send the same one-line change upstream as a PR.

## 🟨 zellij: pane "hangs" after closing claude/nvim, Ctrl+C closes the pane
**Symptom:** in the resurrected `main` session, quitting `claude` or `nvim` in a
pane leaves the pane frozen. No shell prompt comes back. Ctrl+C then removes the
pane ("crashes").

**Cause (confirmed 2026-11-19):** resurrection restores those panes as
**command panes** (`pane command="claude"` in
`~/.cache/zellij/contract_version_1/session_info/main/session-layout.kdl`).
`ps` showed `claude` (pid 13607) as a direct child of the zellij server, with no
zsh between them. When the command exits, zellij holds the pane and waits:
Enter = re-run, Esc = drop to a shell, Ctrl+C = close the pane. Zellij prints
that hint in the pane frame, and `pane_frames false` in `config.kdl` hides it.
So the "hang" is the held state, and the "crash" is the documented Ctrl+C close.
Not a zellij bug.

**Workaround:** press **Esc** in the held pane to get a zsh prompt.

**Tried:** nothing yet. Candidate fixes: `post_command_discovery_hook` in
`config.kdl` to rewrite the serialized command (untested), or turn pane frames
back on so the hint shows.

**Related: prompt lands mid-screen or at the bottom after resurrection
(diagnosed 2026-11-29, not fixed).** `serialize_pane_viewport true` in
`config.kdl` makes zellij save each shell pane's viewport to
`~/.cache/zellij/contract_version_1/session_info/main/initial_contents_N`. Each
file holds the full viewport height (54 lines, most of them blank padding).
On resurrection zellij replays those 54 lines into the pane, then starts zsh.
The new two-line `bira` prompt therefore prints below the replayed lines, a
few lines down or at the very bottom. `initial_contents_4` shows the old
prompt lines saved above the padding. Verified by reading the files. Ctrl+C on
a held command pane closes it, so the sibling pane in the same split resizes.
That resize then hits the open upstream resize/redraw bug (see "zellij
resurrection" entry, zellij#3675). Inferred, not reproduced. Candidate fix:
`serialize_pane_viewport false`, set 2026-11-29 (not yet tested on a resurrection). Ctrl+L failing to clear and a
cursor/input mismatch are not explained yet.

---

## 🟩 claude-pane: resume the same session per zellij pane
**Goal:** after a reboot, pressing Enter on a resurrected claude pane resumes
the claude session that pane had, not a new one.

**How (2026-12-01):**
- Zellij saves the foreground command line of each pane (confirmed in a test
  session: a bash script that does not `exec` is saved as
  `bash <script> <args>`, not as its child process).
- `claude()` in `home/.zshrc` runs `~/.claude/bin/claude-pane <uuid>` inside
  zellij. Subcommands and `-p`/`-h`/`-v` bypass it.
- `claude-pane` passes `--settings` with a SessionStart hook
  (`~/.claude/hooks/claude-pane-record.sh`). The hook writes the session id and
  cwd to `~/.local/state/claude-pane/<uuid>` on start, `/clear` and `/resume`.
  Nothing goes in `~/.claude/settings.json`, so a new machine needs only
  `stow claude home` and a normal claude install.
- On the next run, `claude-pane` runs `claude --resume <id>`. If the id is
  invalid, the transcript is gone, or resume exits 1, it starts a new session.

**Tried / didn't work:**
- `zellij action new-pane --in-place --pane-id <id>` works for a normal pane
  but zellij ignored it for panes inside a stack (no pane created). Adding a
  pane with `--stacked --tab-id <id> --start-suspended` works.
- `--no-focus` with `--stacked` still moved the focus in the stack.

**Note:** `claude/.claude/bin` and `claude/.claude/hooks` match `.claude` in
`.gitignore`, so they need `git add -f`.

---

## 🟩 2026-12-01 pull from the Omarchy MacBook (commits 24a37b9, 3c66c15, 59cf0f5)
Applied the steps that `347ffe9` put in `CLAUDE.md`, then removed that section.
- **zsh package move:** `~/.zshrc` and
  `~/.oh-my-zsh/custom/themes/bira-status.zsh-theme` were dangling links into
  `home/`. Removed both links, `stow --no-folding zsh`, `stow -R home`.
  `scripts/stow-audit.sh`: linked 383, drifted 0, not stowed 0.
  `alias i sup` gives the dnf5/dnf versions.
- **SUPER+Z:** `hyprctl binds` shows SUPER+Z = `toggle_special` only. SUPER+S
  has no binding. No `hyprctl reload` (Hyprland reloads on file change).
- **espanso:** after `systemctl --user restart espanso`, the detection and
  inject workers log `L=us`. The daemon still logs one
  `WARN keyboard layout watcher couldn't determine active layout`. Harmless:
  the workers use the explicit layout. Unit left on the wait-loop, as the
  steps said.
- **Not merged to master on purpose:** the `theme` lines in
  `zellij/.config/zellij/config.kdl` differ per machine (`noctalia` here,
  `omarchy` on the MacBook) and the `noctalia-theme-applied` stamp changes on
  every theme apply. Do not commit the stamp: it conflicts on every merge of
  master into `omarchy`.

