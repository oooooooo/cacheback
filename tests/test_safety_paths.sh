#!/usr/bin/env bash
# shellcheck disable=SC2088,SC2016,SC2034,SC2329,SC2086  # "~/..." is literal output; checks read variables inside eval; paths are mktemp names.
. "$(dirname "$0")/lib/env.sh" || exit 1
# Deleting stays inside the real home dir and never reaches data that cannot be regenerated:
# - an unusable HOME (unset, empty, relative, missing, /, a link to /, control characters or
#   "|") stops cacheback with a one-line "cacheback: HOME ..." error on stderr, in every mode;
# - XDG_CACHE_HOME is used only when it resolves to a dir strictly inside $HOME and outside
#   ~/Library (except ~/Library/Caches); otherwise ~/.cache is used and the report says so;
# - a parent dir that is (or becomes, after the scan) a symlink to outside $HOME is not
#   followed, for delete and empty; symlinks that stay inside the home dir still work;
# - "Other items" deletes exactly the dir it measured (trailing blanks, hidden names);
# - Local History of Android Studio and Corepack's package managers are never "Other items".
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
fail=0
check() { "$@" || { echo "FAIL: $CASE: $*"; fail=1; }; }
mk() { mkdir -p "$1"; head -c "${2:-1100000}" /dev/zero > "$1/a"; }
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
nd() { mktemp -d "$W/t.XXXXXX"; }
# An unknown child of the cache dir is offered (as review) only when it marks itself a cache.
tmk() { mk "$@"; printf 'Signature: 8a477f597d28d172789f06886806bc55\n' > "$1/CACHEDIR.TAG"; }
mkdir -p "$W/bin"; printf '#!/bin/sh\nexit 1\n' > "$W/bin/docker"; chmod +x "$W/bin/docker"
P=$W/bin:$ND:/usr/bin:/bin
# all KEYS ENV...: pick everything in the checklist and confirm.
all() { local keys=$1; shift; printf '%b' "$keys" | env CB_ASSUME_TTY=1 NO_COLOR=1 TERM=xterm PATH=$P "$@" 2>&1; }

# Bad HOME values, by name: the value is built inside each sandbox T. NL: the dir name ends in a
# newline and a sibling without it holds data ($(...) would strip the newline and pick the sibling).
# The -p root is given through the bad HOME where it can be, so it looks inside that HOME.
for bad in UNSET EMPTY REL ROOT DSLASH MISSING FILE ROOTLINK NL TAB MIDNL ESC PIPE CTRLREL; do
  for mode in ask -t -n; do
  CASE="HOME=$bad ($mode)"; T=$(nd); mk "$T/proj/node_modules"; mkdir -p "$T/tmp"; pr=$T/proj
  case $bad in
    UNSET|EMPTY) h="" ;; REL) h=rel/home ;; ROOT) h=/ ;; DSLASH) h=// ;; MISSING) h=$T/nope ;;
    FILE) h=$T/afile; : > "$h" ;; ROOTLINK) h=$T/rootlink; ln -s / "$h"; pr=$h$T/proj ;;
    NL) h="$T/h"$'\n'; mkdir -p "$h"; mk "$T/h/.npm/_logs" ;;
    TAB) h="$T/a"$'\t'"b" ;; MIDNL) h="$T/a"$'\n'"b" ;; ESC) h="$T/a"$'\e'"b" ;; PIPE) h="$T/a|b" ;;
    CTRLREL) h=$'rel\n"x\\\t' ;;
  esac
  case $bad in TAB|MIDNL|ESC|PIPE) mkdir -p "$h"; mk "$h/.npm/_logs"; pr=$h/proj; mk "$pr/node_modules" ;; esac
  args=(-q -m 1 -p "$pr"); [ $mode = ask ] || args+=("$mode")
  if [ $bad = UNSET ]; then e=(env -u HOME); else e=(env HOME="$h"); fi
  printf 'y\nayy\n' | (cd "$T" && "${e[@]}" CB_ASSUME_TTY=1 TERM=xterm TMPDIR="$T/tmp" CB_OS=linux PATH=$P \
    "$CB" "${args[@]}" > "$W/stdout" 2> "$W/stderr"); st=$?
  check [ "$st" -eq 1 ]
  check [ ! -s "$W/stdout" ]
  check [ "$(grep -c '' "$W/stderr")" -eq 1 ]
  check eval '! grep -q "$(printf "\t")" "$W/stderr"'
  check eval 'grep -Eqx "cacheback: HOME (is not an absolute path|contains a control character or \||is not a directory|is the root directory): .*" "$W/stderr"'
  check eval '! LC_ALL=C grep -q "[[:cntrl:]]" "$W/stderr"'   # one line, whatever HOME holds
  check [ -s "$pr/node_modules/a" ]
  check [ -s "$T/proj/node_modules/a" ]
  check [ -z "$(ls -A "$T/tmp")" ]
  [ $bad = NL ] && check [ -s "$T/h/.npm/_logs/a" ]
  case $bad in TAB|MIDNL|ESC|PIPE) check [ -s "$h/.npm/_logs/a" ] ;; esac
  done
