#!/usr/bin/env bash
# Wait until the login keyring (ksecretd, collection "kdewallet") is on the
# session bus and unlocked, then exit 0. Exit 1 after the timeout.
#
# Used as ExecStartPre= by user units that read a secret with secret-tool
# (rclone-gdrive, restic-mount). Why it exists: those units start from
# default.target, which can run before Hyprland runs pam_kwallet_init. Calling
# secret-tool then makes D-Bus activate a SECOND ksecretd with a locked wallet
# and a password prompt. See docs/problems.md -> "tuigreet: fingerprint login,
# then a second password prompt" (2026-10-14 section).
#
# The check never calls org.freedesktop.secrets until a process already owns
# the name, so it cannot trigger that activation itself.
set -u
timeout=${1:-120}
for ((i = 0; i < timeout; i++)); do
    if busctl --user list --no-legend 2>/dev/null \
        | awk '$1 == "org.freedesktop.secrets" && $2 ~ /^[0-9]+$/ {ok=1} END {exit !ok}'; then
        locked=$(busctl --user get-property org.freedesktop.secrets \
            /org/freedesktop/secrets/aliases/default \
            org.freedesktop.Secret.Collection Locked 2>/dev/null)
        [ "$locked" = "b false" ] && exit 0
    fi
    sleep 1
done
echo "keyring not unlocked after ${timeout}s" >&2
exit 1
