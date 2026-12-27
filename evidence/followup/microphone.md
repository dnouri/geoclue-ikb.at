# Angle 2  -  Why the microphone stopped working

**Investigated:** 2026-12-27 13:36-13:53 CET, host `redhotcar`, read-only except reversible mute tests.
**Raw evidence:** `/home/daniel/tmp/geoclue-case2/microphone/` (state, logs, WAVs, analyses).

## Verdict

**No suspicious process has hijacked or is holding the microphone.** At the snapshot, `pactl list source-outputs` was empty, no `/dev/snd/pcm*` device was open, and only PipeWire/WirePlumber held `controlC0..2`/`seq`. Voxtype was idle, keyd/ydotool do not touch audio, and browsers had no active capture stream.

The problem is a **combination of two layers**:

1. **VERIFIED  -  the default source was muted.** Source 59 (`alsa_input.pci-0000_c3_00.6.HiFi__Mic1__source`, "Digital Microphone", the internal DMIC) was `MUTED` at volume `0.69` (45220/65536, −9.67 dB). `parecord` on the default source produced pure digital zeros. The ThinkPad microphone-mute LED (`/sys/class/leds/platform::micmute`) was on (`brightness=1`), matching the mute state. The ALSA UCM switch `Mic ACP LED Capture Switch` was `off`. Toggling `wpctl set-mute 59 0` turned that switch `on` and the LED off; restoring mute returned all three to the original state. This is a real soft mute, not a hardware volume-zero or wrong routing.
2. **VERIFIED observation, cause GAP  -  even when unmuted, the ACP63 DMIC stream contains only a stuck DC value, not audio.** Raw ALSA capture from card 2 (`hw:2,0`, `acp63`, `snd_soc_ps_mach` / `snd_ps_pdm_dma` / `snd_soc_dmic`) was almost entirely `-2147483648` (negative full scale) with zero variation after the first ~0.2 s, both muted and unmuted. Through PipeWire/UCM, unmuted capture became a constant `-10765` (`-0.32852` full-scale) after a ~50 ms start transient, with `std = 0.0` for the rest of the 2-4 s recordings. Playing a 1 kHz tone through the speaker during an unmuted raw capture did not change the result. Thus software unmuting removes the exact-zero silence but the DMIC still produces no usable signal; the remaining fault is in the DMIC/ALSA/kernel path or the microphone hardware.

Most likely **immediate user-visible cause**: the mic mute was toggled (by the ThinkPad mic-mute key/desktop volume UI or an equivalent API call) between **2026-12-26 19:12** (evidence then: Mic1 volume 0.90, not muted) and **2026-12-27 13:32** (`default-routes` saved `mute=true`, volume 0.69). **Underlying fault:** DMIC data path stuck at negative DC; cannot be fixed by PipeWire settings and may be a kernel 7.3.8/driver regression (installed Dec 25 10:52) or hardware failure  -  **GAP**, no boot logs show a known-good capture after the update.

## Current hardware/software state (VERIFIED)

