# cacheback

Find caches and old tool versions you can safely delete — on **macOS** and **Linux / WSL**.

`cacheback` is a single, **read-only** bash script. It measures well-known cache
directories and superseded tool versions, sorts them by size, and prints a suggested
cleanup command for each one. **It never deletes anything** — you review the list and
run the commands you want yourself.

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

Items are tagged:

- `[old]` — superseded; the current version was detected and is kept.
- `[review]` — probably unused, but a project or device may still need it. Check first.

## Install

```sh
git clone https://github.com/oooooooo/cacheback.git
cd cacheback
./cacheback
```

Optionally copy or symlink `cacheback` into a directory on your `PATH`.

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
    4.6G  ~/Library/Developer/CoreSimulator/Devices               iOS simulators
          -> xcrun simctl delete unavailable
    2.4G  ~/.local/share/pnpm                                     pnpm store / global
          -> pnpm store prune
  Total (approx.): 21.3G

=== Old versions (any size) ===
  Claude Code — keeping: 2.1.327
    [old]       328M  ~/.local/share/claude/versions/2.1.323
             -> rm -f "/Users/you/.local/share/claude/versions/2.1.323"
  Old versions total: 10 items, 1.4G (excluding Homebrew/mise/apt/snap)
```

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
