#!/bin/bash
# shellcheck disable=SC2088  # "~/..." is literal output.
# What -p offers in your project trees, for a person to review (tests/macos_check.sh runs it):
#   FAIL   a row whose dir git tracks (vendored: npm install may not bring it back)
#   INFO   rows the version before the last change to cacheback offered and this one does not,
#          with the project files next to each (names only), so a wrong drop shows
#   INFO   rows this version offers and that one did not
#   SKIP   what could not be compared or checked, and why
#   ERROR  a cacheback run that failed
# Both versions run with -t: they only list, never delete. A row that only moved past the top
# 30 (bigger rows came or went) is checked on its own and called that, not dropped or new.
# Usage: tests/p_review.sh [-b COMMIT | -o OLD_CACHEBACK] ROOT...
# Exit: 0 nothing to fix, 1 a FAIL line, 2 a cacheback run failed, 3 git not found.
# Not named test_*.sh: it reads your real project trees.
R=$(cd "$(dirname "$0")/.." && pwd)
base=""; old=""
case $1 in
  -b) base=$2; shift 2 ;;
  -o) old=$2; shift 2 ;;
esac
S=$(mktemp -d) || exit 1; trap 'rm -rf "$S"' EXIT
args=()
for r in "$@"; do
  if [ -d "$r" ]; then args+=(-p "$r"); else echo "not found: $r"; fi
done
git=1; command -v git >/dev/null 2>&1 || git=0
# The old version: a file, or cacheback at a commit (by default the one before its last change).
if [ -z "$old" ] && [ $git -eq 1 ]; then
  [ -n "$base" ] || base=$(git -C "$R" log -n 2 --format=%h -- cacheback 2>/dev/null | sed -n 2p)
  # A shallow clone has no commit before the last change; git show ":cacheback" would read the
  # index (this version) and compare it with itself.
  if [ -n "$base" ] && git -C "$R" rev-parse -q --verify "$base^{commit}" >/dev/null &&
      git -C "$R" show "$base:cacheback" > "$S/old" 2>/dev/null; then
    old=$S/old; chmod +x "$old"
    echo "compared with $base: $(git -C "$R" log -n 1 --format=%s "$base")"
  else
    echo "SKIP  not compared: no commit ${base:-before the last change to cacheback} in this clone"
  fi
elif [ -n "$old" ]; then
  echo "compared with $old"
  if cp "$old" "$S/old" && chmod +x "$S/old"; then old=$S/old; else echo "cannot read $old" >&2; exit 2; fi
fi
[ ${#args[@]} -gt 0 ] || exit 0
rows() { # cacheback args... -> its project TARGETs, sorted; a failed run stops the review
  local cb=$1 rc; shift
  "$cb" -t "$@" > "$S/out" 2> "$S/err"; rc=$?
  if [ $rc -ne 0 ]; then { echo "ERROR  cacheback -t exit $rc ($cb):"; cat "$S/err"; } >&2; exit 2; fi
  awk -F'\t' '$2=="project"{print $4}' "$S/out" | LC_ALL=C sort
}
offers() { rows "$1" -p "$2" | grep -qxF -- "$2"; }   # cacheback dir: true if it offers dir alone
tilde() { case $1 in "$HOME"/*) printf '~/%s' "${1#"$HOME"/}" ;; *) printf '%s' "$1" ;; esac; }
rows "$R/cacheback" "${args[@]}" > "$S/new" || exit 2
rc=0
if [ $git -eq 1 ]; then
  while IFS= read -r d; do
    [ -n "$(git -C "${d%/*}" ls-files -- "${d##*/}" 2>/dev/null | head -1)" ] || continue
    echo "FAIL  -p offers a dir that git tracks: $(tilde "$d")"; rc=1
  done < "$S/new"
fi
if [ -n "$old" ]; then
  rows "$old" "${args[@]}" > "$S/was" || exit 2
  LC_ALL=C comm -23 "$S/was" "$S/new" > "$S/gone"; LC_ALL=C comm -13 "$S/was" "$S/new" > "$S/came"
  while IFS= read -r d; do
    if offers "$R/cacheback" "$d"; then echo "INFO  still offered, now below the top 30: $(tilde "$d")"; continue; fi
    next=""
    for f in package.json deno.json deno.jsonc pnpm-workspace.yaml Cargo.toml pom.xml build.sbt \
        next.config.js next.config.mjs next.config.cjs next.config.ts turbo.json settings.gradle \
        settings.gradle.kts build.gradle build.gradle.kts gradlew pubspec.yaml Podfile Podfile.lock \
        pyproject.toml setup.py requirements.txt; do
      [ -e "${d%/*}/$f" ] && next+=" $f"
    done
    echo "INFO  no longer offered: $(tilde "$d") (next to it:${next:- none})"
  done < "$S/gone"
  while IFS= read -r d; do
    if offers "$old" "$d"; then echo "INFO  offered before too, now in the top 30: $(tilde "$d")"; continue; fi
    echo "INFO  newly offered: $(tilde "$d")"
  done < "$S/came"
fi
if [ $git -eq 0 ]; then echo "SKIP  not compared and not checked for dirs git tracks: git not found"; exit 3; fi
exit $rc
