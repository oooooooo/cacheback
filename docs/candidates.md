# Candidate targets from similar tools

Cleanup targets found in the **source code** of similar open-source cleaners that
`cacheback` does **not** cover yet. Not adopted yet — this is a backlog.

Researched 2026-11-18 by reading the actual definition files (not READMEs):

| Short name | Repository | Files read |
|---|---|---|
| Mole | tw93/Mole | `lib/clean/dev.sh`, `user.sh`, `system.sh`, `purge_shared.sh`, `cmd/analyze/cleanable.go` |
| mac-cleanup | fwartner/mac-cleanup | `mac-cleanup` |
| mac-cleanup-py | mac-cleanup/mac-cleanup-py | `mac_cleanup/default_modules.py` |
| BleachBit | bleachbit/bleachbit | `cleaners/{claude,vscode,slack,discord,docker,android_studio,winetricks}.xml` |
| kondo | tbillington/kondo | `kondo-lib/src/lib.rs` |
| npkill | voidcosmos/npkill | `src/core/constants/profiles.constants.ts` |
| DevCleaner | vashpan/xcode-dev-cleaner | `DevCleaner/Model/XcodeFiles.swift` |

Scope: regenerable disk space only. Privacy/history wiping (browser history, cookies,
recent files) is intentionally out of scope.

Status legend for future work: `[ ]` not done, `[x]` adopted, `[-]` rejected (say why).

---

## 0. Mechanisms to adopt first

- [ ] **`CACHEDIR.TAG` detection** (Mole `cleanable.go`, npkill). A directory containing a
  `CACHEDIR.TAG` file whose content starts with
  `Signature: 8a477f597d28d172789f06886806bc55` declares itself a regenerable cache
  (written by Cargo `target`, `.pytest_cache`, `.mypy_cache`, `.ruff_cache`, uv, ...).
  A generic `find -name CACHEDIR.TAG` pass in `-p` mode (and possibly under `~`) catches
  unlisted caches safely.
- [ ] **Marker-file gating for `-p`** (kondo, npkill). Only flag an artifact dir when its
  project marker sits next to it, e.g. `target` only with `Cargo.toml` / `pom.xml` /
  `build.sbt`; `vendor` only with `composer.json`. `cacheback` currently matches `target`
  unconditionally. Required before adding the generic names in section C.

## A. Known cache paths

