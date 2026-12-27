# Package integrity review  -  geoclue-2.0 2.7.2-2 on Debian 13 (trixie)

**Verdict: `PRISTINE`** for `geoclue-2.0` 2.7.2-2 and its installed files. Every package file is byte-for-byte identical to the official Debian trixie `.deb`, the source package matches the Debian archive and its declared patch stack, and the running service uses the packaged unit and AppArmor profile in enforce mode with no drop-ins or preload overrides. The only local change found is **outside the package**: a user-level autostart override that hides the demo agent.

All raw output referenced below is under `/home/daniel/tmp/geoclue-case2/integrity/`.

## 1. Package provenance and archive verification  -  VERIFIED

| Field | Value |
|---|---|
| Package | `geoclue-2.0` 2.7.2-2 amd64, `install ok installed` |
| Maintainer | Laurent Bigonville `<bigon@debian.org>` |
| Installed size | 462 KiB (`dpkg-query`) |
| Archive | `pool/main/g/geoclue-2.0/geoclue-2.0_2.7.2-2_amd64.deb` from `deb.debian.org/debian trixie` |
| `.deb` size | 120700 bytes |
| `.deb` SHA256 | `5985a3d5e4b31aae1c5c038f7a8004a3de6c66cf6416f527cb0f0c82d4330207` |
| `.deb` MD5 | `975fa6daffe49cc01c4d06c82854d623` |
| apt candidate | 2.7.2-2, from `http://deb.debian.org/debian trixie/main amd64 Packages` |

The downloaded `.deb` matches the `Packages` stanza for trixie/main in size, MD5 and SHA256. `InRelease` was verified with `gpgv` against `/usr/share/keyrings/debian-archive-keyring.gpg`: **Good signature** from the Debian Archive Automatic Signing Key (12/bookworm), the Debian Archive Automatic Signing Key (13/trixie), and the Debian Stable Release Key (13/trixie), dated 2026-11-21. `debsums`, `debsig-verify`, and `aa-status` are not installed; the package is verified through signed archive metadata rather than a per-`.deb` detached signature.

Evidence: `dq-fields.txt`, `apt-policy.txt`, `apt-show.txt`, `Packages-entry.txt`, `InRelease` (`gpgv` output in session transcript), `geoclue-2.0_2.7.2-2_amd64.deb`.

## 2. Installed files vs package payload  -  VERIFIED

- `dpkg -V geoclue-2.0` → clean (no output, exit 0): `dpkg-V-geoclue.txt`.
- All 20 entries in `/var/lib/dpkg/info/geoclue-2.0.md5sums` were recomputed and matched.
- All 3 conffiles match both the `dpkg-query` conffile hash database and the `.deb` payload:

| Conffile | MD5 | SHA256 |
|---|---|---|
| `/etc/apparmor.d/usr.libexec.geoclue` | `6759d6a7c977c5337cfe2fb1d3934919` | `6d87bcd697a2282d1838961a82f537bf8a5f3d32322e91326d44ae44480fb6be` |
| `/etc/geoclue/geoclue.conf` | `c8fb4f6064471008d0196a548bfab975` | `8e0bc3429cbcbef4c353497f55e5032951ee0991b17a31fb48e576df207b75ec` |
| `/etc/xdg/autostart/geoclue-demo-agent.desktop` | `0103d06ba39d32da3e537748b40a97a8` | `250ca8799e193f7713a8213a7ad8f121976a046e6b95a278c22dc192de3c1482` |

- The `.deb` contains 23 regular files (20 checksummed + 3 conffiles) and 33 directories. Every file-list entry was compared between installed filesystem and `dpkg-deb -x` extraction: **56/56 MATCH, 0 DIFF** (`compare.txt`).
- `cmp` confirms installed `/usr/libexec/geoclue` and `/usr/libexec/geoclue-2.0/demos/agent` are byte-identical to the extracted package payload.
- Installed control metadata (`conffiles`, `md5sums`, `postinst`, `prerm`, `preinst`, `postrm`) is byte-identical to the `.deb` control directory.

### Package binary facts

| File | Size / perms / owner | SHA256 | MD5 | Build ID | ELF |
|---|---|---|---|---|---|
| `/usr/libexec/geoclue` | 326248, `0755 root:root` | `b5144ce1008187a1e18268c59b686ef065cf42eb05b54a64d29d2b90f3c8d4d8` | `0c1f5516f4f6c688c52ab4f73f0eb6c2` | `89c17b6da28e6777977d0832f06460bf2e2dde6b` | x86-64 PIE, stripped, BIND_NOW, GNU_RELRO, NX stack |
| `/usr/libexec/geoclue-2.0/demos/agent` | 47528, `0755 root:root` | `902d0fbf614a7c985a9a98918c41bcbe52a30088ff743996a68f5dfced999908` | `c70ceebb8e2ea41f56a9ded623b0b58d` | `5b656561ca1440d4d1fcde99b6f507a992114969` | x86-64 PIE, stripped |

