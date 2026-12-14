#!/usr/bin/env bash
# shellcheck disable=SC2088,SC2016,SC2034,SC2329  # "~/..." is literal output; checks read variables inside eval.
. "$(dirname "$0")/lib/env.sh" || exit 1
# Docker: stopped containers and images no container uses are listed one per line, oldest first,
# with their size and when they last ran (containers) or were pulled (images), and each can be
# picked in the checklist. Running, paused and restarting containers and images any container
# uses (matched by image ID, not tag; also as an image mount) are never offered. Commands name
# full IDs (a name equal to a short ID resolves first), never force, never prune parent images,
# and remove tags only while they still point at the image that was measured. When the container list cannot be read
# completely, no image is offered. No blanket prune that could remove volumes or container data
# is suggested.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
fail=0
check() { "$@" || { echo "FAIL: $CASE: $*"; fail=1; }; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin"
id() { printf '%s%s' "$1" "$(printf '%064d' 0 | cut -c$((${#1} + 1))-)"; }   # hex id padded to 64
CO=$(id a01); CR=$(id b02); CN=$(id c03); CP=$(id d04); CS=$(id e05); CT=$(id f06)
IPG=$(id 1a); ING=$(id 2b); IAL=$(id 3c); INO=$(id 4d); ITO=$(id 5e); IDA=$(id 6f); IMY=$(id 7a)
IDE=$(id 8b); IAS=$(id 9c); IOL=$(id 0ab); ISN=$(id 0dd); CD=$(id 0aa); CM=$(id 0bb); CX=$(id 0cc)
# Containers: Id|Name|Config.Image|Image|Status|StartedAt|FinishedAt|Created|SizeRw|image mounts
# (shuffled; creation order disagrees with last-run order). "retag" was created from myapp:old,
# which now carries another tag: only the image ID ties it to its image. "a01000000000" is named
# like olddb's short ID. "mnt" runs nginx with the image assets:v1 mounted by ID.
cat > "$T/containers" <<C
$CN|/neverrun|alpine:3|sha256:$IAL|created|0001-01-01T00:00:00Z|0001-01-01T00:00:00Z|2026-03-04T00:00:00Z|0
$CR|/web|nginx:1|sha256:$ING|running|2026-11-19T00:00:00Z|0001-01-01T00:00:00Z|2020-01-01T00:00:00Z|1024
$CO|/olddb|postgres:15|sha256:$IPG|exited|2025-01-02T03:04:05Z|2025-01-05T00:00:00Z|2026-06-01T00:00:00Z|734003200
$CP|/paused|nginx:1|sha256:$ING|paused|2024-01-01T00:00:00Z|0001-01-01T00:00:00Z|2024-01-01T00:00:00Z|5000
$CS|/restarting|nginx:1|sha256:$ING|restarting|2024-01-01T00:00:00Z|2024-01-02T00:00:00Z|2024-01-01T00:00:00Z|5000
$CT|/retag|myapp:old|sha256:$IMY|exited|2024-02-01T00:00:00Z|2024-02-02T00:00:00Z|2024-02-01T00:00:00Z|2048
$CD|/a01000000000|alpine:3|sha256:$IAL|exited|2026-01-01T00:00:00Z|2026-01-02T00:00:00Z|2026-01-01T00:00:00Z|3072
$CM|/mnt|nginx:1|sha256:$ING|running|2026-11-19T00:00:00Z|0001-01-01T00:00:00Z|2026-11-19T00:00:00Z|0|sha256:$IAS 
$CX|/leaving|nginx:1|sha256:$ING|removing|2024-01-01T00:00:00Z|2024-01-02T00:00:00Z|2024-01-01T00:00:00Z|4000
C
# Images: Id|RepoTags (space-separated)|Metadata.LastTagTime|Created|Size|len RepoDigests (shuffled;
# build dates disagree with pull dates). mydb:snapshot has no digest: committed here, no registry has it.
cat > "$T/images" <<I
sha256:$ITO|ghcr.io/x/tool:2.0|2026-11-10T00:00:00Z|2020-01-01T00:00:00Z|3000000000|1
sha256:$IPG|postgres:15|2025-01-01T00:00:00Z|2024-12-01T00:00:00Z|400000000|1
sha256:$INO|node:18 node:lts-old|2024-05-06T00:00:00Z|2026-04-01T00:00:00Z|1100000000|1
sha256:$ING|nginx:1|2026-11-18T00:00:00Z|2026-10-01T00:00:00Z|190000000|1
sha256:$IDA||0001-01-01T00:00:00Z|2023-07-08T00:00:00Z|50000000|1
sha256:$IAL|alpine:3|2026-03-04T00:00:00Z|2026-02-01T00:00:00Z|8000000|1
sha256:$IMY|myapp:new|2024-01-15T00:00:00Z|2024-01-10T00:00:00Z|60000000|1
sha256:$IDE|6f0000000000:latest|2026-02-02T00:00:00Z|2026-02-01T00:00:00Z|1000000|1
sha256:$IAS|assets:v1 assets:latest|2022-01-01T00:00:00Z|2022-01-01T00:00:00Z|90000000|1
sha256:$IOL|oldtag:1|0001-01-01T00:00:00Z|2021-05-05T00:00:00Z|2000000|1
sha256:$ISN|mydb:snapshot|2023-03-03T00:00:00Z|2023-03-03T00:00:00Z|70000000|0
I
# The stub follows the CLI contract: listing needs -a/-q/--no-trunc, inspect needs --size for
# containers and the exact --format templates below (fields are printed in that order), and
# prints only the IDs asked for (failing on an unknown one, as docker does). The image list
# repeats an ID, as the containerd store does for an image with several tags.
# rm/rmi remove rows, so a rescan sees the change. CB_DOCKER_FAIL=ls makes the container list fail.
cat > "$T/bin/docker" <<'D'
#!/bin/bash
echo "docker $*" >> "$HOME/docker-calls"
D=$HOME/..
has() { local f=$1; shift; for a in "$@"; do [ "$a" = "$f" ] && return 0; done; return 1; }
# The engine resolves a container by full ID, then name, then ID prefix; an image by tag
# (":latest" implied), then ID or ID prefix.
cres() { awk -F'|' -v a="$1" '$1 == a { print; f = 1; exit } END { exit !f }' "$D/containers" ||
  awk -F'|' -v a="/$1" '$2 == a { print; f = 1; exit } END { exit !f }' "$D/containers" ||
  awk -F'|' -v a="$1" 'index($1, a) == 1 { print; f = 1; exit } END { exit !f }' "$D/containers"; }
ires() { local r=$1; case ${r##*/} in *:*) ;; *) r=$r:latest ;; esac
  awk -F'|' -v r="$r" '{ n = split($2, t, " "); for (i = 1; i <= n; i++) if (t[i] == r) { print; f = 1; exit } } END { exit !f }' "$D/images" ||
  awk -F'|' -v a="sha256:${1#sha256:}" 'index($1, a) == 1 { print; f = 1; exit } END { exit !f }' "$D/images"; }
pick() { # resolver format args...: rows asked for, one per argument; exit 1 if one is missing
  local res=$1 fmt=$2 st=0 i row; shift 2
  for i in "$@"; do case $i in -*|*'{{'*) continue ;; esac
    row=$($res "$i") || { st=1; continue; }
    if [ "$fmt" = '{{.Id}}' ]; then printf '%s\n' "${row%%|*}"; else printf '%s\n' "$row"; fi; done; return $st; }
fmt() { local p=""; for a in "$@"; do [ "$p" = --format ] && { printf '%s' "$a"; return; }; p=$a; done; }
# Containers need .ID: with .Id the CLI falls back to the JSON map, where a container without
# mounts has no HostConfig.Mounts and the template fails (checked on Docker 29).
CFMT='{{.ID}}|{{.Name}}|{{.Config.Image}}|{{.Image}}|{{.State.Status}}|{{.State.StartedAt}}|{{.State.FinishedAt}}|{{.Created}}|{{.SizeRw}}|{{range .HostConfig.Mounts}}{{if eq .Type "image"}}{{.Source}} {{end}}{{end}}'
IFMT='{{.Id}}|{{join .RepoTags " "}}|{{.Metadata.LastTagTime}}|{{.Created}}|{{.Size}}|{{len .RepoDigests}}'

case "$1 $2" in
  "info "*) exit 0 ;;
  "system df") printf '%s\n' 'Images|7|3|4.7GB|4.2GB (89%)' 'Containers|6|3|700MB|700MB (99%)' \
                 'Local Volumes|2|1|1GB|500MB (50%)' 'Build Cache|10|0|300MB|300MB' ;;
  "container ls")
    [ "${CB_DOCKER_FAIL:-}" = ls ] && exit 1
    has -a "$@" && has -q "$@" && has --no-trunc "$@" || exit 2
    cut -d'|' -f1 "$D/containers" ;;
  "container inspect") has --size "$@" && [ "$(fmt "$@")" = "$CFMT" ] || exit 2; shift 2; pick cres "$CFMT" "$@" ;;
  "image ls") has -q "$@" && has --no-trunc "$@" || exit 2; cut -d'|' -f1 "$D/images"; head -1 "$D/images" | cut -d'|' -f1 ;;
  "image inspect") f=$(fmt "$@"); [ "$f" = "$IFMT" ] || [ "$f" = '{{.Id}}' ] || exit 2; shift 2; pick ires "$f" "$@" ;;
  "rm "*)
    shift; for a in "$@"; do case $a in -*) exit 2 ;; esac
      row=$(cres "$a") || { st=1; continue; }
      case $(cut -d'|' -f5 <<< "$row") in running|paused|restarting) st=1; continue ;; esac
      grep -vF -- "${row%%|*}|" "$D/containers" > "$D/c.new"; mv "$D/c.new" "$D/containers"; done; exit ${st:-0} ;;
  "rmi "*)
    shift; for a in "$@"; do case $a in --no-prune) continue ;; -*) exit 2 ;; esac
      row=$(ires "$a") || { st=1; continue; }; iid=${row%%|*}; tags=$(cut -d'|' -f2 <<< "$row")
      r=$a; case ${r##*/} in *:*) ;; *) r=$r:latest ;; esac
      case " $tags " in *" $r "*) byid=0 ;; *) byid=1 ;; esac
      n=$(wc -w <<< "$tags")
      # A tag of an image with other tags is only untagged; the last reference (or the ID) removes
      # the image, which the engine refuses while any container uses it, or by ID with several tags.
      if [ "$byid" = 0 ] && [ "$n" -gt 1 ]; then
        awk -F'|' -v id="$iid" -v r="$r" 'BEGIN { OFS = "|" } $1 == id { n = split($2, t, " "); k = ""; for (i = 1; i <= n; i++) if (t[i] != r) k = k (k == "" ? "" : " ") t[i]; $2 = k } { print }' "$D/images" > "$D/i.new"
      else
        [ "$byid" = 1 ] && [ "$n" -gt 1 ] && { st=1; continue; }
        cut -d'|' -f4 "$D/containers" | grep -qxF -- "$iid" && { st=1; continue; }
        grep -vF -- "$iid|" "$D/images" > "$D/i.new"
      fi
      mv "$D/i.new" "$D/images"; done; exit ${st:-0} ;;
  *) exit 2 ;;
