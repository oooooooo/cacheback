#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2088,SC2086,SC2034,SC2329  # stubs hold literal $ variables; "~/..." is literal output; checks are eval strings.
# Tests that miss a docker stub must not reach the real engine (select-all would remove images).
unset DOCKER_CONTEXT; export DOCKER_HOST=unix:///nonexistent/cacheback-tests.sock DOCKER_CONFIG=/nonexistent/cacheback-tests
ND=$(cd "$(dirname "$0")" && pwd)/nodocker   # a docker that always fails, on every PATH below
# The developer's tool variables move tool dirs (cacheback hides those): not into the tests.
unset NVM_DIR FNM_DIR VOLTA_HOME PNPM_HOME BUN_INSTALL DENO_DIR CARGO_HOME RUSTUP_HOME PYENV_ROOT \
  RBENV_ROOT ASDF_DATA_DIR SDKMAN_DIR GRADLE_USER_HOME GOMODCACHE PIPX_HOME POETRY_HOME \
  MAMBA_ROOT_PREFIX NPM_CONFIG_PREFIX npm_config_prefix N_PREFIX GOPATH XDG_CACHE_HOME CB_ASSUME_TTY BASH_ENV
# Names that are not plain:
# - a filesystem name with spaces in df (autofs's "map auto_home" on a Mac, an SMB share), or a
#   df line without numbers: the disk line and the free space after deleting show the real
#   numbers or are left out;
# - bytes that are not UTF-8 (a path on an SMB or exFAT volume, a variable's value), which the
#   Mac's tr, sed, grep and find handle differently in a UTF-8 locale: tool dirs, the hidden dirs
#   of ~ and known caches stay hidden, and the right dir is deleted.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
fail=0
CASE=""
check() { "$@" || { echo "FAIL: $CASE: $*"; fail=1; }; }
P=$(mktemp -d) || exit 1; trap 'rm -rf "$P"' EXIT
mk() { mkdir -p "$1"; head -c "${2:-300000}" /dev/urandom > "$1/a"; }
B=$'\xe9'   # Latin-1 "e acute": not UTF-8 on its own

# --- df ---------------------------------------------------------------------------------------
# Free space is 1G while ~/.npm/_logs exists, 2G after it is deleted.
dfcase() { # name: the line after the header ("" = header only) -> out
  T=$P/df; rm -rf "$T"; mkdir -p "$T/bin" "$T/home"; mk "$T/home/.npm/_logs" 2000000
  printf '#!/bin/sh\necho "Filesystem 1024-blocks Used Available Capacity Mounted on"\n%s\n' "$1" > "$T/bin/df"
  chmod +x "$T/bin/df"
  out=$(printf 'y\nayy\n' | (cd "$T/home" && CB_ASSUME_TTY=1 HOME=$T/home CB_OS=linux NO_COLOR=1 TERM=xterm \
    PATH=$T/bin:$ND:/usr/bin:/bin "$CB" -q -m 1 2>&1))
  check eval '[ ! -e "$T/home/.npm/_logs" ]'
  check eval '! printf "%s\n" "$out" | grep -q "integer expression"'
}
free='if [ -e "$HOME/.npm/_logs" ]; then f=1048576; else f=2097152; fi'
for fs in "map auto_home" "//me@nas/My Big Share" "/dev/disk3s5"; do
  CASE="df names the filesystem '$fs'"
  dfcase "$free; echo \"$fs 4194304 \$((4194304 - f)) \$f 50% /Volumes/My Home\""
  check eval 'printf "%s\n" "$out" | grep -qx "Disk: 3.0G used / 1.0G free (50% used)"'
  check eval 'printf "%s\n" "$out" | grep -qx "Free space: 1.0G -> 2.0G (+1.0G)"'
