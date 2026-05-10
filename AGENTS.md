# AGENTS.md

This file is for AI coding agents working in this repository. Assume no prior context. The project is a Windows mpv portable configuration fork, not a conventional source-code application.

## Project Snapshot

- Repository: `JsonBorn98/mpv-lazy-fork`
- Upstream: `hooke007/mpv_PlayKit`
- Platform: Windows
- Primary goal: keep a personal mpv portable setup reproducible across machines.
- Main workflow: use Scoop or an upstream package for the mpv runtime, then layer this repository's personal config, VapourSynth presets, model files, and deployment automation on top.

The repository contains many prebuilt binaries and runtime assets such as `mpv.exe`, `python.exe`, `VSPipe.exe`, `Lib/`, `vs-plugins/`, and top-level DLLs. Treat these as vendor/runtime assets unless a task explicitly requires touching them.

## Architecture

The project is organized as layered runtime content:

1. Upstream runtime layer: mpv, Python, VapourSynth, plugins, and bundled tools from `mpv_PlayKit`, Scoop, or a manually supplied base package.
2. Dependency sync layer: `deploy/modules/dependency-sync/`, used to resolve, download, extract, verify, and copy missing dependencies.
3. Personal config layer: `portable_config/`, including mpv config, key bindings, script options, shaders, fonts, and VS presets.
4. Model layer: `vs-plugins/models/`, excluding TensorRT engine cache files.
5. Local runtime cache layer: generated files such as `portable_config/_cache`, `saved-props.json`, `*.engine`, and `*.engine.cache`; do not sync or commit these.

## Important Directories

```text
bootstrap.ps1                         First-time deployment coordinator
deploy.ps1                            Daily update, repair, cache, status, rollback entry point
deploy/DeploySupport.ps1              Shared path, manifest, backup, archive, and sync helpers
deploy/manifest.json                  Single deployment data source
deploy/modules/dependency-sync/        Dependency sync module, public entry: Invoke-DependencySync
installer/                            Windows registration, file association, and test-mode scripts
portable_config/                      Main editable mpv configuration layer
portable_config/scripts/uosc/          Vendored uosc UI code
portable_config/scripts/thumbfast.lua  Vendored thumbnail backend
portable_config/scripts/input_plus.lua Personal helper commands
portable_config/scripts/save_global_props.lua Persistent property helper
portable_config/vs/                   VapourSynth presets
portable_config/shaders/              GLSL shader library
vs-plugins/models/                    ONNX model files
vs-scripts/                           User VapourSynth script search path
python314._pth                        Isolated portable Python path configuration
portable.vs                           VapourSynth portable-mode marker
```

## Deployment Commands

Use PowerShell 5.1+ on Windows.

First deployment into a Scoop mpv installation:

```powershell
.\bootstrap.ps1 -ScoopApp mpv
```

First deployment into an explicit runtime directory:

```powershell
.\bootstrap.ps1 -TargetDir C:\Path\To\Mpv
```

Use the local checkout instead of cloning the configured repository:

```powershell
.\bootstrap.ps1 -ScoopApp mpv -ConfigRepoUrl ''
```

Update an existing runtime:

```powershell
.\deploy.ps1 -Action Update -TargetDir C:\Path\To\Mpv
```

Repair missing dependency files without a full update:

```powershell
.\deploy.ps1 -Action Repair -TargetDir C:\Path\To\Mpv
```

Clear runtime cache:

```powershell
.\deploy.ps1 -Action ClearCache -TargetDir C:\Path\To\Mpv
```

Show status or roll back:

```powershell
.\deploy.ps1 -Action Status -TargetDir C:\Path\To\Mpv
.\deploy.ps1 -Action Rollback -TargetDir C:\Path\To\Mpv
```

## Git Workflow

- Keep `origin` pointed at `JsonBorn98/mpv-lazy-fork`.
- Keep `upstream` pointed at `hooke007/mpv_PlayKit`.
- Prefer merge-based upstream synchronization for routine updates.
- Keep personal changes grouped into small, topical commits.
- Leave `rerere` enabled so recurring upstream conflicts become easier to resolve.
- Do not rebase published personal-history branches unless the user explicitly asks.

## Editing Priorities

Prefer editing these files for normal customization:

| Goal | Preferred file |
| --- | --- |
| Key bindings and uosc menu actions | `portable_config/input_uosc.conf` |
| Right-click menu structure | `portable_config/input_contextmenu_plus.conf` |
| Script options | `portable_config/script-opts.conf` |
| Global mpv defaults | `portable_config/mpv.conf` |
| Conditional behavior | `portable_config/profiles.conf` |
| Personal Lua commands | `portable_config/scripts/input_plus.lua` |
| Persistent property logic | `portable_config/scripts/save_global_props.lua` |
| Dependency source metadata | `deploy/manifest.json` |
| Dependency sync behavior | `deploy/modules/dependency-sync/DependencySync.psm1` |

## Vendor Boundaries