| # | OS | Path | What | Cleanup | Source | Note |
|---|---|---|---|---|---|---|
| 1 | mac | `~/Library/Developer/XCTestDevices` | Simulator clones from parallel XCTest; often many GB | quit Xcode; `rm -rf ~/Library/Developer/XCTestDevices/*` | Mole | |
| 2 | mac | `/Library/Developer/CoreSimulator/Caches` | System-level simulator dyld caches | `sudo rm -rf /Library/Developer/CoreSimulator/Caches/*` (rebuilt) | Mole | |
| 3 | mac | `~/Library/Developer/Xcode/iOS Device Logs` | Old device logs / crash DBs | `rm -rf` contents | mac-cleanup, DevCleaner | |
| 4 | mac | `~/Library/Developer/Xcode/DocumentationCache`, `/Library/Developer/Xcode/DocumentationCache` (`DeveloperDocumentation*.index`), `~/Library/Developer/Shared/Documentation/DocSets` | Per-Xcode-version doc indexes | keep newest, delete the rest | DevCleaner, Mole | |
| 5 | mac | `~/Library/Developer/Xcode/UserData/IB Support` | Interface Builder cache | `rm -rf` | Mole | |
| 6 | mac | `~/Library/Developer/CoreSimulator/Profiles/Runtimes/*/Contents/Resources/RuntimeRoot/System/Library/Caches/*` | Caches inside simulator runtimes | `rm -rf` with Simulator closed | Mole | |
| 7 | mac | `~/Library/Application Support/<App>/{Cache,Code Cache,GPUCache,DawnGraphiteCache,DawnWebGPUCache,CachedData,CachedExtensionVSIXs,CachedProfilesData,blob_storage,Crashpad,logs}` | Electron app caches (Cursor, Claude, Discord, Windsurf, Antigravity, Docker Desktop, Slack GPUCache, ...) | quit the app, then delete | BleachBit, Mole | Glob over `Application Support/*/` instead of per-app entries |
| 8 | linux | `~/.config/{Code,Cursor,Slack,discord,Claude}/{Cache,Code Cache,GPUCache,CachedData,CachedExtensionVSIXs,logs}`, Flatpak `~/.var/app/*/cache` | Same Electron caches on Linux (no VS Code/Cursor desktop entries today) | quit the app, then delete | BleachBit | |
| 9 | both | `~/.claude/{cache,downloads,plugins/cache,debug,logs}`, `~/.claude/*.log` | Claude Code caches/logs | `rm -rf` | BleachBit | **Never touch** `~/.claude/projects` (sessions/memory), `file-history`, `backups`, `plugins/marketplaces` |
| 10 | mac | `~/Library/Caches/com.anthropic.claudefordesktop`, `~/Library/Application Support/Claude/{Cache,Code Cache,GPUCache,sentry}` | Claude Desktop caches | quit the app, then delete | Mole | Do not touch `vm_bundles` (re-downloaded VM) |
| 11 | both | `~/.cache/codex-runtimes`, `~/.codex/.tmp` | Codex CLI runtimes / staging | `rm -rf` when Codex is not running | Mole | |
| 12 | both | `${COREPACK_HOME:-~/.cache/node/corepack}` | Corepack pnpm/yarn binaries | `corepack cache clean` | Mole | |
| 13 | both | `~/.rustup/downloads`, `~/.rustup/tmp` | Leftover toolchain downloads | `rm -rf` | Mole | |
| 14 | both | `~/.pyenv/cache`, `~/.rbenv/cache` | Source tarballs from builds | `rm -rf` | Mole | |
| 15 | both | `~/.bundle/cache`, `~/.gem/specs`, `~/.gem/ruby/*/cache/*.gem` | Bundler/RubyGems download caches | `rm -rf` | Mole | We only list `~/.gem` as a whole |
| 16 | both | `~/.cache/electron` (mac: `~/Library/Caches/electron`), `~/.cache/node-gyp`, `~/.node-gyp` | Electron zips, node-gyp headers | `rm -rf` | Mole | |
| 17 | mac | `~/.docker/buildx/cache`, `~/.docker` | Buildx cache (only listed on Linux today) | `docker buildx prune` | Mole | |
| 18 | both | `/nix/store` | Nix garbage | `nix-collect-garbage -d` / `nix-store --gc` | Mole | |
| 19 | linux | `~/.local/share/containers` | Rootless Podman/Buildah storage | `podman system prune -a` | Mole (partial: `storage/tmp/*`) | **Risky:** `-a` removes images/volumes |
| 20 | both | `~/mambaforge/pkgs` | Conda package cache | `conda clean --tarballs --index-cache` | Mole | |
| 21 | both | `~/.ivy2/cache`, `~/.sbt/boot`, `~/.stack/programs`, `~/.cabal/packages`, `~/.hex/cache`, `~/.mix/archives`, `~/.opam/download-cache`, `~/.cpan/build`, `~/.cache/zig` | JVM/Scala/Haskell/BEAM/OCaml/Perl/Zig caches | `rm -rf` | Mole | |
| 21b | both | `~/.conan2/p` | Conan C++ packages | `conan cache clean` / `conan remove '*'` | mac-cleanup-py | |
| 22 | both | `~/.cache/pre-commit` | pre-commit hook envs; often 1 GB+ | `pre-commit gc` (stale) / `pre-commit clean` (all) | Mole | |
| 23 | both | `~/.android/build-cache`, `~/.android/cache` | Safe subpaths of `~/.android` | `rm -rf` | Mole, mac-cleanup | |
| 24 | both | `~/.expo/{expo-go,android-apk-cache,ios-simulator-app-cache,native-modules-cache,template-cache,versions-cache,schema-cache}` | Expo caches | `rm -rf` | Mole | |
| 25 | both | `~/.cache/{prisma,typescript,webpack,vite,eslint,prettier,gitlab-runner}`, `~/.config/gcloud/logs`, `~/.azure/logs`, `~/.kube/cache`, `~/.sonar`, `~/.oh-my-zsh/cache` | Smaller dev caches | `rm -rf` contents | Mole | |
| 26 | both | `~/*.hprof` | Java / Android Studio heap dumps; GB each | `rm ~/*.hprof` | mac-cleanup, mac-cleanup-py | |
| 27 | mac | `~/Library/Application Support/Steam/{appcache,depotcache,htmlcache,logs,steamapps/shadercache,steamapps/temp,steamapps/download}` (linux analogue `~/.local/share/Steam/...`, unverified) | Steam caches | `rm -rf` with Steam closed | mac-cleanup, Mole | |
| 28 | mac | `~/Library/Application Support/Adobe/Common/Media Cache Files` | Adobe media cache | `rm -rf` contents | mac-cleanup | |
| 29 | mac | `~/Library/Application Support/Google/DriveFS/*/content_cache`, `~/Dropbox/.dropbox.cache` | Sync-client caches | clear from the app | mac-cleanup | **Risky:** DriveFS may hold offline/unsynced files — list as `[review]` only |
| 30 | mac | `$(getconf DARWIN_USER_CACHE_DIR)` → `com.apple.metal`, `com.apple.metalfe`, `com.apple.gpuarchiver` | GPU shader caches | `rm -rf` (regenerated) | Mole | |
| 31 | mac | `~/Library/iTunes/iPhone Software Updates/*.ipsw` | Cached device firmware; GB each | `rm` | Mole | |
| 32 | mac | `/Applications/Install macOS *.app` | Leftover macOS installers (~12–15 GB) | `sudo rm -rf` after checking | Mole | **Risky:** may be kept for a USB installer. Leave `/macOS Install Data` alone |
| 33 | linux | `~/.winetrickscache`, `~/.wine/drive_c/windows/temp` | Wine/winetricks temp | `rm -rf` | BleachBit | |

