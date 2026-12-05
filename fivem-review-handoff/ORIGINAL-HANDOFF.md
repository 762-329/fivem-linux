# Handoff: Build and set up FiveM on Linux Mint (private 2-player server)

You're helping me run a private FiveM server for me and one friend. Everything runs on Linux Mint: both players' PCs and the server. We never join public servers. Work step by step, show me each command before running anything with `sudo`, and **stop and ask me** if any verification check below fails.

## Background (already researched and reviewed)
- FiveM's official client crashes under Wine/Proton. We use **github.com/izmystic/fivem-linux**, which is official `citizenfx/fivem` plus a 7-file patch for Wine. Guide: https://izmystic.dev/blog/fivem-on-linux
- A prior review found:
  - The fork commit `dc53c9da9bcde0e9f48abeee879e8a369d8eec33` merges upstream commit `6381a41391cb21e66979af7a280201644bbd6760`. Its tree is `ba319375e46616a6f78dbd1f8a4e3cf603b32eb0`, identical to upstream.
  - `git diff HEAD^2 HEAD` gives exactly 7 files (+201/−8):
    - two `&& !CfxIsWine()` guards in `code/client/citicore`
    - a Wine UI fallback in `UpdaterUI.cpp`
    - build tweaks in `premake5.lua`, `build_client.ps1` and `cfxPackClient.psm1`
    - `.github/workflows/build_wine_windows.yml`
  - Submodules are unchanged. Nothing malicious was found.
  - **One gap remains:** nobody has confirmed from build logs that a release zip came from that exact commit and workflow. Building it ourselves closes this.
- Must use **GTA V Legacy** (Steam app 271590), not Enhanced. FiveM on Enhanced under Proton has an unfixed keyboard bug.
- My fork already exists: **`762-329/fivem-linux`**, at `dc53c9da9…` (verified).

## Phase 1: Verify the source
1. Clone `762-329/fivem-linux` into a fresh directory, deep enough to include the merge commit.
2. Confirm that HEAD is `dc53c9da9bcde0e9f48abeee879e8a369d8eec33` and that `git rev-parse HEAD^2^{tree}` equals the upstream tree:
   ```bash
   git fetch --depth 1 https://github.com/citizenfx/fivem 6381a41391cb21e66979af7a280201644bbd6760
   git rev-parse FETCH_HEAD^{tree}   # must be ba319375e46616a6f78dbd1f8a4e3cf603b32eb0
   ```
3. Run `git diff HEAD^2 HEAD --stat` and read the full diff. It must be the 7 files listed above, with no network code or new binaries. If anything differs, **stop**.

## Phase 2: Build on GitHub from my fork
The client is a Windows build (MSVC), so GitHub's Windows runner builds it. Don't try to build it locally.
1. Make sure `gh` is installed and signed in to my account (`gh auth status`). If it isn't, walk me through `gh auth login`.
2. Actions may be disabled on the fork. If `gh workflow list -R 762-329/fivem-linux` shows nothing, tell me to open the fork's **Actions** tab in my browser and click "enable workflows". Then continue.
3. Start the build:
   ```bash
   gh workflow run build_wine_windows.yml -R 762-329/fivem-linux --ref master
   gh run list -R 762-329/fivem-linux --workflow build_wine_windows.yml -L 1
   gh run watch <run-id> -R 762-329/fivem-linux
   ```
   It takes about an hour.
4. **Verify provenance:** the run's `headSha` must be `dc53c9da9bcde0e9f48abeee879e8a369d8eec33`. Use `gh run view <id> --json headSha,workflowName,event,conclusion`.
   - Skim the log (`gh run view <id> --log`). Check that it checked out that commit and ran `build_client.ps1`, then the release step.
   - If the release step failed but the build succeeded, download the `fivem-client` artifact instead (`gh run download <id>`).
5. Download `fivem-client.zip` from the fork's newest release into a new, empty folder. Record its SHA-256.

## Phase 3: Check the built zip (don't run anything from it yet)
- Inventory it. Expect about 419 files, including `FiveM/FiveM.exe`, `FiveM/FiveM.com`, `FiveM/FiveM_Diag.exe`, about 20 `CitizenFX_SubProcess_*.bin` executables, and an empty `FiveM.exe.formaldev`.
- Optionally compare its file list with the previously reviewed release:
  - URL: `https://github.com/izmystic/fivem-linux/releases/download/build-12/fivem-client.zip`
  - SHA-256: `f2d9a298225b89e01824bc57d9609d62354e9debd044bf288702b7ff7831e189`

  The file lists should match. The binaries won't be byte-identical, because each build embeds its own timestamps.
- Scan strings (`strings -n 8` and `-el`) across all `.dll/.exe/.com/.bin/.js` files and the nested zips. Expect only Cfx/FiveM, Rockstar, Microsoft and Chromium-related domains, and no raw IPs other than 127.0.0.1 and 0.0.0.0. Flag anything else to me.

## Phase 4: Install the client (my PC; my friend repeats this on theirs)
1. **Isolation first:** set up a separate Linux user account for gaming, or at least remove Wine's `Z:` drive mapping from the prefix.
2. Make sure GTA V **Legacy** is installed in Steam. Run it once, sign in to the Rockstar Launcher, reach the menu, then quit. The prefix is `~/.local/share/Steam/steamapps/compatdata/271590/pfx`.
3. Follow the guide's **Route A (Steam)**:
   - Unzip into `$PFX/drive_c`.
   - Create `$PFX/drive_c/FiveM/CitizenFX.ini` with `IVPath=Z:\home\<user>\.local\share\Steam\steamapps\common\Grand Theft Auto V`. Adjust the path if `Z:` was removed or the library is elsewhere.
   - Add `FiveM.exe` to Steam as a non-Steam game and force Proton Experimental.
   - Launch options: `STEAM_COMPAT_DATA_PATH=/home/<user>/.local/share/Steam/steamapps/compatdata/271590 CitizenFX_NoTenUI=1 %command%`
4. Check that the FiveM menu loads. If the menu is black or slow, run `nui_useSharedResources false` in the F8 console and restart.

## Phase 5: Server on Mint (native; no Wine needed)
1. Download the latest *recommended* Linux server files from the official source (`runtime.fivem.net/artifacts/fivem/build_proot_linux/master/`). Extract them and start txAdmin.
2. In the server files, remove `"svadhesive"` from `components.json`. Find it with `find . -name components.json`.
3. In `server.cfg`, add:
   ```cfg
   set sv_lan 1
   set steam_webApiKey "<my key from steamcommunity.com/dev/apikey>"
   set sv_enforceSteamAuth true
   ```
4. **Exposure rules (important):**
   - LAN mode disables ticket checks, so never port-forward 30120 or 40120 on the router.
   - My friend connects over our home network or via **Tailscale** only.
   - Restrict the firewall to the LAN or Tailscale range.
   - Keep txAdmin (port 40120) reachable only from localhost or the LAN.
5. Test by joining with F8 → `connect <server-ip>`. Then deploy **Qbox** via txAdmin, which needs `sudo apt install mariadb-server`. Switch player identifiers from `license:` to `steam:`.

## Rules
- Never run downloaded binaries before Phases 1–3 pass.
- Never use the guide's `/releases/latest` link, or any newer fork commit, without repeating Phases 1–3 on it.
- This client only ever connects to our own server.
- Don't update anything automatically. If something breaks after a game or FiveM update, tell me first.
- Ask before using `sudo` and before changing firewall or router settings.
