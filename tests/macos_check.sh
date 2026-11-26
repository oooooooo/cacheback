#!/bin/bash
# shellcheck disable=SC2016,SC2086,SC2012  # $BASH_VERSION is for the inner shell; rc is a number; ls output is only shown.
# Checks cacheback on a real Mac in one run and writes everything to one log file to send back:
#   1. the machine: macOS, /bin/bash, the BSD tools cacheback probes, the home volume
#   2. syntax on /bin/bash 3.2
#   3. every test (tests/run.sh) with PATH cut to /usr/bin:/bin, so /bin/bash 3.2 and the BSD
#      tools run even when Homebrew's bash or GNU coreutils come first in your PATH
#   4. an APFS clone in a throwaway HOME: what -p reports for it
#   5. the real report of your home (-n and -t: neither asks to delete, so nothing is deleted),
#      and tests/p_review.sh on ~/src, ~/work and ~/ghq
#   6. optional, by hand: the checklist in a throwaway HOME, to see keys and drawing in your
#      terminal (docker there always fails, so no image is touched even if you press y)
# Usage: tests/macos_check.sh            (from the repo; about a minute plus the real scan)
# Not named test_*.sh: tests/run.sh must not run it.
unset DOCKER_CONTEXT
# Sections 4 and 6 run in a throwaway HOME, where docker must never be the real one.
NODOCKER=(env DOCKER_HOST=unix:///nonexistent/cacheback-check.sock DOCKER_CONFIG=/nonexistent/cacheback-check)
cd "$(dirname "$0")/.." || exit 1
REPO=$PWD; CB=$REPO/cacheback; ND=$REPO/tests/nodocker
LOG=${TMPDIR:-/tmp}/cacheback-macos-check-$(date +%Y%m%d-%H%M%S).log
S=$(mktemp -d) || exit 1; trap 'rm -rf "$S"' EXIT
# Asked before output goes through tee, which is not a terminal.
TTY=0; [ -t 0 ] && [ -t 1 ] && TTY=1
exec > >(tee "$LOG") 2>&1
RES=()
res() { RES+=("$1  $2"); echo "--> $1  $2"; }
sec() { printf '\n===== %s =====\n' "$1"; }
probe() { printf '%-34s ' "$1:"; if eval "$2" >/dev/null 2>&1; then echo yes; else echo no; fi; }
# Asked now, not after the long run: a question at the end scrolls by, and an Enter pressed
# while waiting answers it.
a=n
if [ $TTY -eq 1 ]; then
  printf 'At the end, open the checklist to try it by hand (a few minutes)? [y/N] '; read -r a </dev/tty
fi

sec "1. Machine"
sw_vers 2>/dev/null || echo "sw_vers: not found (not macOS?)"
uname -a
echo "/bin/bash: $(/bin/bash -c 'echo $BASH_VERSION')"
echo "bash that cacheback's shebang finds with PATH=/usr/bin:/bin: $(PATH=/usr/bin:/bin /usr/bin/env bash -c 'echo $BASH_VERSION')"
echo "bash first in your PATH: $(command -v bash) $(bash -c 'echo $BASH_VERSION')"
for t in find stat du awk xargs sort sed date df stty zsh; do printf '%-6s %s\n' "$t" "$(PATH=/usr/bin:/bin command -v $t)"; done
echo "-- what cacheback probes (with PATH=/usr/bin:/bin):"
(
  PATH=/usr/bin:/bin
  probe "stat -c (GNU) works" 'command stat -c %Y /'
  probe "stat -f (BSD) works" 'command stat -f %m /'
  probe "du -l (hard links once) works" 'command du -skl /dev/null'
  probe "xargs -r works" 'command xargs -r true </dev/null'
  probe "find -H works" 'command find -H / -maxdepth 0'
  probe "find -ipath works" 'command find / -maxdepth 0 -ipath /'
  probe "find -false works" 'command find / -maxdepth 0 -false'
  probe "du -d works" 'command du -k -d 0 /dev/null'
  probe "date -r works (BSD)" 'command date -r 0 +%Y'
  probe "sort -V works" 'printf "1\n2\n" | command sort -V'
  printf '%-34s %s\n' "awk:" "$({ command awk --version || command awk -version; } 2>/dev/null | head -1)"
)
echo "-- home volume:"
df -Pk "$HOME" | tail -1
mount | grep -F " on $(df -P "$HOME" | tail -1 | awk '{print $NF}') " || true
diskutil info "$(df -P "$HOME" | tail -1 | awk '{print $NF}')" 2>/dev/null | grep -E 'Personality|Case|File System' || true
touch "$S/case"; if [ -e "$S/CASE" ]; then echo "TMPDIR volume: case-insensitive"; else echo "TMPDIR volume: case-sensitive"; fi
[ "$(/usr/bin/stat -f %d "$S" 2>/dev/null)" = "$(/usr/bin/stat -f %d "$HOME" 2>/dev/null)" ] && echo "TMPDIR is on the home volume" ||
  echo "TMPDIR is NOT on the home volume (clone check below may not reflect home)"

sec "2. Syntax on /bin/bash"
if /bin/bash -n "$CB"; then res PASS "/bin/bash -n cacheback"; else res FAIL "/bin/bash -n cacheback"; fi
for t in tests/*.sh; do /bin/bash -n "$t" || res FAIL "/bin/bash -n $t"; done

sec "3. Tests with PATH=/usr/bin:/bin"
start=$(date +%s)
if env -i HOME="$HOME" TMPDIR="${TMPDIR:-/tmp}" TERM="${TERM:-xterm}" PATH=/usr/bin:/bin:/usr/sbin:/sbin \
  /bin/bash tests/run.sh; then res PASS "tests/run.sh ($(( $(date +%s) - start )) s)"
else res FAIL "tests/run.sh ($(( $(date +%s) - start )) s): see the FAIL lines above"; fi

sec "4. APFS clone in a throwaway HOME"
H=$S/home; mkdir -p "$H/src/a/node_modules" "$H/src/b"
printf '{}' > "$H/src/a/package.json"; printf '{}' > "$H/src/b/package.json"
head -c 50000000 /dev/urandom > "$H/src/a/node_modules/big"
if cp -cR "$H/src/a/node_modules" "$H/src/b/node_modules" 2>/dev/null; then
  echo "b/node_modules is an APFS clone of a/node_modules (50 MB, no new blocks)"
  (cd "$H" && "${NODOCKER[@]}" HOME="$H" PATH="$ND:/usr/bin:/bin" "$CB" -t -m 1 -p "$H/src" 2>&1) | awk -F'\t' '$3=="delete"{print $1 " KB  " $5}'
  echo "(Expected: both rows count the full 50 MB; cacheback cannot tell a clone from a copy.)"
  res INFO "APFS clone measured (see section 4)"
else
  echo "cp -c failed: the volume is not APFS or cp has no -c"; res INFO "no APFS clone check"
fi

sec "5. Real report of your home (read-only; -n and -t never delete)"
# With PATH=/usr/bin:/bin, so /bin/bash 3.2 and the BSD tools walk your real files; docker
# (outside that PATH) is listed once more with your PATH: read-only commands only.
SYS=(env PATH=/usr/bin:/bin:/usr/sbin:/sbin)
start=$(date +%s); "${SYS[@]}" "$CB" -n -q; rc=$?
res "$([ $rc -eq 0 ] && echo PASS || echo FAIL)" "cacheback -n -q, /bin/bash and BSD tools: exit $rc, $(( $(date +%s) - start )) s"
start=$(date +%s); tsv=$("${SYS[@]}" "$CB" -t 2>"$S/t.err"); rc=$?
res "$([ $rc -eq 0 ] && echo PASS || echo FAIL)" "cacheback -t, /bin/bash and BSD tools: exit $rc, $(( $(date +%s) - start )) s, $(printf '%s\n' "$tsv" | grep -c .) records"
[ -s "$S/t.err" ] && { echo "-t wrote to stderr:"; cat "$S/t.err"; }
printf '%s\n' "$tsv" | awk -F'\t' '{n[$2 "/" $3]++} END {for (k in n) print "  " k ": " n[k]}'
bad=$(printf '%s\n' "$tsv" | awk -F'\t' -v h="$HOME/" '($3=="delete"||$3=="empty") && index($4, h)!=1')
# With no records (-t failed) there is nothing to check: not a pass.
if [ $rc -ne 0 ] || [ -z "$tsv" ]; then res FAIL "records inside \$HOME: not checked, -t gave no records"
elif [ -z "$bad" ]; then res PASS "every delete/empty record is inside \$HOME"; else res FAIL "delete/empty records outside \$HOME:"; echo "$bad"; fi
if command -v docker >/dev/null; then
  start=$(date +%s); "$CB" -n -q | sed -n '/=== Docker/,$p'; rc=${PIPESTATUS[0]}
  res "$([ $rc -eq 0 ] && echo PASS || echo FAIL)" "cacheback -n -q with your PATH ($(bash -c 'echo $BASH_VERSION')), Docker rows above: $(( $(date +%s) - start )) s"
fi
roots=()
for p in "$HOME/src" "$HOME/work" "$HOME/ghq"; do
    [ -d "$p" ] || continue
    roots+=("$p")
    start=$(date +%s); "${SYS[@]}" "$CB" -n -q -m 100000 -p "$p" | sed -n '/=== Regenerable build outputs/,$p'; rc=${PIPESTATUS[0]}
    res "$([ $rc -eq 0 ] && echo PASS || echo FAIL)" "cacheback -n -q -p ~/${p##*/}: $(( $(date +%s) - start )) s"
