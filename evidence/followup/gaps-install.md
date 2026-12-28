# Gap-closure wave A  -  installation, root access, evidence, live state

**Date:** 2026-12-27 (read-only host audit; no sudo/password available; final snapshot 15:05 CET)
**Raw artifacts:** `/home/daniel/tmp/geoclue-case3/gaps/`
**Labels:** `VERIFIED` = direct observation; `INFERRED` = supported by correlated evidence; `GAP` = not established.

| # | Gap | Attempted | Result | Key evidence pointer |
|---|---|---|---|---|
| 1 | Exact apt/dpkg transaction that installed `geoclue-2.0` on 2025-09-11 | Read every retained apt/dpkg rotation, backups, installer files, package manager state, shell history, timestamps, source lists; checked ACLs and `sudo -n` | **CLOSED  -  lost by rotation** (batch reconstructed; exact command unrecoverable) | `gaps/apt-log-search.txt`, `gaps/dpkg-info-2025-09-11.txt`, `/etc/logrotate.d/apt` |
| 2 | Root-only artifacts: `/proc/4036/{maps,environ,exe}`, `/etc/polkit-1/rules.d` | Recorded modes/ownership/ACLs, tested reads, sought readable substitutes (`status`, `cgroup`, `mountinfo`, `systemctl show`, D-Bus, package `ldd`), tested `sudo -n` | **PARTIAL**  -  direct maps/environ/exe/local polkit rules stay root-only; substitutes documented | `gaps/proc-root-only.txt` |
| 3 | Historical query frequency/triggers; meaning of `LatitudeAuto=55.63` / `LongitudeAuto=13.07`; decodability of `qtposition-geoclue2` | Decoded 41-byte state file, checked kwinrc/NightColor schema, KWin binaries/source, full journal around the stored timestamp and all GeoClue activations | **PARTIAL**  -  one historical geolocation result **VERIFIED** (2026-06-27 03:42:12, 55.6325/13.0714); historical BeaconDB HTTP frequency remains **OPEN** | `gaps/qtposition-decode.txt`, `gaps/qtposition-geoclue2.bin`, `evidence/malware/journal_full.txt` |
| 4 | AP/evidence artifacts; network-side logs | Sanitized and copied BSS recovery list; inventoried prior artifacts, TLS gaps, NetworkManager/DHCP/DNS state | **PARTIAL**  -  `evidence/followup/bss-recovered.tsv` added; TLS plaintext, 19 signals, Age/Frequency, historical router/DNS logs remain unavailable | `gaps/bss-recovered.tsv`, `gaps/network-side.txt` |
| 5 | Current live status and changes since 13:33 | Checked service, D-Bus, processes, autostart override, PipeWire/WirePlumber, journal, sockets | **CLOSED**  -  geoclue active, demo agent stopped/hidden, mic still muted; no new location trigger/query | `gaps/live-status.txt` |

---

## 1. Installation transaction  -  CLOSED (lost by rotation)

**Why it is unrecoverable (`VERIFIED`):**

