# cacheback

Find caches and old tool versions you can safely delete — on **macOS** and **Linux / WSL**.

`cacheback` is a single, **read-only** bash script. It measures well-known cache
directories and superseded tool versions, sorts them by size, and prints a suggested
cleanup command for each one. **It never deletes anything** — you review the list and
run the commands you want yourself.

Prefer not to copy-paste? The companion script **`cacheback-clean`** shows the same
findings as a checklist: select items with space, press `y`, confirm, and only those are
deleted.

## What it finds

- **Known caches** (above a size threshold): package manager caches (npm, pnpm, Yarn,
  pip, uv, Cargo, Go, Gradle, Maven, CocoaPods, Homebrew, ...), browser-automation
  downloads (Playwright, Puppeteer), IDE caches, Xcode DerivedData and simulators,
  Docker, and the contents of `~/Library/Caches` / `~/.cache`.
- **Old versions** (any size), keeping the one currently in use:

  | Tool | What is kept |
  |---|---|
  | Claude Code, Cursor Agent | the version linked from `~/.local/bin` + running versions |
  | nvm, fnm | `node -v`, the default alias, the newest |
  | pyenv, rbenv | the global version, `$PYENV_VERSION`, the newest |
  | rustup | the default toolchain |
  | asdf | versions in `~/.tool-versions`, the newest per tool |
  | SDKMAN | the `current` link, the newest |
  | mise | whatever `mise prune --dry-run` would keep |
  | VS Code / Cursor server, Gradle, Android SDK, Xcode DeviceSupport, uv Python, JetBrains, editor extensions | the newest / most recently used |

  Homebrew (`brew cleanup`, `brew autoremove`), apt (`autoremove`) and disabled snap
  revisions are reported as counts.
- **Project build outputs** (optional, `-p`): `node_modules`, `target`, `.next`,
  `.venv`, `__pycache__`, `Pods`, ... under the directories you name.
- **Largest directories** in `~/Library` (macOS) or `~/.local/share` / `~/.config`
  (Linux), and the largest dot-directories in `~`.

Old-version groups are tagged:

- `[old]` — superseded; the current version was detected and is kept.
- `[review]` — probably unused, but a project or device may still need it. Check first.

## Install

```sh
git clone https://github.com/oooooooo/cacheback.git
cd cacheback
./cacheback
```

Optionally copy or symlink `cacheback` and `cacheback-clean` into a directory on your
`PATH`.

Requirements: bash 3.2+ (macOS's built-in `/bin/bash` works) and standard
`du` / `df` / `find` / `awk`. Tools such as `brew`, `mise` or `docker` are queried only
if installed.

## Usage

```sh
cacheback                 # known caches (>= 100 MB) + old versions + largest dirs
cacheback -m 500          # only list caches of 500 MB or more
cacheback -q              # quick: skip the "largest directories" scan
cacheback -p ~/src        # also scan project trees (repeatable: -p ~/src -p ~/work)
cacheback -h              # help
```

Output is colored on a terminal (sizes by magnitude, suggested commands in cyan).
Set `NO_COLOR=1` to disable colors.

Example (abridged):

```
=== Known caches (>= 100 MB) ===
    4.6G  ~/Library/Developer/CoreSimulator/Devices               -> xcrun simctl delete unavailable
    2.4G  ~/.local/share/pnpm                                     -> pnpm store prune
    1.5G  ~/Library/Caches/ms-playwright                          -> rm -rf ~/Library/Caches/ms-playwright if unused
  Total (approx.): 21.3G

=== Old versions (any size) ===
  [old] Claude Code — keeping: 2.1.327
    328M  ~/.local/share/claude/versions/2.1.323                  -> rm -f ~/.local/share/claude/versions/2.1.323
  Old versions total: 10 items, 1.4G (excluding Homebrew/mise/apt/snap)
```

## Interactive cleanup: `cacheback-clean`

```sh
cacheback-clean               # caches (>= 100 MB) and old versions
cacheback-clean -m 500 -p ~/src
```

```
cacheback-clean  2 selected, 3.9G   (2/48)
space select   a all/none   y delete selected   q quit   up/down j/k move
  [x]    2.4G  [cache]   ~/.local/share/pnpm - pnpm store / global: pnpm store prune
> [x]    1.5G  [cache]   ~/Library/Caches/ms-playwright - Playwright browsers
  [ ]    337M  [old]     ~/.local/share/claude/versions/2.1.326 - Claude Code
  [ ]    187M  [review]  ~/Library/Android/sdk/build-tools/34.0.0 - Android ...
```

| Key | Action |
|---|---|
| `↑` `↓` / `j` `k` | move |
| `space` | select / unselect |
| `a` | select all / none |
| `y` | show what will run, then ask `[y/N]` before deleting |
| `q` | quit without deleting |

- Nothing is pre-selected. `[review]` items may still be needed — check before selecting.
- Only items with a mechanical cleanup are offered: deleting a path, or a tool's own clean
  command (`pnpm store prune`, `pyenv uninstall`, `brew cleanup`, ...). Items that need
  manual steps ("quit the app first") and anything requiring `sudo` stay in the report.
- Paths are deleted only if they are inside your home directory.
- It runs `cacheback -t` under the hood, so keep both scripts in the same directory
  (symlinks are fine) or put `cacheback` on your `PATH`.

## Notes

- Sizes are measured with `du` and are approximate.
- On macOS, some folders can't be read unless your terminal has **Full Disk Access**.
- On Linux, sizes under `/var` may be under-reported unless run with `sudo`.
- On WSL, freeing space inside Linux does not shrink the Windows-side virtual disk
  (VHDX) automatically; compact it from Windows afterwards.
- Always read a suggested command before running it. Deleting a cache is usually safe
  (it is rebuilt on demand) but may cost a re-download.

## License

[MIT](LICENSE)
