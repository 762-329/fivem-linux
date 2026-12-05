# Handoff: independent review before installing FiveM on Linux Mint

**You are a fresh reviewer.** The owner wants an independent check of everything below **before installing anything**. Don't trust the previous session's conclusions: re-run the checks, read the sources, and challenge the setup guide. Report problems plainly. **Don't run anything from the client zip.**

Goal: a private FiveM server for two players. Everything runs on Linux Mint, and the server runs on the same PC as player 1. The client is `762-329/fivem-linux`: official `citizenfx/fivem` plus a 7-file Wine patch from `izmystic/fivem-linux`, built on GitHub Actions in the owner's fork. Background and the original plan are in `ORIGINAL-HANDOFF.md`.

## Package contents
| Path | What it is |
|---|---|
| `HANDOFF.md` | this file |
| `SETUP-GUIDE.md` | the install guide to review (Parts A–D) |
| `ORIGINAL-HANDOFF.md` | the owner's original plan and rules |
| `scripts/01-verify-source.sh` | re-runs Phase 1: fork vs upstream, the diff |
| `scripts/02-verify-build.sh` | re-runs Phase 2: Actions run and release provenance, downloads the zip |
| `scripts/03-check-zip.sh` | re-runs Phase 3: inventory, comparison with build-12, strings/host/IP scan |
| `evidence/phase1-source/` | verification output, plus the full `fork-vs-upstream.patch` |
| `evidence/phase2-build/` | raw GitHub API JSON (run, jobs, artifacts, releases, tags) and the full build log (`job.log.gz`) |
| `evidence/phase3-zip/` | file lists, differing files, host/IP lists, host→file map, the 03 script's output |
| `config/` | templates: `CitizenFX.ini`, `fxserver.service`, `server.cfg.additions`, `hosts.additions`, the `steam-allowlist` resource |

All three scripts were run in the previous session against fresh downloads, and all passed. They need `git`, `curl`, `jq`, `unzip`, `binutils` (`strings`), `perl` and `python3`. Run them from outside the downloaded data, with new, empty work directories:
```bash
bash scripts/01-verify-source.sh "$(mktemp -d)"
```
```bash
bash scripts/02-verify-build.sh "$(mktemp -d)/dl"
```
```bash
bash scripts/03-check-zip.sh /path/to/dl/fivem-client.zip "$(mktemp -d)/work"
```

## Key identifiers
- Fork commit: `dc53c9da9bcde0e9f48abeee879e8a369d8eec33`. It merges upstream `6381a41391cb21e66979af7a280201644bbd6760`, whose tree is `ba319375e46616a6f78dbd1f8a4e3cf603b32eb0`.
- Actions run: https://github.com/762-329/fivem-linux/actions/runs/47016831684 (run #1, `workflow_dispatch` by the owner, 2026-12-03 02:05–03:10 UTC, success)
- Release `build-1` → `fivem-client.zip`, SHA-256 **`386e2d3e11948cf18b325a6349a8e20d6dfc46206008b46ae5e2b90f494ec14a`**. That matches GitHub's asset digest and the owner's local download.
- Reference: izmystic `build-12`, SHA-256 `f2d9a298225b89e01824bc57d9609d62354e9debd044bf288702b7ff7831e189`

## What the previous session found

**Phase 1 (source): passed.**
- HEAD, the second parent and the upstream tree all match. The upstream tree was fetched directly from `citizenfx/fivem`.
- The diff is exactly 7 files, +201/−8, with no gitlinks and no binaries:
  - `!CfxIsWine()` guards in `DllGameComponent.Win32.cpp` and `SEHTableHandler.Win32.cpp`
  - TenUI forced off under Wine in `UpdaterUI.cpp`
  - `premake5.lua`: an SDK version environment override
  - `build_client.ps1`: symbol upload skipped on dry runs
  - `cfxPackClient.psm1`: `RGL-ElevationHelper.exe` made optional
  - the new workflow `build_wine_windows.yml`, which uses only official `actions/*`, builds with `CFX_DRY_RUN=true`, bundles the VC++ 14.44 runtime from the runner's Visual Studio, packages the zip, adds an empty `FiveM.exe.formaldev` to skip the updater, and publishes a release with `github.token`

**Phase 2 (provenance): passed.**
- The run's `head_sha` is `dc53c9da…`, the workflow is `build_wine_windows.yml`, the event is `workflow_dispatch`, and all steps succeeded.
- The log shows checkout of that SHA → `build_client.ps1` with every commit field set to `dc53c9da…` → artifact upload → 7z → `gh release create build-1 --target dc53c9da…`.
- The release author and asset uploader are both `github-actions[bot]`. It's the only release and the only tag.
- The release's `created_at` (2026-10-29) is the commit date. `published_at` (2026-12-03T03:10:06Z) falls inside the run.

