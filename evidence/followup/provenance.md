# GeoClue / in-process mechanism  -  installation provenance and architecture map

**Scope:** Angle 6 of the follow-up round: where the "in-process thing" lives, how and when it was installed, and how that shapes the real-vulnerability conclusion. Read-only checks as user `daniel` on hostname `redhotcar`, Debian 13 (trixie), 2026-12-27 13:36-13:47 CET (+01:00); no `sudo` used. Raw evidence: `/home/daniel/tmp/geoclue-case2/provenance/`.

**Labels:** `VERIFIED` = direct observation from package metadata, file metadata, `/proc`, D-Bus, systemd, or retained journal; `INFERRED` = conclusion from indirect evidence; `GAP` = not established with available evidence.

---

## 1. Bottom line

| Question | Answer | Status |
| --- | --- | --- |
| What is the "in-process thing"? | KDE Night Light's **`colorcorrectlocationupdater.so`** plugin, loaded **inside `/usr/bin/kded6`**, together with Qt's **`libqtposition_geoclue2.so`** positioning plugin and **`libQt6Positioning.so.6`**. There is no separate visible client process for this request. | **VERIFIED** (`/proc/3787/maps`; `journal_full.txt` lines 5060240 etc.) |
| Where does the GeoClue request go? | In-process Qt plugin talks over the **system D-Bus** to `org.freedesktop.GeoClue2`, which systemd activates as the out-of-process **`/usr/libexec/geoclue`** service (uid `geoclue`, PID 4036). GeoClue in turn talks over D-Bus to out-of-process `wpa_supplicant` / `NetworkManager` / `ModemManager`, and performs HTTPS to the compiled-in BeaconDB endpoint. | **VERIFIED** for process/D-Bus topology; **INFERRED** for full per-request path (prior timeline) |
| How was it installed? | Normal Debian package batch on **2025-09-11** (11:48-12:43 CEST), same day as the KDE Plasma/Qt desktop stack. `geoclue-2.0` was **auto-installed** as the `Recommends` of `libqt5positioning5`; the runtime consumer is the Qt6/KDE stack. No bespoke installer, no local build of the geo stack. | **VERIFIED** for packages/dates/auto flag; exact apt command **GAP** (logs rotated before 2025-12-03) |
| Is any code injected or tampered? | GeoClue/KDE/Qt and PipeWire/WirePlumber packages pass `dpkg -V`; kded6 and audio processes load only `/usr/lib` package-owned libraries; no `LD_PRELOAD`, no `/etc/ld.so.preload`, no `QT_PLUGIN_PATH`, no local PipeWire/WirePlumber modules/scripts, no local geoclue config. The only notable package-file deviation found is **`/usr/bin/voxtype`**, replaced by a symlink to package-owned `voxtype-vulkan` after install (GPU switch). | **VERIFIED** (`dpkg -V`; `/proc/*/maps`; env snapshot) |
| What is the demo agent? | A **separate** user process `/usr/libexec/geoclue-2.0/demos/agent` from package `geoclue-2.0`, auto-started via XDG autostart. It is the authorization agent (`org.freedesktop.GeoClue2.Agent`), not the location requestor. Hidden and stopped by a user autostart override on **2026-12-27 09:17:56 CET**. | **VERIFIED** (prior timeline; current `~/.config/autostart` override; journal) |
| Where is the real vulnerability? | Best supported by provenance: a **stock-design/privacy issue**, not a Trojan. Stock KDE Night Light activates stock GeoClue at login; Debian's GeoClue build defaults Wi-Fi lookup to `https://api.beacondb.net/v1/geolocate`. Microphone failure is separate and local to the audio/kernel configuration; it is not caused by in-process GeoClue code. | **INFERRED**; CVE applicability and microphone root cause remain for other angles |

---

## 2. GeoClue / desktop location path: install and ownership map

Package ownership, version, and install/update evidence (source: `dpkg-query`, `/var/lib/dpkg/info/*.list` mtimes, `consolidated_pkg_mtimes.tsv`, `file_mtimes.txt`):