esac
D
chmod +x "$T/bin/docker"
H=$T/home; mkdir -p "$H"
run() { (cd "$H" && HOME=$H CB_OS=linux NO_COLOR=1 TERM=xterm PATH=$T/bin:$ND:/usr/bin:/bin "$CB" "$@" 2>&1); }
recs() { (cd "$H" && HOME=$H CB_OS=linux PATH=$T/bin:$ND:/usr/bin:/bin "$CB" -t) | awk -F'\t' '$4 ~ /docker rmi? /'; }
line() { printf '%s\n' "$1" | grep -n -- "$2" | head -1 | cut -d: -f1; }

CASE="report"
out=$(run -q -n)
check eval '! printf "%s\n" "$out" | grep -Eq -- "-> docker (volume prune|container prune|image prune|system prune)"'
check eval 'printf "%s\n" "$out" | grep -Eq "Local Volumes: .*-> docker volume ls -f dangling=true"'
sec=$(printf '%s\n' "$out" | sed -n '/^=== Docker containers not running/,/^$/p')
check eval 'printf "%s\n" "$sec" | grep -Eq "^ +700M  olddb \(postgres:15\), last ran 2025-01-05 +-> docker rm $CO$"'
check eval 'printf "%s\n" "$sec" | grep -Eq "^ +0K  neverrun \(alpine:3\), created 2026-03-04, never ran +-> docker rm $CN$"'
check eval 'printf "%s\n" "$sec" | grep -Eq "^ +2K  retag \(myapp:old\), last ran 2024-02-02 +-> docker rm $CT$"'
check eval '! printf "%s\n" "$sec" | grep -Eq "web|paused|restarting|mnt|leaving"'
check eval '[ "$(line "$sec" retag)" -lt "$(line "$sec" olddb)" ] && [ "$(line "$sec" olddb)" -lt "$(line "$sec" neverrun)" ]'
sec=$(printf '%s\n' "$out" | sed -n '/^=== Docker images no container uses/,/^$/p')
# A tagged image's command checks that its tags still name the measured image, as the record does:
# a command copied later must not remove whatever image a tag names by then.
check eval 'printf "%s\n" "$sec" | tr -s " " | grep -qF "node:18 node:lts-old, tagged 2024-05-06 -> [ \"\$(docker image inspect --format '"'"'{{.Id}}'"'"' node:18 node:lts-old | sort -u)\" = sha256:$INO ] && docker rmi --no-prune node:18 node:lts-old"'
check eval 'printf "%s\n" "$sec" | tr -s " " | grep -qF "ghcr.io/x/tool:2.0, tagged 2026-11-10 -> [ \"\$(docker image inspect --format '"'"'{{.Id}}'"'"' ghcr.io/x/tool:2.0 | sort -u)\" = sha256:$ITO ] && docker rmi --no-prune ghcr.io/x/tool:2.0"'
check eval '! printf "%s\n" "$sec" | grep -E -- "-> docker rmi --no-prune " | grep -Evq "sha256:[0-9a-f]{64}$"'
check eval 'printf "%s\n" "$sec" | grep -Eq "^ +48M  <none>, built 2023-07-08 +-> docker rmi --no-prune sha256:$IDA$"'
check eval 'printf "%s\n" "$sec" | tr -s " " | grep -qF "oldtag:1, built 2021-05-05 -> [ \"\$(docker image inspect --format '"'"'{{.Id}}'"'"' oldtag:1 | sort -u)\" = sha256:$IOL ] && docker rmi --no-prune oldtag:1"'
check eval '! printf "%s\n" "$sec" | grep -Eq "postgres|nginx|alpine|myapp|assets"'
# No registry has it (no digest): shown with why, but no command to paste and no record.
check eval 'printf "%s\n" "$sec" | grep -Eq "^ +67M  mydb:snapshot, tagged 2023-03-03  \(local only: no registry has it; docker save keeps a copy\)$"'
check [ "$(printf '%s\n' "$sec" | grep -c 'ghcr.io/x/tool:2.0')" -eq 1 ]
check eval '[ "$(line "$sec" "<none>")" -lt "$(line "$sec" node:18)" ] && [ "$(line "$sec" node:18)" -lt "$(line "$sec" tool:2.0)" ]'

