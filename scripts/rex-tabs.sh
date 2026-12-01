#!/bin/bash
# List Rex tabs by the title of their program, and move tabs into their own sessions.
#
#   rex-tabs.sh list  [-s SESSION]              tabs with window ID, label and program title
#   rex-tabs.sh move  WINDOW TARGET [-s SESSION] move WINDOW to session TARGET, created if missing;
#                                                a source session left with no tab is removed
#   rex-tabs.sh split [-s SESSION] [-n]          move every other tab to a session named after its title
#
# SESSION defaults to the session that holds $REX_BLOCK. split leaves the tab that
# holds $REX_BLOCK in place, and -n prints the moves without making them.
# Run it outside the Claude Code sandbox: the sandbox blocks the Rex server socket.

set -euo pipefail

die() { printf 'rex-tabs: %s\n' "$*" >&2; exit 1; }
command -v jq >/dev/null || die "jq is not installed"

SESSION=""
DRY=0

# Claude Code prefixes its title with a status glyph such as ✳ or a spinner frame.
clean_title() { sed -E 's/^[^[:alnum:]]+//'; }

slug() {
  tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+|-+$//g' | cut -d- -f1-4
}

inspect() {
  if [ -n "$SESSION" ]; then rex session inspect "$SESSION" --json; else rex session inspect --json; fi
}

# Block and window targets resolve only inside the session named by -s, or the caller's own.
block_title() {
  rex block call -s "$1" -b "$2" title </dev/null 2>/dev/null | jq -r '.title // ""' | clean_title
}

# Prints: session_id <TAB> window_id <TAB> label <TAB> focused block_id
windows() {
  inspect | jq -r '.session_id as $s | .windows[] | [$s, .window_id, .label, (.focused_block_id // .layers[0].blocks[0].block_id)] | @tsv'
}

session_exists() {
  rex ls --json | jq -e --arg s "$1" '.sessions[] | select(.label == $s or .session_id == $s)' >/dev/null
}

move_window() {
  local source=$1 window=$2 target=$3 created placeholder
  if [ "$DRY" -eq 1 ]; then
    printf 'would move %s -> %s\n' "$window" "$target"
    return
  fi
  if session_exists "$target"; then
    rex window move -s "$source" "$window" --to "$target" </dev/null
    printf 'moved %s -> %s\n' "$window" "$target"
    return
  fi
  # rex new always opens a first tab, so it is closed once the moved tab is in place.
  created=$(rex new "$target" --window rex-tabs-placeholder --json </dev/null)
  placeholder=$(printf '%s' "$created" | jq -er '.initial_windows[0].window_id')
  rex window move -s "$source" "$window" --to "$target" </dev/null
  rex window close -s "$target" "$placeholder" </dev/null
  printf 'moved %s -> %s (new session)\n' "$window" "$target"
}

# Rex keeps a session after its last tab leaves.
kill_if_empty() {
  local count
  count=$(rex session inspect "$1" --json </dev/null | jq '.windows | length')
  if [ "$count" -eq 0 ]; then
    rex kill "$1" </dev/null
    printf 'removed empty session %s\n' "$1"
  fi
}

cmd_list() {
  local session window label block
  while IFS=$'\t' read -r session window label block; do
    printf '%s\t%s\t%s\n' "$window" "$label" "$(block_title "$session" "$block")"
  done < <(windows)
}

cmd_split() {
  local session window label block title target own_window=""
  if [ -n "${REX_BLOCK:-}" ]; then
    own_window=$(rex block ls --json </dev/null | jq -r --arg b "$REX_BLOCK" '.blocks[] | select(.block_id == $b) | .window_id')
  fi
  while IFS=$'\t' read -r session window label block; do
    [ "$window" = "$own_window" ] && continue
    title=$(block_title "$session" "$block")
    if [ -z "$title" ]; then
      printf 'skip %s (%s): no title\n' "$window" "$label" >&2
      continue
    fi
    target=$(printf '%s' "$title" | slug)
    [ -n "$target" ] || { printf 'skip %s: title gives no name\n' "$window" >&2; continue; }
    move_window "$session" "$window" "$target"
  done < <(windows)
}

sub=${1:-}
[ -n "$sub" ] || die "usage: rex-tabs.sh list|move|split [options] (see the header of this file)"
shift

args=()
while [ $# -gt 0 ]; do
  case $1 in
    -s) SESSION=${2:?-s needs a session}; shift 2 ;;
    -n) DRY=1; shift ;;
    *) args+=("$1"); shift ;;
  esac
done

case $sub in
  list) cmd_list ;;
  move)
    [ "${#args[@]}" -eq 2 ] || die "usage: rex-tabs.sh move WINDOW TARGET [-s SESSION]"
    source=$(inspect | jq -r '.session_id')
    move_window "$source" "${args[0]}" "${args[1]}"
    [ "$DRY" -eq 1 ] || kill_if_empty "$source"
    ;;
  split) cmd_split ;;
  *) die "unknown command: $sub" ;;
esac
