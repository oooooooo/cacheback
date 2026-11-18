# AGENTS.md — cacheback

Notes for agents/developers continuing work on `cacheback`.

## What it is

`cacheback` is a **read-only** bash script that lists deletable caches and old
tool versions on **macOS** and **Linux / WSL (Ubuntu)**, each with a suggested cleanup
command. It is intended to be published (English only).

Two scripts:

- `cacheback` — the scanner/report. **Read-only.**
- `cacheback-clean` — interactive checklist that deletes what the user selects. It gets
  its items from `cacheback -t` (machine-readable output) and is the **only** place
  where anything is deleted.

Hard rules:

- **`cacheback` never deletes anything.** It only measures and prints hints.
  Only run read-only / dry-run tool commands (`brew cleanup -n`, `mise prune --dry-run`,
  `apt-get -s autoremove`, `uv python dir`, ...).
- **`cacheback-clean` deletes only after explicit selection + a `[y/N]` confirmation.**
  Nothing pre-selected. `rm` / `rmc` targets must be strictly inside `$HOME` (checked by
  `safe_path`). No `sudo` commands are offered.
- **No personal data** in the script (no usernames, hostnames, project names). Use `$HOME`.
- English for code, comments and output.

## Usage

```
./cacheback                             # known caches (>= 100 MB) + old versions (any size) + largest dirs
./cacheback -m 500                      # size threshold for the cache list (MB)
./cacheback -q                          # skip "largest directories" scan (faster)
./cacheback -p ~/src                    # also scan project trees (node_modules, target, .venv, ...); repeatable
./cacheback -h                          # help (printed from the leading header comment)
CB_OS=linux ./cacheback                 # force the Linux branch (smoke test on a Mac)
./cacheback -t                          # machine-readable records (for cacheback-clean)
./cacheback-clean [-m MB] [-p DIR]      # interactive checklist; deletes after y/N
```

## Structure (top to bottom)

1. Option parsing, OS detection (`uname`; WSL via `/proc/version` containing "microsoft").
2. Path variables: `H=$HOME`, `L=~/Library`, `AS=~/Library/Application Support`,
   `C=${XDG_CACHE_HOME:-~/.cache}`.
3. Target lists as heredocs, one entry per line: `path|description|cleanup hint`
   - `COMMON` (both OSes), `MAC`, `LINUX`. Nonexistent paths are skipped automatically.
4. **Known caches** section (threshold-based), then breakdown of `~/Library/Caches`
   and/or `~/.cache`, then `docker system df`.
5. **Old versions** section (size-independent) — see below.
6. Optional project scan (`-p`).
7. Largest directories (skipped with `-q`), then notes (Full Disk Access, sudo, WSL VHDX).

### `-t` mode (interface to cacheback-clean)

`-t` implies `-q`, redirects normal output to `/dev/null` and writes records to fd 3
(the original stdout) via `emit`:

```
KB <TAB> LEVEL <TAB> KIND <TAB> TARGET <TAB> LABEL
LEVEL: cache | old | review | project      KB 0 = size unknown
KIND:  rm (delete path) | rmc (delete contents) | cmd (run shell command)
```

- Known caches: `cache_emit` classifies the hint. `rm -rf <same path>[ ...]` → `rm`,
  `rm -rf <path>/*` → `rmc`, an exact match in its command whitelist → `cmd`; anything
  else is not emitted. Add new safe, non-sudo commands to that whitelist.
- Old versions: `rm -f/-rf @P@`, `nvm uninstall`, `sdk uninstall` (shell functions) → `rm`;
  other hints → `cmd` with `@P@`/`@N@` quoted by `printf %q`.
- mise / Homebrew / simulators: `cmd` with KB 0. Project scan: `rm`, level `project`.

### Old-version helpers

- `old_versions LABEL DIR KEEP HINT LEVEL [FILTER_REGEX]`
  - Lists entries of `DIR` except those in KEEP.
  - KEEP: space-separated names; tokens `newest` (highest by `sort -V`) and `mtime`
    (most recently modified) are resolved. Names not present in DIR are dropped.
  - HINT placeholders: `@P@` = quoted full path, `@N@` = entry name.
  - LEVEL: `old` (superseded; current is detected) or `review` (may still be needed).
  - Adds to `OLD_TOTAL` / `OLD_COUNT`, so always call it in the current shell — never
    inside a piped `while` loop (that runs in a subshell and loses the totals). Feed loops
    with a here-string (`done <<< "$list"`) instead, as `grouped_old` does.