**Phase 3 (zip): passed, with one flag.**
- 419 files, the same paths as build-12. It includes `FiveM.exe`, `FiveM.com`, `FiveM_Diag.exe`, 20 `CitizenFX_SubProcess_*.bin` and an empty `.formaldev`.
- 115 files differ from build-12. The differences are compiled binaries, plus 6 Lua native zips with identical inner content and `rpc_natives.json` with semantically identical JSON.
  - `libcef.dll`, `node.dll`, `legitimacy.dll`, `ui.zip` and `ui-big.zip` are byte-identical to build-12.
  - `legitimacy.dll` is byte-identical to upstream's checked-in `code/components/legitimacy/release/legitimacy.dll`.
- No URL host was added to or removed from the rebuilt binaries compared with build-12's copies.
- The non-version IPs are:
  - Chromium's DNS-over-HTTPS provider list and SSDP multicast, in `libcef.dll`
  - a canned Rockstar `RegionBucketLookUpResponse` XML in `legitimacy.dll`, containing 185.56.65.153 and version 1.0.8.161
- **Flag:** the main-menu UI bundle (`citizen/ui.zip` → `app/assets/index-*.js`) contains a Sentry DSN, `o432808.ingest.us.sentry.io`. It comes from the official Cfx UI bundle that upstream's `ext/ui-build/build.cmd` downloads from a pinned `downloads.cfx-services.net` URL. It's not from the fork. The owner chose to block it (see A5).
- Caveat: this was a static scan and comparison. It can't rule out behaviour hidden in compiled code. The assurance rests on build provenance plus reviewed source.

## Findings the setup guide relies on (verified in source)
1. **`CitizenFX.ini` needs a `[Game]` section.** The client calls `GetPrivateProfileString(L"Game", L"IVPath", …)` in `code/client/shared/Utils.Win32.cpp`. ORIGINAL-HANDOFF.md omits the header, and the guide adds it.
2. **`sv_lan 1` only skips the Cfx ticket check** (`code/components/citizen-server-impl/src/InitConnectMethod.cpp`, around lines 625 and 790). It doesn't restrict client IPs. So with `sv_lan`, **anyone who can reach port 30120 can join**, and network restriction is the main gate.
3. **The server never enforces `sv_enforceSteamAuth`.** It's only exposed in `/info.json` (`InfoHttpHandler.cpp`). In `SteamIdentityProvider.cpp`, a client with no `authTicket` is admitted without a `steam:` identifier. That's why the guide adds `config/steam-allowlist`, a `playerConnecting` check against two `steam:` IDs. It's **untested**.
4. **With `sv_lan`, there's no `license:` identifier.** It comes from the ticket's `entitlementHash`, and the ticket is skipped (`LicenseIdentityProvider.cpp`, `InitConnectMethod.cpp` around line 744). This is why Qbox must switch to `steam:`.

## Please review, in priority order
1. Re-run scripts 01–03 and read `fork-vs-upstream.patch` in full yourself.
2. Skim `evidence/phase2-build/job.log.gz`. Check whether the build downloaded anything outside upstream's normal mechanisms (CEF, the UI bundle, NuGet/yarn and similar are expected upstream behaviour).
3. Review the hosts that don't come from `libcef.dll`/`node.dll` (`evidence/phase3-zip/filehost.tsv.gz`) and the IP list.
4. Challenge `SETUP-GUIDE.md`, especially these **unverified items**:
   - Removing Wine's `Z:` drive would break Proton launches. The guide recommends a separate `gamer` user instead. Is that right?
   - Removing `"svadhesive"` from the server's `components.json`. Why it's needed (presumably the open-source client has no adhesive), whether it's still needed on current server builds, and whether txAdmin or the server then needs a license key.
   - Chromium/CEF under Wine might read the *prefix* hosts file rather than `/etc/hosts`. The guide blocks the hosts in both.
   - `127.0.0.1:30120` from a Proton client reaching a native server on the same PC.
   - The `steam-allowlist` resource's correctness (the `deferrals` usage, the `steam:` identifier format).
   - The exact Qbox setting for `steam:` identifiers. **Not researched yet.**
   - The firewall rules (`ufw` on `tailscale0` plus LAN), the Tailscale node-sharing model, and txAdmin being reachable only because 40120 isn't allowed (rather than bound to localhost).
   - Steam auth working with a non-Steam-shortcut FiveM under Proton (the client needs a Steam ticket).
   - The systemd unit's hardening (`ProtectSystem=full`) not breaking txAdmin or FXServer.
5. Report a clear verdict for each item, with anything that must change before installation.

## Rules (from the owner)
- Never run downloaded binaries before the review passes. Use no other build or commit without repeating Phases 1–3.
- Show every `sudo` command before running it, and ask before firewall or router changes. Never port-forward 30120 or 40120.
- No automatic updates. The client only ever connects to the owner's own server.