done

CASE="HOME with a trailing slash"; T=$(nd); mk "$T/.npm/_logs"
out=$(cd "$T" && all 'y\nayy\n' HOME="$T/" CB_OS=linux "$CB" -q -m 1)
check [ ! -e "$T/.npm/_logs" ]

CASE="HOME is a symlink"; T=$(nd); mk "$T/real/.npm/_logs"; ln -s "$T/real" "$T/link"
out=$(cd "$T" && all 'y\nayy\n' HOME="$T/link" CB_OS=linux "$CB" -q -m 1)
check [ ! -e "$T/real/.npm/_logs" ]

# Rejected XDG_CACHE_HOME values: the note says so, ~/.cache is used instead, and nothing the
# value points at is offered.
for x in HOME HOME/ HOME/. LIBRARY APPSUPPORT MOBILE ALIASHOME ALIASLIB ALIASAS ALIASOUT ALIASPIPE OUT REL PIPE MISSING FILE NL; do
  CASE="XDG_CACHE_HOME=$x"; T=$(nd); O=$(nd); os=linux
  tmk "$T/.cache/unknownapp"; mk "$T/Documents/report"; keep=()
  case $x in
    HOME) X=$T ;; HOME/) X=$T/ ;; HOME/.) X=$T/. ;;
    LIBRARY) os=mac; X=$T/Library; mk "$X/Mobile Documents/x"; mk "$X/Messages"; keep=("$X/Mobile Documents/x" "$X/Messages") ;;
    APPSUPPORT) os=mac; X="$T/Library/Application Support"; mk "$X/SomeApp"; keep=("$X/SomeApp") ;;
    MOBILE) os=mac; X="$T/Library/Mobile Documents"; mk "$X/com~apple~CloudDocs"; keep=("$X/com~apple~CloudDocs") ;;
    OUT) X=$O; mk "$O/lib"; keep=("$O/lib") ;;
    REL) X=rel/cache; mk "$T/rel/cache/lib"; keep=("$T/rel/cache/lib") ;;
    PIPE) X="$T/c|x"; mk "$X/JetBrains/IntelliJIdea2024.1/LocalHistory"; keep=("$X/JetBrains/IntelliJIdea2024.1/LocalHistory") ;;
    ALIASHOME) X=$T/alias; ln -s "$T" "$X" ;;
    ALIASLIB) os=mac; X=$T/alias; mk "$T/Library/Messages"; ln -s "$T/Library" "$X"; keep=("$T/Library/Messages") ;;
    ALIASAS) os=mac; X=$T/alias; mk "$T/Library/Application Support/SomeApp"; ln -s "$T/Library/Application Support" "$X"; keep=("$T/Library/Application Support/SomeApp") ;;
    ALIASOUT) X=$T/xc; mk "$O/lib"; ln -s "$O" "$X"; keep=("$O/lib") ;;
    ALIASPIPE) X=$T/alias; mk "$T/c|x/Google/AS/LocalHistory"; ln -s "$T/c|x" "$X"; keep=("$T/c|x/Google/AS/LocalHistory") ;;
    NL) X="$T/Documents"$'\n'; mkdir -p "$X" ;;
    MISSING) X=$T/nope ;;
    FILE) X=$T/afile; : > "$X" ;;
  esac
  out=$(cd "$T" && HOME=$T XDG_CACHE_HOME=$X CB_OS=$os NO_COLOR=1 PATH=$P "$CB" -q -m 1 2>&1)
  tsv=$(cd "$T" && HOME=$T XDG_CACHE_HOME=$X CB_OS=$os PATH=$P "$CB" -t -m 1)
  check eval 'printf "%s\n" "$out" | grep -q "^Note: XDG_CACHE_HOME (.*) is ignored"'
  check eval 'printf "%s\n" "$tsv" | awk -F"\t" -v t="$T/.cache/unknownapp" "\$4==t" | grep -q .'
  check eval '! printf "%s\n" "$out" | grep -Eq -- "-> rm -rf (/|rel|.*(JetBrains|Documents|Mobile|Messages|SomeApp|lib|CloudDocs))"'
  check eval '! printf "%s\n" "$tsv" | grep -Eq "$O|/rel/cache|JetBrains|Documents|Mobile Documents|Messages|SomeApp|CloudDocs|/xc/|/alias/|Google"'
  out=$(cd "$T" && all 'y\nayy\n' HOME="$T" "XDG_CACHE_HOME=$X" CB_OS=$os "$CB" -q -m 1)
  check [ -s "$T/.cache/unknownapp"/a ]   # review: a does not select it
  check [ -s "$T/Documents/report/a" ]
  for f in ${keep[@]+"${keep[@]}"}; do check [ -s "$f/a" ]; done