- `/etc/logrotate.d/apt` keeps `rotate 12`, `monthly`, `compress` for both `history.log` and `term.log`.
- The oldest readable APT/dpkg logs are `/var/log/apt/history.log.12.gz` and `/var/log/dpkg.log.12.gz`, both beginning **2025-12-03 23:37:37** (`Start-Date: …; Commandline: apt upgrade`). The 12 compressed generations run from Dec 2025 to Nov 2026; the current file covers through 2026-12-27. September 2025 is beyond the retained window and was rotated out.
- `/var/log/apt/term.log*` is `root:adm` mode `0640`; `getfacl` shows **no ACL**, and `daniel` is not in `adm`. `zcat` gives `Permission denied`. `sudo -n true` and `sudo -n -l` both fail with `sudo: a password is required`; `/root` is mode `0700` unreadable. No readable copy of `term.log` exists.
- No `packagekit` log files exist (`/var/log/packagekit*` absent); `~/.local/share/Discover` is absent; `~/.cache/discover` holds cache directories dated Jul 2025 and no transaction history; `~/.config/discoverrc` only has `UseOfflineUpdates=true`.
- `~/.bash_history` has no timestamps. Its `sudo apt update` / `sudo apt upgrade` lines (189-190) cannot be dated; line order is not chronological (e.g. line 96 `sudo apt install erlang` corresponds to 2026-07-08 in retained history).
- `/var/lib/dpkg/status-old` equals current status; `/var/backups/dpkg.status.*` begin Dec 2025; `/var/log/apt/eipp.log.xz` is current-only. Container-layer `/var/log/apt` copies under `~/.local/share/containers/storage/` are dated 2025-04-04, 2025-10-07 and 2026-06-30 and belong to container images, not the host.

**Reconstructed batch (`VERIFIED` from `/var/lib/dpkg/info/*.list` mtimes):**

- The `/var/log/installer` data is from the Debian 12 bookworm installer on **2025-07-09**; its status file has **282 packages** and contains no `geoclue-2.0`, `kded6`, `plasma-workspace`, or Qt positioning packages. `/etc/apt/sources.list` was written **2025-09-11 11:32:00 +0200** with trixie entries.
- On **2025-09-11**, **2250 packages** had `.list` files touched from **11:41:49 to 12:55:20 +0200** in phases: 11:41-11:49 (697), 12:01-12:12 (1445), 12:38 (65), 12:43 (30), 12:45 (3), 12:55 (10). `/var/lib/dpkg/arch` and `/var/backups/dpkg.arch*` were written at 12:45:55 (i386 architecture added during the batch).
- `geoclue-2.0.list` mtime is **2025-09-11 12:11:21.335992643 +0200**, in an alphabetical run (`firmware-carl9170`, fonts, `fprintd`, `fuse-overlayfs`, `geoclue-2.0`, `gir1.2-*`, `gnome-*`). Nearby GeoClue stack timestamps: `libqt6positioning6-plugins` 12:04:37, `libqt5positioning5` 12:06:26, `kded6` 12:08:17, `plasma-workspace` 12:43:15.
- Earliest retained `apt.extended_states` backup (`/var/backups/apt.extended_states.6.gz`, 2025-09-25) records `Package: geoclue-2.0` / `Auto-Installed: 1`. `libqt5positioning5` has `Recommends: geoclue-2.0`; the only installed reverse dependency is `libqt5positioning5`. So the auto-install lineage is **VERIFIED**; the exact invoking command is lost.

**Mechanism hints:** both `packagekit` and `plasma-discover` are installed and retained APT history records `Commandline: packagekit role='install-packages'` once and `role='update-packages'` five times, so Discover/PackageKit or an APT CLI command are both plausible. No surviving log distinguishes them. **Close the GAP as "lost by rotation"; do not claim a specific command.**

---

## 2. Root-only artifacts  -  PARTIAL (direct evidence still root-only)

