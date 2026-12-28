# Gap-closure wave, angle C  -  Microphone root-cause GAPs

**Investigated:** 2026-12-27 ~14:23-14:45 CET, host `redhotcar`.
**Scope:** read-only on host except short reversible capture/unmute tests. No sudo, no config edits, no service restarts, no module reloads. Original microphone state restored and verified at the end.
**Raw artifacts:** `/home/daniel/tmp/geoclue-case3/microphone/` (logs, WAVs, analyses, unpacked module comparison).

## Executive summary

1. **VERIFIED  -  the DMIC data path is frozen, exactly matching a known ACP63 PDM bug.** Raw `hw:2,0` capture delivers frames without ALSA errors, the DAPM widget and runtime PM report the stream active, yet after a ~0.2 s start transient every sample is the constant `-1.0` full scale (`0x80000000` in `S32_LE`). PipeWire's `-0.32852` value is not a separate fault: it is exactly the same `-1.0` raw value multiplied by the source volume `0.69³ = 0.328512`.
2. **VERIFIED  -  the machine did a long s2idle suspend immediately before the failure window.** `/sys/power/mem_sleep` is `[s2idle]`; `/sys/power/suspend_stats/success = 7` with `total_hw_sleep = 46050921196` (≈12.8 h if the kernel reports microseconds); the user journal has a 12 h 23 min gap from **2026-12-26 20:49:18** to **2026-12-27 09:12:43** in the same boot, ending in a screen unlock at 09:12:45-47. This matches the public bug report *"[BUG] ALSA: amd: ps: acp63 DMIC capture freezes/rails after prolonged s2idle suspend on AMD Phoenix"* (lore.kernel.org, 2026-10-01): same frozen/railed capture without errors, recovery only by full reboot; module reload and PCI unbind do not clear it.
3. **VERIFIED  -  kernel 7.3.8 is not an evidenced regression for this fault.** Both 7.3.4 and 7.3.8 are installed Debian trixie-backports kernels. The ACP63 PDM suspend/resume driver logic is unchanged between them; the only `acp63` PDM change in 7.3.8 is the 7.3.6 `.open()` rollback fix, plus an unrelated ACP7.x ring-buffer fix. The public rail/freeze report predates 7.3.8 on kernels 6.8 and 7.0. Kernel 7.3.4 remains available in `/boot` and `/lib/modules` for an A/B boot, but a reboot  -  not a kernel downgrade  -  is expected to clear the latch.
4. **GAP  -  who muted the source remains unlogged.** The change is pinned to **2026-12-27 13:32:24** (`default-routes` wrote Mic1 `mute=true`, `channelVolumes=[0.328512, 0.328512]`, i.e. `wpctl` volume 0.69; at 2026-12-26 19:12:35 it was unmuted at 0.90). No journal, shell-history, or KDE log records the action. A local user/Plasma/global-shortcut/CLI action is best supported; no background service or rogue process is implicated.
5. **VERIFIED  -  physical key latch/hardware mute switch is ruled out.** The `platform::micmute` LED is software-driven (`audio-micmute` trigger via `snd_ctl_led` / UCM `Mic ACP LED Capture Switch`); software unmute turns the LED off, and there is no microphone rfkill switch (`rfkill` only has Bluetooth and WLAN). `ThinkPad Extra Buttons` exposes `KEY_MICMUTE` (248), a momentary key; past key presses are not logged. KDE has a configured mic-mute shortcut under `[kmix]`.

**Current state at end (VERIFIED):** default source 59 `alsa_input.pci-0000_c3_00.6.HiFi__Mic1__source` at **volume 0.69, MUTED**; `platform::micmute` LED brightness 1; ALSA `Mic ACP LED Capture Switch = off`; persisted `default-routes` restored to `{"mute":true,"channelVolumes":[0.328512,0.328512]}`; no active capture streams.

---

## 1. Kernel, firmware, module and hardware provenance (VERIFIED)

### Running system and boot history

