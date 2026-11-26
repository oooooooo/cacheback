# cacheback

Finds caches you can delete on **macOS** and **Linux / WSL**, and deletes only
the ones you pick and confirm.

<!-- markdownlint-disable MD013 -->
```sh
mkdir -p ~/.local/bin && curl -fsSL https://raw.githubusercontent.com/oooooooo/cacheback/main/cacheback -o ~/.local/bin/cacheback && chmod +x ~/.local/bin/cacheback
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
=== Known caches (>= 100 MB) ===
    2.4G  ~/.local/share/pnpm                                     -> pnpm store prune
    1.5G  ~/Library/Caches/ms-playwright                          -> rm -rf ~/Library/Caches/ms-playwright (if unused)
    1.2G  ~/.nvm/versions                                         -> nvm ls; nvm uninstall <version>
  Total (approx.): 21.3G

Delete some of these now? [y/N] y

cacheback  2 selected, 3.9G   (2/48)   sorted by size
space select  a all/none  s sort  l tree  y delete  q quit  up/down j/k move
  [x]    2.4G  [cache]               ~/.local/share/pnpm - pnpm store / global: pnpm store prune
> [x]    1.5G  [cache]               ~/Library/Caches/ms-playwright - Playwright browsers
  [ ]    780M  [project] 2024-03-03  ~/src/old/node_modules - then npm/pnpm/yarn install
```
<!-- markdownlint-enable MD013 -->

Nothing is selected at first.

| Key | Does |
| --- | --- |
| `↑` `↓` / `j` `k` | move |
| `space` | select / unselect |
| `a` | select all / none |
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
| Other items | unknown dirs in `~/Library/Caches` or `~/.cache` |
| Docker | stopped containers, images no container uses (oldest first) |
| Projects (`-p`) | `node_modules`, `target`, `.next`, `.venv`, with a date |
| Largest dirs | dot-dirs in `~`, `~/Library`, `~/.local/share`, `~/.config` |

Never offered for deleting:

- installed tool versions (Node, Python, SDKs): the row shows the tool's own
  command instead, as `~/.nvm/versions` above
- paths outside your home directory, and anything that needs `sudo` (Docker
  items and tool commands act on the tool's own data)
- running containers, images in use, and Docker volumes (they may hold data)
- with `-p`, anything inside tool dirs such as `~/.nvm` or `~/.cargo`, app
  bundles (`.app`) and npm's global installs, and a dir that has only the name
  of a build output (`docs/target` without `Cargo.toml`)

`[review]` rows may still be needed: check them before selecting.

## For scripts: `-t`

`cacheback -t` prints the items, one per line, and never deletes:

```text
SIZE_KB <TAB> LEVEL <TAB> ACTION <TAB> TARGET <TAB> LABEL
204800   cache  delete  /home/you/.npm/_logs  ~/.npm/_logs - npm logs
```

- `LEVEL`: `cache` is a known cache; `review` means check first (an unknown dir
  in a cache dir, a Docker item); `project` is a `-p` build output.
- `ACTION`: `delete` deletes `TARGET`; `empty` deletes everything `TARGET`
  holds, hidden entries too, and keeps it; `run` runs `TARGET` with `bash -c`.
  Older versions used `rm`, `rmc` and `cmd`.
- `SIZE_KB` is `0` when unknown or under 1 KB; `LABEL` is for people.

## Notes

- Sizes are approximate. A project's size is what deleting it frees: files
  hard-linked from elsewhere (pnpm's store) are not counted, but APFS and
  Btrfs clones are.
- macOS: give your terminal **Full Disk Access** to measure every folder.
- WSL: the Windows-side disk (VHDX) does not shrink by itself; compact it from
  Windows.
- Set `NO_COLOR=1` to turn colors off.

## License

[MIT](LICENSE)