| Component | Path | Package / version | Install or package-info date | Role / execution mode |
| --- | --- | --- | --- | --- |
| GeoClue daemon | `/usr/libexec/geoclue` | `geoclue-2.0` `2.7.2-2` | `.list` mtime `2025-09-11 12:11:21 +0200`; binary mtime `2024-12-22` | **Out-of-process**, system service, uid `geoclue`, PID 4036, started by D-Bus activation |
| GeoClue D-Bus activation | `/usr/share/dbus-1/system-services/org.freedesktop.GeoClue2.service` | `geoclue-2.0` | file mtime `2024-12-22` (package payload) | `SystemdService=geoclue.service`; names `org.freedesktop.GeoClue2` |
| GeoClue systemd unit | `/usr/lib/systemd/system/geoclue.service` | `geoclue-2.0` | package payload | Static, `Type=dbus`, `BusName=org.freedesktop.GeoClue2`, `User=geoclue`, `ExecStart=/usr/libexec/geoclue` |
| GeoClue config | `/etc/geoclue/geoclue.conf` | `geoclue-2.0` (conffile) | conffile mtime `2024-12-22`; package install config ctime `2025-09-11 12:14:59` | Stock default; Wi-Fi source enabled, `submit-data=false`, no URL override; compiled default `https://api.beacondb.net/v1/geolocate` |
| Demo agent | `/usr/libexec/geoclue-2.0/demos/agent` | `geoclue-2.0` | same package install | **Separate process**; XDG autostart `/etc/xdg/autostart/geoclue-demo-agent.desktop`; authorization agent `org.freedesktop.GeoClue2.Agent`; currently stopped |
| KDE daemon host | `/usr/bin/kded6` | `kded6` `6.13.0-1` | `.list` mtime `2025-09-11 12:08:17 +0200` | **In-process host** for KDE plugins; PID 3787, started by user unit `plasma-kded6.service` at `2026-12-26 18:14:46.9` |
| Night Light location plugin | `/usr/lib/x86_64-linux-gnu/qt6/plugins/kf6/kded/colorcorrectlocationupdater.so` | `plasma-workspace` `4:6.3.6-2` | `.list` mtime `2025-09-11 12:43:15 +0200`; `.so` mtime `2025-07-21` | **Loaded in-process into kded6** (verified in `/proc/3787/maps`). Description: "Provides location updates for Night Light"; links `libQt6Positioning.so.6` |
| KDE colorcorrect library | `/usr/lib/x86_64-linux-gnu/libcolorcorrect.so.6.3.6` | `libcolorcorrect6` `4:6.3.6-2` | `.list` mtime `2025-09-11 12:04:38 +0200` | Loaded in-process into kded6 |
| Qt6 Positioning library | `/usr/lib/x86_64-linux-gnu/libQt6Positioning.so.6.8.2` | `libqt6positioning6` `6.8.2-3` | `.list` mtime `2025-09-11 12:04:36 +0200`; `.so` mtime `2025-03-01` | Loaded in-process into kded6 and other Qt apps (kalendarac, akonadi agents) |
| Qt6 GeoClue plugin | `/usr/lib/x86_64-linux-gnu/qt6/plugins/position/libqtposition_geoclue2.so` | `libqt6positioning6-plugins` `6.8.2-3` | `.list` mtime `2025-09-11 12:04:37 +0200`; `.so` mtime `2025-03-01` | **Loaded in-process into kded6**; implements GeoClue2 client over system D-Bus (`CreateClient`, `DesktopId`, etc.) |
| Qt5 Positioning library | `/usr/lib/x86_64-linux-gnu/libQt5Positioning.so.5.15.15` | `libqt5positioning5` `5.15.15+dfsg-3+b1` | `.list` mtime `2025-09-11 12:06:26 +0200`; `.so` mtime `2025-03-14` | Installed, auto; `Recommends: geoclue-2.0`; **not mapped by any running process** at capture time |
| NetworkManager | `/usr/sbin/NetworkManager` | `network-manager` `1.52.1-1` | `.list` mtime `2025-09-11 12:08:14 +0200` | Out-of-process system daemon; owns `org.freedesktop.NetworkManager` |
| wpa_supplicant | `/usr/sbin/wpa_supplicant` | `wpasupplicant` `2:2.10-24+deb13u2` | `.list` mtime `2026-12-18 00:45:42 +0100` (upgrade); initial install date **GAP** | Out-of-process system daemon; owns `fi.w1.wpa_supplicant1`; GeoClue depends/recommends it |
| ModemManager | `/usr/sbin/ModemManager` | `modemmanager` `1.24.0-1+deb13u1` | `.list` mtime `2025-09-11 12:08:51 +0200` | Out-of-process system daemon; present but no modem source in use |
| AppArmor profile | `/etc/apparmor.d/usr.libexec.geoclue` + empty `/etc/apparmor.d/local/usr.libexec.geoclue` | `geoclue-2.0` | package-owned, unmodified; local include 0 bytes (2025-09-11) | Geoclue runs in enforcing profile (`/proc/4036/attr/current`) per prior timeline |

Other GeoClue-related facts:
- `geoclue-2.0` has **only one installed reverse dependency: `libqt5positioning5`**, and `/var/lib/apt/extended_states` marks both `libqt5positioning5` and `geoclue-2.0` as `Auto-Installed: 1`. `libqt6positioning6-plugins` is also auto-installed. (**VERIFIED**; `apt-cache rdepends --installed geoclue-2.0`, `/var/lib/apt/extended_states`)
- `geoclue-2.0`, `plasma-workspace`, `kded6`, `libqt6positioning6`, `libqt6positioning6-plugins`, `libqt5positioning5`, `kwin-wayland`, `kwin-common`, `wireplumber`, `pipewire*`, `libspa-0.2-modules` all pass `dpkg -V` with no deviations. (**VERIFIED**; `dpkgV_geoaudio.txt`)
- Loaded kded6 plugins include `colorcorrectlocationupdater.so` and `ktimezoned.so` (both `plasma-workspace`); `geotimezoned.so` is on disk but not loaded. `colorcorrectlocationupdater.so` links `libQt6Positioning.so.6`; `libqtposition_geoclue2.so` links `libQt6Positioning.so.6` and `libQt6DBus.so.6`. (**VERIFIED**; `kded6_loaded_plugins.txt`, `ldd`)
- No `/etc/geoclue/conf.d/*` drop-ins; prior findings verified conffile MD5s match package defaults. (**VERIFIED** prior timeline §2)

### 2.1 The exact request chain (who calls whom)