done

# Accepted XDG_CACHE_HOME values: no note, and its children are offered and deleted.
for x in PLAIN SLASH LINKIN HOMELINK LIBCACHES; do
  CASE="XDG_CACHE_HOME accepted: $x"; T=$(nd); os=linux; h=$T; tmk "$T/xc/unknownapp"; X=$T/xc
  case $x in
    SLASH) X=$T/xc/ ;;
    LINKIN) mv "$T/xc" "$T/realxc"; ln -s "$T/realxc" "$T/xc" ;;
    HOMELINK) mkdir "$T/real"; mv "$T/xc" "$T/real/xc"; ln -s "$T/real" "$T/link"; h=$T/link; X=$T/link/xc ;;
    LIBCACHES) os=mac; rm -rf "$T/xc"; X=$T/Library/Caches; tmk "$X/unknownapp" ;;
  esac
  out=$(cd "$T" && all 'y\nayy\n' HOME="$h" "XDG_CACHE_HOME=$X" CB_OS=$os "$CB" -q -m 1)
  check eval '! printf "%s\n" "$out" | grep -q "XDG_CACHE_HOME"'
  check eval 'printf "%s\n" "$out" | grep -q "unknownapp"'
  check [ -s "$X/unknownapp"/a ]   # review: a does not select it
  check [ -d "$X" ]
done

CASE="parents that are symlinks to outside"; T=$(nd); O=$(nd)
# ~/.cache (delete, Other items) and ~/.terraform.d (empty) point outside, ~/.aws (grandparent of
# ~/.aws/cli/cache) too; ~/.npm/_logs is a leaf link. ~/.gradle/caches is real (positive control).
mk "$O/tf/plugin-cache/p"; ln -s "$O/tf" "$T/.terraform.d"
mk "$O/aws/cli/cache"; ln -s "$O/aws" "$T/.aws"
mk "$O/npm/_logs"; mkdir -p "$T/.npm"; ln -s "$O/npm/_logs" "$T/.npm/_logs"
mk "$T/.gradle/caches"
# An outside dir whose name starts with the home dir's name is outside too.
S="${T}x"; mk "$S/c2/other"; ln -s "$S/c2" "$T/.cache"
out=$(cd "$T" && all 'y\nayy\n' HOME=$T CB_OS=linux "$CB" -q -m 1)
check [ -s "$S/c2/other/a" ]
check [ -s "$O/tf/plugin-cache/p/a" ]
check [ -s "$O/aws/cli/cache/a" ]
check [ -s "$O/npm/_logs/a" ]
check [ ! -e "$T/.gradle/caches" ]
# They are not offered at all, rather than offered and then skipped.
check eval '! printf "%s\n" "$out" | grep -Eq "\] +~/\.(cache/other|terraform\.d|aws)|skipped: now resolves outside"'
rm -rf "$S"