CASE="-t"
r=$(recs)
check eval '! printf "%s\n" "$r" | grep -q mydb'
check [ "$(printf '%s\n' "$r" | grep -c .)" -eq 9 ]
check [ "$(printf '%s\n' "$r" | cut -f4 | sort -u | grep -c .)" -eq 9 ]
check eval 'printf "%s\n" "$r" | grep -qx "3	review	run	docker rm $CD	a01000000000 (alpine:3) - last ran 2026-01-02"'
check eval 'printf "%s\n" "$r" | grep -qx "48828	review	run	docker rmi --no-prune sha256:$IDA	<none> - built 2023-07-08"'
check eval 'printf "%s\n" "$r" | grep -qxF "977	review	run	[ \"\$(docker image inspect --format '"'"'{{.Id}}'"'"' 6f0000000000:latest | sort -u)\" = sha256:$IDE ] && docker rmi --no-prune 6f0000000000:latest	6f0000000000:latest - tagged 2026-02-02"'
check eval 'printf "%s\n" "$r" | grep -qx "716800	review	run	docker rm $CO	olddb (postgres:15) - last ran 2025-01-05"'
check eval 'printf "%s\n" "$r" | grep -qx "0	review	run	docker rm $CN	neverrun (alpine:3) - created 2026-03-04, never ran"'
check eval 'printf "%s\n" "$r" | grep -qxF "1074219	review	run	[ \"\$(docker image inspect --format '"'"'{{.Id}}'"'"' node:18 node:lts-old | sort -u)\" = sha256:$INO ] && docker rmi --no-prune node:18 node:lts-old	node:18 node:lts-old - tagged 2024-05-06"'
check eval '! printf "%s\n" "$r" | cut -f4 | grep -Eq -- " (-f|--force)( |$)"'
check eval '! printf "%s\n" "$r" | cut -f4 | grep -E "docker rmi" | grep -vq -- "--no-prune"'
check eval '! printf "%s\n" "$r" | awk -F"\t" "NF!=5" | grep -q .'