- **Kernel:** `7.3.8+deb13-amd64`, package `7.3.8-1~bpo13+1`, built 2026-12-12. `/proc/version`: `#1 SMP PREEMPT_DYNAMIC Debian 7.3.8-1~bpo13+1 (2026-12-12)`.
- **Boot cmdline:** `BOOT_IMAGE=/vmlinuz-7.3.8+deb13-amd64 root=/dev/mapper/redhotcar--vg-root ro zswap.enabled=1 zsawp.max_pool_percent=50`.
- **Boot timing:** `uptime -s` / kernel btime is **2026-12-26 15:10:07**; the user journal boot ID starts at **18:14:37** (desktop login), and `systemd-analyze` reports a long kernel phase (3 h 04 min) before userspace. Thus prior notes' "booted 18:14" refers to user-session start, not kernel load.
- **Installed kernels:**
  - `linux-image-7.3.8+deb13-amd64` 7.3.8-1~bpo13+1  -  installed **2026-12-25 10:52** via `apt upgrade`.
  - `linux-image-7.3.4+deb13-amd64` 7.3.4-1~bpo13+1  -  installed **2026-12-18 00:45**, still installed; `/boot/vmlinuz-7.3.4+deb13-amd64`, `initrd.img-7.3.4+deb13-amd64`, config and full module tree present. It is available for an A/B boot (selecting it requires root/GRUB; `grub.cfg` is root-only and was not read).
  - Old `linux-image-6.18.5+deb13-amd64` package was purged; only an empty `/lib/modules/6.18.5+deb13-amd64` stub remains. Ancient `6.1.0-38/39` module dirs are leftovers without boot images.
  - `apt-cache policy` lists both 7.3.4 and 7.3.8 as installed trixie-backports versions (backports repo still publishes 7.3.4 metadata).
- **Debian changelog:** `/usr/share/doc/linux-image-7.3.8+deb13-amd64/changelog.Debian.gz` confirms `7.3.8-1` unstable and `7.3.8-1~bpo13+1` trixie-backports uploaded **Sat, 12 Dec 2026 17:44:47 +0100** by Ben Hutchings. This is a real Debian backport of the official 7.3.8 stable release.
- **Upstream 7.3.8:** `ChangeLog-7.3.8` downloaded from kernel.org; header commit `5c986616994475d0e5f56f22dfddd2fadcd2c07b`, `Linux 7.3.8`, dated **Sun, 6 Dec 2026 09:19:17 +0900**. Relevant ACP/PDM changes between 7.3.4 and 7.3.8:
  - 7.3.8: `ASoC: amd: acp: fix PDM ring buffer address on ACP7.x resume`  -  ACP7.x only, not ACP6.3.
  - 7.3.7: `ASoC: amd: ps: guard adata->sdw dereferences with NULL check in IRQ`.
  - 7.3.6: `ASoC: amd: ps: Fix acp63_pdm_dma_close() being skipped on rollback` and related `.close()` rollback fixes.
  - No ACP63 suspend/resume re-initialisation or s2idle freeze/rail fix is included.
- **Driver source/binary comparison 7.3.4 vs 7.3.8** (decompressed from `/lib/modules/*/kernel/sound/...`, copies in artifact `modcomp/`):
  - `snd-soc-ps-mach` and `snd-soc-dmic`: `.text` byte-identical.
  - `snd-ps-pdm-dma`: `.text` differs only by compile-time struct-field offsets (e.g. `snd_pcm_runtime` private-data offset `0x178` → `0x1a0`; kernel config difference) and the **7.3.6 `.open()` rollback fix** (7.3.8 explicitly returns 0 instead of returning the `snd_pcm_hw_constraint_integer()` result). Disassembly of `acp63_pdm_resume`, `acp63_pdm_suspend`, and `acp63_pdm_dai_trigger` is otherwise the same instruction flow.
  - Kernel config diff 7.3.4 → 7.3.8: only `+CONFIG_DRM_AMD_DC_DCE` and removal of `CONFIG_PHY_GOOGLE_USB`; no audio, PDM, or suspend configuration change.