- **Host/kernel:** `7.3.8+deb13-amd64` (7.3.8-1~bpo13+1); booted 2026-12-26 18:14:37 CET; kernel package installed 2026-12-25 10:52.
- **Cards:** card 0 Radeon HDMI (profile off); card 1 `Generic_1` HD-Audio ALC257 Analog; card 2 `acp63` (`snd_soc_ps_mach`/`snd_ps_pdm_dma`) with `DMIC capture dmic-hifi-0`. `snd_pci_acp6x` blacklisted; `/etc/modprobe.d/audio-fix.conf` sets `snd_hda_intel dmic_detect=0` (kernel warns this option is deprecated in favor of `snd-intel-dspcfg.dsp_driver=1`).
- **Software:** PipeWire/pipewire-pulse `1.4.2-1`, WirePlumber `0.5.8-2`, libasound2 `1.2.14-1+deb13u1`, alsa-ucm-conf `1.2.14-1`, voxtype `1.0.1-1`, keyd `2.5.0-4`, ydotool `1.0.4-2~bpo13+1`. `dpkg -V pipewire wireplumber` clean; `dpkg -V voxtype` only the previously documented symlink hash `?M5?????? /usr/bin/voxtype` (benign package layout/symlink target).
- **Audio routing:** default sink `alsa_output.pci-0000_c3_00.6.HiFi__Speaker__sink` (vol 0.82, not muted); default source `alsa_input.pci-0000_c3_00.6.HiFi__Mic1__source`, `SUSPENDED`, **MUTED**, vol 0.69. Other source 58 `...HiFi__Mic2__source` ("Stereo Microphone", 3.5 mm jack `Mic Jack=off`, port `not available`) is unmuted at 1.00. Card profile `HiFi (Mic1, Mic2, Speaker)` is the correct active profile; Mic1 port is active.
- **Mixer (card 1):** `Capture Switch on,on`, `Capture Volume 63/63 (100%)`, `Digital Capture Volume 60,60`, `Mic Boost 3,3 (+30 dB)`, `Auto-Mute Mode Disabled`, `Mic Jack off`, `Headphone Jack off`. `Mic ACP LED Capture Switch` is the UCM switch attached to the mic LED: `off` when source muted, `on` when unmuted. Card 2 has no mixer controls.
- **LED / keys:** `/sys/class/leds/platform::micmute` brightness `1` (on) while source muted, `0` when unmuted; trigger `[audio-micmute]`. `evtest` and `rfkill` commands are not installed; no radio kill switch applies to the internal DMIC. Input stack shows both `keyd virtual keyboard` and `ydotoold virtual device`; keyd config only swaps leftalt/leftctrl, no mic key binding.
- **Config:** no `/etc/pipewire`, `/etc/wireplumber`, `/etc/asound.conf`, or `~/.asoundrc`; `~/.config/wireplumber` and `~/.config/pulse` contain no custom rules. There is **one user PipeWire override**, renamed to `~/.config/pipewire/pipewire.conf.d/99-acp63-microphone.conf.disabled` (file mtime 2025-10-08; directory mtime **2026-11-02 20:38**). Its content exposed an `alsa_input.acp63_dmic` source via `plughw:acp63,0` with a 2 s `wpctl set-default` exec. Stock UCM now exposes the same hardware as card 1 device 2 (`Mic1`, `CapturePCM "hw:acp63"` via `/usr/share/alsa/ucm2/HDA/HDA.conf` + `HiFi-acp.conf`), so the old override would have duplicated it.
- **Persisted WirePlumber state:** `~/.local/state/wireplumber/default-nodes` (Dec 26 18:14) default source = `...HiFi__Mic1__source`; `default-profile` (Dec 17) = `HiFi (Mic1, Mic2, Speaker)`; `default-routes` held `...Mic1={"mute":true,"channelVolumes":[0.328512,0.328512]}`  -  file mtime **2026-12-27 13:32:24** before our tests (we restored original state; mtime later reflects our toggles). `stream-properties` contains historical entries including "ThinkPad microphone DC test" and `alsa_input.acp63_dmic`, not active streams.
- **No system services changed**; user PipeWire/WirePlumber/voxtype units standard and running since boot.

## Capture tests (VERIFIED)

All files in `/home/daniel/tmp/geoclue-case2/microphone/`; summaries:

| Test | Result |
|---|---|
| `parecord` default (source 59 muted) 4 s | 64000 frames, **all zero** (`unique=1`, rms 0). |
| `pw-record --target 59` (muted) 5 s | all zero. |
| `arecord -D hw:2,0 -f S32_LE -r 48000 -c 2` (card 2 DMIC, muted or unmuted) | 2 s / 96000 frames; after ~0.2 s **std 0.0**, samples all `-2147483648` (`mean=-0.99955`, max `+2147483647` only in start transient); 5-19 unique values. Same while unmuted and during 1 kHz playback. |
| `arecord -D plughw:acp63,0 -f S16_LE -r 16000 -c 1` (muted or unmuted) | 2 s; mean `-0.9992`, post-0.2 s std `0.0` (constant `-32768`). |
| `wpctl set-mute 59 0`, wait, then `parecord` / `pw-record --target 59` | nonzero constant `-0.32852` full-scale (`-10764`/`-10765` s16), `std=0.0` after ~50 ms; `Mic ACP LED Capture Switch=on`, LED off. Restored to mute afterwards. |
| `pw-record --target 58` (Mic2) | low-level noise, mean `-0.0003`, std `0.00125`, min/max `-0.0103/+0.0013`; port not available (no 3.5 mm mic). |
| `arecord -D hw:1,0 ...` | first attempt `audio open error: Device or resource busy`; second `set_params:1398: Channels count non available` (card 1 requires 2 channels at 16 kHz; not a fault). `plughw:1,0` captures near-silent noise (std `0.00038`). |
| `arecord -D hw:2,0` while another PipeWire source stream is still closing | `audio open error: Device or resource busy` (raw `hw:acp63` has one substream; not a shareable dmix device). Not present when idle. |
| Tone response: `pw-play tone.wav` (1 kHz, 2 s) while `arecord hw:2,0` unmuted | raw data still stuck at `-1.0` after 0.2 s; no modulation captured. |