done
CASE="df shows autofs with zeros"
dfcase 'echo "map auto_home 0 0 0 100% /System/Volumes/Data/home"'
check eval 'printf "%s\n" "$out" | grep -qx "Disk: 0.0G used / 0.0G free (100% used)"'
check eval 'printf "%s\n" "$out" | grep -qx "Free space: 0K -> 0K"'
CASE="df shows negative available space (UFS with its reserve used)"
dfcase 'echo "/dev/ada0p2 4194304 5242880 -1048576 125% /"'
check eval 'printf "%s\n" "$out" | grep -qx "Disk: 5.0G used / -1.0G free (125% used)"'
for line in ':' 'exit 1' 'echo "fs 4194304 1 2 - /"'; do
  CASE="df gives no usable line ($line): no disk line, no free space line"
  dfcase "$line"
  check eval '! printf "%s\n" "$out" | grep -q "^Disk:"'
  check eval '! printf "%s\n" "$out" | grep -q "^Free space:"'
  check eval 'printf "%s\n" "$out" | grep -q "^Done: 1 succeeded"'
done

# --- bytes that are not UTF-8 ------------------------------------------------------------------
# On a Mac the real BSD tools run in en_US.UTF-8. Elsewhere tr and sed are replaced by ones that
# act like BSD's: tr writes what comes before the bad byte and fails, sed writes nothing and
# fails (GNU find and grep match bytes as they are, so the find and grep fixes go unchecked here).
S=$P/strict; mkdir -p "$S"
if [ "$(uname)" = Darwin ]; then
  LOC=en_US.UTF-8; SP=""
  printf 'a%s' "$B" | LC_ALL=$LOC tr '[:upper:]' '[:lower:]' >/dev/null 2>&1 &&
    echo "note: this tr takes the bad byte in $LOC: the byte cases check nothing here"
else
  LOC=C.UTF-8; SP=$S:
  cat > "$S/tr" <<S
#!/bin/bash
case \${LC_ALL:-\${LC_CTYPE:-\${LANG:-}}} in ''|C|POSIX) exec $(command -v tr) "\$@" ;; esac
f=\$(mktemp); cat > "\$f"
if iconv -f UTF-8 -t UTF-8 "\$f" >/dev/null 2>&1; then $(command -v tr) "\$@" < "\$f"; rc=\$?
else iconv -f UTF-8 -t UTF-8 "\$f" 2>/dev/null | $(command -v tr) "\$@"; echo "tr: Illegal byte sequence" >&2; rc=1; fi
rm -f "\$f"; exit \$rc
S
  cat > "$S/sed" <<S
#!/bin/bash
case \${LC_ALL:-\${LC_CTYPE:-\${LANG:-}}} in ''|C|POSIX) exec $(command -v sed) "\$@" ;; esac
f=\$(mktemp); cat > "\$f"
if iconv -f UTF-8 -t UTF-8 "\$f" >/dev/null 2>&1; then $(command -v sed) "\$@" < "\$f"; rc=\$?
else echo "sed: RE error: illegal byte sequence" >&2; rc=1; fi
rm -f "\$f"; exit \$rc
S
  chmod +x "$S/tr" "$S/sed"
fi
cb() { # home args... -> cacheback's stdout; stderr in $P/err
  local h=$1; shift
  (cd "$h" && env -u LC_ALL -u LC_CTYPE LANG=$LOC HOME="$h" NO_COLOR=1 TERM=xterm PATH="$SP$ND:/usr/bin:/bin" "$CB" "$@" 2>"$P/err")
}
recs() { cb "$@" -t -m 1 | awk -F'\t' '$2=="project"{print $4}'; }
noerr() { ! grep -qi "illegal byte" "$P/err"; }

# A tool variable with the byte comes before one that moves a tool dir into the scanned root.
CASE="mac: NVM_DIR holds a byte that is not UTF-8; PNPM_HOME's dir is still a tool dir"
H=$P/home; rm -rf "$H"; mk "$H/.nvm/versions/node/v18.0.0/lib/node_modules/npm"; mk "$H/src/app/node_modules"
echo '{}' > "$H/src/app/package.json"
mk "$H/src/pnpmhome/global/5/node_modules"; echo '{}' > "$H/src/pnpmhome/global/5/package.json"
r=$(NVM_DIR="$P/nvm$B" PNPM_HOME="$H/src/pnpmhome" CB_OS=mac recs "$H" -p "$H/src"); check noerr
check eval '! printf "%s\n" "$r" | grep -qF -- "$H/src/pnpmhome"'
check eval 'printf "%s\n" "$r" | grep -qxF -- "$H/src/app/node_modules"'
out=$(NVM_DIR="$P/nvm$B" PNPM_HOME="$H/src/pnpmhome" CB_OS=mac cb "$H" -n -q -m 1 -p "$H/.nvm"); check noerr
check eval 'printf "%s\n" "$out" | grep -qF "(skipped: ~/.nvm is a tool dir: installed tools are not offered)"'

