# cacheback

Finds caches you can delete on **macOS** and **Linux / WSL**, and deletes only
the ones you pick and confirm.

## Install

<!-- markdownlint-disable MD013 -->
```sh
mkdir -p ~/.local/bin && curl -fsSL https://raw.githubusercontent.com/oooooooo/cacheback/main/cacheback \
  -o ~/.local/bin/cacheback && chmod +x ~/.local/bin/cacheback
cacheback
```
<!-- markdownlint-enable MD013 -->

If the shell says `cacheback: command not found`, `~/.local/bin` is not in
your `PATH` (the default on macOS): run
`echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.zshrc` and open a new
terminal.

## What you see

<!-- markdownlint-disable MD013 -->
```text
$ cacheback -p ~/src
=== Known caches (>= 100 MB) ===
    820M  ~/Library/pnpm/store                                    -> pnpm store prune
    750M  ~/Library/Caches                                        -> quit the app, then delete its folder (regenerated)
    610M  ~/Library/Caches/ms-playwright                          -> pinned per Playwright version: delete those no project uses
    450M  ~/Library/Developer/Xcode/DerivedData                   -> rm -rf ~/Library/Developer/Xcode/DerivedData
    230M  ~/.npm/_cacache                                         -> npm cache clean --force
    180M  ~/.nvm/versions                                         -> nvm ls; nvm uninstall <version>
    140M  ~/Library/Caches/Homebrew                               -> rm -rf ~/Library/Caches/Homebrew
  Total of these rows (approx.): 2.4G

=== Regenerable build outputs in project trees (top 30) ===
    260M  ~/src/shop/node_modules, modified 2024-03-03            -> rm -rf ~/src/shop/node_modules  (then npm/pnpm/yarn install)
    120M  ~/src/api/.venv, modified 2025-11-05                    -> rm -rf ~/src/api/.venv  (then uv sync / python -m venv)

6 item(s) can be deleted from here; the others need the commands above.
Delete some of these now? [y/N] y

cacheback  2 selected, 1.2G   (3/6)   sorted by size
space select  a all caches  s sort  l tree  y delete  q quit  up/down j/k move
  [x]    820M              ~/Library/pnpm/store - pnpm store: pnpm...
  [x]    450M              ~/Library/Developer/Xcode/DerivedData -...
> [ ]    260M  2024-03-03  ~/src/shop/node_modules - then npm/pnpm...
  [ ]    230M              ~/.npm/_cacache - npm cache: npm cache ...
  [ ]    140M              ~/Library/Caches/Homebrew - Homebrew cache
  [ ]    120M  2025-11-05  ~/src/api/.venv - then uv sync / python...
```
<!-- markdownlint-enable MD013 -->

Nothing is selected at first.

| Key | Does |
| --- | --- |
| `↑` `↓` / `j` `k` | move |
| `space` | select / unselect |
| `a` | select all caches and build outputs / none (never the rows under the review heading) |
| `s` | sort by size, or by date (oldest first) |
| `l` / `→` | show what the item holds, like dust |
| `y` | show what will run, then delete after one more `[y/N]` |
| `q` | quit without deleting |

## Options

```sh
cacheback            # known caches (>= 100 MB) and the largest dirs
cacheback -m 500     # only caches of 500 MB or more
cacheback -n         # report only, never ask to delete
cacheback -p ~/src   # also build outputs in your projects (repeatable)
cacheback -q         # skip the "largest dirs" scan (faster)
```

## What it finds

| Section | Examples |
| --- | --- |
| Known caches | npm, pnpm, pip, uv, Cargo, Go, Gradle, Xcode DerivedData |
| Other items | unknown dirs in `~/Library/Caches` or `~/.cache`: listed; offered (as review) only with a `CACHEDIR.TAG` |
| Docker | stopped containers, images no container uses (oldest first); an image no registry has is listed only |
| Projects (`-p`) | `node_modules`, `target`, `.next`, `.venv`, with a date |
| Largest dirs | dot-dirs in `~`, `~/Library`, `~/.local/share`, `~/.config` |

Never offered for deleting:

- installed tool versions (Node, Python, SDKs): the row shows the tool's own
  command instead, as `~/.nvm/versions` above
- paths outside your home directory, and anything that needs `sudo`. Rows
  that run a tool (`docker rm`, `npm cache clean`) let that tool delete its
  own data, wherever it keeps it
- running containers, images in use, and Docker volumes (they may hold data)
- with `-p`, anything inside tool dirs such as `~/.nvm` or `~/.cargo`, app
  bundles (`.app`) and npm's global installs, a dir that has only the name
  of a build output (`docs/target` without `Cargo.toml`, a `target` that
  Cargo did not tag), and one that git tracks or that holds a repository or
  a tool dir
- browsers pinned per tool version (Playwright, Puppeteer) and
  `~/.m2/repository`, which can hold what `mvn install` put there
- VS Code's `workspaceStorage` (each workspace's editor and extension state)
- anything on another disk or share mounted inside a selected dir: such a
  dir is skipped

Review rows are not caches: Trash, logs, a dir that only says it is a
cache, Docker containers and images. The checklist lists them after the
caches, under a heading that says what each kind risks, and `a` does not
select them.

## For scripts: `-t`

`cacheback -t` prints the items, one per line, and never deletes:

```text
SIZE_KB <TAB> LEVEL <TAB> ACTION <TAB> TARGET <TAB> LABEL
204800   cache  delete  /home/you/.npm/_logs  ~/.npm/_logs - npm logs
```

- `LEVEL`: `cache` is a known cache; `review` means not a cache, check first (a
  dir in a cache dir with a `CACHEDIR.TAG`, Trash, logs, a Docker item);
  `project` is a `-p` build output.
- `ACTION`: `delete` deletes `TARGET`; `empty` deletes everything `TARGET`
  holds, hidden entries too, and keeps it; `run` runs `TARGET` with `bash -c`
  from `/` (in a project, `yarn cache clean` would clean that project's cache).
  Older versions used `rm`, `rmc` and `cmd`.
- `SIZE_KB` is `0` when unknown or under 1 KB; `LABEL` is for people.

## Notes

- Sizes are approximate. A project's size is what deleting it frees: files
  hard-linked from elsewhere (pnpm's store) are not counted, but APFS and
  Btrfs clones are.
- macOS: give your terminal **Full Disk Access** to measure every folder.
- WSL: the Windows-side disk (VHDX) does not shrink by itself; compact it from
  Windows.
- Set `NO_COLOR=1` to turn colors off (they are off anyway when the output is
  not a terminal or `TERM=dumb`).

## License

[MIT](LICENSE)
