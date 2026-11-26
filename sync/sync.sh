#!/usr/bin/env bash
# Keep this mirror in sync with cursor/plugins/pstack.
#
#   sync/sync.sh check    exit 0 = up to date, exit 10 = upstream moved (prints old/new rev)
#   sync/sync.sh pull     refresh the `upstream` branch, merge it into `main`, print the
#                         Cursor-ism report for the upstream delta. Leaves conflicts in place.
#   sync/sync.sh report   print Cursor-specific lines added upstream since the last sync
#   sync/sync.sh push     push main + upstream to every configured remote; a failure
#                         on one remote does not skip the others but exits non-zero
#
# Mechanics are deterministic; judgment (conflict resolution, rewriting new
# Cursor-only instructions) is the sync agent's job. See MIRROR.md.
set -euo pipefail

UPSTREAM_URL=${PSTACK_UPSTREAM_URL:-https://github.com/cursor/plugins.git}
UPSTREAM_DIR=pstack
BUNDLED_FILE=sync/bundled.txt
REPO=$(git rev-parse --show-toplevel)
WORK=${PSTACK_SYNC_WORK:-/tmp/pstack-sync}
CLONE=$WORK/cursor-plugins
UPWT=$WORK/upstream-wt
REV_FILE=$REPO/.upstream-rev
# Sibling skills pstack calls (see sync/bundled.txt), read from the checked-out branch.
BUNDLED=$(grep -vE '^\s*(#|$)' "$REPO/$BUNDLED_FILE" 2>/dev/null || true)
CURSORISMS='\.cursor/|\.cursor-plugin|\.mdc\b|agent-transcripts|cursor-team-kit|create-skill|\bAskQuestion\b|\bTask\b tool|subagent_type: *"?generalPurpose|environment: *"cloud"|cloud_base_branch|[Cc]ursor cloud|[Bb]ugbot|cursor\.com|cursor agent|[Cc]ustom [Mm]ode|add-plugin|Use as Mode'

cd "$REPO"

fetch_upstream() {
  mkdir -p "$WORK"
  # A partial cache (tmp cleaners strip HEAD/config from old files) fails rev-parse; re-clone it.
  if [ -d "$CLONE/.git" ] && git -C "$CLONE" rev-parse -q --verify HEAD >/dev/null 2>&1 \
     && [ -f "$CLONE/$UPSTREAM_DIR/.cursor-plugin/plugin.json" ]; then
    git -C "$CLONE" fetch -q --depth 1 origin main && git -C "$CLONE" reset -q --hard origin/main
  else
    rm -rf "$CLONE"
    git clone -q --depth 1 --filter=blob:none --sparse "$UPSTREAM_URL" "$CLONE"
  fi
  # shellcheck disable=SC2086
  git -C "$CLONE" sparse-checkout set "$UPSTREAM_DIR" $BUNDLED
  NEW_REV=$(git -C "$CLONE" rev-parse --short HEAD)
  NEW_VER=$(sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' "$CLONE/$UPSTREAM_DIR/.cursor-plugin/plugin.json")
  OLD_REV=$(cat "$REV_FILE" 2>/dev/null || echo none)
}

cmd_check() {
  fetch_upstream
  if [ "$NEW_REV" = "$OLD_REV" ]; then
    echo "up to date: cursor/plugins/pstack @ $OLD_REV (v$NEW_VER)"; exit 0
  fi
  echo "upstream moved: $OLD_REV -> $NEW_REV (v$NEW_VER)"
  # Did pstack/ itself change? cursor/plugins holds other plugins too.
  if [ "$OLD_REV" != none ] && git -C "$CLONE" fetch -q --depth 1 origin "$OLD_REV" 2>/dev/null; then
    # A path newly added to bundled.txt is missing from `upstream`: that is a change too.
    local missing=0 path
    for path in $BUNDLED; do
      git cat-file -e "upstream:skills/$(basename "$path")/SKILL.md" 2>/dev/null || missing=1
    done
    # shellcheck disable=SC2086
    if [ "$missing" = 0 ] && git -C "$CLONE" diff --quiet "$OLD_REV" HEAD -- "$UPSTREAM_DIR" $BUNDLED; then
      echo "no changes under $UPSTREAM_DIR/ or the bundled skills; recording new rev only"
      printf '%s\n' "$NEW_REV" > "$REV_FILE"; exit 0
    fi
  fi
  exit 10
}

# Lay the bundled sibling skills over the upstream worktree at skills/<name>/.
bundle_siblings() {
  local path name
  for path in $BUNDLED; do
    name=$(basename "$path")
    [ -f "$CLONE/$path/SKILL.md" ] || { echo "bundled skill $path not found upstream" >&2; exit 3; }
    [ ! -e "$CLONE/$UPSTREAM_DIR/skills/$name" ] || { echo "bundled skill $name collides with pstack/skills/$name" >&2; exit 3; }
    rsync -a --delete "$CLONE/$path/" "$UPWT/skills/$name/"
    [ -e "$UPWT/skills/$name/LICENSE" ] || cp "$CLONE/${path%%/*}/LICENSE" "$UPWT/skills/$name/LICENSE"
  done
}

cmd_pull() {
  fetch_upstream
  [ -z "$(git status --porcelain)" ] || { echo "working tree not clean; commit or stash first" >&2; exit 2; }
  git switch -q main
  PREV_UP=$(git rev-parse upstream)
  rm -rf "$UPWT"; git worktree prune
  git worktree add -q "$UPWT" upstream
  local excludes=() path
  for path in $BUNDLED; do excludes+=(--exclude "/skills/$(basename "$path")/"); done
  # Excluded folders are left alone by --delete; bundle_siblings refreshes them.
  rsync -a --delete --exclude .git ${excludes[@]+"${excludes[@]}"} "$CLONE/$UPSTREAM_DIR/" "$UPWT/"
  bundle_siblings
  if [ -n "$(git -C "$UPWT" status --porcelain)" ]; then
    git -C "$UPWT" add -A
    git -C "$UPWT" commit -q -m "upstream: cursor/plugins/pstack @ $NEW_REV ($NEW_VER)"
  fi
  git worktree remove --force "$UPWT"
  printf '%s\n' "$NEW_REV" > "$REV_FILE"
  BEFORE=$(git rev-parse HEAD)
  if git merge --no-edit -m "Sync upstream cursor/plugins/pstack @ $NEW_REV ($NEW_VER)" upstream; then
    cp agents/comment-sicko.md skills/no-comments/references/comment-sicko.md
    git add -A
    if [ "$(git rev-parse HEAD)" != "$BEFORE" ]; then git commit -q --amend --no-edit
    elif ! git diff --cached --quiet; then git commit -q -m "Record upstream rev $NEW_REV"; fi
    echo "MERGED cleanly. Now review the report below and rewrite any new Cursor-only instructions."
  else
    cp agents/comment-sicko.md skills/no-comments/references/comment-sicko.md || true
    git add .upstream-rev skills/no-comments/references/comment-sicko.md
    echo "CONFLICTS. Resolve them (keep upstream's new meaning, reapply the harness-neutral wording), then: git add -A && git commit"
  fi
  echo; echo "== Upstream delta (files) =="; git diff --stat "$PREV_UP" upstream | tail -n 40
  echo; cmd_report "$PREV_UP"
}

cmd_report() {
  local base=${1:-}; [ -n "$base" ] || base='upstream@{1}'
  echo "== New Cursor-specific lines added upstream since $base =="
  git diff "$base" upstream -- skills agents docs README.md automations \
    | grep -E '^\+' | grep -vE '^\+\+\+' | grep -nE "$CURSORISMS" || echo "(none)"
  echo
  echo "== Files added upstream (new skills need a full read) =="
  git diff --diff-filter=A --name-only "$base" upstream || true
}

cmd_push() {
  local rc=0 remote
  for remote in $(git remote); do
    echo "== push $remote =="
    git push "$remote" main upstream || { echo "push to $remote FAILED" >&2; rc=1; }
  done
  return $rc
}

case "${1:-}" in
  check) cmd_check ;;
  pull) cmd_pull ;;
  report) cmd_report "${2:-}" ;;
  push) cmd_push ;;
  *) sed -n '2,12p' "$0"; exit 1 ;;
esac