1. Plasma user session starts `/usr/bin/kded6` (PID 3787, parent `systemd --user` PID 1760) through package-owned `/usr/lib/systemd/user/plasma-kded6.service` (`ExecStart=/usr/bin/kded6`, `BusName=org.kde.kded6`; wanted by `plasma-core.target`). (**VERIFIED**)
2. `kded6` loads `colorcorrectlocationupdater.so` and `libqtposition_geoclue2.so` **in-process** (`/proc/3787/maps`; `positioning_map_owners.txt`). The plugin's Night Color configuration is active in `~/.config/kwinrc`: `[NightColor] Active=true`, `LatitudeAuto=55.63`, `LongitudeAuto=13.07`, `LatitudeFixed=55.76`, `LongitudeFixed=13.31`; `kwinrc` mtime `2026-12-26 18:14`; no KDE colorcorrect override in `~/.config/kdedefaults/kwinrc`. (**VERIFIED**)
3. The in-process Qt GeoClue plugin opens a client on the **system D-Bus** to `org.freedesktop.GeoClue2`. Journal proof: `dbus-daemon[1297]: [system] Activating via systemd: service name='org.freedesktop.GeoClue2' unit='geoclue.service' requested by ':1.63' (uid=1000 pid=3787 comm="/usr/bin/kded6")` at `2026-12-26T18:14:47+01:00`; geoclue service starts PID 4036 at `18:14:47.8`. Prior timeline records **22** kded6 activations (2026-06-11 → 2026-12-26) and one from `/usr/bin/systemsettings kcm_nightlight` (2026-06-05). (**VERIFIED**; `journal_full.txt` lines 1195355, 1223088, 2394525, 2398786, 5060240; prior timeline §3).
4. Out-of-process `geoclue` uses D-Bus clients to `wpa_supplicant` (`fi.w1.wpa_supplicant1`), `NetworkManager`, and `ModemManager`; strings in `/usr/libexec/geoclue` include all three names. Its compiled Wi-Fi geolocation URL is `https://api.beacondb.net/v1/geolocate` (prefix visible in binary + prior source extraction). (**VERIFIED** for package strings/D-Bus names; full network payload/timing is prior/other angle)
5. The **demo agent** is a separate out-of-process autostart client. It connects to `org.freedesktop.GeoClue2.Agent`; it is whitelisted (`geoclue-demo-agent`) and authorizes requests; it does **not** activate GeoClue (prior timeline §7). Current boot: started `18:14:48`, stopped `2026-12-27 09:17:56` after `~/.config/autostart/geoclue-demo-agent.desktop` was created with `Hidden=true`. (**VERIFIED**; `~/.config/autostart`; user journal)
6. **Current state after hiding:** no demo agent process; `geoclue.service` still active (PID 4036, since 18:14:47); `kded6` still logs `Geolocator stopped` at 09:17:57 and 09:20:33; future requests still possible. (**VERIFIED** live; prior timeline §4/§7)

### 2.2 Why GeoClue was installed (dependency provenance)

- Installer date: `/var/log/installer/*` mtimes **2025-07-09 23:07**, `/etc/machine-id` 22:49:33. `/var/log/installer/status` contains no `geoclue-2.0`, no `libqt5positioning5`, no `pipewire`, no `plasma-workspace`  -  those came later. (**VERIFIED**)
- All location/KDE/Qt/PipeWire packages have `/var/lib/dpkg/info/*.list` mtimes inside the **2025-09-11** batch: PipeWire/WirePlumber 12:03:29-12:03:30, Qt6 positioning + plugin 12:04:36-37, `libcolorcorrect6` 12:04:38, `libkf6networkmanagerqt6` 12:04:33, `avahi-daemon` 12:05:04, `libqt5positioning5` 12:06:26, `kded6` 12:08:17, `network-manager` 12:08:14, `speech-dispatcher` 12:08:49, `modemmanager` 12:08:51, `geoclue-2.0` 12:11:21, `plasma-workspace` 12:43:15, `systemsettings` 12:43:20. (**VERIFIED**; `consolidated_pkg_mtimes.tsv`, `dpkg_info_mtimes.tsv`)
- `geoclue-2.0` is auto-installed, and the only installed package that depends/recommends it is `libqt5positioning5` via `Recommends: geoclue-2.0` (`apt-cache rdepends --installed geoclue-2.0`; `apt-mark showauto geoclue-2.0`). The actual runtime caller is Qt6/KDE (`plasma-workspace` → `colorcorrectlocationupdater` → `libQt6Positioning` → `libqtposition_geoclue2`), not Qt5. (**VERIFIED** for dependency relation; **INFERRED** that installing `libqt5positioning5` during the desktop batch pulled in `geoclue-2.0`)
- Exact apt command/transaction is not retained: readable dpkg/apt logs start **2025-12-03 23:37:37**; bash history has no GeoClue install line. (**GAP**; prior timeline §1)
- No upgrade/reinstall of `geoclue-2.0` or Qt positioning after 2025-09-11 is visible; dpkg logs from Dec 2025 onward have no geoclue entries. (**VERIFIED** within retained logs)

---

## 3. Audio / microphone / input stack provenance

| Component | Package/version | Date evidence | Running / in-process facts |
| --- | --- | --- | --- |
| PipeWire core | `pipewire` `1.4.2-1`, `pipewire-bin`, `pipewire-pulse`, `libpipewire-0.3-0t64` | `.list` 2025-09-11 12:03:29-30; `libspa-0.2-modules` updated 2025-09-15 09:54:39 | `pipewire` PID 2210, `pipewire -c filter-chain.conf` PID 2211, `pipewire-pulse` PID 2217 (all user systemd units, started 18:14:37). Stock modules loaded only (`pw-dump`): rt, protocol-native, profiler, metadata, spa-device/node factories, client-node/device, portal, access, adapter, link-factory, session-manager, jackdbus-detect. **No local modules.** |
| WirePlumber | `wireplumber` `0.5.8-2` | `.list` 2025-09-11 12:03:30 | PID 2212, stock Lua scripts from `/usr/share/wireplumber` (mtime 2025-02-07); no local files in `~/.config/wireplumber/*`; state in `~/.local/state/wireplumber/` |
| Filter-chain service | `pipewire` package unit `/usr/lib/systemd/user/filter-chain.service` | package payload 2025-04-14 | Runs stock `/usr/share/pipewire/filter-chain.conf`; enabled user unit; no local filter chain drop-in |
| ALSA | `libasound2t64` `1.2.14-1+deb13u1`, `alsa-ucm-conf` `1.2.14-1`, `alsa-utils` `1.2.14-1` | `libasound2t64.list` updated `2026-09-13 07:02:54`; ALSA UCM/alsa-utils package mtimes correspond to installer/base or updates | No `/etc/asound.conf`, no `~/.asoundrc`; `/etc/alsa/conf.d` stock symlinks |
| Plasma audio | `plasma-pa` `4:6.3.4-1` | `.list` 2025-09-11 12:43:20 | KDE applet/backend, not a standalone daemon; kded6 has pulseaudio integration via stock libs |
| Speech dispatcher | `speech-dispatcher` `0.12.0-5` | `.list` 2025-09-11 12:08:49 | User socket enabled; not a running process at capture |
| Voxtype | `voxtype` `1.0.1-1` | local `.deb` installed **2026-10-21 17:24:02-05** | User service `voxtype.service` enabled via symlink created 2026-10-21 17:31; PID 4162 `/usr/bin/voxtype -q daemon` → exe `/usr/lib/voxtype/voxtype-vulkan`; child PID 4349 `/usr/lib/voxtype/voxtype-osd-gtk4`; started 2026-12-26 18:14:48 |
| keyd | `keyd` `2.5.0-4` | `.list` `2026-01-09 13:57:36 +0100`; apt history `apt install keyd` 13:57:35 | Root service `keyd.service` enabled; `/etc/systemd/system/multi-user.target.wants/keyd.service` created 13:57:36; PID 1304 `/usr/bin/keyd.rvaiya`; separate process, not in-process |
| ydotool | `ydotool` `1.0.4-2~bpo13+1` | `.list` `2026-03-03 17:25:28 +0100`; apt history `apt install ydotool` 17:25:26 | User unit `ydotool.service` enabled; PID 2220 `/usr/bin/ydotoold`; separate process |