## B. Old-version detection

| # | OS | Location | Keep rule | Cleanup | Level | Source |
|---|---|---|---|---|---|---|
| 34 | mac | Simulator runtimes (`xcrun simctl runtime list -j`) | flag runtimes not used by any device in `xcrun simctl list devices -j`; 5–10 GB each, outside `~/Library` | `xcrun simctl runtime delete <id>` | review | Mole `check_orphaned_simulator_runtimes` |
| 35 | mac | `~/Library/Developer/Xcode/DerivedData/*` | flag entries whose `info.plist` `WorkspacePath` no longer exists; skip `ModuleCache` | `rm -rf` entry | old | DevCleaner |
| 36 | both | JetBrains Toolbox: mac `~/Library/Application Support/JetBrains/Toolbox/apps/<product>/ch-*/<build>`, linux `~/.local/share/JetBrains/Toolbox/apps/...` | newest per channel (mtime) | `rm -rf`, or Toolbox "keep previous versions" setting | old | Mole |
| 37 | both | GitHub Copilot CLI `~/.copilot/pkg/universal/<ver>` | the one `~/.local/bin/copilot` links to (same pattern as Claude Code) | `rm -rf` | old | Mole |
| 38 | mac | Claude Desktop bundled Claude Code: `~/Library/Application Support/Claude/claude-code/<ver>`, `.../claude-code-vm/<ver>` | newest, or the one in `claude-code-vm/.sdk-version` | `rm -rf` with Claude Desktop closed | old | Mole |
| 39 | both | Codex app-server `~/.codex/packages/app-server-daemon/releases/*` | current release | `rm -rf` | old | Mole |
| 40 | linux | Flatpak runtimes | unused runtimes | `flatpak uninstall --unused` | review | none of the scanned tools (common practice; optional) |

## C. Project artifact dir names (`-p`)

Check the marker (in parentheses) before flagging. Requires the marker-gating mechanism in section 0.

**Safe to add**

| Ecosystem | Dir names (marker) | Source |
|---|---|---|
| JS | `.nuxt`, `.output` (`nitro.json`), `.svelte-kit`, `.astro`, `.angular`, `.nx` (`nx.json`), `.docusaurus`, `storybook-static`, `coverage` (`lcov.info` / `coverage-final.json`), `.nyc_output`, `.expo` | npkill, Mole, kondo |
| Python | `.tox`, `.nox`, `__pypackages__`, `.pixi` (`pixi.toml`), `htmlcov`, `.eggs`, `venv`/`env` (only if `pyvenv.cfg` exists) | npkill, kondo, Mole |
| Elixir | `_build`, `deps` (`mix.exs`), `.elixir_ls`, `.elixir-tools`, `.lexical` | kondo, npkill |
| Haskell | `.stack-work`, `dist-newstyle` | kondo, npkill |
| Scala | `.bloop`, `.metals` (`build.sbt`), `project/target` | npkill, kondo |
| C/C++ | `cmake-build-debug`, `cmake-build-release`, `CMakeFiles` (`CMakeCache.txt`) | kondo, npkill |
| Swift | `.build`, `.swiftpm` (`Package.swift`), in-project `DerivedData`, `Carthage/Build` | kondo, Mole |
| Android / React Native | `.cxx` (`build.gradle`), `android/build`, `ios/build`, `.metro` | npkill, kondo, Mole |
| Zig | `.zig-cache`, `zig-cache`, `zig-out` (`build.zig`) | kondo, npkill, Mole |
| Terraform | `.terraform` (`.terraform.lock.hcl`) — needs `terraform init` again, resets selected workspace | kondo, npkill |
| Terragrunt | `.terragrunt-cache` | Mole |
| Other | `.cpcache` (`deps.edn`), `elm-stuff` (`elm.json`), `.xwin-cache` (Cargo) | npkill, kondo |

**Needs a gate or carries risk** — list as `[review]`

| Ecosystem | Dir names (marker) | Risk | Source |
|---|---|---|---|
| Godot | `.godot`, `.import` (`project.godot`) | close the editor first | kondo, npkill |
| Unity | `Library`, `Temp`, `Obj` (only with `Assets` + `ProjectSettings`) | full reimport afterwards | kondo, npkill |
| Unreal | `Intermediate`, `DerivedDataCache`, `Saved`, `Binaries` (`*.uproject`) | `Saved` holds user config/autosaves | kondo |
| .NET | `bin`, `obj` (only with `*.csproj` / `project.assets.json`) | generic names | kondo, npkill, Mole |
| Generic | `build`, `dist`, `out` (only beside `package.json`, `build.gradle(.kts)`, `pubspec.yaml`) | may be committed or hand-made | kondo, npkill, Mole |
| PHP | `vendor` (only with `composer.json` + `vendor/autoload.php`) | Go/Ruby projects often commit `vendor/` | npkill, kondo |
| Jupyter | `.ipynb_checkpoints` | notebook autosave backups | kondo, Mole |