- `/proc/4036` is owned by `geoclue` (uid 110, gid 120). Permissions: `maps` `0444`, `environ` `0400`, `smaps_rollup` `0444`, `exe` symlink `0777`, `fd` `0500`, `root`/`cwd` symlinks. Reads/readlinks all fail with `Permission denied` for uid 1000 because procfs applies the ptrace access check (different UID and non-dumpable service), despite the mode bits.
- **Readable substitutes (`VERIFIED`):** `/proc/4036/status` (Name `geoclue`, uid/gid 110/120, Groups 120, 4 threads, VmRSS ~32 MB), `cgroup` (`0::/system.slice/geoclue.service`), `mountinfo`, `cmdline` (`/usr/libexec/geoclue`), `task` (TIDs 4036, 4066, 4067, 4072), `net`. `systemctl show geoclue.service` gives `ExecStart=/usr/libexec/geoclue`, `Environment=GSETTINGS_BACKEND=memory`, no `EnvironmentFiles`, `DropInPaths=`, `ProtectHome=yes`, `ProtectSystem=strict`, `NoNewPrivileges=yes`. D-Bus Manager properties: `InUse=false`, `AvailableAccuracyLevel=6`; tree shows Manager plus lingering `/org/freedesktop/GeoClue2/Client/1`.
- **Polkit:** `/etc/polkit-1/rules.d` is `drwxr-x--- root:polkitd` (no ACL; `daniel` not in `polkitd`), so listing is denied. `localauthority` and `/var/lib/polkit-1` do not exist. The packaged `/usr/share/polkit-1/rules.d/org.freedesktop.GeoClue2.rules` is readable and only grants the `geoclue` user ModemManager Device.Control/Location. Local JS rule overrides remain unenumerable without root; D-Bus PolicyKit `EnumerateActions`/`CheckAuthorization` can test individual actions but cannot prove the absence of a local rule. `sudo -n` fails (password required; no NOPASSWD/empty-password path).
- **Limitation:** loaded-library and environment claims for PID 4036 remain package/unit-based (`ldd /usr/libexec/geoclue`, verified unit, verified package hashes in `evidence/followup/integrity.md`), not direct `/proc/4036/maps` or `/proc/4036/environ` reads. Direct maps/environ/exe/local-polkit remain a root-only gap.

---

## 3. Historical query frequency and triggers  -  PARTIAL

### State file decoded (`VERIFIED`)

`~/.local/share/qtposition-geoclue2` is 41 bytes (mtime/birth `2026-12-26 18:14:47.941`, mode 0664), a Qt6 `QDataStream` big-endian serialization of `QGeoPositionInfo` produced by `/usr/lib/x86_64-linux-gnu/qt6/plugins/position/libqtposition_geoclue2.so` (uses `QSaveFile`/`QFile`, `QGeoPositionInfo::dataStreamIn/Out`, UTF-16 path fragment `/qtposition-geoc…`):

| Field | Bytes / layout | Value |
|---|---|---|
| QDateTime | QDate int64 julianDay `2461219`; QTime int32 `13332000` ms; timeSpec `0` = local | **2026-06-27 03:42:12 local** |
| Latitude | double BE at offset 13 | **55.6325** |
| Longitude | double BE at offset 21 | **13.0714** |
| Altitude | double BE at offset 29 = `0x7ff8000000000000` | NaN |
| Attributes map count | int32 at offset 37 | 0 |

### Historical trigger/result correlation (`VERIFIED` for the result, `INFERRED` for the cause)

In the full system journal (`evidence/malware/journal_full.txt` lines 1781721-1781732):

- 03:42:02 systemsettings starts;
- 03:42:03 demo agent logs `Geolocation service in use`;
- **03:42:12 the stored position timestamp;**
- 03:42:19 `kded6[3171]: org.kde.colorcorrectlocationupdater: Geolocator stopped`;
- 03:42:21 demo agent logs `Geolocation service not in use`; systemsettings exits.

So the 41-byte file preserves a **real earlier geolocation result** from a 2026-06-27 Night Light settings session. It proves a historical fix existed; it does **not** prove the transport (BeaconDB HTTP vs cached/IP fallback), nor the number of prior queries: no network/DNS trace exists for that date and the TLS/fix path was not logged.

### `LatitudeAuto=55.63` / `LongitudeAuto=13.07` (`VERIFIED` not schema defaults; consistent with stored result)

