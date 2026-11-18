#!/usr/bin/env bash
# Old versions never offer every entry: when the current version cannot be resolved, the newest
# is kept; mtime keep picks a real entry; each entry is listed once; dangling symlinks still count.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
V=$T/.local/share/claude/versions
mkdir -p "$V"; touch "$V/1.0.0" "$V/2.0.0"; ln -s "$T/nowhere" "$V/0.9.0"
B=$T/.vscode-server/bin
# The most recently used build sorts lowest by name, so only mtime can pick it.
mkdir -p "$B/bbb"; sleep 1; mkdir -p "$B/aaa"; sleep 1; mkdir -p "$B/x
y"
D=$T/.gradle/wrapper/dists
mkdir -p "$D/gradle-7.0" "$D/gradle-8.0" "$D/a
gradle-7.0"
fail=0
tsv=$(cd "$T" && HOME=$T CB_OS=linux PATH=/usr/bin:/bin "$CB" -t)
t() { printf '%s\n' "$tsv" | awk -F'\t' -v p="$1" '$4==p' | wc -l; }
[ "$(t "$V/2.0.0")" -eq 0 ] || { echo "FAIL: newest Claude Code offered with no launcher"; fail=1; }
[ "$(t "$V/1.0.0")" -eq 1 ] || { echo "FAIL: old Claude Code not offered"; fail=1; }
[ "$(t "$V/0.9.0")" -eq 1 ] || { echo "FAIL: dangling version symlink not offered"; fail=1; }
[ "$(t "$B/aaa")" -eq 0 ] || { echo "FAIL: most recent server build offered"; fail=1; }
[ "$(t "$B/bbb")" -eq 1 ] || { echo "FAIL: old server build not offered"; fail=1; }
[ "$(t "$D/gradle-7.0")" -eq 1 ] || { echo "FAIL: gradle-7.0 listed $(t "$D/gradle-7.0") times"; fail=1; }
[ $fail -eq 0 ] && echo PASS
exit $fail
