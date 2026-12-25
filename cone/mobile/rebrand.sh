#!/usr/bin/env bash
# Apply Cone's manifests to the Flutter sources for a single build, then
# restore the working copy. Run in a dedicated checkout.
#
#   cone/mobile/rebrand.sh apply     refuse a dirty source tree; write the iOS identity
#                                    (ios/Flutter/AppOverrides.xcconfig);
#                                    replacements (hash-checked), lines, the word rule (count-checked)
#   cone/mobile/rebrand.sh restore   every path apply may have written back to HEAD; Cone's xcconfig removed
#   cone/mobile/rebrand.sh finish    after a build: restore and verify the source tree
#   cone/mobile/rebrand.sh scan      after apply: no Buzz, BUZZ, Block or bee outside keep.tsv / exceptions.tsv
#   cone/mobile/rebrand.sh measure   on a clean tree: apply, print the user-visible "Buzz" left (target 0), restore
#   cone/mobile/rebrand.sh assert    after apply: identity, plists, pictures
#   cone/mobile/rebrand.sh check     apply, scan, measure, assert, restore — one verdict
#   cone/mobile/rebrand.sh count     on a clean tree: lines applied, strings.tsv rows printed, restored
#   cone/mobile/rebrand.sh hits      every hit the word rule would rewrite, with its text (for review)
#
# Run from anywhere; needs git and node (any current Node; no packages). The
# transform (cone/mobile/rebrand/transform.mjs) does the text work; this script
# does the whole-file replacements, the xcconfig and the git bookkeeping.
# Every failure names a path.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/../.."
REBRAND=cone/mobile/rebrand
TRANSFORM="$REBRAND/transform.mjs"
TEMPLATE=cone/mobile/AppOverrides.xcconfig
XCCONFIG=ios/Flutter/AppOverrides.xcconfig

die() { echo "rebrand: $*" >&2; exit 1; }

# replacements.tsv: path<TAB>sha256 — the upstream file's content at
# cone/mobile/UPSTREAM. The replacement is files/<path>.
replacement_rows() { awk 'NF && !/^#/' "$REBRAND/replacements.tsv"; }

verify_replacements() {
  local bad=0 rel sha have
  while IFS=$'\t' read -r rel sha; do
    [[ -f "$REBRAND/files/$rel" ]] || { echo "rebrand: $rel: no replacement at $REBRAND/files/$rel" >&2; bad=1; continue; }
    [[ -f "$rel" ]] || { echo "rebrand: $rel: replacement target missing upstream" >&2; bad=1; continue; }
    have="$(shasum -a 256 "$rel" | cut -d' ' -f1)"
    [[ "$have" == "$sha" ]] || { echo "rebrand: $rel: upstream content changed (sha256 $have, pinned $sha) — review the diff, carry it into $REBRAND/files/$rel, then update replacements.tsv" >&2; bad=1; }
  done < <(replacement_rows)
  (( bad == 0 )) || exit 1
}

apply_replacements() {
  local rel sha
  while IFS=$'\t' read -r rel sha; do
    cp "$REBRAND/files/$rel" "$rel"
  done < <(replacement_rows)
  echo "rebrand apply: $(replacement_rows | wc -l | tr -d ' ') files replaced"
}

all_paths() {
  { replacement_rows | cut -f1; node "$TRANSFORM" paths; } | sed '/^$/d' | sort -u
}

# Restore checks out every path apply wrote from HEAD, so apply refuses to start
# on uncommitted work it would erase (review of ConeDigital/cone-buzz#8).
mobile_changes() {
  git status --porcelain --untracked-files=all -- ios lib assets pubspec.yaml pubspec.lock
}

refuse_dirty() {
  local dirty
  dirty="$(mobile_changes)" || die "cannot read mobile status"
  [[ -z "$dirty" ]] || die "the tree is not clean under ios, lib or assets; commit, stash or restore first:"$'\n'"$dirty"
}

# The iOS identity goes through upstream's supported, gitignored override.
# A developer's own AppOverrides.xcconfig is never overwritten or removed.
verify_xcconfig() {
  [[ ! -L "$XCCONFIG" ]] || die "$XCCONFIG is a symlink; leaving it untouched"
  local worktree=ios/Flutter/WorktreeOverrides.xcconfig
  [[ ! -e "$worktree" && ! -L "$worktree" ]] || die "$worktree exists; use a clean checkout"
  if [[ -e "$XCCONFIG" ]]; then
    die "$XCCONFIG exists; move it away first — apply never overwrites it"
  fi
  git check-ignore -q "$XCCONFIG" || die "$XCCONFIG is not gitignored upstream any more; the identity would show as a change"
}