- `~/.config/kwinrc` `[NightColor]` (mtime 2026-12-26 18:14:46): `Active=true`, `DayTemperature=6000`, `NightTemperature=2800`, `LatitudeAuto=55.63`, `LongitudeAuto=13.07`, `LatitudeFixed=55.76`, `LongitudeFixed=13.31`. No `Mode` key.
- Installed package `kwin-data` schema `/usr/share/config.kcfg/nightlightsettings.kcfg` defaults are **all `0.`** for `LatitudeAuto`, `LongitudeAuto`, `LatitudeFixed`, `LongitudeFixed`. Installed KWin binaries (`kwin_wayland`, `kwin_x11`, `libkwin.so.6.3.6`, `kcm_nightlight.so`) contain no 55.63/13.07 numeric or ASCII constants; KWin master `constants.h` and `nightlightmanager.cpp` contain no coordinate defaults (only temperature/transition constants). The values are therefore **not stock schema defaults**.
- They correspond to the stored fix rounded to two decimals (`55.6325 → 55.63`, `13.0714 → 13.07`); exact rounding location in KWin/colorcorrect was not traced. **Conclusion:** `LatitudeAuto`/`LongitudeAuto` are derived from a stored geolocation result (the June 27 fix), not KDE default coordinates.

### What stays GAP

- Number/timing of actual BeaconDB HTTPS queries before 2026-12-26 19:03:44, and whether each of the 22 `kded6` login activations (or the 2026-06-27 settings session) triggered network egress: **OPEN WITH REASON**  -  only one controlled strace capture exists (Dec 26 19:03), no persistent HTTP/DNS log, TLS payload encrypted, and GeoClue's in-memory cache can suppress repeat requests. Journal records service activations and `Geolocator stopped`, not query results. The state file proves one historical fix; it does not prove query frequency.

---

## 4. AP/evidence artifacts and network-side logs  -  PARTIAL

### Public artifact added

- **Copied:** `/home/daniel/tmp/geoclue-report/bss-proxies-recovered.tsv` → `evidence/followup/bss-recovered.tsv` (and raw copy under `gaps/bss-recovered.tsv`).
  - SHA256 `fce82a2523ed8f930206d7e0e95027103d50485105e450b7f41338d9e7f7585a`; 161 lines = header + **160 data rows**.
  - Columns: `bss_path`, `ssid`, `bssid`, `signal_dbm_or_NA`, `included_candidate`.
  - Counts: 29 blank SSID rows; 19 rows have `signal_dbm_or_NA = NA`; `included_candidate`: 131 yes, 29 no. No Age or Frequency columns. Grep for full-name/surname/email/password/token terms: none. The file contains SSIDs/BSSIDs (network identifiers), which are allowed for public artifacts; no full name or secret.
- **Raw trace:** `/home/daniel/tmp/harden/evidence/traps-network/geoclue-strace.txt`, size 1,340,184 bytes, SHA256 `95cf2a626b48e1391586d12834464cc95045cae31f05c1ca79cca8ae7681c5fc` (hash also in `gaps/geoclue-strace.sha256`). It contains SSIDs/BSSIDs/private IPs (no full-name matches in a quick grep), already summarized publicly by `evidence/sanitized-network-excerpt.txt`, `evidence/byte-accounting.tsv`, and `evidence/transmission.json`; recommend keeping the raw file out of the repo unless identifiers are intentionally published.

**What closes which gap:**

| Evidence | Closes / supports | Still missing / encrypted |
|---|---|---|
| `bss-recovered.tsv` (D-Bus scan recovery) | SSID/BSSID for recovered scan entries; 131 non-ignored candidate APs; business/training venue SSIDs | 19 signal values (`NA`), Age and Frequency columns; exact AP count actually sent in the 11,316-byte TLS record |
| `sanitized-network-excerpt.txt` + `byte-accounting.tsv` + `transmission.json` | DNS/HTTPS timing, endpoint, TLS record sizes, idle close; confirms one query | TLS 1.3 plaintext body/response bytes; no keylog; exact JSON fields/count inferred from source/binary |
| `evidence/followup/integrity.md` / `provenance.md` | Package/binary/source provenance, unit, AppArmor, package polkit rule | Root-only `/proc` maps/environ and local polkit rules |

