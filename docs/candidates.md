# Candidate targets from similar tools

Cleanup targets found in the **source code** of similar open-source cleaners
that `cacheback` does **not** cover yet. Not adopted yet — this is a backlog.

Researched 2026-11-18 by reading the actual definition files (not READMEs).
Reviewed 2026-11-20 by Codex and Claude Code: unsafe entries were moved to
section B or marked **Risky**, and rows 41+ were added.

<!-- markdownlint-disable MD013 -->
| Short name | Repository | Files read |
| --- | --- | --- |
| Mole | tw93/Mole | `lib/clean/dev.sh`, `user.sh`, `system.sh`, `purge_shared.sh`, `cmd/analyze/cleanable.go` |
| mac-cleanup | fwartner/mac-cleanup | `mac-cleanup` |
| mac-cleanup-py | mac-cleanup/mac-cleanup-py | `mac_cleanup/default_modules.py` |
| BleachBit | bleachbit/bleachbit | `cleaners/{claude,vscode,slack,discord,docker,android_studio,winetricks}.xml` |
| kondo | tbillington/kondo | `kondo-lib/src/lib.rs` |
| npkill | voidcosmos/npkill | `src/core/constants/profiles.constants.ts` |
| DevCleaner | vashpan/xcode-dev-cleaner | `DevCleaner/Model/XcodeFiles.swift` |
<!-- markdownlint-enable MD013 -->

Scope: regenerable disk space only. Privacy/history wiping (browser history,
cookies, recent files) and installed tool versions are intentionally out of
scope.

Status legend for future work: `[ ]` not done, `[x]` adopted, `[-]` rejected
(say why).

---

## 0. Mechanisms to adopt first

- [ ] **`CACHEDIR.TAG` detection** (Mole `cleanable.go`, npkill). A directory
  containing a `CACHEDIR.TAG` file whose content starts with
  `Signature: 8a477f597d28d172789f06886806bc55` declares itself a regenerable
  cache (written by Cargo `target`, `.pytest_cache`, `.mypy_cache`,
  `.ruff_cache`, uv, ...). A generic `find -name CACHEDIR.TAG` pass in `-p`
  mode (and possibly under `~`) catches unlisted caches safely.
- [x] **Marker-file gating for `-p`** (kondo, npkill). Only flag an artifact
  dir when its project marker sits next to it, e.g. `target` only with
  `Cargo.toml` / `pom.xml` / `build.sbt`; `vendor` only with `composer.json`.
  `cacheback` currently matches `target` unconditionally. Required before
  adding the generic names in section C.

## A. Known cache paths

