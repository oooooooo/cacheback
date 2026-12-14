# AGENTS.md — cacheback

Notes for agents/developers continuing work on `cacheback`.

## What it is

`cacheback` is a single bash script that lists deletable caches on **macOS**
and **Linux / WSL (Ubuntu)**, each with a suggested cleanup command, and then
offers to delete the ones the user picks. It is intended to be published
(English only).

Hard rules:

- **The scan and report never delete anything.** Only run read-only tool
  commands (`docker system df`, ...).
- **Deleting happens only after three explicit steps**: the user answers `y`
  to "Delete some of these now?", selects items in the checklist (nothing
  preselected), and answers `y` to the final confirmation. The prompt appears
  only when stdin and stdout are terminals, `TERM` is set and not `dumb`, and
  neither `-n` nor `-t` is given; otherwise nothing is deleted and no temp file
  is written.
- **Installed tool versions are never offered** (Node/Python/Ruby/Java
  versions, rustup toolchains, Android SDK packages, editor extensions and
  server builds, JetBrains dirs, Xcode DeviceSupport, simulators, Homebrew
  kegs, ...). Which version is still in use cannot be detected reliably, so the
  "Old versions" section was removed. Their parent dirs may appear under Known
  caches with a descriptive hint (`nvm ls; nvm uninstall <version>`) that is
  not emitted as a record. Do not whitelist commands that remove old versions
  (`gem cleanup`, `brew cleanup`, `vagrant box prune`, `mise prune`, ...).
- `delete` / `empty` targets must be strictly inside `$HOME` (`safe_path`, checked
  when loading the checklist and again before deleting). No `sudo` commands are
  offered.
- **No personal data** in the script (no usernames, hostnames, project names).
  Use `$HOME`. The one exception is the repository URL in `-h`, where the
  details are (README); `-h` lists only the options.
- English for code, comments and output.

## Usage

```sh
./cacheback                 # known caches (>= 100 MB) + largest dirs
./cacheback -m 500          # size threshold for the cache list (MB)
./cacheback -q              # skip "largest directories" scan (faster)
./cacheback -p ~/src        # also scan project trees (repeatable)
./cacheback -h              # help (printed from the leading header comment)
CB_OS=linux ./cacheback     # force the Linux branch (smoke test on a Mac)
./cacheback -n              # report only, never ask to delete
./cacheback -t              # machine-readable records only
```

## Structure (top to bottom)

1. Option parsing, OS detection (`uname`; WSL via `/proc/version` containing
   "microsoft").
2. `HOME` check (absolute, an existing dir, not `/` even through a symlink,
   no control characters or `|`; otherwise a `cacheback: HOME ...` line on
   stderr and exit 1), then path variables: `H` (`HOME` without a trailing slash),
   `HP` (its physical path), `L=~/Library`, `AS=~/Library/Application
   Support`, and `C=$XDG_CACHE_HOME` only if its physical path passes
   `cachedir_ok`: strictly inside `$HP`, not in `~/Library` other than
   `~/Library/Caches`, not in a user dir (`~/Documents`, `~/Desktop`, ...)
   and not a parent of `~/.local/share`, `~/.config`, `~/.ssh` or the XDG
   data, config and state dirs; compared case-insensitively on macOS (else
   `~/.cache`, and the report says so). `~/.cache` is checked the same way:
   a link to `~` is not broken down, and one to `~/Library/Caches` is listed
   once (`C_IS_LC`). `phys` resolves paths; it keeps a
   name that ends in a newline intact.
3. Target lists as heredocs, one entry per line:
   `path|description|cleanup hint`
   - `COMMON` (both OSes), `MAC`, `LINUX`. Nonexistent paths are skipped
     automatically.