CASE="an outside dir whose name is the home dir's name plus a newline"; T=$(nd)
# $(...) strips trailing newlines: this dir must not pass for the home dir itself.
mk "$T"$'\n'"/unknownapp"; ln -s "$T"$'\n' "$T/.cache"; mk "$T/.gradle/caches"
out=$(cd "$T" && all 'y\nayy\n' HOME=$T CB_OS=linux "$CB" -q -m 1)
check [ -s "$T"$'\n'"/unknownapp/a" ]
check [ ! -e "$T/.gradle/caches" ]
rm -rf "$T"$'\n'

CASE="mac: ~/Library/Caches points outside"; T=$(nd); O=$(nd)
mk "$O/caches/SomeApp"; mkdir -p "$T/Library"; ln -s "$O/caches" "$T/Library/Caches"; mk "$T/.gradle/caches"
out=$(cd "$T" && all 'y\nayy\n' HOME=$T CB_OS=mac "$CB" -q -m 1)
check [ -s "$O/caches/SomeApp/a" ]
check [ ! -e "$T/.gradle/caches" ]

CASE="links that are the target itself"; T=$(nd); O=$(nd)
# The empty target or an Other items child is itself a link to outside: at most the link goes.
mk "$O/tf/p"; mkdir -p "$T/.terraform.d"; ln -s "$O/tf" "$T/.terraform.d/plugin-cache"
mk "$O/big"; mkdir -p "$T/.cache"; ln -s "$O/big" "$T/.cache/biglink"; tmk "$T/.cache/unknownapp"
out=$(cd "$T" && all 'y\nayy\n' HOME=$T CB_OS=linux "$CB" -q -m 1)
check [ -s "$O/tf/p/a" ]
check [ -s "$O/big/a" ]
check [ -s "$T/.cache/unknownapp"/a ]   # review: a does not select it

CASE="parents that are symlinks inside the home dir"; T=$(nd)
tmk "$T/realcache/unknownapp"; ln -s "$T/realcache" "$T/.cache"
mk "$T/realtf/plugin-cache/p"; ln -s "$T/realtf" "$T/.terraform.d"
out=$(cd "$T" && all 'y\nayy\n' HOME=$T CB_OS=linux "$CB" -q -m 1)
check [ -s "$T/realcache/unknownapp"/a ]   # review: a does not select it
check [ ! -e "$T/realtf/plugin-cache/p" ]
check [ -d "$T/realtf/plugin-cache" ]

CASE="parents swapped for symlinks after the scan"; T=$(nd); O=$(nd)
mk "$T/.npm/_logs"; mk "$O/npm/_logs"; mk "$T/.terraform.d/plugin-cache/p"; mk "$O/tf/plugin-cache/p"
mkfifo "$W/keys"; ( cd "$T" && env CB_ASSUME_TTY=1 HOME=$T CB_OS=linux NO_COLOR=1 TERM=xterm PATH=$P "$CB" -q -m 1 < "$W/keys" > "$W/swap.out" 2>&1 ) &
exec 5> "$W/keys"; printf 'y\n' >&5
ready=0; for _ in $(seq 1 300); do grep -q 'Delete some' "$W/swap.out" 2>/dev/null && { ready=1; break; }; sleep 0.1; done
check [ "$ready" -eq 1 ]
sleep 0.5   # the checklist is drawn after the prompt's answer is read
mv "$T/.npm" "$T/npm.real"; ln -s "$O/npm" "$T/.npm"
mv "$T/.terraform.d" "$T/tf.real"; ln -s "$O/tf" "$T/.terraform.d"
printf 'ayy\n' >&5; exec 5>&-; wait
check [ -s "$O/npm/_logs/a" ]
check [ -s "$O/tf/plugin-cache/p/a" ]
check [ -s "$T/npm.real/_logs/a" ]
check eval '[ "$(grep -c "skipped: now resolves outside your home directory" "$W/swap.out")" -eq 2 ]'
rm -f "$W/keys"

