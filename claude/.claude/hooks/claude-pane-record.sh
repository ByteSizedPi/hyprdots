#!/usr/bin/env bash
# SessionStart hook for ~/.claude/bin/claude-pane. If claude runs under
# claude-pane, record the current session id and cwd for that pane key.
# Line 1 = session id, line 2 = cwd.
#
# This hook must never block or break claude start. Every failure path
# exits 0 without output.
[[ -n ${CLAUDE_PANE_KEY:-} ]] || exit 0
[[ $CLAUDE_PANE_KEY =~ ^[A-Za-z0-9._-]+$ ]] || exit 0 # key is a file name
command -v jq >/dev/null 2>&1 || exit 0

input=$(cat) || exit 0
sid=$(jq -r '.session_id // empty' <<<"$input" 2>/dev/null) || exit 0
cwd=$(jq -r '.cwd // empty' <<<"$input" 2>/dev/null) || exit 0
[[ -n $sid ]] || exit 0

dir=${XDG_STATE_HOME:-$HOME/.local/state}/claude-pane
mkdir -p "$dir" 2>/dev/null || exit 0

# Write to a temp file and rename, so a crash never leaves half a file.
tmp=$(mktemp "$dir/.tmp.XXXXXX" 2>/dev/null) || exit 0
if printf '%s\n%s\n' "$sid" "$cwd" >"$tmp" 2>/dev/null; then
    mv -f "$tmp" "$dir/$CLAUDE_PANE_KEY" 2>/dev/null
fi
rm -f "$tmp" 2>/dev/null

# Remove keys that no pane used for 180 days (claude-pane touches its file
# on every run), and temp files left by a crash.
find "$dir" -maxdepth 1 -type f \( -mtime +180 -o -name '.tmp.*' -mmin +60 \) -delete 2>/dev/null
exit 0