Both have mtime `2024-12-22 10:11:37 +0100` (same as `.deb` entries), ctime `2025-09-11 12:11:21 +0200`, and no extended attributes. `file` reports both stripped.

Minor timestamp note: installed `/etc/xdg/autostart/geoclue-demo-agent.desktop` has mtime `2024-12-24 18:06:58 +0100` rather than the `.deb` timestamp `2024-12-22 10:11:37`; content hash is identical to the package. This is consistent with dpkg retaining an identical conffile across an upgrade and is not evidence of content change.

## 3. Source package and compiled-in patches  -  VERIFIED / INFERRED

Source provenance (`source-hashes.txt`, `dsc-full.txt`):

| Artifact | SHA256 |
|---|---|
| `geoclue-2.0_2.7.2.orig.tar.bz2` | `01d24a44a036769049411899ae83c9a86f73d272cca3df6af5a03bfac32456d2` |
| `geoclue-2.0_2.7.2-2.debian.tar.xz` | `c836e08b642cd7eb3c568050f05084b09e0f2081f92745f9b7defc5fa679d9cf` |
| `geoclue-2.0_2.7.2-2.dsc` | `00ee19896688349b8397f02629982f868a2ab4441dc490b27f54e8d9776b120d` |

Fresh downloads from `deb.debian.org` match the local copies under `/home/daniel/tmp/geoclue-report/src/`. Extracted pristine `orig` source is identical to the local `geoclue-2.7.2` tree; the pristine `debian/` tree is identical to the local tree; applying `debian/patches/series` (3 patches) to pristine source reproduces the local `geoclue-patched` tree exactly.