CASE="a parent link retargeted inside the home dir after the scan"; T=$(nd)
mk "$T/cache-a/_logs"; mk "$T/other/_logs"; ln -s cache-a "$T/.npm"
mkfifo "$W/keys"; ( cd "$T" && env CB_ASSUME_TTY=1 HOME=$T CB_OS=linux NO_COLOR=1 TERM=xterm PATH=$P "$CB" -q -m 1 < "$W/keys" > "$W/retarget.out" 2>&1 ) &
exec 5> "$W/keys"; printf 'y\n' >&5
ready=0; for _ in $(seq 1 300); do grep -q 'Delete some' "$W/retarget.out" 2>/dev/null && { ready=1; break; }; sleep 0.1; done
check [ "$ready" -eq 1 ]
sleep 0.5
rm "$T/.npm"; ln -s other "$T/.npm"   # still inside the home dir, but not what was measured
printf 'ayy\n' >&5; exec 5>&-; wait
check [ -s "$T/other/_logs/a" ]
check eval 'grep -q "skipped: now resolves elsewhere" "$W/retarget.out"'
rm -f "$W/keys"

# The link points outside, or at the home dir itself (whose contents are not the cache).
for to in OUTSIDE HOME; do
  CASE="empty target swapped for a symlink to $to right before it is entered"; T=$(nd); O=$(nd)
  mk "$T/.terraform.d/plugin-cache/p"; mk "$O/tf/p"; echo keep > "$T/important.txt"
  dest=$O/tf; [ $to = HOME ] && dest=$T
  # BASH_ENV runs in cacheback's shell: the DEBUG trap swaps the dir just before the cd into it,
  # after any check made on the path before that.
  cat > "$W/swap.env" <<EOF
set -T
trap 'case \$BASH_COMMAND in *'"'"'cd -P -- "./\$b"'"'"'*) [ -L "$T/.terraform.d/plugin-cache" ] || { mv "$T/.terraform.d/plugin-cache" "$T/pc.real"; ln -s "$dest" "$T/.terraform.d/plugin-cache"; } ;; esac' DEBUG
EOF
  out=$(cd "$T" && all 'y\nayy\n' HOME=$T CB_OS=linux BASH_ENV="$W/swap.env" "$CB" -q -m 1)
  check [ -L "$T/.terraform.d/plugin-cache" ]
  check [ -s "$O/tf/p/a" ]
  check [ -s "$T/important.txt" ]
  check [ -s "$T/pc.real/p/a" ]
  check eval 'grep -q "skipped: now resolves outside your home directory\|skipped: now a symlink\|skipped: now resolves elsewhere" <<< "$out"'
done

for os in linux mac; do
  CASE="a known cache dir created during the scan ($os)"; T=$(nd); mk "$T/.android/avd"; tmk "$T/.cache/unknownapp"
  G=$T/.cache/Google; trig=/.android
  [ $os = mac ] && { G=$T/Library/Caches/Google; trig=/Library/Logs; mk "$T/Library/Logs/x"; tmk "$T/Library/Caches/unknownapp"; }
  # du creates Android Studio's Local History while a dir listed after the Google entry is
  # measured, and logs what it measures.
  cat > "$W/bin/du" <<EOF