CASE="s sorts containers and images by their date, oldest first"
out=$(printf 'y\nsq' | (cd "$H" && CB_ASSUME_TTY=1 HOME=$H CB_OS=linux NO_COLOR=1 TERM=xterm PATH=$T/bin:$ND:/usr/bin:/bin "$CB" -q 2>&1))
order=$(printf '%s\n' "${out##*cacheback  }" | sed -nE 's/^..\[.\] +[^ ]+  +([0-9]{4}-[0-9]{2}-[0-9]{2} +)?([^ ]+) .*/\2/p' | tr '\n' ' ')
check eval '[ "$order" = "oldtag:1 <none> retag node:18 olddb a01000000000 6f0000000000:latest neverrun ghcr.io/x/tool:2.0 " ]'

CASE="pick a container, a tagged image and an untagged one"
# Checklist (by size): tool:2.0, node:18, olddb, <none>, oldtag:1, 6f0000000000:latest,
# a01000000000, retag, neverrun.
out=$(printf 'y\n j  yy\n' | (cd "$H" && CB_ASSUME_TTY=1 HOME=$H CB_OS=linux NO_COLOR=1 TERM=xterm PATH=$T/bin:$ND:/usr/bin:/bin "$CB" -q 2>&1))
check eval 'grep -qx "docker rmi --no-prune ghcr.io/x/tool:2.0" "$H/docker-calls"'
check eval 'grep -qx "docker rm $CO" "$H/docker-calls"'
check eval 'grep -qx "docker rmi --no-prune sha256:$IDA" "$H/docker-calls"'
check eval '! grep -Eq "^docker (rm|rmi) .*(b02|c03|d04|e05|f06|0aa|0bb|node|postgres|nginx|alpine|myapp|assets)" "$H/docker-calls"'
check eval 'grep -q "^$CD|/a01000000000|" "$T/containers"'
check eval 'grep -q "^sha256:$IDE|6f0000000000:latest|" "$T/images"'
check eval '! grep -Eq "^docker( [a-z]+)? prune" "$H/docker-calls"'
check eval '! grep -Eq -- " (-f|--force)( |$)" "$H/docker-calls"'
out=$(run -q -n)
check eval '! printf "%s\n" "$out" | grep -Eq "olddb|<none>|tool:2\.0"'
check eval 'printf "%s\n" "$out" | grep -q "neverrun"'
check eval 'printf "%s\n" "$out" | grep -q "node:18"'
# olddb was the only container on postgres:15, which is unused now.
check eval 'printf "%s\n" "$out" | tr -s " " | grep -qF "postgres:15, tagged 2025-01-01 -> [ \"\$(docker image inspect --format '"'"'{{.Id}}'"'"' postgres:15 | sort -u)\" = sha256:$IPG ] && docker rmi --no-prune postgres:15"'