# Names: APFS (and so macOS on most volumes) refuses to create a name that is not UTF-8, so
# there only a variable can hold such a byte.
if mkdir "$P/probe$B" 2>/dev/null; then
  # A home with the byte, and one below a dir with the byte and a valid "e acute", scanned from
  # above and from itself.
  for os in mac linux; do
    for top in "$P/caf$B" "$P/$(printf '\303\251')$B"; do
      H=$top/home; rm -rf "$top"; mk "$H/src/app/node_modules"; mk "$H/.work/app/node_modules"; mk "$H/.gradle/x/node_modules"
      # Each has its package.json: the hidden ones are left out as hidden dirs of ~, not as unbuilt.
      for d in src/app .work/app .gradle/x; do echo '{}' > "$H/$d/package.json"; done
      for root in "$top" "$H"; do
        CASE="$os: a home below a name that is not UTF-8, -p $root"
        r=$(CB_OS=$os recs "$H" -p "$root"); check noerr
        check eval 'printf "%s\n" "$r" | grep -qxF -- "$H/src/app/node_modules"'
        check eval '! printf "%s\n" "$r" | grep -qF -- "$H/."'
      done
      rm -rf "$top"
    done
  done

  # Two projects whose names differ only by the byte: each is its own row, and deleting one
  # leaves the other.
  CASE="mac: caf and caf+byte: the one selected is deleted, not the other"
  H=$P/home; rm -rf "$H"
  mk "$H/src/caf$B/node_modules" 600000; echo '{}' > "$H/src/caf$B/package.json"
  mk "$H/src/caf/node_modules"; echo '{}' > "$H/src/caf/package.json"
  r=$(CB_OS=mac recs "$H" -p "$H/src"); check noerr
  check eval '[ "$(printf "%s\n" "$r" | grep -cxF -- "$H/src/caf$B/node_modules")" -eq 1 ]'
  check eval '[ "$(printf "%s\n" "$r" | grep -cxF -- "$H/src/caf/node_modules")" -eq 1 ]'
  lab=$(CB_OS=mac cb "$H" -t -m 1 -p "$H/src" | awk -F'\t' -v t="$H/src/caf$B/node_modules" '$4==t{print $5}')
  check eval 'printf "%s\n" "$lab" | grep -q ", modified [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9] - "'
  # The larger one is the first row: space selects it, y and y delete it.
  out=$(printf 'y\n yy\n' | CB_ASSUME_TTY=1 CB_OS=mac cb "$H" -q -m 1 -p "$H/src"); check noerr
  check eval '[ ! -e "$H/src/caf$B/node_modules" ] && [ -e "$H/src/caf$B/package.json" ]'
  check eval '[ -e "$H/src/caf/node_modules/a" ]'

  # A known cache below an XDG_CACHE_HOME with the byte is not an "Other items" row.
  CASE="mac: XDG_CACHE_HOME holds a byte that is not UTF-8; ~/.c?che/Google is not offered"
  H=$P/home; rm -rf "$H"; mk "$H/.c${B}che/Google/AndroidStudio" 2000000; mk "$H/.c${B}che/other" 2000000
  r=$(XDG_CACHE_HOME="$H/.c${B}che" CB_OS=mac cb "$H" -t -m 1); check noerr
  check eval '! printf "%s\n" "$r" | awk -F"\t" "{print \$4}" | grep -qxF -- "$H/.c${B}che/Google"'
  check eval 'printf "%s\n" "$r" | awk -F"\t" "{print \$4}" | grep -qxF -- "$H/.c${B}che/other"'
else
  echo "note: this filesystem refuses names that are not UTF-8: the name cases are skipped"
fi

[ $fail -eq 0 ] && echo PASS
exit $fail