#!/bin/sh
echo "\$*" >> "$W/du.log"
for a in "\$@"; do case \$a in *$trig) mkdir -p "$G/AS/LocalHistory"; head -c 1100000 /dev/zero > "$G/AS/LocalHistory/a" ;; esac; done
exec /usr/bin/du "\$@"
EOF
  chmod +x "$W/bin/du"; : > "$W/du.log"
  out=$(cd "$T" && all 'y\nayy\n' HOME=$T CB_OS=$os "$CB" -q -m 1)
  rm -f "$W/bin/du"
  # The race was exercised: Google did not exist when the known entries were measured.
  check eval 'grep -q -- "$trig" "$W/du.log" && ! grep -q "/Google" "$W/du.log"'
  check [ -s "$G/AS/LocalHistory/a" ]
  check [ -s "$T/.cache/unknownapp"/a ]   # review: a does not select it
  [ $os = mac ] && check [ -s "$T/Library/Caches/unknownapp"/a ]   # review: a does not select it
done

CASE="mac: a known dir listed under another case"; T=$(nd)
# APFS ignores case: ~/Library/Caches/google is the Google dir (Local History).
mk "$T/Library/Caches/google/AS/LocalHistory"; tmk "$T/Library/Caches/unknownapp"
out=$(cd "$T" && all 'y\nayy\n' HOME=$T CB_OS=mac "$CB" -q -m 1)
check [ -s "$T/Library/Caches/google/AS/LocalHistory/a" ]
check [ -s "$T/Library/Caches/unknownapp"/a ]   # review: a does not select it

CASE="-t and the report under parents that point outside"; T=$(nd); O=$(nd)
tmk "$O/c/unknownapp"; ln -s "$O/c" "$T/.cache"; mk "$O/npm/_logs"; ln -s "$O/npm" "$T/.npm"
mk "$O/tf/plugin-cache/p"; ln -s "$O/tf" "$T/.terraform.d"; mk "$T/.gradle/caches"
tsv=$(cd "$T" && HOME=$T CB_OS=linux PATH=$P "$CB" -t -m 1)
check eval '[ "$(printf "%s\n" "$tsv" | awk -F"\t" "\$3==\"delete\"||\$3==\"empty\"" | cut -f4)" = "$T/.gradle/caches" ]'
out=$(cd "$T" && HOME=$T CB_OS=linux NO_COLOR=1 PATH=$P "$CB" -q -m 1 2>&1)
check eval '! printf "%s\n" "$out" | grep -q -- "-> rm -rf ~/.cache/unknownapp"'
# Known caches there get no command to paste (it would delete outside), but say why.
check eval '! printf "%s\n" "$out" | grep -Eq -- "-> rm -rf ~/\.(npm/_logs|terraform\.d)"'
check eval 'printf "%s\n" "$out" | grep -Eq "^ +[0-9.]+[KMG]  ~/\.npm/_logs  \(resolves outside your home directory\)$"'
check eval 'printf "%s\n" "$out" | grep -q -- "-> rm -rf ~/.gradle/caches"'