Patches declared in `/home/daniel/tmp/geoclue-report/src/debian/patches/series`:
1. `0001-Mozilla-Include-SSID-for-geolocate-and-submission-re.patch`  -  adds `"ssid"` to WiFi `wifiAccessPoints` entries for locate and submit JSON.
2. `0002-Mozilla-replace-rather-than-append-User-Agent.patch`  -  uses `soup_message_headers_replace` for User-Agent (later superseded by 0003's session-level UA).
3. `0003-Web-Source-Set-User-Agent-on-Soup-Session-Constructi.patch`  -  sets session User-Agent to `geoclue/2.7.2` plus `(%s; %s)` or `PRETTY_NAME`; removes per-message UA.

Build configuration:
- `debian/rules`: `DEB_BUILD_MAINT_OPTIONS = hardening=+all`; `--libexecdir=/usr/libexec`; `-Ddbus-srv-user=geoclue`; `-Dsystemd-system-unit-dir=/usr/lib/systemd/system`; `-Ddefault-wifi-url=https://api.beacondb.net/v1/geolocate`; `dh_apparmor --profile-name=usr.libexec.geoclue -pgeoclue-2.0`.
- `debian/changelog` 2.7.2-2 (2024-12-22): `debian/rules: Use api.beacondb.net instead of beacondb.net`; previous entry switches source to beaconDB. Debian security tracker lists trixie version **2.7.2-2** (and no CVE rows on the fetched page); this is the current trixie version.

Compiled-in evidence in `/usr/libexec/geoclue`:
- Only HTTP(S) URL in the binary is the beaconDB endpoint. At file offset `0x3c950` are 32 bytes `https://api.beacondb.net/v1/geol`; the compiler emits the remaining bytes `olocate\0` as the immediate `0x657461636f6c6f` written at offset 30 (`movabs` at `0x21615`, store at `0x21632`), yielding `https://api.beacondb.net/v1/geolocate\0`. Disassembly: `dis-url-context.txt`. So the apparent truncated string in `strings` is a compiler optimisation, not a changed URL.
- User-Agent pieces present: `geoclue/2.7.2`, `PRETTY_NAME`, `%s; %s`, `%s (%s)` (offset `0x372c2` area)  -  matches patch 0003.
- SSID JSON key `ssid` present at file offsets 222686, 245677, 245708, 249669, 249989; `wifiAccessPoints`, `signalStrength`, `X-Nickname` present  -  matches patch 0001 and Mozilla payload.
- No extra URLs, endpoints, or unexpected domains found; default submit URL is empty (not set by `debian/rules`), so only locate endpoint is embedded.
- **INFERRED** rather than bit-for-bit rebuilt: exact source-to-binary correspondence was checked by source/patch comparison and binary strings/disassembly, not by rebuilding in a matching Debian build environment. The hash match to the signed archive `.deb` makes a local rebuild unnecessary for package provenance.

## 4. Runtime configuration and confinement  -  VERIFIED, with GAPs

- `systemctl cat geoclue.service` shows only `/usr/lib/systemd/system/geoclue.service`, identical to package (SHA256 `8e6c5bcf43707edf3e73f4bdf9c10c54b49ccb7476c7014ebbaa24d99b2b9a62`). No drop-ins exist in `/etc/systemd/system`, `/run/systemd/system`, or `/usr/lib/systemd/system`; `DropInPaths=` is empty.
- Unit settings: `User=geoclue`, `Environment="GSETTINGS_BACKEND=memory"`, `ExecStart=/usr/libexec/geoclue`, `Type=dbus`, `BusName=org.freedesktop.GeoClue2`, plus `ProtectSystem=strict`, `ProtectHome=yes`, `PrivateTmp=yes`, `PrivateNetwork=no`, `ProtectKernelTunables=yes`, `ProtectKernelModules=yes`, `ProtectControlGroups=yes`, `MemoryDenyWriteExecute=yes`, `RestrictRealtime=yes`, `NoNewPrivileges=yes`. `systemctl show` reports no `EnvironmentFiles` and only `GSETTINGS_BACKEND=memory`.
- No `LD_PRELOAD`/`LD_LIBRARY_PATH` in `/etc/environment`, `/etc/profile.d`, systemd manager environment (`systemctl show-environment`) or unit configuration (`ld-check2.txt`).
- Running process: PID 4036, started `2026-12-26 18:14:47 +0100`, UID/GID 110/120 (`geoclue`), 4 threads, `CapEff=0`, `NoNewPrivs=1`, `Seccomp=2`, 8 seccomp filters, cgroup `/system.slice/geoclue.service`. D-Bus owner `org.freedesktop.GeoClue2` on `:1.89` (with `:1.92`); `busctl status` shows `Label=/usr/libexec/geoclue (enforce)`.
- AppArmor: kernel enabled (`/sys/module/apparmor/parameters/enabled = Y`); kernel profile `usr.libexec.geoclue.117` reports name `/usr/libexec/geoclue`, **mode `enforce`**, kernel `sha256` `5f5353d1e731ec6afcdfdc146cc3f947b6ea0d1bd7bb98b57d535196cf8bc8c7`, `raw_sha256` `598c9c1e69eae046d921724c060e440af04e117688300407e5218c54968a61fa`. Disk profile matches package. No `disable` or `force-complain` link. `/etc/apparmor.d/local/usr.libexec.geoclue` exists, is empty (SHA256 `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`), created at install time; no local additions.
- D-Bus: `/usr/share/dbus-1/system-services/org.freedesktop.GeoClue2.service` (`Exec=/usr/libexec/geoclue`, `User=geoclue`, `SystemdService=geoclue.service`) and both `/usr/share/dbus-1/system.d/org.freedesktop.GeoClue2*.conf` match package. No GeoClue files in `/etc/dbus-1/system.d` or `session.d`.
- Polkit: packaged `/usr/share/polkit-1/rules.d/org.freedesktop.GeoClue2.rules` matches package (SHA256 `392e205d6b993b8e629c35ddd2307ad8460bd41ff893801028c2e530fe816567`).
- Empty/clean package state dirs: `/etc/geoclue/conf.d` empty; `/var/lib/geoclue` empty; `/usr/libexec/geoclue-2.0` contains only `demos/agent`; `/etc/geoclue` contains only `geoclue.conf` (pristine).
- `dpkg -V` and file-list comparisons show no unexpected GeoClue files anywhere in `/etc`, `/usr/libexec`, `/usr/share/dbus-1`, `/usr/share/polkit-1`, `/usr/lib/systemd/system`, or `/etc/apparmor.d`.

### Local override outside the package (not a package modification)

`~/.config/autostart/geoclue-demo-agent.desktop` (69 bytes, mtime `2026-12-27 09:17`, i.e. after the service's last start) contains:

```ini
[Desktop Entry]
Type=Application
Name=Geoclue Demo Agent
Hidden=true
```

This hides the demo agent from XDG autostart for the user. It has no `Exec=` line and is benign; it does not alter any packaged file (`/etc/xdg/autostart/geoclue-demo-agent.desktop` remains the pristine package conffile and is identical to `/usr/share/applications/geoclue-demo-agent.desktop`). Also present is a 41-byte user state file `~/.local/share/qtposition-geoclue2` (binary, mtime `2026-12-26 18:14`), unrelated to package integrity.

## 5. Shared libraries  -  VERIFIED

All libraries resolved by `ldd /usr/libexec/geoclue` are owned by installed Debian packages; each package is at the trixie candidate version and `dpkg -V` is clean. Full list with per-library hashes: `ldd-pkgs.txt`; verification: `dpkg-V-deps.txt`.

| Library package | Version | `dpkg -V` | Notes / main library SHA256 |
|---|---|---|---|
| `libsoup-3.0-0` | 3.6.5-3 | clean | `libsoup-3.0.so.0` `c9d0bd83ec004bca89f5c99e19e474263a77e7ac0e72230e5a96111597b734a3` |
| `libglib2.0-0t64` (amd64 & i386) | 2.84.4-3~deb13u5 | clean | `libglib-2.0.so.0` `980ab64e995225de1543779e3bafafac9d705904d42ca3b5eb76e7a336cc5e1d`; `libgio` `ada55aa7...` |
| `libnghttp2-14` | 1.64.0-1.1+deb13u2 | clean | `207268890b5be3043575c97af4e08c8326a12321a8a83e7278681b6b6f7d5ea8` |
| `libjson-glib-1.0-0` | 1.10.6+ds-2 | clean | `2c3a94650245b1cd0e3cfc3d17eefd3bf924d4366fe2a6875a51f0187f9e69fe` |
| `libavahi-client3` / `libavahi-common3` / `libavahi-glib1` | 0.8-16 | clean | all package-owned |
| `libmm-glib0` | 1.24.0-1+deb13u1 | clean | `9451f773e2ae6ec92305e558b73782ab37be67af755d8b289659ed08f16401df` |
| `libnotify4` | 0.8.6-1 | clean | demo agent dependency |
| `libc6` | 2.41-12+deb13u6 | clean | `c66a84daaeb6dc9e981282f22685037ba36914860f749c45dff6ab4273f4ffde` |
| `libdbus-1-3` | 1.16.6-0+deb13u1 | clean | `adc2eb5dba8963bac8dc3dccc3e2439e88999f2688660e86b1392c92f2842bbe` |
| `libsystemd0` | 257.13-1~deb13u1 | clean | `c59f9015342de9c2dcb2decccb3d83218849fe3e4388c723a6528254fd7606f0` |
| `libpcre2-8-0` | 10.46-1~deb13u3 | clean |  -  |
| `zlib1g` | 1:1.3.dfsg+really1.3.1-1+deb13u1 | clean |  -  |
| `libssl3t64` | 3.5.10-1~deb13u1 | clean | installed and clean, **not** in geoclue's `ldd`/NEEDED graph |
| `libcurl4t64` | 8.14.1-2+deb13u7 | clean | installed and clean, **not** linked by geoclue |

`readelf -d` NEEDED list contains only GLib/GIO/GObject/GIO modules, `libm`, `libjson-glib`, `libsoup-3.0`, `libmm-glib`, Avahi client/common/glib, and `libc` (`needed-geoclue.txt`). No unexpected libraries.

## 6. Related packages and launchers  -  VERIFIED / INFERRED

Full output: `dpkg-V-relevant.txt`, `other-packages.txt`, `apt-policy-others.txt`, `version-compare.txt`.

| Package | Installed version | Source | `dpkg -V` | Notes |
|---|---|---|---|---|
| `libsoup-3.0-0` | 3.6.5-3 | trixie | clean |  -  |
| `libglib2.0-0t64` | 2.84.4-3~deb13u5 | trixie | clean | both amd64 and i386 instances clean |
| `wpasupplicant` | 2:2.10-24+deb13u2 | trixie-security | clean | package name is `wpasupplicant`; `wpa_supplicant` is not a separate package here |
| `pipewire` | 1.4.2-1 | trixie | clean | `/usr/bin/pipewire` SHA256 `d87f82b8ae8a9f29e0dc7c170111ee74104ec43cd81a62d20d40019647272e39` |
| `wireplumber` | 0.5.8-2 | trixie | clean | `/usr/bin/wireplumber` SHA256 `63ded0849c499b9cb2974975141bd9801d0af2fc7e2a1adcf08a65897441d698` |
| `voxtype` | 1.0.1-1 | **local `.deb`**, not in Debian archive | **one symlink mismatch** | installed 2026-10-21 17:24 with `apt install ./voxtype_1.0.1-1_amd64.deb` (`apt/history.log.2.gz`); 39/40 md5sum entries match; see below |
| `keyd` | 2.5.0-4 | trixie | clean | binary is `/usr/bin/keyd.rvaiya` (`4145b807...`); `/usr/bin/keyd` does not exist by design; unit `/usr/lib/systemd/system/keyd.service` |
| `ydotool` | 1.0.4-2~bpo13+1 | trixie-backports | clean | `/usr/bin/ydotool` SHA256 `f35a2c35862da5c928978187b80e926c8710ab25c1f9016a55084d7c4b121ead` |
| `libqt5positioning5` | 5.15.15+dfsg-3+b1 | trixie | clean |  -  |
| `libqt6positioning6` | 6.8.2-3 | trixie | clean |  -  |
| `kded6` | 6.13.0-1 | trixie | clean |  -  |
| `libcolorcorrect6` | 4:6.3.6-2 | trixie | clean | `libcolorcorrect.so.6.3.6` SHA256 `c19159d746b510e5d23c2db0c3ad9e0a24c5ac8deb8a678949f21082540ecb37` |
| `plasma-workspace` | 4:6.3.6-2 | trixie | clean | owns `colorcorrectlocationupdater.so` (SHA256 `045c5a8639342103c736f0e96f50a1696214bb965efea1f225876eaaf8984dd4`) and `libcolorcorrectplugin.so`; no separate `kf6-colorcorrect` or `kf6-colord` package |

### Voxtype local-install note

`voxtype` has no Debian archive entry (apt policy shows only `/var/lib/dpkg/status`, priority 100), so its provenance is the upstream/local `.deb` installed on 2026-10-21, not a signed Debian archive. Its conffile `/etc/voxtype/config.toml` matches the recorded conffile hash. All packaged files match `voxtype.md5sums` except `/usr/bin/voxtype`, a symlink to `/usr/lib/voxtype/voxtype-vulkan`: `dpkg -V` reports `?M5?????? /usr/bin/voxtype`. The recorded hash (`9a778656...`) does not match the symlink target's hash (`4d67b907...`), while the target's own md5sum entry matches exactly; the postinst comments describe a wrapper script while the package ships a symlink. This looks like an upstream packaging inconsistency, is confined to a non-geoclue local package, and does not affect GeoClue. Provenance beyond "installed from a local `.deb`" is **INFERRED**, not archive-verified.

## 7. Limits and gaps  -  GAP

- No `sudo`: `/proc/4036/maps`, `/proc/4036/environ`, and `/proc/4036/exe` are readable only by root/`geoclue`, so loaded libraries and environment of the running process could not be read directly. `ldd`, NEEDED list, unit environment, systemd manager environment, and clean library packages were checked instead. Memory-only tampering in PID 4036 cannot be excluded.
- `/etc/polkit-1/rules.d` is not listable by uid 1000 (permission denied), so local polkit rules beyond the pristine package rule in `/usr/share/polkit-1/rules.d` are unverified.
- Kernel AppArmor `raw_data` is root-only; only the exported profile metadata (`mode=enforce`, `name`, `sha256`, `raw_sha256`) was readable. The on-disk profile and empty local include are pristine.
- `debsums`, `debsig-verify`, and `aa-status` are absent. Archive `InRelease` was verified with `gpgv`; no per-`.deb` signature was checked.
- `dpkg`/`apt` logs covering the 2025-09-11 package ctime have been rotated out; the recorded install event is unavailable, though package files match the signed archive `.deb`.
- Source was not rebuilt to compare build IDs bit-for-bit; compiled-in patch evidence is verified by strings/disassembly and matches the Debian patch stack. Source-to-binary equivalence is **INFERRED**; package file integrity is **VERIFIED**.
- Checks covered GeoClue and the listed related packages, not an exhaustive audit of every installed package or kernel/initramfs.

## Bottom line

`geoclue-2.0` 2.7.2-2 is the pristine Debian trixie package: 23/23 files byte-identical to the signed-archive `.deb`, conffiles and md5sums matching, source archive/patch stack matching the Debian archive, default URL `https://api.beacondb.net/v1/geolocate` and `geoclue/2.7.2` User-Agent compiled in, AppArmor enforcing, unit and D-Bus/polkit files untouched, and all loaded libraries clean Debian packages. The only non-package local change is the benign user autostart override hiding the demo agent, created after the service's last start.