### 3.1 Local audio/kernel configuration vs package defaults

- `/etc/modprobe.d/audio-fix.conf`: **unowned local file**, `root:root`, mtime **2025-09-15 10:53:17 +0200**, content: `options snd_hda_intel dmic_detect=0`. (`modprobe_files.txt`)
- `/etc/modprobe.d/blacklist.conf`: **unowned local file**, mtime **2025-08-04 13:08:52 +0200**, content: `blacklist snd_pci_acp6x`.
- These two predate voxtype by ~13 months and are directly relevant to the ACP63 internal DMIC not being exposed by default; they are the only custom kernel-audio config found.
- `/etc/security/limits.d/audio.conf` (`@audio` rtprio/memlock, comment "Provided by the jackd package") mtime **2025-08-23**; `25-pw-rlimits.conf` is package-owned by `pipewire-bin` (2025-04-14). No custom `limits.d` entries after 2025.
- User PipeWire config: only one local file, `~/.config/pipewire/pipewire.conf.d/99-acp63-microphone.conf.disabled` (979 bytes, mtime **2025-10-08 18:36:11 +0200**, ctime/rename **2026-11-02 20:38:23 +0100**). It tries to expose `api.alsa.pcm.source` on `plughw:acp63,0` as `alsa_input.acp63_dmic` and run a `wpctl set-default` helper via `context.exec`; its `.disabled` suffix means it is not loaded. `~/.config/pipewire/pipewire-pulse.conf.d`, `~/.config/wireplumber/main.lua.d`, `~/.config/wireplumber/wireplumber.conf.d` are empty; `~/.config/pulse` contains only `cookie` (2025-07-09).
- WirePlumber state: `~/.local/state/wireplumber/default-nodes` (mtime 2026-12-26 18:14:38) lists default source `alsa_input.pci-0000_c3_00.6.HiFi__Mic1__source`; `default-profile` (2026-12-17), `default-routes` (2026-12-27 13:32). Current `pactl get-default-source` returns `HiFi__Mic1__source`. No local Lua scripts or custom rules in WirePlumber.
- `/etc/pipewire` and `/etc/wireplumber` do not exist; no system-wide drop-ins. (**VERIFIED**)
- Audio package integrity: `wireplumber`, `pipewire`, `pipewire-bin`, `libspa-0.2-modules`, `pipewire-pulse` all `dpkg -V` clean. (**VERIFIED**; `dpkgV_geoaudio.txt`)
- **Conclusion for microphone provenance:** the audio stack is stock Debian; the only local interventions are `snd_hda_intel dmic_detect=0` (2025-09-15), blacklist `snd_pci_acp6x` (2025-08-04), the disabled ACP63 PipeWire config (written 2025-10-08, disabled 2026-11-02), and runtime WirePlumber state selecting Mic1. None is in-process code injected into PipeWire/WirePlumber; no connection to GeoClue was found. Whether these fully explain the microphone failure belongs to the microphone/audio angle  -  **not proven here (GAP)**.

### 3.2 Voxtype specifics (local software)

- Origin: bash history shows `wget https://github.com/peteonrails/voxtype/releases/download/v1.0.1/voxtype_1.0.1-1_amd64.deb` followed by `sudo apt install ./voxtype_1.0.1-1_amd64.deb`. Local file `/home/daniel/tmp/voxtype_1.0.1-1_amd64.deb` (363,417,336 bytes, mtime `2026-09-01 01:10`, sha256 `2308e762f9fd2986a2052c931388b13e7e1c74f067b6be25cacbe710546c4a0e`); package maintainer `Peter Jackson <pete@peteonrails.com>`, homepage `https://voxtype.io`. (**VERIFIED**)
- Installed `2026-10-21 17:24:02-05` by apt (`apt/history.log`); no dependency pull triggered (depends only libasound2/libc6/curl; recommends pipewire-alsa, wtype, wl-clipboard). (**VERIFIED**)
- **Local modification:** package's `/usr/bin/voxtype` is a 1073-byte POSIX wrapper script (md5 `9a778656...`) that selects AVX-512/AVX2/Vulkan; installed `/usr/bin/voxtype` is now a **symlink** to `/usr/lib/voxtype/voxtype-vulkan`, mtime `2026-10-21 17:24:31` (26 s after install). Bash history has `voxtype setup gpu --enable` / `sudo voxtype setup gpu --enable` right after install. `dpkg -V voxtype` flags only `/usr/bin/voxtype`; all other package files are clean, and `voxtype-vulkan` is package-owned. (**VERIFIED**, `voxtype_bin_original.bin`, `dpkg -V`)
- Models under `~/.local/share/voxtype/models/` downloaded 2026-10-21 17:25-18:31 (whisper ggml models, parakeet ONNX). Config `~/.config/voxtype/config.toml` mtime **2026-11-03 21:27**; backups under `~/.local/state/voxtype-setup/backups/replacement-*` (Oct 22 and Nov 3) and local setup repo `/home/daniel/co/-scratch/voxtype-setup` (Oct 22). Current config uses `engine="whisper"`, `audio.device="default"`, `mode="paste"`, `osd.frontend="gtk4"`; an earlier Oct 22 backup had a `post_process.command` invoking `~/.local/share/voxtype-setup/clipboard_history.py`, but current config has no post-processor and `~/.local/share/voxtype-setup` is empty (created Nov 3 23:00). (**VERIFIED**)
- Voxtype runs as user service with OSD child; no in-process code shared with kded6/GeoClue.

