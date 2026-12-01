#!/usr/bin/env bash
# Warm the remote locations that file managers (Luciole, Dolphin) touch, so the
# first click on Network or GoogleDrive after login does not wait on cold
# backends. Run by fm-warmup.service at idle CPU/IO priority.
#
# Each step prints how long it took. Read the result with:
#   journalctl --user -u fm-warmup -b
set -u

step() {
    local name=$1; shift
    local t0=$EPOCHREALTIME
    "$@" >/dev/null 2>&1
    local rc=$?
    printf '%-28s %6.2f s  (exit %d)\n' "$name" "$(echo "$EPOCHREALTIME - $t0" | bc)" "$rc"
}

# Wait for the network, but do not block forever on a plane.
step "network online"        nm-online -q -t 120

# Start gvfsd and the udisks2 volume monitor (Places sidebar entries).
step "gvfs volume monitors"  gio mount -l

# Start gvfsd-network, gvfsd-dnssd and gvfsd-wsdd. Discovery is async, so give
# the backends time to find servers, then list again to fill their cache.
step "network:/// (spawn)"   timeout 60 gio list network:///
sleep 15
step "network:/// (filled)"  timeout 60 gio list network:///

# GoogleDrive: rclone-gdrive.service already mounted it (this unit runs after
# it). Read the top two levels so the kernel and rclone dir caches are warm.
gd="$HOME/GoogleDrive"
if mountpoint -q "$gd"; then
    step "GoogleDrive stat -f"   timeout 60 stat -f "$gd"
    step "GoogleDrive depth 2"   timeout 120 find "$gd" -maxdepth 2 -printf ''
else
    echo "GoogleDrive not mounted, skipped"
fi