- `grouped_old LABEL DIR MATCH_REGEX STRIP_SED HINT LEVEL` — for dirs with many
  products/extensions with versions in their names (VS Code extensions, JetBrains);
  keeps the newest per group.
- `running SUBPATH` — versions currently running (from `ps`), e.g. `claude/versions`.
- `link_target` — `readlink` of a symlink.

How "current" is detected:

| Tool | Kept |
|---|---|
| Claude Code `~/.local/share/claude/versions` | target of `~/.local/bin/claude` + running versions |
| Cursor Agent `~/.local/share/cursor-agent/versions` | targets of `~/.local/bin/{agent,cursor-agent}` + running |
| nvm / fnm | `node -v`, default alias, newest |
| pyenv / rbenv | global `version` file, `$PYENV_VERSION`, newest |
| rustup | `rustup default` / `settings.toml` |
| asdf | `~/.tool-versions`, newest per tool |
| SDKMAN | `current` symlink, newest |
| mise | delegated to `mise prune --dry-run` (only `tool@version` lines shown) |
| VS Code / Cursor server bins | most recently modified |
| Gradle, Android SDK, Xcode DeviceSupport, uv Python, JetBrains, extensions | newest |

## Compatibility constraints

- Must run on **macOS `/bin/bash` 3.2**: no associative arrays, no `mapfile`/`readarray`,
  no `${var,,}`. `+=`, `printf -v`, `sort -V` are OK (tested).
- Shebang is `#!/usr/bin/env bash`.
- Use `DU`/`DF`/`LS` wrappers (`command du` etc.): the author's interactive shell aliases
  `du`→`dust`, `df`→`duf`, `ls`→colored ls. Aliases do not apply to scripts, but keep the
  wrappers for safety.
- Colors: only when stdout is a TTY and `NO_COLOR` is unset. Print sizes with
  `hsize KB [WIDTH]` (pads, then colors: >= 1G red, >= 100M yellow, else green),
  suggested commands with `cmd`, section headers with `hdr`. Never put color codes inside
  `%Ns` padding (escape codes break alignment) — pad first, as `hsize` does.
- Display paths via `short()` (uses `$TILDE` variable; bash 5 may tilde-expand a literal
  `~` in `${var/pat/~}`). Hints use full quoted paths because `"~/..."` does not expand.
- BSD vs GNU: stick to `du -sk`, `df -Pk`, `find -print0 | xargs -0`, `paste -sd' ' -`.
- Avoid double counting in the cache total: children of `~/Library/Caches`, `~/.cache`
  and `~/.vscode-server` are excluded from `TOTAL` (see the `case` in the cache loop).
  Add new parent dirs there if you list both a parent and its children.

## Testing

```
# cacheback-clean: test in a sandbox (fake cacheback emitting records, HOME=<tmp dir>),
# driven by expect; or run for real and quit with q / answer n.

/bin/bash -n cacheback && bash -n cacheback   # syntax on bash 3.2 and 5.x
./cacheback -q                          # mac run (~30 s)
CB_OS=linux ./cacheback -q              # Linux branch smoke test
./cacheback -q -p ~/work                # project scan
```

Not yet verified on a real WSL/Ubuntu machine — do that before publishing.

## Status / TODO

- [ ] Run on real WSL (Ubuntu): check `/var/*` entries, snap, `apt-get -s autoremove`,
      `~/.vscode-server` detection, WSL note.
- [x] Add LICENSE (MIT) and README.
- [x] `grouped_old` results were missing from "Old versions total" (piped loop) — fixed with a here-string.
- [ ] Homebrew: `brew cleanup -n` line format (`Would remove`) not verified when items exist.
- [ ] Ideas not implemented yet (from a Codex review): simulator runtime images
      (`xcrun simctl runtime list`), .NET SDKs (`dotnet --list-sdks`), Docker buildx
      builders (`docker buildx du`), `$TMPDIR` / `DARWIN_USER_CACHE_DIR` on macOS,
      Gradle `jdks/`.
- [ ] Adopt targets from similar tools (Mole, mac-cleanup, BleachBit, kondo, npkill, DevCleaner):
      see [`docs/candidates.md`](docs/candidates.md). Start with its section 0
      (`CACHEDIR.TAG` detection, marker-file gating for `-p`); tick items there as they land.
      Respect its "Risky" notes — e.g. never list `~/.claude/projects` as deletable.
- Known non-goals: Claude desktop app data (`~/Library/Application Support/Claude/vm_bundles`)
  is intentionally not listed as deletable (re-downloaded by the app).