---

## 4. Process provenance map (live capture 2026-12-27 ~13:40)

| Process | PID / started | Binary / exe | Package or local provenance | Started by / notes |
| --- | --- | --- | --- | --- |
| `keyd.rvaiya` | 1304 / 2026-12-26 18:14:37 | `/usr/bin/keyd.rvaiya` | `keyd` 2.5.0-4 (2026-01-09) | `keyd.service`, enabled root unit; config `/etc/keyd/default.conf` local (mtime 2026-03-10, swaps alt/ctrl; backup `default.conf~` 2026-01-09) |
| `sshd` | 1673 / 18:14:37 | `/usr/sbin/sshd` | `openssh-server` (base) | system service |
| `pipewire` | 2210 / 18:14:37 | `/usr/bin/pipewire` | `pipewire` 1.4.2-1 (2025-09-11) | user `pipewire.service`, enabled |
| `pipewire -c filter-chain.conf` | 2211 / 18:14:37 | `/usr/bin/pipewire` | `pipewire` package + stock `filter-chain.conf` | user `filter-chain.service`, enabled |
| `wireplumber` | 2212 / 18:14:37 | `/usr/bin/wireplumber` | `wireplumber` 0.5.8-2 (2025-09-11) | user `wireplumber.service`, enabled |
| `pipewire-pulse` | 2217 / 18:14:37 | `/usr/bin/pipewire` | `pipewire-pulse` 1.4.2-1 (2025-09-11) | user `pipewire-pulse.service`, enabled |
| `ydotoold` | 2220 / 18:14:37 | `/usr/bin/ydotoold` | `ydotool` 1.0.4-2~bpo13+1 (2026-03-03) | user `ydotool.service`, enabled via graphical-session wants |
| `kded6` | 3787 / 18:14:46.9 | `/usr/bin/kded6` | `kded6` 6.13.0-1 (2025-09-11) | user `plasma-kded6.service`; **loads colorcorrectlocationupdater.so + libqtposition_geoclue2.so in-process** |
| `geoclue` | 4036 / 18:14:47.8 | `/usr/libexec/geoclue` | `geoclue-2.0` 2.7.2-2 (2025-09-11) | system D-Bus activated by kded6; uid `geoclue`; profile `/usr/libexec/geoclue (enforce)` |
| `voxtype` | 4162 / 18:14:48.1 | `/usr/lib/voxtype/voxtype-vulkan` | `voxtype` 1.0.1-1 local GitHub `.deb` (2026-10-21) | user `voxtype.service`, enabled; `/usr/bin/voxtype` symlink local GPU switch |
| `voxtype-osd-gtk4` | 4349 / 18:14:48.5 | `/usr/lib/voxtype/voxtype-osd-gtk4` | `voxtype` package | child of voxtype PID 4162; owns `io.voxtype.OsdGtk4` |
| `dropbox` | 4242 / 18:14:48.3 | `~/.dropbox-dist/dropbox-lnx.x86_64-282.4.9093/dropbox` | `dropbox` package 2025.05.20 installed 2025-07-11; local daemon updated 2026-12-17 (v282.4.9093) | `~/.config/autostart/dropbox.desktop` (created/updated 2026-12-26 18:14:52); no package-owned binary for client |
| `kdeconnectd` | 246552 / 2026-12-27 12:01:59 | `/usr/bin/kdeconnectd` | `kdeconnect` 25.04.2-1+deb13u1 (2025-12-03; upgrade) | Autostart unit masked `~/.config/systemd/user/app-org.kde.kdeconnect.daemon@autostart.service -> /dev/null` on 2026-12-27 09:19; restarted by D-Bus activation via `/usr/share/dbus-1/services/org.kde.kdeconnect.service` requested by `plasma-browser-integration-host` at 12:01:59 |
| `ssh-agent` (two instances) | 3626 / 2026-12-26 18:14:45; 77738 / 2026-12-26 19:39:59 | `/usr/bin/ssh-agent` | `openssh-client` | user units/sockets plus gcr-ssh-agent |
| `gnome-keyring-daemon`, `gcr-ssh-agent`, `xdg-permission-store` | 3534, 3623, 3303 | `/usr/bin/...`, `/usr/libexec/...` | `gnome-keyring`, `gcr`, `xdg-dbus-proxy`/portal packages | user services; stock |
| Docker daemon/containerd | docker started 2026-12-27 09:19:11; containerd 18:14:37 | `/usr/bin/dockerd`, `/usr/bin/containerd` | `docker-ce` 29.10.2, `containerd.io` 2.4.3 (upgrades 2026-12-18; initial install **GAP**, logs rotated) | system services; containers in cgroups: `mailpit` (/mailpit), `minio` (`minio server /data`), `postgres` + workers; user not in docker group so `docker ps` permission denied; earlier `docker ps` via sudo in harden evidence |
| `tor` | service active (exited), no `tor` user process found | `/usr/sbin/tor` | `tor` 0.4.9.15-0+deb13u1 (upgraded 2026-10-31; initial install **GAP**; `torbrowser-launcher` 2025-10-04) | `tor.service` multi-instance master active/exited; `tor@default` disabled and masked (`/etc/systemd/system/tor@default.service -> /dev/null` 2026-12-27 09:20); `tor.service` disabled but active (master exit)  -  prior state had tor@default active before hardening |
| Podman | inactive | `/usr/bin/podman` | `podman` 5.4.2 (last updated 2026-02-20; initial in 2025 batch **INFERRED**) | `podman.service` enabled but inactive; user podman warning about overlay/vfs graph driver from `~/.local/share/containers` (2025-07-10) |
| Brave / Chromium / node | many PIDs | `/opt/brave.com/brave/brave` (`brave-browser` 1.101.68), `/usr/lib/chromium/chromium`, `~/.local/share/mise/.../node` | packages/local mise | Normal user apps; not GeoClue/audio related |
| Splashtop | not running | `~/bin/splashtop-business` shell wrapper | local unpacked `~/.local/opt/splashtop-business-3.8.6.0` (top dir/files 2026-12-04 04:39); `.desktop` 2026-12-04 | not a package; not running at capture |
| Demo agent | none | `/usr/libexec/geoclue-2.0/demos/agent` | `geoclue-2.0` | stopped 2026-12-27 09:17:56; autostart hidden |