done
# What -p offers that git tracks, and what the last change to cacheback dropped or added.
if [ ${#roots[@]} -gt 0 ]; then
  echo "-- -p rows to review (tests/p_review.sh):"
  "${SYS[@]}" tests/p_review.sh "${roots[@]}"; rc=$?
  case $rc in
    0) res PASS "-p offers no dir that git tracks (INFO lines above: rows the last change dropped or added)" ;;
    1) res FAIL "-p offers a dir that git tracks: see the FAIL lines above" ;;
    3) res INFO "-p rows not reviewed: git not found" ;;
    *) res FAIL "tests/p_review.sh exit $rc: see the ERROR lines above" ;;
  esac
fi

sec "6. The checklist in your terminal (throwaway HOME, by hand)"
if [ $TTY -eq 0 ]; then echo "stdin or stdout is not a terminal: skipped"
elif [ "$a" != y ]; then echo "not asked for at the start: skipped"; fi
if [ "$a" = y ]; then
  mkdir -p "$H/Library/Logs/x" "$H/Library/Caches/someapp" "$H/src/c/node_modules/.pnpm/p" "$H/src/c/node_modules/react"
  printf '{}' > "$H/src/c/package.json"
  head -c 3000000 /dev/urandom > "$H/Library/Logs/x/a.log"; head -c 400000 /dev/urandom > "$H/Library/Logs/.hidden"
  head -c 2000000 /dev/urandom > "$H/Library/Caches/someapp/c"
  head -c 6000000 /dev/urandom > "$H/src/c/node_modules/.pnpm/p/x"; head -c 900000 /dev/urandom > "$H/src/c/node_modules/react/x"
  cat <<'EOF'