### Network-side logs (`VERIFIED` availability)

- `/var/lib/NetworkManager` is `0700 root:root`  -  unreadable (lease files/secrets). `/var/lib/dhcp` is empty. `/etc/NetworkManager/system-connections` is readable as a directory but its 26 `*.nmconnection` files are `0600 root:root` (names/mtimes visible; contents unreadable). `/etc/NetworkManager/NetworkManager.conf` readable.
- Current lease is readable via `nmcli` and `/run/NetworkManager/devices/2`: active connection `tk-patienten-internet` on `wlp1s0`, IP `10.253.16.246/20`, gateway `10.253.31.250`, DNS `10.253.254.1`, DHCP server `10.16.245.3`, domain `tirol-kliniken`, lease 1800 s, expiry epoch `1798380327` = 2026-12-27 15:05:27 +01:00. `/etc/resolv.conf` has same search domain/nameserver.
- Prior root-captured system journal (`journal_full.txt`) shows DHCP lease events around 2026-12-26 18:17-18:24 (address `10.253.16.54`); no NetworkManager lines exist for the 19:03 trap window in that excerpt, and **no router, hospital, or DNS-resolver logs are stored locally** (resolver 10.253.254.1 is remote). Historical DHCP lease history and resolver-side query logs remain a **GAP**; only the current lease plus journal lease events are available.

---

## 5. Live status  -  CLOSED (no relevant changes)

Snapshot `2026-12-27T15:05+01:00` (`gaps/live-status.txt` records 14:47 snapshot plus final recheck):

- **GeoClue:** `geoclue.service` **active/running**, MainPID **4036**, started 2026-12-26 18:14:47 CET; `InUse=false`, `AvailableAccuracyLevel=6`; lingering `/org/freedesktop/GeoClue2/Client/1`; no geoclue TCP socket in `ss -tunap`.
- **Demo agent:** **stopped/inactive** (no `demos/agent` process; user unit inactive); `~/.config/autostart/geoclue-demo-agent.desktop` unchanged (mtime 2026-12-27 09:17:56, `Hidden=true`).
- **Microphone:** default source 59 (`Ryzen HD Audio Controller Digital Microphone`) still **`Volume: 0.69 [MUTED]`**; `~/.local/state/wireplumber/default-routes` was rewritten at 14:37:27 (state save) but mute remains true.
- **No new location activity:** `kwinrc` and `qtposition-geoclue2` mtimes unchanged (2026-12-26 18:14); no GeoClue activation or `Geolocator stopped` in the user journal since 2026-12-27 09:20:33; after 13:33 only unrelated `kded6` StatusNotifierItem tray register/unregister lines (13:37-13:47), browser/session activity and `sudo -n` audit lines. No new state change affecting GeoClue, demo agent, or mic mute.

---

## Public artifact recommendations

1. Publish `evidence/followup/bss-recovered.tsv` (already copied) and cite its count/`NA` caveats; keep the raw strace hash, not necessarily the raw personal trace.
2. Add the decoded `qtposition-geoclue2` state (hex + decoded fields + journal correlation) to the public repo evidence; optionally include the 41-byte file itself (`gaps/qtposition-geoclue2.bin`) since it contains only coordinates/timestamp.
3. Publish the reconstructed 2025-09-11 batch timeline/sibling list (not all 2254 raw lines unless useful) and state clearly that apt/dpkg logs were rotated out before 2025-12-03; no exact command is claimed.
4. Document root-only limitations (`/proc/4036/{maps,environ,exe}`, `/etc/polkit-1/rules.d`, `/var/lib/NetworkManager`) and the readable substitutes in the public report.
5. Keep the open limits explicit: historical BeaconDB query count/payload, TLS plaintext, 19 missing signal values, Age/Frequency, and router/DNS logs remain unrecoverable from the laptop.