`/proc` map limits: `/proc/4036/maps` (geoclue, owned by `geoclue`) is readable only as owner/root; as user `daniel` it returns permission denied. Own-process maps for kded6, pipewire, wireplumber, ydotoold, voxtype, kdeconnectd were inspected. No process executable was found under `/tmp`, `/home`, or `memfd` except local Dropbox/Dropbox dist and user app binaries; memfd mappings were normal allocations (`memfd:pulseaudio` in kded6, `memfd:pipewire-memfd` in pipewire/wireplumber, `memfd:lp_dma_buf` in voxtype vulkan, `memfd:wayland-cursor`/`kwin-dmabuf-feedback-table` in kded6, fonts caches). No executable memfd code. (**VERIFIED**; `maps_nonusr.txt`, `process_start_times.txt`)

---

## 5. Hidden / local custom code audit

- `/etc/ld.so.preload` does not exist. No `LD_PRELOAD` or `LD_LIBRARY_PATH` in systemd user environment, kded6, pipewire, wireplumber, voxtype, or OSD process environments. No `QT_PLUGIN_PATH`/`QML*` override; Qt loads plugins from the stock `/usr/lib/x86_64-linux-gnu/qt6/plugins/...` path. (`process_env_selected.txt`, `env_config_files.txt`)
- `XDG_CONFIG_DIRS` in session is `/home/daniel/.config/kdedefaults:/etc/xdg:/usr/share/desktop-base/kf5-settings` (standard Plasma pattern). `~/.config/kdedefaults` contains only small default KDE configs dated 2025-07-09 plus `kwinrc` default dated 2026-11-22; no GeoClue/location/autostart overrides. (**VERIFIED**)
- `/etc/environment` is stock comments; `/etc/environment.d/90qt-a11y.conf` sets `QT_ACCESSIBILITY=1`; `/etc/profile.d` files are stock (`gawk`, `bash_completion`, `vte`, `flatpak`) plus unowned `/etc/profile.d/dotnet-cli-tools-bin-path.sh` (2026-12-18), which only adjusts PATH for dotnet tools. No geo/audio env vars. (**VERIFIED**)
- Shell rc: `~/.profile` sources `~/.config/brave.env` (mtime 2026-12-27 09:17:55; created in the same minute as hardening, exact origin not established) and adds `~/bin`/`~/.local/bin` to PATH; `~/.bashrc` has no geo/audio hooks. (**VERIFIED**)
- Local executable paths: `/usr/local/bin` contains only unowned `sops` (52 MB, mtime 2026-09-28; not in running process set); `/usr/local/sbin` empty; `/opt` contains package-owned `brave.com` and root-only `/opt/containerd` (dir 2025-07-17, package directory unowned by dpkg path but containerd.io owns binaries elsewhere). `/home/daniel/bin` contains user tools/symlinks (splashtop-business script, jsonschema, yt-dlp, pi, gmcli, playwright-cli, polymarket, uv/uvx, python3.11 symlink to scratch project, yt-audio.sh); none auto-started except via user commands. `~/.local/bin -> ~/bin` symlink from 2025-07-11. (**VERIFIED**; `local_paths.txt`)
- AppArmor: active; `/etc/apparmor.d/local/usr.libexec.geoclue` is 0 bytes (2025-09-11); geoclue runs in its stock enforcing profile. (**VERIFIED**)
- GeoClue config drop-ins: `/etc/geoclue/conf.d` empty; no `~/.config/geoclue`, `~/.local/share/geoclue`, or cache exists; conffiles match package defaults (prior timeline §2). (**VERIFIED**)
- kded6 in-process libraries all resolve under `/usr/lib` (except fontconfig cache files); no `.so` from `/home`, `/tmp`, `/opt`, or `/usr/local`. PipeWire/WirePlumber load only stock modules/scripts; no local wireplumber Lua scripts or pipewire modules. Voxtype loads no third-party plugins; its config post-processor was removed by Nov 3 and the old helper directory is empty. (**VERIFIED**)
- `dpkg -V` clean for `geoclue-2.0`, `plasma-workspace`, `libqt6positioning6`, `libqt6positioning6-plugins`, `libqt5positioning5`, `kded6`, `kwin-wayland`, `kwin-common`, `wireplumber`, `pipewire`, `pipewire-bin`, `libspa-0.2-modules`, `pipewire-pulse`. The only package deviation found is `voxtype` `/usr/bin/voxtype` (wrapper script replaced with symlink to package-owned `voxtype-vulkan`; GPU switch per history). (**VERIFIED**)

---

## 6. Timeline (provenance)