**Journal during tests:** no PipeWire/WirePlumber/ALSA errors were emitted. Current boot has only boot-time WirePlumber warnings (`api.alsa.acp.device` SPA handle missing, libcamera plugin missing) and one unrelated link failure at 13:02:45. The mentioned **`Device or resource busy` / `Start error: Operation not supported`** messages are **not from this boot**: preserved history shows them on **2026-04-02 10:06:16-10:06:22** on an older boot/session, repeatedly for `_ucm0001.hw:acp63` and source node `alsa_input...HiFi__Mic1__source-62` during Chromium/WebRTC activity (likely a conflict with a second open of `hw:acp63`, consistent with the old custom `acp63_dmic` node plus UCM Mic1 both existing then). Also `Dec 17 04:10:47 pipewire[2099]: spa.alsa: hw:acp63c: snd_pcm_avail after recover: Broken pipe` appears in older boot logs.

## Who was using the microphone? (VERIFIED)

- `pactl list source-outputs`: **empty** at every check; `pactl list source-outputs short` empty.
- `lsof /dev/snd/*` / `fuser -v /dev/snd/*`: only `/dev/snd/controlC0..2` and `/dev/snd/seq` held by `pipewire` (PID 2210) and `wireplumber` (PID 2212). No `/dev/snd/pcm*` open at idle.
- `wpctl status` clients: PipeWire/WirePlumber, kwin_wayland/plasmashell (video nodes only), Brave input (audio service PID 5443), Chromium input (audio service PID 246759), plus CLI tools. No active audio streams; Brave/Chromium audio services are registered but not capturing.
- **Voxtype** (`/usr/bin/voxtype -q daemon`, PID 4162, started 18:14:48; user unit `voxtype.service`): config has `device="default"`, `hotkey.enabled=false`, `mode="toggle"`, whisper small.en on Vulkan; `state` file idle; no open `/dev/snd/pcm*`; loads `libpipewire-0.3` and `libasound_module_pcm_pipewire.so`, no network sockets. Journal shows `app-voxtype-record-toggle` started at **13:28:34** and **13:29:27** (OSD show + Whisper GPU init), likely two user/coordinator test recordings; no stream remained and no errors logged. So voxtype uses the default source on demand and does not hold/leak the mic.
- **keyd** (PID 1304, system service) config `/etc/keyd/default.conf`: swaps leftalt/leftcontrol only; **ydotoold** (PID 2220, user service) idle. Neither opens audio.
- No other processes map `libpulse`/`libpipewire` beyond KDE/desktop apps, browsers, voxtype, and CLI test tools.

## Timeline (dates VERIFIED from files/logs; interpretations marked)