- **drivers loaded:** `snd_pci_ps`, `snd_soc_ps_mach`, `snd_ps_pdm_dma`, `snd_soc_dmic` bind card 2 (`acp63`); `snd_hda_intel` binds cards 0/1 (Radeon HDMI; Realtek ALC257 on card 1). `snd_pci_acp6x` is blacklisted and not loaded.
- **Module parameters:** `snd_hda_intel dmic_detect=N` (from `/etc/modprobe.d/audio-fix.conf`); `snd_ps_pdm_dma pdm_gain=3` (root-owned 0644, not writable by user without root); `snd_soc_dmic` wakeup/modeswitch delays 0. `dmic_detect=0` is an Intel HDA option and does not participate in the AMD ACP63 path; blacklisting `snd_pci_acp6x` removes the legacy ACP6x driver, not the `snd_pci_ps` ACP63 path used here.
- **Hardware/firmware:** LENOVO `21F8002JMX`, ThinkPad T14s Gen 4, board `SDK0T76530 WIN`; BIOS `R2EET51W (1.32)` dated **2026-07-10**. PCI endpoint `0000:c3:00.5` `1022:15e2` sub `17aa:50d8`, bound to `snd_pci_ps`; child platform devices `acp_ps_mach`, `acp_ps_pdm_dma.0`, `dmic-codec.0` bound to their drivers.
- **System logs:** `dmesg` and system journal are root-only (`dmesg: Operation not permitted`; user not in `adm`/`systemd-journal`). No kernel errors could be checked directly. User journal is readable and contains no ALSA/ACP errors during the current boot's capture tests.
- **UCM:** `/usr/share/alsa/ucm2/HDA/HDA.conf` + `HiFi.conf` + `HiFi-acp.conf`. `HiFi-acp.conf` defines `Mic1` as `CapturePCM "hw:${var:AcpCardId}"`, `CaptureMixerElem "Mic ACP LED"`, `CaptureSwitch "Mic ACP LED Capture Switch"`. Card 2 itself has no mixer controls; the LED/capture switch lives on card 1 (ALC257) and is driven by UCM/`snd_ctl_led`.

## 2. Capture tests and observed fault signature (VERIFIED)

All artifacts under `/home/daniel/tmp/geoclue-case3/microphone/`; analysis in `wav_analysis.json`.

| Test | Result |
|---|---|
| Unmute `wpctl set-mute 59 0` | `Mic ACP LED Capture Switch=on`, `platform::micmute=0`. Runtime volume remained 0.69. |
| Raw `arecord -D hw:2,0 -f S32_LE -r 48000 -c 2 -d 3` (unmuted) | After 0.2 s: **uniq=1, mean = min = max = −1.000000 full scale, std = 0.0**. Start transient only. |
| Same raw capture with 1 kHz speaker tone played via `pw-play` | Identical: after 0.2 s all samples `−1.0`, 1 kHz DFT magnitude ≈ 0, std 0. `pw-play` exit 0. Speaker monitor capture confirmed the 1 kHz tone in the PipeWire graph (RMS 0.142 FS, 1 kHz magnitude 0.092 FS). |
| PipeWire default source 59 (unmuted, volume 0.69), 4 s | Every sample constant **−0.3285217 FS** (s16 −10765, uniq=4 only during start transient, std 0 after 0.2 s). This equals raw −1.0 × `0.69³ = 0.328512`. With tone: unchanged, std 0. |
| `plughw:2,0` S16_LE 16 kHz mono and S24_LE 44.1 kHz stereo | After 0.2 s constant frozen value, std 0; no response to tone. |
| Supported hw params `hw:2,0` (`--dump-hw-params`) | Only `S32_LE`, 2 channels, 48000 Hz; period 512-1024 frames, 4 periods, buffer 2048-4096 frames; one substream (exclusive). |
| DAPM/runtime state during raw capture | `acp63-dmic-capture/dapm_widget`: **`PM State: On`**; `acp_ps_pdm_dma.0/power/runtime_status: active`. Driver/controller believe capture is active. |
| `Mic2` source 58 | Varying low-level noise: uniq 1001, mean 0.00043 FS, std 0.0028 FS; 1 kHz tone negligible. `Mic Jack off` (no 3.5 mm mic); not a fault indicator. |
| Card 1 `hw:1,0` / `plughw:1,0` | Varying low-level noise (uniq 178/126, std ~0.0006/0.0004 FS), no tone; confirms ALSA capture via ALC257 works for its (unpopulated) analog input. |
| Attempt to inspect/write `pdm_gain` | Reads `3`; root-owned 0644, no unprivileged write test performed (no config/module changes allowed). |

The raw `S32_LE` result matches the public report's failure signature (`uniq=1`, AC-RMS 0, DMA advances, no errors). A high-pass/DC filter in PipeWire cannot recover this: there is no AC content to filter.

## 3. Suspend evidence and root-cause ranking

### Suspend evidence (VERIFIED)