| Date/time (+02:00 CEST unless noted) | Event | Status / evidence |
| --- | --- | --- |
| 2025-07-09 22:49-23:07 | Debian 13 installed (`/etc/machine-id`, `/var/log/installer/*`); installer base does not list geoclue/Qt positioning/pipewire/plasma-workspace | **VERIFIED** (`stat /var/log/installer/*`; grep installer/status) |
| 2025-07-11 11:03 | `dropbox` package 2025.05.20 installed; `~/.local/share/containers` created 2025-07-10 | **VERIFIED** (`.list` mtime; directory metadata) |
| 2025-08-04 13:08 | Unowned `/etc/modprobe.d/blacklist.conf` (`blacklist snd_pci_acp6x`) written | **VERIFIED** (mtime/content) |
| 2025-08-23 23:03 | `/etc/security/limits.d/audio.conf` (`@audio` rtprio/memlock) present | **VERIFIED** (mtime) |
| 2025-09-11 11:48-12:43 | Major Debian/Plasma/Qt/PipeWire batch: PipeWire/WirePlumber 12:03, Qt6 positioning+plugin 12:04, libcolorcorrect6 12:04, NetworkManager/kded6/ModemManager/speech-dispatcher ~12:08, libqt5positioning5 12:06, **geoclue-2.0 12:11:21**, plasma-workspace/systemsettings 12:43 | **VERIFIED** (`.list` mtimes; apt auto state) |
| 2025-09-15 10:53 | Unowned `/etc/modprobe.d/audio-fix.conf` (`options snd_hda_intel dmic_detect=0`) written; PipeWire/ALSA packages updated 09:54 | **VERIFIED** (mtime/content) |
| 2025-10-04 | `torbrowser-launcher` 0.3.7-3 installed | **VERIFIED** (`.list` mtime) |
| 2025-10-08 18:36 | User writes `~/.config/pipewire/pipewire.conf.d/99-acp63-microphone.conf` (later `.disabled`) | **VERIFIED** (mtime; ctime 2026-11-02) |
| 2025-12-03 23:37 | Retained apt/dpkg log starts; kdeconnect upgraded to `25.04.2-1+deb13u1`; Docker containerd/docker-ce upgrade recorded (earlier install not in retained logs) | **VERIFIED** for upgrades; initial Docker install **GAP** |
| 2026-01-09 12:48 / 13:57 | OBS installed; `apt install keyd` 2.5.0-4 at 13:57; `/etc/keyd/default.conf~` 13:58 | **VERIFIED** (apt history, `.list`, file mtime) |
| 2026-03-03 17:25 | `apt install ydotool` 1.0.4-2~bpo13+1 | **VERIFIED** (apt history, `.list`) |
| 2026-03-10 18:02 | `/etc/keyd/default.conf` edited (leftalt↔leftcontrol) | **VERIFIED** (mtime/content) |
| 2026-03-27 / 2026-10-04 | `torsocks` 2026-03-27; tor upgrades through year; `tor` upgraded 2026-10-31 | **VERIFIED** (`.list` mtimes / dpkg log) |
| 2026-10-21 17:24 | Local `voxtype_1.0.1-1_amd64.deb` installed; models downloaded 17:25-18:31; `/usr/bin/voxtype` replaced by Vulkan symlink 17:24:31; user service enabled 17:31 | **VERIFIED** (apt history, `.list`, stat, bash history) |
| 2026-10-22 / 2026-11-03 | `voxtype-setup` scratch repo active; config edits/backups; current voxtype config 2026-11-03 21:27; ACP63 pipewire override renamed `.disabled` 2026-11-02 20:38 | **VERIFIED** (file metadata, backups) |
| 2026-12-04 04:39 | Splashtop Business 3.8.6.0 unpacked to `~/.local/opt`, wrapper in `~/bin`, desktop file | **VERIFIED** (file metadata) |
| 2026-12-17 18:55 | Dropbox local daemon updated to 282.4.9093 | **VERIFIED** (directory mtime) |
| 2026-12-18 00:45 | Docker/containerd upgrades; wpasupplicant upgraded to `2:2.10-24+deb13u2` | **VERIFIED** dpkg log/.list mtimes |
| 2026-12-26 18:14:36 | Boot; keyd/pipewire/wireplumber/ydotoold/kded6/geoclue/voxtype/dropbox start; `kded6` activates `geoclue.service` at 18:14:47; demo agent starts 18:14:48 | **VERIFIED** (journal, process start times) |
| 2026-12-26 19:03 | Audit trap attaches strace to geoclue (prior round) | **VERIFIED** prior timeline |
| 2026-12-27 09:17:56 | User autostart override `~/.config/autostart/geoclue-demo-agent.desktop` (`Hidden=true`) created; demo agent stopped; kded6 `Geolocator stopped` 09:17:57 and 09:20:33 | **VERIFIED** (file stat/content; user journal) |
| 2026-12-27 09:19-09:21 | Hardening: kdeconnect autostart unit masked; `tor@default` disabled/masked; `tor.service` disabled; Docker restarted/reconfigured; `tor@default.service` masked | **VERIFIED** (journal sudo lines, symlink mtimes) |
| 2026-12-27 12:01:59 | `kdeconnectd` restarted via D-Bus activation from `plasma-browser-integration-host` despite masked autostart unit (KDE Connect D-Bus service file stock) | **VERIFIED** (user journal; `/usr/share/dbus-1/services/org.kde.kdeconnect.service`) |

---

## 7. How "the in-process thing" got here

**No unique Trojan installer was found.** The provenance trail is consistent with stock Debian packaging:

1. The Debian installer (2025-07-09) laid down the base system without GeoClue/Qt positioning/Plasma.
2. On **2025-09-11**, the desktop/Plasma/Qt/PipeWire stack was installed in one large package batch. `libqt6positioning6`, its `libqtposition_geoclue2.so` plugin, `libcolorcorrect6`, `kded6`, `network-manager`, and `plasma-workspace` all carry `.list` mtimes in this batch. `geoclue-2.0` arrived 12:11:21, auto-installed via `libqt5positioning5`'s `Recommends`. The exact apt command is not retained, but package order and auto flags make a dependency pull overwhelmingly likely.
3. The runtime consumer is the stock KDE Night Light plugin in `kded6` (`colorcorrectlocationupdater.so`) plus the stock Qt6 GeoClue2 positioning plugin. This code was already on disk from the same package batch; no extra installation happened at login or on 2026-12-26. The "in-process" appearance is simply that KDE loads both `.so` files into the long-lived `kded6` process instead of spawning a visible client process.
4. The demo agent is a separate stock GeoClue package component started by XDG autostart. It was hidden/stopped on 2026-12-27; hiding it did not remove kded6 or GeoClue.

