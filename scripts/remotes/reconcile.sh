#!/usr/bin/env bash
# Bring the on-demand remotes into the state that matches what is reachable.
# Run every minute by remotes-reconcile.timer. Safe to run by hand at any time.
#
# Why polling: devices come and go (Tailscale switched off, phone away, laptop
# suspended). There is no single event for "jjserver is back". Checking once a
# minute and fixing the difference is simple and always converges. Same
# reasoning as "reconcile-on-wake" in ~/server/docs/ARCHITECTURE.md.
#
# Remotes handled here:
#   restic-mount.service  ~/backups, restic over SFTP to jjserver.
#       jjserver reachable and mount missing or broken -> start / restart.
#       jjserver unreachable and mount running         -> stop, so ~/backups
#           is an empty folder instead of returning I/O errors.
#   KDE Connect phone     reachable and not mounted -> mount.
#
# Not handled here (already graceful): /mnt/pve-prod/* are systemd automounts
# (fstab, soft CIFS, 20 s mount timeout); ~/GoogleDrive is rclone with its own
# timeouts.
#
# Every action is logged: journalctl --user -u remotes-reconcile
set -u

# ── Backups (restic) ──────────────────────────────────────────────────────
JJSERVER=jjserver.tail2d486a.ts.net
BACKUPS=$HOME/backups

reachable() { timeout 3 bash -c "exec 3<>/dev/tcp/$1/$2" 2>/dev/null; }

if reachable "$JJSERVER" 22; then
    if ! systemctl --user -q is-active restic-mount.service; then
        echo "backups: jjserver reachable, starting restic-mount"
        systemctl --user start --no-block restic-mount.service
    else
        # Health check: restic's SFTP backend is one `ssh jjserver -s sftp`
        # child process. When the connection drops, that child exits and
        # restic never starts a new one; the mount then returns I/O errors.
        # A file listing is NOT a reliable test: restic answers the snapshot
        # list (and cached trees) from memory even with the link dead.
        main=$(systemctl --user show -p MainPID --value restic-mount.service)
        if [ "${main:-0}" -gt 0 ] && mountpoint -q "$BACKUPS" \
            && ! pgrep -P "$main" -x ssh >/dev/null; then
            echo "backups: SSH link to jjserver gone, restarting restic-mount"
            systemctl --user restart --no-block restic-mount.service
        fi
    fi
else
    if systemctl --user -q is-active restic-mount.service; then
        echo "backups: jjserver unreachable, stopping restic-mount"
        systemctl --user stop --no-block restic-mount.service
    fi
fi

# ── Phone (KDE Connect) ───────────────────────────────────────────────────
# Mount every paired, reachable device whose filesystem is not mounted yet.
if command -v kdeconnect-cli >/dev/null && busctl --user status org.kde.kdeconnect >/dev/null 2>&1; then
    for id in $(kdeconnect-cli -a --id-only 2>/dev/null); do
        obj=/modules/kdeconnect/devices/$id/sftp
        mounted=$(busctl --user call org.kde.kdeconnect "$obj" org.kde.kdeconnect.device.sftp isMounted 2>/dev/null)
        if [ "$mounted" = "b false" ]; then
            echo "phone $id: reachable, mounting"
            busctl --user call --timeout=30 org.kde.kdeconnect "$obj" \
                org.kde.kdeconnect.device.sftp mountAndWait >/dev/null 2>&1 \
                || echo "phone $id: mount failed"
        fi
    done
fi
exit 0