Try, then note anything that looks wrong:
  - cacheback scans the throwaway HOME, then asks "Delete some of these now?" itself (its
    first of three steps before deleting): y opens the checklist
  - up/down and j/k move, and wrap at the ends; Ctrl/Shift/Alt+arrows do nothing
  - space selects, a selects all and none, s sorts by date and back
  - l or right on ~/src/c/node_modules shows a tree with bars; any key goes back
  - a long label is cut at the window's edge, not wrapped; resize the window too
  - q quits ("Nothing was deleted."); or select ~/Library/Logs, y, y: it empties the
    throwaway dir, hidden file included
EOF
  (cd "$H" && "${NODOCKER[@]}" HOME="$H" PATH="$ND:/usr/bin:/bin" "$CB" -q -m 1 -p "$H/src") </dev/tty >/dev/tty 2>"$S/ui.err"; crc=$?
  # The checklist draws on the terminal, not in the log: its errors are copied here.
  [ -s "$S/ui.err" ] && { echo "cacheback wrote to stderr:"; cat "$S/ui.err"; }
  echo "after the checklist, the throwaway Logs holds: $(ls -A "$H/Library/Logs" | tr '\n' ' ')"
  printf 'Anything wrong? Type it on one line (Enter for nothing): '; read -r note </dev/tty
  if [ $crc -eq 0 ] && [ ! -s "$S/ui.err" ]; then res INFO "checklist by hand: ${note:-no problems noted}"
  else res FAIL "checklist by hand: cacheback exit $crc${note:+; $note}"; fi
fi

sec "Summary"
printf '%s\n' "${RES[@]}"
echo
echo "Log: $LOG"
echo "It holds paths under your home (shown as ~) and the sizes found; check it before sending."