| Date/time | Event |
|---|---|
| 2025-08-04 / 2025-09-15 | `/etc/modprobe.d/blacklist.conf` blacklists `snd_pci_acp6x`; `audio-fix.conf` sets `snd_hda_intel dmic_detect=0`. |
| 2025-10-08 18:36 | Custom `99-acp63-microphone.conf` created: "Enable ACP63 DMIC as default microphone ... works in Audacity". |
| 2026-04-02 10:06 | Historical PipeWire errors: `_ucm0001.hw:acp63: capture open failed: Device or resource busy`; `Mic1__source-62 suspended -> error (Start error: Operation not supported)` during browser/WebRTC activity. (Old boot, not current.) |
| 2026-10-21 17:24 | `voxtype` 1.0.1-1 installed from local deb; models downloaded 17:25-18:31. |
| 2026-11-02 20:38 | User PipeWire override directory mtime: `99-acp63-microphone.conf` renamed/disabled (file timestamp preserved 2025-10-08). **INFERRED** intentional retirement because stock UCM already exposes Mic1 via acp63; reason not logged. |
| 2026-11-03 21:27 | `~/.config/voxtype/config.toml` written (KDE Plasma 6 preset, default source, manual stop). |
| 2026-12-25 10:52 | Kernel 7.3.8-1~bpo13+1 installed; boots from Dec 25 12:16 onward use it. |
| 2026-12-26 18:14:37 | Current boot; PipeWire/WirePlumber/pipewire-pulse/voxtype started. |
| 2026-12-26 19:12:35 | Preserved evidence `voxtype-audio-state.txt`: source 59 vol **0.90, not muted**; no source-outputs. |
| 2026-12-27 13:28:34 / 13:29:27 | Two `voxtype-record-toggle` invocations; OSD shown; Whisper backend GPU init; no errors. |
| 2026-12-27 13:32:24 | `default-routes` last written before our tests with Mic1 **mute=true, volume 0.328512**  -  mute/volume change happened by this time; actor not recorded in journal. |
| 2026-12-27 13:36-13:53 | This investigation; mute toggled only temporarily and restored (state final: 0.69 MUTED, switch off, LED on). |

## Explanation ranking

- **Software mute (VERIFIED, immediate cause of exact-zero capture):** source 59 muted and LED on; unmuting switches `Mic ACP LED Capture Switch` on and LED off. This alone makes all default-routed clients (including voxtype, which follows default) receive digital zero. **Restore action:** `wpctl set-mute @DEFAULT_AUDIO_SOURCE@ 0` (or `pactl set-source-mute @DEFAULT_SOURCE@ 0`), and raise source volume if desired (original 0.69 is intentional state? Note initial evidence had 0.90 before 13:32; exact actor unknown  -  GAP).
- **DMIC data path fault (VERIFIED symptom, cause GAP):** even unmuted, card 2 `hw:acp63` returns constant negative DC with no acoustic response; this is below PipeWire (raw ALSA already affected). PipeWire profile, routing, and UCM mapping are correct; WirePlumber state only contributes the mute. That leaves **hardware failure of the DMIC array**, **driver/kernel regression** (`snd_soc_ps_mach`/`snd_ps_pdm_dma`/`snd_soc_dmic` after kernel 7.3.8 install Dec 25), or a **hardware/firmware mute latch** not exposed to software as candidates. Kernel regression is plausible but unproven; no known-good capture log after Dec 25 exists.
- **Voxtype leakage (ruled out):** idle, no active stream, no open PCM, no leaked source-output; its two recording toggles are expected user actions.
- **keyd/ydotool (ruled out):** input remappers only; no audio bindings, no audio fds.
- **Trojan/rogue audio client (no evidence):** empty source-outputs, only PipeWire/WirePlumber own controls; no unknown process has audio libraries or devices open.
- **PipeWire/WirePlumber package corruption or user config (ruled out for the fault):** stock package verify clean; only custom override is disabled and stock UCM performs its role; no current-boot capture errors.

**Recommended restoration steps:** first unmute the default source (`wpctl set-mute @DEFAULT_AUDIO_SOURCE@ 0`); if capture remains constant DC after unmute, test direct hardware and consider reverting/retesting kernel 7.3.8 (or booting 7.3.4) since the DMIC data path itself is stuck. Re-enabling the old custom `plughw:acp63` override would not fix the raw hardware symptom (the raw `hw:2,0` path also returns stuck data), but is a useful A/B check if UCM routing is suspected. Re-run `parecord` and verify `Mic ACP LED Capture Switch=on` / `platform::micmute=0`.

## Gaps

- Who/what muted source 59 and changed volume `0.90 → 0.69` between 2026-12-26 19:12 and 2026-12-27 13:32: **GAP** (no journal entry for volume/mute API calls; WirePlumber state mtime is the only timestamp).
- Whether the DMIC became stuck after the Dec 25 kernel 7.3.8 update or was already broken: **GAP** (no capture test in logs before/after; April 2026 errors were a separate busy/start failure).
- Exact hardware vs kernel-driver root cause of the constant negative DC: **GAP** (no physical mic test or kernel boot comparison possible read-only; speaker-tone test not acoustically verified by ear, though it played through the default sink without error).
- No `evtest`/`rfkill` installed; physical microphone-mute key event state not directly observed (LED state correlates with software mute, so mute via keypress is INFERRED possible only).