CASE="Other items names"; T=$(nd)
mk "$T/.cache/tool " 5000000; mkdir -p "$T/.cache/tool"; echo keep > "$T/.cache/tool/keep"
mk "$T/.cache/.hidden"; mk "$T/.cache/tab	name"
# Only a child that marks itself a cache is offered (as review): tag them all.
for d in "tool " .hidden "tab	name"; do printf 'Signature: 8a477f597d28d172789f06886806bc55\n' > "$T/.cache/$d/CACHEDIR.TAG"; done
tsv=$(cd "$T" && HOME=$T CB_OS=linux PATH=$P "$CB" -t -m 1)
kb=$(printf '%s\n' "$tsv" | awk -F'\t' -v t="$T/.cache/tool " '$4==t {print $1}')
check [ "${kb:-0}" -ge 4800 ]
check eval '! printf "%s\n" "$tsv" | awk -F"\t" -v t="$T/.cache/tool" "\$4==t" | grep -q .'
check eval 'printf "%s\n" "$tsv" | awk -F"\t" -v t="$T/.cache/.hidden" "\$4==t" | grep -q .'
check eval '! printf "%s\n" "$tsv" | grep -q "tab"'
out=$(cd "$T" && HOME=$T CB_OS=linux NO_COLOR=1 PATH=$P "$CB" -q -m 1 2>&1)
line=$(printf '%s\n' "$out" | grep -F -- '-> rm -rf ~/' | grep -F 'tool' | head -1)
pasted=${line#*-> rm -rf }; pasted=${pasted%  (*}   # the note after the command
got=$(cd "$T" && HOME=$T bash --norc -c "printf '%s\n' $pasted" 2>&1)
check [ "$got" = "$T/.cache/tool " ]
out=$(cd "$T" && all 'y\n  yy\n' HOME=$T CB_OS=linux "$CB" -q -m 1)   # review rows: a does not select them
check [ ! -e "$T/.cache/tool " ]
check [ ! -e "$T/.cache/.hidden" ]
check [ -s "$T/.cache/tool/keep" ]
check [ -s "$T/.cache/tab	name/a" ]

for os in linux mac; do
  CASE="IDE Local History and Corepack ($os)"; T=$(nd)
  mk "$T/.cache/Google/AndroidStudio2024.2/LocalHistory"; mk "$T/.cache/node/corepack/v1/pnpm/9.0.0"
  [ $os = mac ] && mk "$T/Library/Caches/Google/AndroidStudio2024.2/LocalHistory"
  out=$(cd "$T" && HOME=$T CB_OS=$os NO_COLOR=1 PATH=$P "$CB" -q -m 1 2>&1)
  tsv=$(cd "$T" && HOME=$T CB_OS=$os PATH=$P "$CB" -t -m 1)
  check eval '! printf "%s\n" "$tsv" | grep -Eq "/Google|/\.cache/node"'
  check eval 'printf "%s\n" "$out" | grep -Eq "^ +[0-9.]+[KMG]  ~/\.cache/Google +-> [^ ]"'
  check eval 'printf "%s\n" "$out" | grep -Eq "^ +[0-9.]+[KMG]  ~/\.cache/node +-> [^ ]"'
  [ $os = mac ] && check eval 'printf "%s\n" "$out" | grep -Eq "^ +[0-9.]+[KMG]  ~/Library/Caches/Google +-> [^ ]"'
  check eval '! printf "%s\n" "$out" | grep -Eq -- "-> rm -rf .*(Google|\.cache/node)"'
  out=$(cd "$T" && all 'y\nayy\n' HOME=$T CB_OS=$os "$CB" -q -m 1)
  check [ -s "$T/.cache/Google/AndroidStudio2024.2/LocalHistory/a" ]
  check [ -s "$T/.cache/node/corepack/v1/pnpm/9.0.0/a" ]
  [ $os = mac ] && check [ -s "$T/Library/Caches/Google/AndroidStudio2024.2/LocalHistory/a" ]
done

CASE="a known cache that grows past the threshold during the scan"; T=$(nd)
mk "$T/.cache/JetBrains/IntelliJIdea2024.1/LocalHistory"
# du reports JetBrains under the threshold the first time it is measured, then above it.
cat > "$W/bin/du" <<EOF
#!/bin/sh
for a in "\$@"; do case \$a in */.cache/JetBrains)
  if [ -e "$W/du-seen" ]; then echo "5000	\$a"; else : > "$W/du-seen"; echo "10	\$a"; fi; exit 0 ;; esac; done
exec /usr/bin/du "\$@"
EOF
chmod +x "$W/bin/du"
tsv=$(cd "$T" && HOME=$T CB_OS=linux PATH=$P "$CB" -t -m 1)
check eval '! printf "%s\n" "$tsv" | grep -q JetBrains'
rm -f "$W/du-seen"
out=$(cd "$T" && HOME=$T CB_OS=linux NO_COLOR=1 PATH=$P "$CB" -q -m 1 2>&1)
check eval '! printf "%s\n" "$out" | grep -q -- "-> rm -rf ~/.cache/JetBrains"'
rm -f "$W/bin/du" "$W/du-seen"

[ $fail -eq 0 ] && echo PASS
exit $fail