CASE="a tag moved to an image in use while the prompt was open"
cp "$T/images" "$T/images.saved"; cp "$T/containers" "$T/containers.saved"; : > "$H/docker-calls"
rm -f "$T/keys"; mkfifo "$T/keys"
( cd "$H" && CB_ASSUME_TTY=1 HOME=$H CB_OS=linux NO_COLOR=1 TERM=xterm PATH=$T/bin:$ND:/usr/bin:/bin "$CB" -q < "$T/keys" > "$T/move.out" 2>&1 ) &
exec 5> "$T/keys"; printf 'y\n' >&5
ready=0; for _ in $(seq 1 300); do grep -q 'Delete some' "$T/move.out" 2>/dev/null && { ready=1; break; }; sleep 0.1; done
check [ "$ready" -eq 1 ]
sleep 0.5
# node:lts-old now names nginx's image (used by web), which also keeps nginx:1.
awk -F'|' -v n="$INO" -v g="$ING" 'BEGIN { OFS = "|" } $1 == "sha256:" n { $2 = "node:18" } $1 == "sha256:" g { $2 = "nginx:1 node:lts-old" } { print }' "$T/images" > "$T/i.new"; mv "$T/i.new" "$T/images"
printf ' yy\n' >&5; exec 5>&-; wait
check eval 'grep -q "^sha256:$ING|nginx:1 node:lts-old|" "$T/images"'
check eval 'grep -q "^sha256:$INO|node:18|" "$T/images"'
check eval '! grep -q "^docker rmi" "$H/docker-calls"'
check eval 'grep -qxF "docker image inspect --format {{.Id}} node:18 node:lts-old" "$H/docker-calls"'
check eval 'grep -q "failed" "$T/move.out"'
cp "$T/images.saved" "$T/images"; cp "$T/containers.saved" "$T/containers"; rm -f "$T/keys"