4. **Known caches** section (threshold-based), then the children of
   `~/Library/Caches` and/or `~/.cache` not already listed there ("Other
   items"), then Docker: reclaimable size per type from `docker system df`
   (no prune commands, in its rows or in Known caches hints), then stopped
   containers and images that no container uses, one row each, oldest first
   (`docker_items`). A tagged image with no `RepoDigests` (committed, loaded
   or built here, maybe the only copy) is listed with a note and no record. Running containers and
   images used by any container (also as an image mount) are never listed;
   images are listed only if every container could be read and no container
   mounts an image by tag (the engine keeps the ID it resolved then). The
   container template must use `.ID`: with `.Id` the CLI falls back to the
   JSON map, where a container without mounts has no `HostConfig.Mounts` and
   the template fails (Docker 29).
5. Optional project scan (`-p`). A dir named like a build output (`ART`)
   is offered only if it shows it is one (`isbuilt`, on its physical path):
   the project file it is built from is next to it (`node_modules` with
   `package.json`, `deno.json(c)` or `pnpm-workspace.yaml`; `target` with
   `pom.xml` or `build.sbt`, while Cargo's must hold its `CACHEDIR.TAG`, as a
   `target` next to `Cargo.toml` may not be Cargo's when `target-dir` moved
   it; `.gradle`, `.dart_tool`, `Pods`,
   `.next`, `.turbo`, `.parcel-cache` likewise), or it marks itself (a
   `CACHEDIR.TAG` with the standard signature, read as a regular file:
   `.pytest_cache`, `.mypy_cache`, `.ruff_cache`, a moved `target`;
   `pyvenv.cfg` in `.venv`; only `*.pyc` and `.DS_Store` in `__pycache__`).
   A build output that git tracks a file in (`tracked`: a vendored
   `node_modules` or `Pods`) is not offered; nor is one inside a repository
   that cannot be checked (no `git`, which the report notes, or `git
   ls-files` fails there). The repository is found as git finds it (a `.git`
   file, or a `.git` dir with `HEAD`), and `GIT_DIR` and the like are unset
   for the call. Nothing in an app bundle (`*.app` with `Contents/Info.plist`) or an npm
   prefix (`X/lib/node_modules` without `X/lib/package.json`) is offered,
   also above the root and case-insensitively on macOS (`installed`): an
   Electron app ships `package.json` next to its `node_modules`. A `target`
   that fails is searched further (`docs/target/app/node_modules`); other
   names that fail hold installed packages and are not (`outputs`).
   Roots are resolved first (`ROOTS`, logical;
   `RPHYS`, physical), so a missing one is reported, not fed into the NUL
   pipeline; `find -H` follows a root that is a symlink. The hidden dirs of
   `~`, `~/Library` and `~/Android` hold tool installs (`~/.gradle`, global
   `node_modules` per Node version), not projects: they are pruned where the
   walk enters `$HOME` from above, found by physical path (a check on the
   logical path let `-p ~/up/home`, with `~/up -> ..`, delete `~/.gradle`; on
   macOS the pattern keeps the case of `HP` and uses `-ipath`; a leading `//`
   is dropped; `~` and the dirs above it are walked into even when named like
   a build output). Each dir is taken once by physical path, not inside
   another one taken, and spelled under `~` when it is there. Dirs are
   measured on their own and ranked by what deleting one alone frees
   (`links`: files with links outside it stay); one awk pass over the rows
   shown splits those into links to outside every row (a store; they stay)
   and links only between rows (freed when those are deleted too). Sizes from
   `du -l` (one `du` per dir where `du` has no `-l`, macOS 11) bound that, so
   dirs are measured exactly only until no smaller one can reach the top 30.
   `projdir` picks the project of a build output: the `.git` root, else the
   outermost dir with a project file, not above the root (also by physical
   path) and never `~` itself. `lastmod` dates it by its newest regular file
   outside build outputs, `.git` and `.DS_Store` (folder times change when
   nested outputs are created or deleted); `~` and dirs above it get no date.
   `stat`/`date`/`du`/`xargs -r` flavors are probed with `command`, not taken
   from `OS`. Clones (APFS, Btrfs) cannot be told from copies and count in
   full.
6. Largest directories (skipped with `-q`), then notes (Full Disk Access,
   sudo, WSL VHDX).
7. The delete prompt and checklist. Rows of level `review` come after the
   caches and build outputs (`NC` rows), under a heading that names the risk
   of each kind present (`REVN`); `a` selects only the rows before `NC`, and
   the confirmation lists review rows under their own heading. Labels and
   commands are shown with control characters as `?`. `s` sorts rows by the date they were
   emitted with (`labeldate`: after `, modified` in project labels, after
   ` - ` in Docker labels; not a date in a path or name), oldest first and
   undated last, or by size; dates get their own column so a cut label
   does not hide them. `l` or right (`tree_view`) shows what a path row
   holds: `du -k -d 2` measured now, largest first, 10 per dir, with bars;
   it reads only, counts hard links in full (so it may show more than the
   row), and a `run` row shows its command. Keys come from
   `readkey`. Escape sequences are read whole (Ctrl/Alt/Shift arrows,
   function keys) and ignored unless they are plain arrows: a fixed two-byte
   read left the final `A` as the select-all key. `read -t` takes whole
   seconds only on bash 3.2.

### Tool dirs (`TOOLDIRS`)

`-p` never offers anything inside these dirs of `~`, even when a root names
them: they hold installed tools (each Node version's global packages, Go
modules, conda environments, editor extensions), not a project's output, and
installed versions are never offered. `toolpaths` also adds where a listed
dir resolves (a symlink into dotfiles or onto another disk) and where the
tools' variables put them (`NVM_DIR`, `CARGO_HOME`, `PNPM_HOME`, `GOPATH`'s
`pkg`, ...; never `~` itself, as `N_PREFIX=~` would hide every project).
Wherever they are, `lib/node_modules` without `lib/package.json` is an npm
prefix (n, a Node build, `.npmrc`'s `prefix`) and a dir with `emsdk.py` at its
top is an emsdk checkout. A root inside a tool dir is reported as skipped.
Matched by physical path (case-insensitively on macOS); a bind mount of `~`
is not resolved (its records fall outside `$HOME` and are dropped, but the
report still prints them). Other hidden dirs (`-p ~/.work`) are scanned
when named; all hidden dirs are pruned when the walk enters `~` from above.

<!-- markdownlint-disable MD013 -->
| Group | Dirs |
| --- | --- |
| Version managers, toolchains | `.asdf` `.cabal` `.cargo` `.deno` `.dotnet` `.elan` `.ghcup` `.gem` `.jenv` `.julia` `.nodenv` `.nvm` `.opam` `.pyenv` `.rbenv` `.rustup` `.rye` `.sdkman` `.stack` `.volta` `.bun` `.pub-cache` `.dartServer` `.gradle` `.m2` `.nuget` `.composer` `.cocoapods` `go/pkg` `.conda` `miniconda3` `anaconda3` `miniforge3` `mambaforge` `.fnm` `.fvm` `fvm` `.jdks` `.virtualenvs` `.pixi` `.mamba` `micromamba` `n` `.npm-global` `.npm-packages` `.linuxbrew` `opt` |
| Package caches, stores, per-user installs | `.npm` `.pnpm-store` `.yarn` `.cache` `.local` `.config` `Library/pnpm` `Library/Caches` |
| Editors, remote servers, AI agents | `.vscode` `.vscode-server` `.vscode-insiders` `.cursor` `.cursor-server` `.windsurf` `.windsurf-server` `.zed` `.claude` `.codex` `.gemini` `.copilot` `.vscode-oss` `.codeium` `.kiro` `.trae` `.positron` |
| SDKs, devices, containers | `.android` `Android` `Library/Android` `.platformio` `.arduino15` `.espressif` `.mozbuild` `.docker` `.colima` `.minikube` `.kube` `.vagrant.d` `.terraform.d` `.ollama` `.ccache` `.aws` `.var` (Flatpak) `snap` `emsdk` |
| macOS app data | `Library/Application Support` `Library/Developer` `Library/Containers` |
<!-- markdownlint-enable MD013 -->

Add a dir here and in `TOOLDIRS` together, with a case in
`tests/test_tool_dirs_safe.sh` when it adds a new kind.

### Records (`-t` output and the delete checklist)

`emit` writes one record per deletable item to fd 3. With `-t` (implies `-q`),
fd 3 is the original stdout and the report goes to `/dev/null`. When the delete
prompt will be shown, fd 3 is a `mktemp` file that the checklist reads after
the report (sorted by size, the largest per action and target, paths outside
`$HOME` dropped) and
removes right away; an EXIT trap also removes it. Otherwise fd 3 is
`/dev/null`.

```text
SIZE_KB <TAB> LEVEL <TAB> ACTION <TAB> TARGET <TAB> LABEL
LEVEL:  cache | review | project      SIZE_KB 0 = size unknown
ACTION: delete (the path) | empty (all it holds, keep it) | run (a command)
```

The names are spelled out because `-t` users read them; README ("For
scripts: `-t`") explains every column and value. `-h` does not list `-t`: it
is for scripts and tests. The checklist skips an action it does not know (a
record from an older version that called them `rm`, `rmc`, `cmd`).

- Known caches: `cache_kind` classifies the hint (`cache_emit` uses it).
  `rm -rf <same path>` exactly → `delete` (a caveat after it, such as
  `(if unused)`, means a check by hand: use a descriptive hint instead), `find <path> -mindepth 1 -delete` →
  `empty`
  (not `rm -rf <path>/*`: `*` skips hidden entries, which `remove` deletes and
  the size counts; the label reads `<path> (contents)`), an exact match
  in its command whitelist → `run`; anything else is not emitted. Add new safe,
  non-sudo cache commands to that whitelist.
- Project scan: `delete`, level `project`. Docker containers and images: `run`,
  level `review`: `docker rm <full id>` (the engine resolves a name before an
  ID prefix), `docker rmi --no-prune sha256:<id>` for an untagged image, and
  for a tagged one `docker rmi --no-prune <tags>` behind a check that every
  tag still names the measured image ID (the report prints the same checked
  command). Never `-f`. Tags must
  match `[A-Za-z0-9._/:@ -]`. Dates: `last ran` (`FinishedAt`), `tagged`
  (`Metadata.LastTagTime`, which re-tagging or re-pulling resets), `built`.
- "Other items" rows are listed, but a record (`delete`, level `review`) and
  an `rm` command come only with a `CACHEDIR.TAG` (`cachetag`): an unknown
  dir is not known to be regenerable (`~/.cache/R` holds what renv projects
  link to, `coursier` installed JDKs). The loop counts to 15 itself (not
  `head`), so only rows that were shown are recorded even when SIGPIPE is
  ignored. Every existing known path is skipped there, whatever its size.
- Trash (`~/.local/share/Trash`) and `~/Library/Logs` are `empty` records of
  level `review` (`cache_emit`): often cleared, but not caches.
- `-p` drops a build output that git tracks a file in (`tracked`), or that
  holds a repository (`.git`, `.hg`, `.svn`, `.jj`) or a tool dir
  (`holdswork`).
- `delete` / `empty` records are emitted only if the parent dir resolves
  inside the physical home dir, and `remove` checks that again from inside the parent
  right before deleting (for `empty`, the target must resolve to exactly that
  parent's child), so a dir swapped for a symlink is not followed. The
  checklist also records where each parent resolved when it was loaded
  (`R_PP`): a link moved since, even inside the home dir, is skipped
  ("now resolves elsewhere"). `remove` also skips a target with a mount
  point at or below it in `/proc/self/mountinfo` (`mounted_in`; tests point
  `CB_MOUNTINFO` at a file), and deletes with `find -xdev -delete`, so it
  never crosses to another filesystem where there is no mount table.
  `tests/test_mounts.sh` mounts tmpfs in a user namespace. "Other
  items" of a dir that resolves outside the home dir are not listed, and
  Known caches rows there show no `rm` command. On macOS, names are matched
  case-insensitively against the known entries.
- When the prompt will be shown, the scan runs with stdin from `/dev/null`
  (tools such as `docker` may prompt or read stdin) and the terminal is
  restored for the prompt; `stty` state is saved and restored on exit (bash 3.2
  can leave `-echo` after a trap in `read -s`).
- Known caches print one line per item, the cleanup hint in place of the
  description (the description is used only in `-t` labels). Tagged "Other
  items" rows get `rm -rf <qpath>`; each child is measured by its own path (names
  with a tab or newline are skipped).

## Compatibility constraints

- Must run on **macOS `/bin/bash` 3.2**: no associative arrays, no
  `mapfile`/`readarray`, no `${var,,}`. `+=`, `printf -v`, `sort -V` are OK
  (tested).
- bash 3.2 finds the end of a `$( )` by counting parentheses and quotes, not
  by parsing: inside one, start every `case` pattern with `(` (`(a|b) ...;;`),
  and keep here-document bodies in `$(cat <<EOF ...)` free of a lone `'` or
  `"` (`Corepack's` broke the whole script on macOS). `bash -n` on bash 4+
  misses both; `tests/test_bash32_parse.sh` checks them (with `/bin/bash` on
  a Mac, with `tests/lib/bash32_comsub.py` elsewhere).
- Shebang is `#!/usr/bin/env bash`.
- Errors are one line on stderr, `cacheback: what: details`, with the raw
  error at the end (`die`); a usage mistake (an unknown option, a `-m` that
  is not a whole number, an argument without `-p`) adds `Try 'cacheback -h'.`
  and exits 2 (`usage_error`), anything else exits 1. Nothing goes to stdout,
  so `-t` gives no records. `tests/test_cli_errors.sh` covers each one.
- Every external command the script needs is in the check near the top
  (`required commands not found`); add a new one there. `stty` is not (the
  checklist copes without it), nor `git` (without it `-p` offers nothing in a
  repository), nor `docker` and the tools that `run` records call. `tests/test_missing_tools.sh` runs every path with only those
  commands. The README does not list requirements: a missing command is named
  at run time.
- Use the `DU`/`DF` wrappers (`command du`, `command df`): the author's
  interactive shell aliases `du`→`dust` and `df`→`duf`. Aliases do not apply
  to scripts, but keep the wrappers for safety; `ls` is not used.
- Colors: only when stdout is a TTY, `TERM` is not `dumb` and `NO_COLOR` is
  unset. Print sizes with
  `hsize KB [WIDTH]` (pads, then colors: >= 1G red, >= 100M yellow, else
  green), suggested commands with `cmd`, section headers with `hdr`. Never put
  color codes inside `%Ns` padding (escape codes break alignment) — pad first,
  as `hsize` does.
- Print every item with `row KB TEXT [CMD] [NOTE]` (`SIZE  TEXT -> CMD
  (NOTE)`, same columns in all sections). CMD must be runnable as-is (it is
  colored as a command); explanations go in NOTE.
- Display paths via `short()` (uses `$TILDE` variable; bash 5 may tilde-expand
  a literal `~` in `${var/pat/~}`). "Other items" and project commands use
  `qpath`: `~/` plus the single-quoted rest (`"~/..."` does not expand; `%q`
  leaves `#`, a zsh glob). Record TARGETs keep full paths. `run` records are
  run with `bash -c` in `/` by the delete checklist. `emit` drops records whose fields
  contain a tab or newline.
- `shopt -u patsub_replacement` at the top: bash 5.2 otherwise rewrites `&` and
  `\` in the replacement of `${var//pat/rep}`.
- BSD vs GNU: stick to `du -sk`, `df -Pk`, `find -print0 | xargs -0`,
  `paste -sd' ' -`. Read `df` through `dfk`: a filesystem name with spaces
  (autofs's `map auto_home`, an SMB share) shifts the columns, so they are
  found from the capacity column.
- Paths may hold bytes that are not UTF-8 (SMB, exFAT, a variable's value).
  In a UTF-8 locale the Mac's `tr` stops at such a byte, its `sed` fails and
  its `find -ipath` matches no such pattern, which offered tool dirs and the
  hidden dirs of `~`. Run `tr`, `sed`, `grep -i` and `find` patterns on paths
  with `LC_ALL=C` (`lower`, `fpat`), and the `sort`s whose lines carry paths
  that are later deleted; case folding is then ASCII only. Not the
  whole script: the checklist cuts labels by characters.
  `tests/test_odd_names.sh` covers both; where the filesystem refuses such
  names (APFS), it checks only the variables.
- Avoid double counting in the cache total: children of `~/Library/Caches`,
  `~/.cache` and `~/.vscode-server` are excluded from `TOTAL` (see the `case`
  in the cache loop). Add new parent dirs there if you list both a parent and
  its children.

## Testing

```sh
# The delete flow is tested with CB_ASSUME_TTY=1 (tests/test_interactive.sh),
# which lets keystrokes be piped in; for a real run, answer n or press q.

tests/run.sh                    # all tests/test_*.sh (sandbox HOME, stubs)
/bin/bash -n cacheback && bash -n cacheback   # syntax on bash 3.2 and 5.x
./cacheback -q                  # mac run (~30 s)
CB_OS=linux ./cacheback -q      # Linux branch smoke test
./cacheback -q -p ~/work        # project scan
tests/macos_check.sh            # Mac: bash -n, tests, real report
tests/p_review.sh ~/src         # -p rows git tracks, and what the last change moved
```

Tests build a throwaway `HOME` with `mktemp -d` and replace tools (`npm`,
`docker`, ...) with stubs that print their arguments, so printed and `-t`
commands are checked by running them. Every test file starts with
`. "$(dirname "$0")/lib/env.sh" || exit 1`, and `tests/run.sh` refuses one
that does not: `tests/lib/env.sh` unsets `DOCKER_CONTEXT`, points
`DOCKER_HOST` and `DOCKER_CONFIG` at nonexistent paths, sets `ND` (a docker
that always fails) and unsets the developer's tool variables. A test that
selects all items without a docker stub would otherwise remove the machine's
real images (this happened twice while the Docker listing was developed).
A test that cannot run here (a tool it needs is missing) exits 77, and
`tests/run.sh` shows it as `skip`, not `ok`. Never pipe `y` into a manual
run whose `PATH` reaches real tools. `tests/test_no_old_versions.sh` keeps
installed versions out of the report, the records and the checklist;
`tests/test_tool_dirs_safe.sh` covers `-p ~` and a cache dir with a space.
Write the test first and see it fail for the expected reason.

Run on real WSL2 (Ubuntu) as well as macOS before publishing.

## Status / TODO

- [x] Run on real WSL2 (Ubuntu): `/var/*` entries, `~/.cursor-server`
      detection and the WSL note work.
- [x] Run on a real Mac (macOS 27.2.1, `/bin/bash` 3.2.57, BSD tools):
      `tests/macos_check.sh` passes, the checklist by hand included (issues
      #1 and #2). It found that the script did not parse on bash 3.2
      (`tests/test_bash32_parse.sh` now checks that on Linux too) and test
      stubs that assumed GNU `stat` and `du`.
- [x] Add LICENSE (MIT) and README.
- [x] Removed the "Old versions" section: a Codex review found that the
      in-use version could be offered (wrong groups, other roots, tool
      commands that delete more than shown).
- [ ] Wrong-deletion bugs found by Codex and Claude Code on 2026-11-20
      (reproduced in sandboxes unless marked; fix with a test first):
  - [x] Empty or relative `HOME`: `safe_path` accepts any absolute path.
        A second Codex review added: `HOME` ending in a newline, symlink
        aliases in `XDG_CACHE_HOME`, an `rmc` target swapped right before it
        is entered, known dirs created during the scan, short Docker IDs that
        name another container, tags moved before the delete, image mounts,
        `docker rmi` pruning parents (all fixed with tests).
  - [x] Unusual `XDG_CACHE_HOME` (`$HOME`, `~/Library`, outside `$HOME`,
        relative, containing `|`): "Other items" offers `~/Documents`,
        iCloud Drive or JetBrains Local History, and prints `rm` for paths
        outside `$HOME`.
  - [x] Parent symlinks: `~/.cache` (or a parent swapped after the scan)
        pointing outside `$HOME` lets the checklist delete outside files.
  - [x] "Other items" reads `du` output by line: `tool` (trailing space) is
        measured but `tool` is deleted.
  - [x] "Other items" offers Android Studio's Local History
        (`~/.cache/Google`, `~/Library/Caches/Google`) and Corepack's
        installed package managers (`~/.cache/node`).
  - [x] `LISTED` holds only known paths above the threshold, so a known
        child can become an "Other items" `rm` (not reproduced; timing).
  - [x] `-p` matched names only: `~/Applications/*.app`, Homebrew and
        `src/docs/target` (no project marker) were offered. Marker gating
        (`tests/test_project_markers.sh`).
  - [x] A `node_modules` or `Pods` committed to git (vendored, maybe with
        local edits) passes marker gating; it is not re-downloadable.
        `tracked` drops it (`tests/test_project_tracked.sh`).
  - [x] `run` records ran in the caller's directory: in a Yarn Berry project
        `yarn cache clean` removes its `.yarn/cache`, and a project's `.npmrc`
        or `uv.toml` moves the cache. They now run in `/`
        (`tests/test_interactive.sh`).
  - [ ] `run` records are still not bound to the measured path: an
        environment variable or `~/.npmrc` can move the cache a command
        cleans (`npm_config_cache`), NuGet `all` clears more than the row
        shows, and dedup by command hides the other paths. Each still cleans
        only a cache, so the size, not the deletion, can be wrong.
  - [x] Printed Docker commands `docker volume prune -a` and
        `docker container prune` can delete database volumes and container
        data (not emitted as records). Replaced by per-item listing of
        stopped containers and unused images.
  - [x] `~/.m2/repository` as a whole can hold locally installed artifacts
        that are not re-downloadable.
  - [x] Playwright/Puppeteer `delete` ignores "(if unused)"; they are browser
        builds pinned per tool version. All three now get a descriptive
        hint and no record (`tests/test_conditional_caches.sh`).
  - [x] `empty` (then `rmc`) deletes hidden entries while the confirmation
        shows `/*`.
  - [x] `-t` emits `delete` records outside `$HOME` (`emit` drops them;
        `tests/test_safety_paths.sh`).
  - [x] A byte that is not UTF-8 in a path or a tool variable made the
        Mac's `tr`/`sed`/`find -ipath` fail, so `-p` offered tool dirs and
        the hidden dirs of `~` (`tests/test_odd_names.sh`; APFS refuses such
        names, so on a Mac only the variables were checked).
  - [ ] Case folding is ASCII only (`LC_ALL=C`): a root or tool variable
        typed in another non-ASCII case than the disk spells it (or NFC vs
        NFD) misses the tool-dir match. Comparing by device and inode
        (`-ef`) would catch both. `tests/test_tool_dirs_unicode.sh`
        reproduces it where the filesystem treats both spellings as one
        name (APFS); elsewhere it is skipped. Fix once it fails on a Mac.
- [x] Wrong deletions found by Codex (codex-kwc) and Claude Code on
      2026-12-13, fixed with tests: `XDG_CACHE_HOME=~/Documents` (or `~/.local`,
      `~/.config`) and `~/.cache -> ~` broke user data down into "Other
      items"; macOS `~/.cache -> ~/Library/Caches` offered JetBrains Local
      History; unknown children of the cache dir (`R`, `coursier`, `Cypress`,
      `deno`) were offered; Trash and Logs were `cache`; a repository or a tool
      dir inside a `-p` output, and a `target` next to `Cargo.toml` that was not
      Cargo's, were offered; a parent link moved inside `~` after the scan;
      `a` selected review rows; tagged images no registry has were offered;
      `docker system prune -a --volumes` and `docker buildx prune` hints; a
      project outside `~` printed `rm`; a carriage return in a name reached
      the terminal; a relative `DOCKER_CONFIG` changed meaning in `/`.
- [x] Left from that review, fixed with tests: a mount inside a candidate was
      deleted through (`mounted_in`, `find -xdev`); the report printed
      `docker rmi <tags>` without the tag check; `workspaceStorage` was
      suggested for deleting (a `note: ...` hint is printed as a note, with
      no command).
- [ ] Ideas not implemented yet (from a Codex review): `$TMPDIR` /
      `DARWIN_USER_CACHE_DIR` on macOS, Docker buildx builders
      (`docker buildx du`).
- [ ] Adopt targets from similar tools (Mole, mac-cleanup, BleachBit, kondo,
      npkill, DevCleaner): see [`docs/candidates.md`](docs/candidates.md).
      Start with its section 0 (`CACHEDIR.TAG` detection, marker-file gating
      for `-p`); tick items there as they land. Respect its "Risky" notes —
      e.g. never list `~/.claude/projects` as deletable. Skip candidates that
      remove tool versions.
- Known non-goals: Claude desktop app data
  (`~/Library/Application Support/Claude/vm_bundles`) is intentionally not
  listed as deletable (re-downloaded by the app).
