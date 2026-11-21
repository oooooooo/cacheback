# cacheback

Find caches you can safely delete — on **macOS** and **Linux / WSL**.

`cacheback` is a single bash script. It measures well-known cache directories,
sorts them by size, and prints a suggested cleanup command for each one. Then it
asks whether to delete some of them now: answer `y`, pick items in a checklist,
confirm, and only those are deleted. **The scan itself never deletes
anything**, and without a terminal (pipes, scripts) or with `-n` there is no
prompt.

## What it finds

- **Known caches** (above a size threshold): package manager caches (npm, pnpm,
  Yarn, pip, uv, Cargo, Go, Gradle, Maven, CocoaPods, Homebrew, ...),
  browser-automation downloads (Playwright, Puppeteer), IDE caches, Xcode
  DerivedData, and the contents of `~/Library/Caches` / `~/.cache`.
- **Docker** (if running): reclaimable space per type, then stopped containers
  (with their last run date) and images no container uses (with the date they
  were last tagged or pulled), oldest first, each with its own `docker rm` /
  `docker rmi`. Running containers and images any container uses (also as an
  image mount) are never offered. Volumes are not offered: they may hold
  databases.
- **Project build outputs** (optional, `-p`): `node_modules`, `target`,
  `.next`, `.venv`, `__pycache__`, `Pods`, ... under the directories you name.
  Hidden dirs at the top of `~`, `~/Library` and `~/Android` are skipped (tool
  installs) unless you name them, however the path is spelled; known tool
  dirs (`~/.nvm`, `~/.cargo`, `~/go/pkg`, conda, editor servers, ...; the
  list is in AGENTS.md) are skipped even when named. Each dir is
  listed once. Each row shows when its project last changed (the newest file
  in the repository, or the outermost dir with a project file, outside build
  outputs and `.git`) and the size deleting frees: files hard-linked from
  elsewhere (pnpm's store) stay, and the note says how much, or how much is
  shared with other listed dirs. Only hard links are counted: copy-on-write
  clones (APFS, Btrfs, XFS; pnpm and uv use them by default on macOS) are
  counted in full.
- **Largest directories** in `~/Library` (macOS) or `~/.local/share` /
  `~/.config` (Linux), and the largest dot-directories in `~`.

Installed tool versions (nvm, pyenv, rustup, SDKMAN, Android SDK, editor
extensions, ...) are never offered for deletion: which version is still in use
cannot be told reliably. Their folders appear under Known caches with a hint
for the tool that manages them, e.g. `nvm ls; nvm uninstall <version>`.

## Install

```sh
git clone https://github.com/oooooooo/cacheback.git
cd cacheback
./cacheback
```

Optionally copy or symlink `cacheback` into a directory on your `PATH`.

Requirements: bash 3.2+ (macOS's built-in `/bin/bash` works) and standard
`du` / `df` / `find` / `awk`. `docker` is queried only if installed.

## Usage

```sh
cacheback            # known caches (>= 100 MB) + largest dirs
cacheback -m 500     # only list caches of 500 MB or more
cacheback -q         # quick: skip the "largest directories" scan
cacheback -p ~/src   # also scan project trees (repeatable)
cacheback -n         # report only, never ask to delete
cacheback -h         # help
```

Output is colored on a terminal (sizes by magnitude, suggested commands in
cyan). Set `NO_COLOR=1` to disable colors.

Example (abridged):

<!-- markdownlint-disable MD013 -->
```text
=== Known caches (>= 100 MB) ===
    2.4G  ~/.local/share/pnpm                                     -> pnpm store prune
    1.5G  ~/Library/Caches/ms-playwright                          -> rm -rf ~/Library/Caches/ms-playwright (if unused)
    1.2G  ~/.nvm/versions                                         -> nvm ls; nvm uninstall <version>
  Total (approx.): 21.3G
```
<!-- markdownlint-enable MD013 -->

## Deleting

After the report, `cacheback` asks `Delete some of these now? [y/N]`. Answer
`y` to get a checklist of the same findings (`-m` and `-p` apply here too):

<!-- markdownlint-disable MD013 -->
```text
cacheback  2 selected, 3.9G   (2/48)   sorted by size
space select  a all/none  s sort  l tree  y delete  q quit  up/down j/k move
  [x]    2.4G  [cache]               ~/.local/share/pnpm - pnpm store / global: pnpm store prune
> [x]    1.5G  [cache]               ~/Library/Caches/ms-playwright - Playwright browsers
  [ ]    780M  [project] 2024-03-03  ~/src/old/node_modules, modified 2024-03-03 - then npm/pnpm/yarn install
```
<!-- markdownlint-enable MD013 -->

| Key | Action |
| --- | --- |
| `↑` `↓` / `j` `k` | move |
| `space` | select / unselect |
| `a` | select all / none |
| `s` | sort by size, or by date (oldest first; rows without a date last) |
| `l` / `→` | show what the item holds, like dust (any key: back) |
| `y` | show what will run, then ask `[y/N]` before deleting |
| `q` | quit without deleting |

- Nothing is pre-selected. `[review]` items may still be needed — check before
  selecting.
- Only items with a mechanical cleanup are offered: deleting a path, or a
  tool's own clean command (`pnpm store prune`, `uv cache clean`, ...). Items
  that need manual steps ("quit the app first") and anything requiring `sudo`
  stay in the report.
- Paths are deleted only if they are inside your home directory, also when
  a parent folder is a symlink. `XDG_CACHE_HOME` is used only if it points
  to a folder inside your home directory (not `~`, and not in `~/Library`
  other than `~/Library/Caches`).
- Sizes are from the scan; already removed items are skipped.

## Notes

- Sizes are measured with `du` and are approximate.
- On macOS, some folders can't be read unless your terminal has **Full Disk
  Access**.
- On Linux, sizes under `/var` may be under-reported unless run with `sudo`.
- On WSL, freeing space inside Linux does not shrink the Windows-side virtual
  disk (VHDX) automatically; compact it from Windows afterwards.
- Always read a suggested command before running it. Deleting a cache is
  usually safe (it is rebuilt on demand) but may cost a re-download.

## License

[MIT](LICENSE)