**Unusual/local items relative to stock Debian/KDE (all benign or user tooling, none forms the GeoClue call chain):**
- `/usr/bin/voxtype` symlink to `voxtype-vulkan` (local `voxtype setup gpu --enable`), voxtype local `.deb` and config/backups.
- `/etc/modprobe.d/audio-fix.conf` and `blacklist.conf`; disabled ACP63 PipeWire config; keyd config edits; ydotool; Dropbox local auto-updated client; Splashtop local unpacked app; Docker/Podman/Tor installations; local `sops`; `~/bin` tools; Tor/keyd/KDE Connect/Docker local service changes.
- `kded6` itself loads only stock `/usr/lib` plugins; its environment and maps contain no local code.

---

## 8. Where the real vulnerability sits  -  synthesis

**Proven by installation/provenance evidence:**
- The in-process code is **stock Debian Plasma/KDE + Qt6** (`plasma-workspace` 4:6.3.6-2, `libqt6positioning6-plugins` 6.8.2-3, `libqt6positioning6` 6.8.2-3, `libcolorcorrect6` 4:6.3.6-2, `kded6` 6.13.0-1), all `dpkg -V` clean and installed in the normal 2025-09-11 batch. No tampered package, no injected `.so`, no LD_PRELOAD, no local Qt/plugin path, no local GeoClue config.
- GeoClue itself (`geoclue-2.0` 2.7.2-2) is stock, auto-installed, and its config is package-default: Wi-Fi source enabled, `submit-data=false`, no URL override; Debian compiles the default lookup URL to `https://api.beacondb.net/v1/geolocate`. The demo agent is stock, separate, and only an authorization agent.
- The mechanism behind hidden location activity is therefore a **design/transparency/privacy issue**: KDE Night Light in `kded6` makes GeoClue requests at login (22 recorded kded6 activations, 2026-06-11 → 2026-12-26; plus one from System Settings Night Light on 2026-06-05) without a separate visible client process; GeoClue's default Wi-Fi source sends nearby Wi-Fi scan data to BeaconDB for geolocation. This matches prior lifecycle/network findings.
- The microphone path is **stock PipeWire 1.4.2 / WirePlumber 0.5.8 / ALSA** with only local kernel/audio config decisions (`dmic_detect=0`, `snd_pci_acp6x` blacklist, disabled ACP63 override, WirePlumber state defaulting to Mic1); provenance finds **no code injection into audio processes** and **no link between the GeoClue in-process plugin and the microphone failure**.

**Not proven by provenance (needs other angles / GAPs):**
- Exact apt transaction before 2025-12-03 is lost (install date from `.list` mtime is solid, but command line is not). No earlier pre-2025-09-11 version history is readable.
- Whether every `kded6` activation produced a complete location lookup / BeaconDB HTTPS request, and exact request timing/payloads, is not in installation provenance (needs network/journal/trap evidence).
- CVE applicability for GeoClue 2.7.2-2, Qt6 Positioning 6.8.2-3, or Plasma 6.3.6 is for the CVE angle; provenance shows the code is stock, so any CVE would be an upstream/Debian package issue, not a local Trojan.
- Exact microphone failure root cause (hardware/Audio/ALSA/route vs. kernel module/config) is for the microphone/audio angle; provenance narrows it to the local modprobe/PipeWire/WirePlumber state, not hidden in-process code.

**Bottom line:** the "in-process thing" is not a secretly installed mechanism. It is the stock KDE Night Light location updater loaded inside `kded6` (with the stock Qt GeoClue2 positioning plugin), installed as part of the normal Debian Plasma/Qt package batch on **2025-09-11** and only activated at each login; the real issue is GeoClue + BeaconDB default behavior, with the demo agent as a separate authorization helper that was hidden on 2026-12-27. The microphone issue is a separate local audio-stack/config trail.

---

## 9. Evidence index

All under `/home/daniel/tmp/geoclue-case2/provenance/`:
- `geoclue.files`, `qt5pos.files`, `qt6pos.files`, `kded6.files`, `plasma-workspace.files`, `keyd.files`, `ydotool.files`, `voxtype.files`  -  package file lists
- `consolidated_pkg_mtimes.tsv`, `dpkg_info_mtimes.tsv`, `notable_pkg_mtimes.tsv`, `package_install_dates.tsv`, `net_dbus_pkg_dates.tsv`, `audio_packages.tsv`  -  package versions and info-file dates
- `file_mtimes.txt`, `kded6_loaded_plugins.txt`, `kded6_maps_libs.txt`, `positioning_map_owners.txt`  -  loaded plugins/maps
- `dpkgV_geoaudio.txt`, `maps_nonusr.txt`, `process_env_selected.txt`, `process_start_times.txt`, `process_exes.txt`, `unit_owners.txt`  -  integrity, env, and process provenance
- `pipewire_wireplumber_files.txt`, `audio_local_files.txt`, `modprobe_files.txt`, `etc_config_files.txt`, `env_config_files.txt`, `local_paths.txt`  -  local config and executable inventory
- `voxtype_bin_original.bin`, `key_facts_snapshot.txt`  -  voxtype package-wrapper comparison and consolidated snapshot
- Prior sources cited: `/home/daniel/co/geoclue-ikb.at/research/timeline.md`; `/home/daniel/tmp/harden/evidence/malware/journal_full.txt`; `/home/daniel/tmp/harden/evidence/hardening/*`; `/var/log/installer/status`; `/var/log/apt/history.log*`; `/var/log/dpkg.log*`; `/var/lib/apt/extended_states`.
