# Honey-trap round 2 (Angle 5): microphone, process/file canary, network canary

**Date:** 2026-12-27, 13:36-13:46 CET  
**Scope:** read-only on the host except reversible trap artifacts under `/home/daniel/tmp/geoclue-case2/traps/`. No sudo. No system/browser configuration changed.  
**Raw evidence:** `/home/daniel/tmp/geoclue-case2/traps/` (`baseline-133612.txt`, `roundA/`, `roundB/`, `roundC/`).

## Baseline (13:36:02, VERIFIED)

- `pactl list source-outputs` and `sink-inputs`: **empty**; no process capturing microphone or playing audio.
- `/dev/snd` open only by `pipewire` (2210) and `wireplumber` (2212); no direct ALSA clients.
- Default source: `alsa_input.pci-0000_c3_00.6.HiFi__Mic1__source` = **Digital Microphone (acp63), MUTED, 69 %**.
- Other source: `…HiFi__Mic2__source` = **Stereo Microphone (HD-Audio Generic), unmuted, 100 %**.
- Persistent PipeWire clients include `Brave input` (pid 5443) and `Chromium input` (pid 246759) audio services, plus `kwin_wayland`, `plasmashell`, `libcanberra`, `xdg-desktop-portal`, KDE power management  -  no active streams.
- `voxtype -q daemon` (4162) and `voxtype-osd-gtk4` (4349) running; `geoclue` (4036), Dropbox, keyd, ydotoold, SSH, KDE Connect running.
- WirePlumber journal: startup failure `s-monitors: Failed to create 'api.alsa.acp.device' device` (18:14:38) and a link failure at **13:02:45** today (`WpSiStandardLink … link failed: 1 of 1 PipeWire links failed to activate`).

## Round A  -  Microphone access trap (13:37:32-13:40:00)

**Design.** Sample every 1 s for 55 s: active `pactl` source-outputs, non-PipeWire holders of `/dev/snd/pcmC*`, and `pw-dump` `Audio/Source` node states (`running` = someone is capturing). During the window run three controlled recordings via `parecord`:
1. default source (Mic1, muted), 8 s;
2. Mic2, 8 s idle ambient;
3. Mic2, ~7 s while playing a generated 440 Hz tone to the speakers.

A 10 s follow-up validation (13:39:42-13:40:00) checked the same detectors while recording Mic2 and playing the tone.

**Results (VERIFIED unless noted).**

- **No unknown microphone user.** Every source-output observed was our own `parecord`: source 59 at 13:37:41-47, source 58 at 13:37:53-59 and 13:38:05-11. Validation showed source-outputs, `pcmC1D0c`/`pcmC1D0p` owned by PipeWire, and `Mic2` node state `running` only during the test, returning to `idle`/`suspended` afterwards. No other process opened the mic or `/dev/snd`.
- **Mic1 (default, muted) recording = exact digital silence**: 294 912 frames, RMS 0.0, peak 0 (`roundA/default-muted.wav`).
- **Mic2 recording is not silent but extremely quiet**: idle RMS 22.3, peak 178 (6.8 % samples > 32); tone window RMS 15.1, peak 81 (`roundA/mic2-idle.wav`, `roundA/mic2-tone.wav`, `mic2-tone2.wav`). The 440 Hz speaker tone (amplitude 10 000) was **not visible** in Mic2; per-0.5 s RMS stayed flat ~14-16.5. **INFERRED:** Mic2 is a very low-gain/noise-floor input and/or not acoustically coupled to the speaker; it does not explain the default path, which is muted by configuration. **GAP:** no loopback test of raw ALSA hardware controls (other angle covers audio/UCM configuration).

**Verdict.** No hidden process opened the microphone during the observation. The immediate reason the default microphone yields silence is the **muted default source (Mic1)**; Mic2 shows a very weak signal and no tone pickup.

## Round B  -  Process and file canary trap (13:41:23-13:42:28, 65 s)

**Design.** Created three inert canary files (`notes-2026.txt`, `settings-backup.json`, `.trap-canary-token`, unique token `trap-canary-…-5f3a9c`) under `roundB/canary/` with atime aged to 2020-01-02. Watched the directory continuously with inotify (OPEN/ACCESS/MODIFY/ATTRIB/CLOSE/CREATE/DELETE/MOVE) via a Python ctypes wrapper; scanned `/proc` every 0.25 s for new/exiting PIDs and open fds referencing the canary path; checked atime before/after.

**Results.**

