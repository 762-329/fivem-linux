# FiveM on Linux Mint — install guide (DRAFT, pending fresh review)

Private server for two players. The server runs on the same PC as player 1. Player 2 (the friend) does Part A plus Tailscale only.
**Do not start until the review in HANDOFF.md is complete.**

Accounts on the server/player PC:

| Account | Purpose | sudo |
|---|---|---|
| your normal account | admin tasks | yes |
| `gamer` | Steam, GTA V Legacy, FiveM client | no |
| `fxserver` | FiveM server and txAdmin | no |

Template files are in `config/`. `gamer` is assumed as the username; change it everywhere if you use another.

---

## Part A — Client (both PCs)

**A1. Gaming account** (admin account):
```bash
sudo adduser gamer
```
Log in as `gamer`. The rest of Part A happens there.
*Why not just remove Wine's `Z:` drive instead? Proton launches games through `Z:`, so removing it would probably break GTA and FiveM (not tested).*

**A2. Steam and GTA V Legacy**
1. Use native (`.deb`) Steam, not the Flatpak; the Flatpak uses different paths.
2. Install **Grand Theft Auto V Legacy** (app 271590), *not* Enhanced.
3. Properties → Compatibility: force **Proton Experimental**.
4. Properties → Updates: **only update when launched**.
5. Launch it, sign in to the Rockstar Launcher, reach the main menu, quit.
6. Check:
```bash
ls ~/.local/share/Steam/steamapps/compatdata/271590/pfx/drive_c ~/.local/share/Steam/steamapps/common/"Grand Theft Auto V"/GTA5.exe
```

**A3. Download the client and verify it**
```bash
mkdir ~/fivem-dl && cd ~/fivem-dl && wget https://github.com/762-329/fivem-linux/releases/download/build-1/fivem-client.zip
```
```bash
sha256sum ~/fivem-dl/fivem-client.zip
```
It must be `386e2d3e11948cf18b325a6349a8e20d6dfc46206008b46ae5e2b90f494ec14a`. If it isn't, stop.

**A4. Install into the GTA prefix**
```bash
unzip ~/fivem-dl/fivem-client.zip -d ~/.local/share/Steam/steamapps/compatdata/271590/pfx/drive_c
```
```bash
cat > ~/.local/share/Steam/steamapps/compatdata/271590/pfx/drive_c/FiveM/CitizenFX.ini <<'EOF'
[Game]
IVPath=Z:\home\gamer\.local\share\Steam\steamapps\common\Grand Theft Auto V
EOF
```
(The `[Game]` header is required: the client reads `IVPath` from section `Game`; see `code/client/shared/Utils.Win32.cpp`. ORIGINAL-HANDOFF.md leaves it out.)

**A5. Telemetry block (optional)**: add the lines in `config/hosts.additions` to the prefix hosts file (shown below) and to `/etc/hosts`, which needs sudo from the admin account.
```bash
printf '0.0.0.0 o432808.ingest.us.sentry.io\n0.0.0.0 crash-ingress.fivem.net\n' >> ~/.local/share/Steam/steamapps/compatdata/271590/pfx/drive_c/windows/system32/drivers/etc/hosts
```
```bash
printf '0.0.0.0 o432808.ingest.us.sentry.io\n0.0.0.0 crash-ingress.fivem.net\n' | sudo tee -a /etc/hosts
```

**A6. Add to Steam**
1. Games → Add a Non-Steam Game → `…/compatdata/271590/pfx/drive_c/FiveM/FiveM.exe` (Ctrl+H shows hidden folders).
2. Force Proton Experimental.
3. Launch options:
```
STEAM_COMPAT_DATA_PATH=/home/gamer/.local/share/Steam/steamapps/compatdata/271590 CitizenFX_NoTenUI=1 %command%
```
If the menu is black or slow, press F8, run `nui_useSharedResources false`, and restart.

---

## Part B — Server (player 1's PC)

**B1.** From the admin account:
```bash
sudo adduser --disabled-password --gecos "" fxserver
```
```bash
sudo apt install mariadb-server xz-utils
```

**B2. Database** (choose a password):
```bash
sudo mariadb -e "CREATE DATABASE qbox; CREATE USER 'qbox'@'localhost' IDENTIFIED BY 'CHANGE-ME'; GRANT ALL PRIVILEGES ON qbox.* TO 'qbox'@'localhost';"
```

**B3. Server files.** Copy the `fx.tar.xz` link under **LATEST RECOMMENDED** at `https://runtime.fivem.net/artifacts/fivem/build_proot_linux/master/`. Then:
```bash
sudo -iu fxserver
```
```bash
mkdir -p ~/server && cd ~/server && wget -O fx.tar.xz "PASTE-LINK-HERE" && tar xf fx.tar.xz
```
```bash
grep -n svadhesive "$(find ~/server -name components.json)"
```
Remove the `"svadhesive"` entry with `nano`, and keep the JSON valid.

**B4. systemd service**: install `config/fxserver.service` as `/etc/systemd/system/fxserver.service`, then:
```bash
sudo systemctl daemon-reload && sudo systemctl start fxserver
```
```bash
sudo journalctl -u fxserver -f
```
That log shows txAdmin's PIN. Enabling the service at boot is optional.

**B5. txAdmin**: open `http://localhost:40120`, enter the PIN, create the admin account, and deploy the **CFX Default** template as a first test. If it asks for a license key, a free one comes from portal.cfx.re.

**B6. server.cfg**: add the lines from `config/server.cfg.additions`. Leave `ensure steam-allowlist` out until B8.

**B7. Local test**: in FiveM, press F8 and run `connect 127.0.0.1:30120`.

**B8. Steam allowlist** (second layer behind the firewall): copy `config/steam-allowlist/` into the server's `resources/` folder. Fill in both players' `steam:` identifiers (shown in the server console or txAdmin after a first join), add `ensure steam-allowlist`, and restart. Then check that a client without a listed ID gets rejected.

---

## Part C — Friend access

**C1. Tailscale on both PCs** (official script; it adds Tailscale's apt repository):
```bash
curl -fsSL https://tailscale.com/install.sh | sh
```
```bash
sudo tailscale up
```
Share **only** player 1's PC with the friend: admin console → Machines → Share. Get its address with:
```bash
tailscale ip -4
```

**C2. Firewall on player 1's PC** (replace the LAN range, or drop that rule):
```bash
sudo ufw default deny incoming && sudo ufw default allow outgoing
```
```bash
sudo ufw allow in on tailscale0 to any port 30120 && sudo ufw allow from 192.168.1.0/24 to any port 30120
```
```bash
sudo ufw enable && sudo ufw status verbose
```
Port 40120 (txAdmin) is never opened. **Never port-forward 30120 or 40120.**

**C3.** The friend connects with F8 → `connect <100.x IP>:30120`.

---

## Part D — Qbox
1. Deploy the Qbox recipe in txAdmin (database `qbox` on localhost).
2. Copy over the `server.cfg` additions, including `ensure steam-allowlist`.
3. Switch Qbox's player identifier from `license:` to `steam:`. With `sv_lan 1` clients get no `license:` identifier, because it comes from the skipped Cfx ticket. **The exact Qbox setting hasn't been researched yet.**

## Rules
- Don't update anything automatically. If a GTA or FiveM update arrives, check before playing.
- Use no other client build without repeating the review.
- The client only ever connects to this server.