write_xcconfig() {
  cp "$TEMPLATE" "$XCCONFIG"
  echo "rebrand apply: $XCCONFIG written from $TEMPLATE"
}

remove_xcconfig() {
  if [[ -e "$XCCONFIG" ]]; then
    if cmp -s "$XCCONFIG" "$TEMPLATE"; then rm -f "$XCCONFIG"
    else echo "rebrand restore: $XCCONFIG is not Cone's; left in place" >&2
    fi
  fi
}

cmd_apply() {
  refuse_dirty
  verify_replacements
  verify_xcconfig
  # Hash checks may take time. Recheck for local edits before writing.
  refuse_dirty
  # Only the process that accepted a clean tree can roll back a partial apply.
  mkdir "$state" || die "unfinished apply, check $state before retrying"
  trap 'rollback >/dev/null' EXIT
  write_xcconfig
  apply_replacements
  node "$TRANSFORM" apply
  snapshot > "$state/applied"
  trap 'cmd_restore >/dev/null' EXIT
}

# The state is local to this worktree. A restore invoked without an apply,
# or after editing an applied file, must never discard someone's work.
state="$(git rev-parse --git-path cone-mobile-apply)"
snapshot() {
  local listed
  listed="$(all_paths)" || return 1
  git rev-parse HEAD || return 1
  printf '%s\n' "$listed" || return 1
  printf '%s\n' "$listed" | git hash-object --stdin-paths || return 1
  git hash-object "$XCCONFIG"
}

rollback() {
  local listed p
  local paths=()
  listed="$(all_paths)" || die "cannot enumerate applied files"
  while IFS= read -r p; do
    case "$p" in ios/*|lib/*|assets/*) ;; *) die "unexpected path $p" ;; esac
    git ls-files --error-unmatch "$p" >/dev/null 2>&1 && paths+=("$p")
  done <<<"$listed"
  if (( ${#paths[@]} )); then git restore --worktree -- "${paths[@]}" || die "restore failed"; fi
  if [[ -d "$state" ]]; then
    remove_xcconfig
    rm -f "$state/applied"
    rmdir "$state"
  fi
  echo "rebrand restore: ok (${#paths[@]} paths)"
}

cmd_restore() {
  [[ -d "$state" ]] || { echo "rebrand restore: nothing applied"; return 0; }
  [[ -f "$state/applied" ]] || die "incomplete apply, inspect before restoring"
  local current
  current="$(snapshot)" || die "cannot read applied files"
  if ! git diff --cached --quiet -- ios lib assets || [[ "$current" != "$(cat "$state/applied")" ]]; then
    die "edits after apply, leaving files in place"
  fi
  rollback
}

# Upstream uses Swift packages. Never discard changes to dependency locks.
cmd_finish() {
  local left
  cmd_restore
  left="$(mobile_changes)" || die "cannot read mobile status"
  [[ -z "$left" ]] || die "source tree is not clean after the build:"$'\n'"$left"
  [[ ! -e "$XCCONFIG" ]] || die "$XCCONFIG is still there after the build"
  echo "rebrand finish: source tree is clean"
}

cmd_measure() {
  cmd_apply >/dev/null
  node "$TRANSFORM" measure
}

cmd_count() {
  refuse_dirty
  [[ ! -e "$state" ]] || die "unfinished apply"
  trap 'rollback >/dev/null' EXIT
  verify_replacements
  node "$TRANSFORM" apply-prefix >/dev/null
  node "$TRANSFORM" count
}

cmd_check() {
  cmd_apply
  trap 'cmd_restore' EXIT
  node "$TRANSFORM" scan
  node "$TRANSFORM" measure
  node "$TRANSFORM" assert
  echo "rebrand check: ok"
}

case "${1:-}" in
  apply) cmd_apply; trap - EXIT ;;
  restore) cmd_restore ;;
  scan) node "$TRANSFORM" scan ;;
  assert) node "$TRANSFORM" assert ;;
  measure) cmd_measure ;;
  count) cmd_count ;;
  hits) node "$TRANSFORM" hits ;;
  check) cmd_check ;;
  finish) cmd_finish ;;
  *) die "usage: cone/mobile/rebrand.sh apply|restore|finish|scan|measure|assert|check|count|hits" ;;
esac