<!-- markdownlint-disable MD013 -->
| # | OS | Path | What | Cleanup | Source | Note |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | mac | `~/Library/Developer/XCTestDevices` | Simulator clones from parallel XCTest; often many GB | quit Xcode; `rm -rf ~/Library/Developer/XCTestDevices/*` | Mole | |
| 2 | mac | `/Library/Developer/CoreSimulator/Caches` | System-level simulator dyld caches | `sudo rm -rf /Library/Developer/CoreSimulator/Caches/*` (rebuilt) | Mole | |
| 3 | mac | `~/Library/Developer/Xcode/iOS Device Logs` | Old device logs / crash DBs | `rm -rf` contents | mac-cleanup, DevCleaner | |
| 4 | mac | `~/Library/Developer/Xcode/DocumentationCache`, `/Library/Developer/Xcode/DocumentationCache` (`DeveloperDocumentation*.index`), `~/Library/Developer/Shared/Documentation/DocSets` | Per-Xcode-version doc indexes | `rm -rf` (rebuilt by Xcode) | DevCleaner, Mole | Do not pick a version to keep: whole dir only |
| 5 | mac | `~/Library/Developer/Xcode/UserData/IB Support` | Interface Builder cache | `rm -rf` | Mole | |
| 6 | mac | `~/Library/Developer/CoreSimulator/Profiles/Runtimes/*/Contents/Resources/RuntimeRoot/System/Library/Caches/*` | Caches inside simulator runtimes | `rm -rf` with Simulator closed | Mole | |
| 7 | mac | `~/Library/Application Support/<App>/{Cache,Code Cache,GPUCache,DawnGraphiteCache,DawnWebGPUCache,CachedData,CachedExtensionVSIXs,CachedProfilesData,Crashpad,logs}` | Electron app caches (Cursor, Claude, Discord, Windsurf, Antigravity, Docker Desktop, Slack GPUCache, ...) | quit the app, then delete | BleachBit, Mole | Glob over `Application Support/*/` instead of per-app entries. Not `blob_storage`: IndexedDB blobs are app data |
| 8 | linux | `~/.config/{Code,Cursor,Slack,discord,Claude}/{Cache,Code Cache,GPUCache,CachedData,CachedExtensionVSIXs,logs}`, Flatpak `~/.var/app/*/cache` | Same Electron caches on Linux (no VS Code/Cursor desktop entries today) | quit the app, then delete | BleachBit | |
| 9 | both | `~/.claude/{cache,downloads,debug,logs}`, `~/.claude/*.log` | Claude Code caches/logs | `rm -rf` | BleachBit | **Never touch** `~/.claude/projects` (sessions/memory), `file-history`, `backups`, `plugins/marketplaces`. **Risky:** `plugins/cache` may hold installed plugins (unverified) |
| 10 | mac | `~/Library/Caches/com.anthropic.claudefordesktop`, `~/Library/Application Support/Claude/{Cache,Code Cache,GPUCache,sentry}` | Claude Desktop caches | quit the app, then delete | Mole | Do not touch `vm_bundles` (re-downloaded VM) |
| 11 | both | `~/.codex/.tmp` | Codex CLI staging | `rm -rf` when Codex is not running | Mole | `~/.cache/codex-runtimes` moved to B (installed runtimes) |
| 13 | both | `~/.rustup/downloads`, `~/.rustup/tmp` | Leftover toolchain downloads | `rm -rf` | Mole | |
| 14 | both | `~/.pyenv/cache`, `~/.rbenv/cache` | Source tarballs from builds | `rm -rf` | Mole | |
| 15 | both | `~/.bundle/cache`, `~/.gem/specs`, `~/.gem/ruby/*/cache/*.gem` | Bundler/RubyGems download caches | `rm -rf` | Mole | We only list `~/.gem` as a whole |
| 16 | both | `~/.cache/electron` (mac: `~/Library/Caches/electron`), `~/.cache/node-gyp`, `~/.node-gyp` | Electron zips, node-gyp headers | `rm -rf` | Mole | |
| 17 | mac | `~/.docker/buildx/cache`, `~/.docker` | Buildx cache (only listed on Linux today) | `docker buildx prune` | Mole | |
| 18 | both | `/nix/store` | Nix garbage | `nix-store --gc` | Mole | **Risky:** not `nix-collect-garbage -d`, which deletes old generations (rollback) |
| 19 | linux | `~/.local/share/containers` | Rootless Podman/Buildah storage | `podman system prune -a` | Mole (partial: `storage/tmp/*`) | **Risky:** `-a` removes images/volumes |
| 20 | both | `~/mambaforge/pkgs` | Conda package cache | `conda clean --tarballs --index-cache` | Mole | |
| 21 | both | `~/.ivy2/cache`, `~/.cabal/packages`, `~/.hex/cache`, `~/.opam/download-cache`, `~/.cpan/build`, `~/.cache/zig` | JVM/Haskell/BEAM/OCaml/Perl/Zig caches | `rm -rf` | Mole | `~/.sbt/boot`, `~/.stack/programs`, `~/.mix/archives` moved to B |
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
| 35 | mac | `~/Library/Developer/Xcode/DerivedData/*` whose `info.plist` `WorkspacePath` no longer exists | DerivedData of deleted projects (skip `ModuleCache`) | `rm -rf` entry | DevCleaner | We list DerivedData only as a whole |
| 41 | both | `~/.cargo/git/{db,checkouts}` | Cargo git-source caches; often GBs | `rm -rf ~/.cargo/git/checkouts` or `cargo cache -a` | review 2026-11-20 | |
| 42 | both | `~/.julia/compiled` | Julia precompile caches | `rm -rf` | review 2026-11-20 | |
| 43 | both | `~/.pub-cache` | Dart/Flutter packages | `dart pub cache clean` | review 2026-11-20 | |
| 44 | both | `~/.nvm/.cache`, `~/.volta/tools/inventory` | Node download archives | `nvm cache clear` / `rm -rf` | review 2026-11-20 | |
| 45 | linux | `~/.vscode-server/data/{logs,CachedExtensionVSIXs}`, `~/.cursor-server/data/logs` | VS Code/Cursor Server logs and VSIX downloads (WSL) | `rm -rf` | review 2026-11-20 | |
| 46 | linux | `~/snap/{firefox,chromium}/common/.cache` | Snap browser caches (Ubuntu's default Firefox) | delete with the browser closed | review 2026-11-20 | |
| 47 | both | `~/.minikube/cache`, `~/.vagrant.d/tmp`, `~/.konan/cache`, `~/.gradle/daemon/*/*.log` | Smaller dev caches/logs | `rm -rf` | review 2026-11-20 | |
| 48 | both | `~/.local/share/virtualenv` (mac: `~/Library/Application Support/virtualenv`) | virtualenv seed wheels | `rm -rf` | review 2026-11-20 | |
| 49 | both | `~/.keras/{datasets,models}`, `~/.cache/torch`, `~/.cache/whisper` | Downloaded ML models | `rm -rf` | review 2026-11-20 | `[review]`: large re-download |
| 50 | mac | `~/Library/Containers/*/Data/Library/Caches`, `~/Library/Group Containers/*/Library/Caches` | Sandboxed app caches (Office, App Store apps) | quit the app, then delete | review 2026-11-20 | TCC may prompt |
| 51 | mac | `~/Library/Developer/Xcode/UserData/Previews` | SwiftUI preview simulators | `xcrun simctl --set previews delete all` | review 2026-11-20 | |
| 52 | mac | `~/Library/Developer/CoreSimulator/Devices/*/data/Library/Caches` | Caches inside simulators | `rm -rf` with Simulator closed | review 2026-11-20 | Not the device dirs themselves (app data) |
| 53 | linux | `/var/lib/apt/lists` | apt package lists | `sudo apt update` regenerates | review 2026-11-20 | report only (sudo) |
| 54 | both | `~/.cache/{vscode-cpptools,deno,coursier,golangci-lint,vcpkg/archives,pdm,rattler,thumbnails}` (mac: `~/Library/Caches/...`) | Already shown as Other items; a Known entry adds the tool's command | `deno clean`, `golangci-lint cache clean`, `pdm cache clear`, `pixi clean cache`, `rm -rf` | review 2026-11-20 | |
<!-- markdownlint-enable MD013 -->

## B. Rejected: installed tool versions

`[-]` all. `cacheback` no longer offers installed tool versions (see AGENTS.md):
which version is still in use cannot be detected reliably. Kept for reference.

<!-- markdownlint-disable MD013 -->
| # | OS | Location | Source |
| --- | --- | --- | --- |
| 34 | mac | Simulator runtimes (`xcrun simctl runtime delete`) | Mole |
| 36 | both | JetBrains Toolbox app builds | Mole |
| 37 | both | GitHub Copilot CLI `~/.copilot/pkg/universal/<ver>` | Mole |
| 38 | mac | Claude Desktop bundled Claude Code versions | Mole |
| 39 | both | Codex app-server releases | Mole |
| 40 | linux | Flatpak runtimes (`flatpak uninstall --unused`) | common practice |
| 12 | both | Corepack pnpm/yarn binaries `${COREPACK_HOME:-~/.cache/node/corepack}` | Mole |
| 11 | both | Codex runtimes `~/.cache/codex-runtimes` | Mole |
| 21 | both | `~/.sbt/boot`, `~/.stack/programs` (GHC), `~/.mix/archives` | Mole |
| 55 | both | Playwright/Puppeteer/Cypress/Selenium browser builds (pinned per tool version; cacheback shows Playwright/Puppeteer with a hint, never as a record) | review 2026-11-20 |
<!-- markdownlint-enable MD013 -->

## C. Project artifact dir names (`-p`)

Check the marker (in parentheses) before flagging. Requires the marker-gating
mechanism in section 0.

### Safe to add

<!-- markdownlint-disable MD013 -->
| Ecosystem | Dir names (marker) | Source |
| --- | --- | --- |
| JS | `.nuxt`, `.output` (`nitro.json`), `.svelte-kit`, `.astro`, `.angular`, `.nx` (`nx.json`), `.docusaurus`, `storybook-static`, `coverage` (`lcov.info` / `coverage-final.json`), `.nyc_output`, `.expo` | npkill, Mole, kondo |
| Python | `.tox`, `.nox`, `__pypackages__`, `.pixi` (`pixi.toml`), `htmlcov`, `.eggs`, `venv`/`env` (only if `pyvenv.cfg` exists) | npkill, kondo, Mole |
| Elixir | `_build`, `deps` (`mix.exs`), `.elixir_ls`, `.elixir-tools`, `.lexical` | kondo, npkill |
| Haskell | `.stack-work`, `dist-newstyle` | kondo, npkill |
| Scala | `.bloop`, `.metals` (`build.sbt`), `project/target` | npkill, kondo |
| C/C++ | `cmake-build-debug`, `cmake-build-release`, `CMakeFiles` (`CMakeCache.txt`) | kondo, npkill |
| Swift | `.build` (`Package.swift`), in-project `DerivedData`, `Carthage/Build` | kondo, Mole |
| Android / React Native | `.cxx` (`build.gradle`), `android/build`, `ios/build`, `.metro` | npkill, kondo, Mole |
| Zig | `.zig-cache`, `zig-cache`, `zig-out` (`build.zig`) | kondo, npkill, Mole |
| Terraform | `.terraform` (`.terraform.lock.hcl`) — needs `terraform init` again, resets selected workspace | kondo, npkill |
| Terragrunt | `.terragrunt-cache` | Mole |
| Other | `.cpcache` (`deps.edn`), `elm-stuff` (`elm.json`), `.xwin-cache` (Cargo) | npkill, kondo |
<!-- markdownlint-enable MD013 -->

### Needs a gate or carries risk (list as `[review]`)

<!-- markdownlint-disable MD013 -->
| Ecosystem | Dir names (marker) | Risk | Source |
| --- | --- | --- | --- |
| Godot | `.godot`, `.import` (`project.godot`) | close the editor first | kondo, npkill |
| Unity | `Library`, `Temp`, `Obj` (only with `Assets` + `ProjectSettings`) | full reimport afterwards | kondo, npkill |
| Unreal | `Intermediate`, `DerivedDataCache`, `Saved`, `Binaries` (`*.uproject`) | `Saved` holds user config/autosaves | kondo |
| .NET | `bin`, `obj` (only with `*.csproj` / `project.assets.json`) | generic names | kondo, npkill, Mole |
| Generic | `build`, `dist`, `out` (only beside `package.json`, `build.gradle(.kts)`, `pubspec.yaml`) | may be committed or hand-made | kondo, npkill, Mole |
| PHP | `vendor` (only with `composer.json` + `vendor/autoload.php`) | Go/Ruby projects often commit `vendor/` | npkill, kondo |
| Jupyter | `.ipynb_checkpoints` | notebook autosave backups | kondo, Mole |
| Swift | `.swiftpm` (`Package.swift`) | often holds committed `xcshareddata/xcschemes` | kondo, Mole |
<!-- markdownlint-enable MD013 -->
