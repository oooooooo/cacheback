#!/usr/bin/env bash
# shellcheck disable=SC2016  # stub scripts are written with literal $ variables.
. "$(dirname "$0")/lib/env.sh" || exit 1
# Edge cases of the delete flow: scan tools (docker) never read the user's keys, "Other items" records
# stop at the 15 rows shown even when SIGPIPE is ignored, and Ctrl-C while deleting says so.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
fail=0
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/.npm/_npx"; head -c 3000000 /dev/zero > "$T/.npm/_npx/a"
env_run() { (cd "$T" && HOME=$T CB_OS=linux NO_COLOR=1 TERM=xterm PATH=$T/bin:$ND:/usr/bin:/bin "$@"); }

# A scan tool that reads stdin must not eat the keys meant for the prompt.
printf '#!/bin/sh\n[ "$1" = info ] && cat > "$HOME/docker-stdin"\nexit 0\n' > "$T/bin/docker"; chmod +x "$T/bin/docker"
out=$(printf 'n\n' | CB_ASSUME_TTY=1 env_run "$CB" -q -m 1 2>&1)
[ -e "$T/docker-stdin" ] || { echo "FAIL: docker stub was not run"; fail=1; }
[ -s "$T/docker-stdin" ] && { echo "FAIL: docker read the user's input"; fail=1; }
printf '%s\n' "$out" | grep -q '^Delete some of these now? \[y/N\] Nothing was deleted\.$' || { echo "FAIL: the prompt did not get the user's n"; fail=1; }
rm -f "$T/bin/docker" "$T/docker-stdin"

# 20 unlisted ~/.cache dirs: 15 are shown, so at most 15 are recorded, with SIGPIPE ignored.
for i in $(seq 1 20); do mkdir -p "$T/.cache/u$i"; head -c $((1100000 + i * 1000)) /dev/zero > "$T/.cache/u$i/a"; printf 'Signature: 8a477f597d28d172789f06886806bc55\n' > "$T/.cache/u$i/CACHEDIR.TAG"; done
n=$(env_run bash -c 'trap "" PIPE; exec "$0" -t -m 1' "$CB" | grep -c 'marked as a cache by CACHEDIR.TAG')
[ "$n" -eq 15 ] || { echo "FAIL: $n Other-items records, want 15"; fail=1; }
rm -rf "$T/.cache"

# Ctrl-C while a selected command runs: the user is told deleting stopped.
printf '#!/bin/sh\n: > "$HOME/npm-started"; sleep 30\n' > "$T/bin/npm"; chmod +x "$T/bin/npm"
# Without job control a background job starts with SIGINT ignored, and bash cannot trap a signal
# ignored at entry, so the INT below would never reach cacheback's trap. set -m keeps SIGINT.
out=$T/out; set -m
( printf 'y\n yy\n'; sleep 60 ) | CB_ASSUME_TTY=1 env_run "$CB" -q -m 1 > "$out" 2>&1 &
# Only this job's process group (set -m gives it one): pkill -f also hit cacheback runs of other
# tests running at the same time.
# Ctrl-C once the selected command runs: a fixed delay hit the scan on a slow disk.
for _ in $(seq 1 300); do [ -e "$T/npm-started" ] && break; sleep 0.1; done
kill -INT -- -"$(jobs -p | tail -1)" 2>/dev/null; wait 2>/dev/null; set +m
grep -q 'Interrupted.*in progress may be partly deleted' "$out" || { echo "FAIL: no message after Ctrl-C while deleting"; tail -3 "$out"; fail=1; }
rm -f "$T/bin/npm"

# The checklist checks the records it reads back itself: one outside $HOME, or with an action
# it does not know (an old name), is never listed or run. The scan's docker call writes them
# into the record file, as anything that writes there before it is read back would.
O=$(mktemp -d); trap 'rm -rf "$T" "$O"' EXIT; mkdir -p "$T/tmp" "$O/x" "$T/old" "$T/ok"
printf '#!/bin/sh
for r in "$TMPDIR"/cacheback.*; do [ -e "$HOME/added" ] && break; : > "$HOME/added"
' > "$T/bin/docker"
printf "printf '1\\tcache\\tdelete\\t%%s\\tOUTSIDE\\n1\\tcache\\trm\\t%%s\\tOLDNAME\\n1\\tcache\\tdelete\\t%%s\\tADDED\\n' \"%s\" \"%s\" \"%s\" >> \"\$r\"; done\nexit 1\n" "$O/x" "$T/old" "$T/ok" >> "$T/bin/docker"
chmod +x "$T/bin/docker"
out=$(printf 'y\nayy\n' | CB_ASSUME_TTY=1 TMPDIR=$T/tmp env_run "$CB" -q -m 1 2>&1)
[ -e "$T/added" ] || { echo "FAIL: the docker stub did not add records"; fail=1; }
[ ! -e "$T/ok" ] || { echo "FAIL: the added record inside HOME was not deleted (the setup did not work)"; fail=1; }
printf '%s\n' "$out" | grep -Eq 'OUTSIDE|OLDNAME' && { echo "FAIL: a record outside HOME or with an unknown action was listed"; fail=1; }
printf '%s\n' "$out" | grep -Eq 'not a path inside your home directory|unknown action' && { echo "FAIL: such a record reached the delete step"; fail=1; }
[ -d "$O/x" ] && [ -d "$T/old" ] || { echo "FAIL: a record outside HOME or with an unknown action deleted its target"; fail=1; }
rm -f "$T/bin/docker"

[ $fail -eq 0 ] && echo PASS
exit $fail