CASE="container list unreadable"
out=$(export CB_DOCKER_FAIL=ls; run -q -n)
check eval '! printf "%s\n" "$out" | grep -q "=== Docker images no container uses"'
check eval '[ -z "$(CB_DOCKER_FAIL=ls recs)" ]'

CASE="a container removed between listing and inspecting"
printf '%s\n' "$(id 999)" > "$T/ghost"
cp "$T/bin/docker" "$T/docker.real"
sed 's|^  "container ls")$|  "container ls") cat "$HOME/../ghost";|' "$T/docker.real" > "$T/bin/docker"
out=$(run -q -n)
check eval '! printf "%s\n" "$out" | grep -q "=== Docker images no container uses"'
check eval '! recs | grep -q "docker rmi"'
cp "$T/docker.real" "$T/bin/docker"

# Image mounts by tag: the engine keeps the ID it resolved when the container was created, and
# the tag may name another image now, so which image is in use is unknown and no image is
# offered. A mount by ID (the fixture above) only protects that image; a stopped container's
# mount counts too.
# "sha256:latest" is a tag of a repository named sha256, not an ID.
for m in "assets:v1" "assets" "missing:1" "sha256:latest" "STOPPED"; do
  CASE="image mount $m"; cp "$T/containers" "$T/containers.saved"
  if [ "$m" = STOPPED ]; then
    sed "s/^$CM|\/mnt|nginx:1|sha256:$ING|running|/$CM|\/mnt|nginx:1|sha256:$ING|exited|/" "$T/containers.saved" > "$T/containers"
  else
    sed "s/|sha256:$IAS \$/|$m /" "$T/containers.saved" > "$T/containers"
  fi
  out=$(run -q -n); r=$(recs)
  check eval '! printf "%s\n" "$out" | grep -q "assets"'
  check eval 'printf "%s\n" "$out" | grep -q "=== Docker containers not running"'
  if [ "$m" = STOPPED ]; then
    check eval 'printf "%s\n" "$out" | grep -q "=== Docker images no container uses"'
    check eval 'printf "%s\n" "$r" | grep -q "docker rmi"'
  else
    check eval '! printf "%s\n" "$out" | grep -q "=== Docker images no container uses"'
    check eval '! printf "%s\n" "$r" | grep -q "docker rmi"'
  fi
  cp "$T/containers.saved" "$T/containers"
done

CASE="engine with nothing in it"
: > "$T/containers"; : > "$T/images"
out=$(run -q -n)
check [ -z "$(recs)" ]
check eval 'printf "%s\n" "$out" | grep -q "=== Docker (reclaimable"'
check eval '! printf "%s\n" "$out" | grep -Eq "=== Docker (containers|images)"'

CASE="no docker daemon"
printf '#!/bin/sh\nexit 1\n' > "$T/bin/docker"
out=$(run -q -n)
check eval '! printf "%s\n" "$out" | grep -q "=== Docker"'

[ $fail -eq 0 ] && echo PASS
exit $fail