- `/sys/power/mem_sleep` = **`[s2idle]`** (only s2idle supported; `/sys/power/state` allows `freeze mem disk`; hibernation configured in kernel, disk default `platform`).
- `/sys/power/suspend_stats`: `success=7`, `fail=0`, `total_hw_sleep=46050921196`, `last_hw_sleep=9975188`. If the counter is microseconds (as implied by magnitude), total hardware sleep is ~12.79 h, consistent with the 12 h 23 min journal gap plus later test suspends.
- User journal: `kscreenlocker_greet` starts 2026-12-26 **20:49:18**; no journal entries from **20:49:18 to 2026-12-27 09:12:43**; same boot ID continues at 09:12:43 and the lock screen is unlocked at 09:12:45-47. This proves an overnight suspend/resume in the same boot, not a reboot.
- Power profile: `~/.config/powermanagementprofilesrc` configures battery suspend after 15 min idle and lid action; current lid switch reads `closed` while the machine is running (likely clamshell/external setup), so the exact suspend trigger is not logged. The suspend itself is verified by the journal gap + `suspend_stats`.

### Root-cause ranking

1. **ACP63 PDM DMIC suspend-resume latch / "railed" state  -  VERIFIED symptom match, INFERRED causal mechanism (strongest).**
   - Public report: "[BUG] ALSA: amd: ps: acp63 DMIC capture freezes/rails after prolonged s2idle suspend on AMD Phoenix", Beau Lynn-Miller, **2026-10-01**, https://lore.kernel.org/all/CAE+cq4DqF8DsgzLh89FvED78p53=eUZ1pUq+ePV-tGBodBt=vQ@mail.gmail.com/ (.mbox copy saved locally in `/home/daniel/tmp/2026-11-02-microphone-debug/research/25-content-lore-acp63-dmic-rails.md`). On a ThinkPad T16 Gen 2 AMD (same ACP6.3 Phoenix silicon), prolonged s2idle (>2.5 h; 8-16 h reproductions) causes DMIC capture to start and clock normally but return a constant frozen/railed value (negative full-scale `0x80000000` on kernel 6.8; constant `-0.8337` on 7.0), with zero kernel errors. Short suspends do not trigger. Module reload, PCI unbind/rescan, and driver rebind do **not** recover it; only a full reboot/power-cycle clears the latch. Suggested workaround: suspend-then-hibernate/S4.
   - Our machine: ACP63/Phoenix, 12 h 23 min s2idle gap in current boot, immediately followed by frozen negative-full-scale capture with active DAPM/DMA and no errors. The existing driver's `acp63_pdm_resume()` only re-enables interrupts and reconfigures the DMA ring buffer if a capture stream was active; it does not power-cycle/reset the ACP PDM clock/FIFO block. This fits the reported latch model.
   - Related upstream work: AMD engineer Vijendar Mukunda posted a patch series *"ASoC: amd: ps: pdm: fix CIC decimator transients and resume XRUN"* (v1-v3, Aug 2026; e.g. v3 2026-08-27, https://lore.kernel.org/all/8f209940-f8d7-4e14-b84e-f68a8b6b5c84@amd.com/; saved locally in `research/26-content-lore-acp-pdm-fullscale.md` and `28-content-lore-thread-root.md`). It adds a 300 ms PDM decimator settle on prepare/resume and nonatomic DAI link. Neither the 7.3.8 Debian changelog nor the installed 7.3.8 driver includes a settle/prepare callback (driver has only open/close/hw_params/pointer/pcm_new), so that fix is not in this kernel. The Oct 2026 freeze/rail report describes a different failure (idle-then-resume latch) than the Aug active-capture XRUN, and remains without a cited fix.
   - Definitive confirmation requires a full reboot and immediate retest; not performed in this read-only pass. **Remaining GAP:** whether full reboot restores varying audio (and whether a DMIC hardware fault co-exists).
2. **Hardware failure of DMIC array  -  possible but less likely.** Previously the same machine recorded varying audio with unequal positive DC offsets on 2026-11-02 under kernel 7.1.3 (prior report); the current fault appeared after the long s2idle suspend and matches an external ACP63 bug on other laptops. Cannot be excluded until post-reboot test.
3. **Kernel 7.3.8 regression  -  unlikely.** 7.3.8 vs 7.3.4 has no ACP63 suspend/resume code change and no relevant kernel-config change; external report reproduces on 6.8/7.0 kernels. An A/B boot of 7.3.4 is available but expected to show the same latch after a long suspend (and might still be useful to rule out any other 7.3.8-side change).
4. **Software mute/config  -  immediate cause of exact-zero silence only.** Muting explains why PipeWire/voxtype delivered all zeros, but unmuting exposes the frozen −1.0 signal; source profile/UCM routing is correct.
5. **Physical key/hardware mute latch  -  ruled out as persistent cause.** See below.

### Historical DC-offset issue (context, VERIFIED from prior artifacts)

The 2026-11-02 report (`/home/daniel/tmp/2026-11-02-report-thinkpad-microphone.html`, raw artifacts `/home/daniel/tmp/2026-11-02-microphone-debug/`) showed the DMIC **was producing varying audio** with unequal positive DC offsets (+9.23%/+34.53% via PipeWire; +9.08%/+33.70% raw `hw:acp63`). Related upstream: Linux bugzilla **217721** "Thinkpad T14s Gen3 AMD microphone DC offset" (opened 2023-07-28, NEW, last changed 2024-04-18, https://bugzilla.kernel.org/show_bug.cgi?id=217721) and **218650** (T14s Gen4 missing mic on 6.8, NEW, 2024-03-27, https://bugzilla.kernel.org/show_bug.cgi?id=218650). The old offset is a separate, long-standing ACP63 phenomenon; the new frozen/rail condition is a regression of *state* after suspend, not of the audio driver code.

## 4. Who/when muted, and physical key state

### Timeline around mute (VERIFIED unless marked)

| Time (CET) | Event |
|---|---|
| 2026-12-26 18:14:37 | User session starts; PipeWire/WirePlumber/voxtype started. |
| 2026-12-26 19:12:35 | Preserved evidence `/home/daniel/tmp/harden/evidence/traps-remote/voxtype-audio-state.txt`: source 59 volume **0.90**, not muted; no source-outputs. |
| 2026-12-26 20:48:49-20:49:18 | Screen locks (`kscreenlocker_greet[118518]`). |
| 2026-12-26 20:49:18 → 2026-12-27 09:12:43 | User-journal gap **12 h 23 min**; same boot ID; `suspend_stats` confirms successful s2idle suspends totaling ≈12.8 h. **Overnight s2idle suspend occurred.** |
| 2026-12-27 09:12:45-47 | Lock screen authenticates/unlocks; desktop resumes. |
| 2026-12-27 13:28:34 / 13:29:27 | Two `voxtype-record-toggle` invocations (OSD, Whisper GPU init). No held stream or error logged. |
| 2026-12-27 13:32:24 | `~/.local/state/wireplumber/default-routes` written with Mic1 **`mute=true`, `channelVolumes=[0.328512,0.328512]`** (= wpctl 0.69). No journal entry at 13:32; no entries at all 13:29:29-13:36:42. |
| 2026-12-27 13:36-13:54 | Prior microphone investigation begins; finds Mic1 muted and raw/PipeWire frozen −1.0 / −0.32852; artifacts in `/home/daniel/tmp/geoclue-case2/microphone/`. |
| 2026-12-27 14:35-14:37 | Our unmute tests and restoration; final state muted 0.69, LED on, switch off. |

### Findings on the mute actor

- **VERIFIED:** WirePlumber state change from 0.90/unmuted to 0.69/muted was persisted at **13:32:24**, after the 09:12 resume and shortly after the two voxtype toggles. There is no corresponding log line in the user journal (WirePlumber only logs warnings, KDE/plasma-pa does not log volume changes). No shell history entry exists for `wpctl`/`pactl`/`amixer` (`.bash_history` mtime 2026-12-26 14:34; an interactive Konsole shell was open since 09:14, so unflushed shell history is possible).
- **VERIFIED:** `kglobalshortcutsrc` has `[kmix] mic_mute=Microphone Mute\tMeta+Volume Mute,...` and `ThinkPad Extra Buttons` (`input11`, phys `thinkpad_acpi/input0`) exposes `KEY_MICMUTE` (248). A physical F4 mic-mute keypress would be delivered through the input stack/KDE global shortcut and toggle the PipeWire source mute without a journal entry. The volume change 0.90 → 0.69 also suggests a user-side Plasma volume-applet/volume-key interaction, or a client calling the PulseAudio/PipeWire API.
- **VERIFIED:** No rogue process holds or controls the mic: `pactl list short source-outputs` empty before/after tests, no stray `arecord`/`pw-record`, and earlier process audit found only PipeWire/WirePlumber/desktop clients. keyd swaps Alt/Ctrl only; ydotool is idle.
- **Ruled out as persistent hardware cause:** LED state follows software mute: `wpctl set-mute 59 0` → LED 0 and `Mic ACP LED Capture Switch=on`; restoring mute → LED 1 and switch off. The LED is driven by `snd_ctl_led`/UCM, not a hardware latch; no microphone rfkill exists. The `KEY_MICMUTE` key is momentary and does not retain a readable physical state.
- **Best-supported origin (INFERRED):** a local user action via Plasma volume UI, the configured mic-mute global shortcut/F4 key, or an equivalent session API call during troubleshooting around 13:28-13:32; not a service, script, or intruder process observed in logs.
- **Remaining GAP:** exact actor/command and whether it was keypress vs GUI vs CLI is not recoverable from logs; physical key press history is not logged.

## 5. Recommended next steps

1. **Full reboot/power-cycle** is the only known unprivileged-software action likely to clear the frozen ACP63 PDM state (from the public s2idle latch report). After reboot, before any long suspend, test raw `hw:2,0` and PipeWire source 59 immediately to verify varying audio returns (expected pre-existing positive DC offset may persist).
2. **If audio returns:** unmute the default source (`wpctl set-mute @DEFAULT_AUDIO_SOURCE@ 0`) and consider raising volume if needed; avoid prolonged s2idle (>2 h) or enable suspend-then-hibernate/S4 (requires root config edit) to prevent recurrence. If the mic stays frozen after a full reboot, hardware/DMIC array failure becomes the leading explanation.
3. **Optional A/B confirmation:** boot the installed **7.3.4** kernel and test both before and after an idle interval; this tests whether 7.3.8-side changes matter, though the known bug predates 7.3.8. Root can also inspect `journalctl -k -b 0` around 09:12 and 13:32 (inaccessible to this user) and can test `pdm_gain` 0-2 (root-only module parameter) if desired.
4. **No config rewrite is indicated now:** `dmic_detect=0` and blacklisting `snd_pci_acp6x` do not cause this fault (they are outside the ACP63 `snd_pci_ps` path). No PipeWire filter/route change can restore a frozen AC-RMS-zero stream.

## Remaining GAP status

| GAP | Status |
|---|---|
| Hardware/kernel/firmware cause of stuck DC | **Largely closed (INFERRED):** matches known ACP63 PDM s2idle freeze/rail bug after verified 12 h 23 min same-boot s2idle suspend; not a 7.3.8 regression; confirmation via full reboot remains. |
| Whether kernel 7.3.8 regression or pre-existing | **Closed:** driver suspend/resume logic unchanged vs 7.3.4; external bug predates (6.8/7.0); no relevant 7.3.8 changelog fix/change. 7.3.4 is installed for optional A/B. |
| Who/when muted | **Partially closed:** time pinned to 2026-12-27 13:32:24; actor unlogged **GAP**; local user/Plasma/global-shortcut/CLI most likely, background process ruled out. |
| Physical key state | **Closed for persistent latch:** LED/switch are software-controlled and respond to software unmute; no mic rfkill; `KEY_MICMUTE` is momentary. Past physical key press history is unlogged **GAP**. |
| System kernel log evidence | **GAP (permissions):** `dmesg`/system journal root-only; no ALSA errors appear in user journal; no kernel error needed to explain frozen data. |

## Artifacts

- `/home/daniel/tmp/geoclue-case3/microphone/`:
  - `initial_state.txt`, `unmute_state.txt`, `restored_state.txt`, `test_log.txt`, `play_results.txt`, `dapm_during.txt`, `hwparams_hw2.txt`
  - WAVs and analysis: `hw2_unmuted.wav`, `hw2_tone.wav`, `hw2_plughw_s16.wav`, `hw2_plughw_s24.wav`, `mic1_unmuted.wav`, `mic1_tone.wav`, `mic2.wav`, `hw1_raw.wav`, `hw1_plughw.wav`, `monitor_tone.wav`, `wav_analysis.json`
  - `modcomp/`: unpacked 7.3.4 and 7.3.8 `snd-ps-pdm-dma`, `snd-soc-ps-mach`, `snd-soc-dmic`, `snd-pci-ps`, `snd-pci-acp6x` modules and disassembly checks
  - `ChangeLog-7.3.8`: downloaded upstream stable changelog
- Prior context: `/home/daniel/co/geoclue-ikb.at/research/microphone.md`, `/home/daniel/tmp/geoclue-case2/microphone/`, `/home/daniel/tmp/2026-11-02-microphone-debug/research/` (lore and bugzilla extracts), `/home/daniel/tmp/2026-11-02-report-thinkpad-microphone.html`.