- Treat `portable_config/scripts/uosc/` as vendored uosc code. Prefer changing `script-opts.conf`.
- Treat `portable_config/scripts/thumbfast.lua` as vendored thumbfast code. Prefer configuration changes.
- Treat `portable_config/scripts/contextmenu_plus.lua` as third-party derived code. Prefer editing `input_contextmenu_plus.conf`.
- If vendor-derived code must be changed, preserve upstream headers, provenance markers, and license notes.
- Do not casually edit top-level binaries, bundled Python packages, VapourSynth plugin DLLs, or model files.

## Manifest Rules

`deploy/manifest.json` is the deployment data source:

- `packages`: upstream base package metadata.
- `addons`: optional add-ons such as `vsNV`.
- `dependencyBundles`: dependency groups used by `Repair`.
- `sourceLayers`: repository directories copied into the runtime.
- `cacheRules`: cache paths excluded from sync or removed by `ClearCache`.
- `backupPolicy`: rollback backup retention.

When adding a downloadable package or add-on, prefer updating manifest data instead of hard-coding URLs in scripts. Include `downloadUrl`, `sha256`, `archiveType`, and useful release-page hints when available.

## File Format Rules

- Text files (`.conf`, `.lua`, `.vpy`, `.md`, `.txt`, `.json`, `.glsl`, `.hook`, `.ps1`, `.psm1`) should be UTF-8 with LF line endings.
- Batch files (`.bat`) should keep CRLF line endings because they are Windows console scripts.
- Binary files (`.dll`, `.exe`, `.pyd`, `.zip`, `.7z`, `.ico`, `.ttf`, `.otf`, `.pdf`) should stay binary.
- Respect `.gitattributes`.

## mpv Configuration Wiring

```text
portable_config/mpv.conf
  includes profiles.conf
  includes script-opts.conf
  sets input-conf=input_uosc.conf
  appends shader stacks from ~~/shaders/
  auto-loads Lua scripts under portable_config/scripts/

script-opts.conf
  points contextmenu_plus to input_contextmenu_plus.conf

input_uosc.conf
  contains key bindings and uosc #! menu entries

input_contextmenu_plus.conf
  contains contextmenu_plus #@ dynamic menu entries
```

Notes:

- `osc = no` and `input-builtin-bindings = no` make custom bindings essential.
- `use-filedir-conf = yes` means media-folder config files can affect test results.
- `input_contextmenu_plus.conf` is consumed by `contextmenu_plus.lua`; mpv does not load it directly as an input file.

## Portable Runtime Notes

- `python314._pth` isolates bundled Python and adds `vs-scripts/` plus `Lib/site-packages/`.
- `portable.vs` marks the directory as a portable VapourSynth runtime.
- VapourSynth should load local `vs-plugins/` and `vs-coreplugins/` rather than system-wide plugin directories.
- TensorRT engine files under `vs-plugins/models/` are local cache artifacts and should not be committed.

## Testing And Verification

There is no conventional unit test suite. Use syntax checks and mpv runtime checks appropriate to the change.

PowerShell parser check:

```powershell
$null = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path .\deploy.ps1), [ref]$null, [ref]$null)
$null = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path .\bootstrap.ps1), [ref]$null, [ref]$null)
```

Dependency sync smoke checks:

```powershell
Import-Module .\deploy\modules\dependency-sync\DependencySync.psm1 -Force
Invoke-DependencySync -Mode Resolve -Manifest .\deploy\manifest.json -SourceRoot . | Format-List
.\deploy.ps1 -Action Repair -TargetDir C:\Path\To\Mpv -WhatIf
```

mpv config checks should use the repository-local console executable:

```powershell
.\mpv.com --config=no --include=installer/mpv-test.conf
```

Useful helper scripts:

- `installer\mpv-测试模式.bat`: isolated test config.
- `installer\mpv-纯净模式.bat`: near-upstream baseline behavior.
- `installer\mpv-输入模式.bat`: input and key binding diagnostics.
- `installer\mpv-跑分模式.bat`: renderer benchmark mode.

## Safety Notes

- `deploy.ps1` intentionally refuses to use the repository root, or a child of it, as the deployment target.
- `-NoChecksum` skips SHA256 verification and should only be used for trusted local sources.
- `installer/umpv-install.bat`, `installer/umpv-uninstall.bat`, `installer/mpv-register.bat`, and `installer/mpv-unregister.bat` modify Windows registry and file associations. Run them only when shell integration is explicitly requested.
- `Update` creates backups under `<TargetDir>._backups\<timestamp>` and keeps the most recent backups according to `backupPolicy.retain`.

## Common Pitfalls

- Config changes may appear ignored when `portable_config/saved-props.json` restores persisted values. Clear it with `ClearCache` when needed.
- `~~/` paths do not work in every installer test mode; use absolute paths when those scripts say so.
- `playkit-20260210-vsnv` is tracked in the manifest, but direct download and checksum fields are intentionally empty until a stable archive URL is known. Use `-AddonArchive` for now.
- A `noVS` base package can run personal config, but VS scripts and models need the corresponding VapourSynth runtime files to be present.

## Licensing

This repository contains mixed-license upstream content. See `LICENSE.MD` and upstream files for details. Unlisted files should be treated conservatively as not automatically reusable. Preserve license headers and source notices when editing vendor-derived files.