- **Zero inotify events** and **zero open-fd hits** on the canary directory; atime of all three files unchanged (`atime-before.txt`, `atime-after.txt`). **VERIFIED:** no process read, listed, or touched the canary files.
- 50 new PIDs, 52 exits; all explained (`roundB/roundB.log`):
  - other-angle shells/`curl`/`dpkg`/`dpkg-query`/`python3` under coordinator parent `pi` (6077) working in sibling dirs (`cves`, `integrity`, `microphone`);
  - Docker postgres healthcheck: `containerd-shim-runc-v2` (127441) → `runc` → `runc:[2:INIT]` → `pg_isready -U postgres -d postgres`, repeating every ~8-17 s;
  - Brave/Chromium renderer and utility churn (extension/FilePatcher);
  - kernel `kworker/...-kcryptd` threads.
- No new process from `geoclue`, `voxtype`, `kded6`, `keyd`, `ydotool`, Dropbox, Splashtop, Tor, sshd, speech-dispatcher, node, or Python outside the other angles' commands. **VERIFIED** for the 65 s window; **GAP:** the 0.25 s snapshot could miss sub-0.25 s processes, and canary files were confined to the traps dir (a file scanner examining only `~/Documents` would not trigger them).

## Round C  -  Network/socket and loopback trap (13:43:46-13:44:51, 65 s)

**Design.** Bound loopback TCP canary listeners on unused **127.0.0.1:53099, :9229, :1747, :17500** (port 9222 already occupied by headless Chromium pid 281957; port 17500 was free). The server logged every accept/close, first bytes, and resolved the client PID via `/proc/net/tcp` + `/proc/*/fd` where possible; for HTTP-like ports it replied `200 OK`. In parallel sampled `ss -tanp` every 0.4 s and logged new non-listen TCP endpoints/processes against baseline. Unix and UDP sockets were snapshot at start/end.

**Results.**

- All four listeners bound (`roundC/canary-hits.log`); **zero connections** to any canary port during 65 s.
- New TCP rows (29) were all port 443 outbound from other angles' `pi`/`curl` processes to `184.195.99.115`, `54.86.73.152`, `104.26.8.11`, `104.26.9.11`, `104.18.21.246`, `172.67.70.206`; some rows had `?` process because short-lived `curl` exited between observe and read. No connections appeared from `geoclue`, `voxtype`, Dropbox, KDE Connect, pipewire, or unknown long-lived processes.
- Baseline listeners with no visible owner (non-root `ss -p`): `127.0.0.1:11025, 19000, 19001, 3306, 22, 25, 631, 18025, 55432` (likely root/docker-proxy). `:9222` is headless Chromium (281957). Not investigated further. **GAP:** TCP connections shorter than 0.4 s that do not touch the canary ports, UDP/DNS traffic, and a full Unix-socket set diff were not exhaustively observed.

## Overall assessment

- **VERIFIED:** in three separate windows (55-65 s each) there was **no hidden periodic process, file read of canary, loopback connection, or microphone capture** attributable to a Trojan horse. Everything new was accounted for by other concurrent audit commands, Docker's postgres healthcheck, browser churn, and kernel threads.
- **VERIFIED / likely cause of microphone issue:** the **default source is Mic1 (Digital Microphone) and is muted at 69 %**; recording from it gives exact silence. This is configuration state, not a hidden process. WirePlumber logged a failed link activation at 13:02:45 today and failed to create `api.alsa.acp.device` at boot.
- **INFERRED / secondary mic anomaly:** Mic2 records only very low-level noise (RMS ~15-22, peak < 180) and did not register a 440 Hz speaker tone at amplitude ~10 000; possible hardware/UCM/gain issue. **GAP** for raw ALSA/route verification.
- **Observed, non-hit:** Brave and Chromium keep persistent PipeWire audio-service clients connected with no streams; `kwin_wayland` → `plasmashell` also has an `[init]` video stream node in `wpctl status` (suspended, no active capture). Neither created source-outputs or sink-inputs during Round A.

## Cleanup verification

- No trap scripts/processes remain (`ps` check: no `roundA/B/C`, `parecord`, `paplay`, `trap.py`, `server.py`, `monitor.py`).
- No listeners remain on trap ports `53099, 9229, 1747, 17500` (`ss -ltnp` check).
- Canary directory removed (`roundB/canary`); `/tmp/trap-tone.wav` removed; no `/tmp/trap*` leftovers.
- PipeWire state restored: `source-outputs` and `sink-inputs` empty; default source still `HiFi__Mic1__source` at 69 % muted; Mic2 at 100 % unmuted.
- No system or browser configuration was modified. Raw logs/recordings intentionally kept under `/home/daniel/tmp/geoclue-case2/traps/`.
