# GeoClue, BeaconDB, and a Hospital Wi-Fi Network

<img src="assets/geoclue-wink.svg" alt="Animated diagram: a laptop scans Wi-Fi, posts to BeaconDB, and receives a 25 km IP fallback with a wink" width="100%">

**Where:** University Hospital in Innsbruck (Universitätsklinikum Innsbruck), on the hospital Wi-Fi network `tk-patienten-internet`.
**When:** 26 December 2026, 19:03 CET (18:03 UTC).
**What:** GeoClue 2.7.2-2 on Debian 13 scanned nearby Wi-Fi and sent an encrypted `POST` to `https://api.beacondb.net/v1/geolocate` containing the local Wi-Fi environment. BeaconDB answered with an IP fallback: latitude 47.2833, longitude 11.5167, accuracy 25,000 metres, `fallback: ipf`. GeoClue labelled it `ipf fallback (from WiFi data)`.

The laptop did not ask the hospital where it was. It asked a public database, over the hospital's Wi-Fi, and the hospital carried the question. No hospital record or hospital software is known to have received the Wi-Fi list. The visible recipient was BeaconDB. What the hospital network itself logged is a separate question, not answered by this evidence.

**Quick check for your own computer:**

```sh
git clone https://github.com/dnouri/geoclue-ikb.at.git
cd geoclue-ikb.at
./scripts/check-geoclue.sh
```

**Technical assistance:** [geoclue@ikb.at](mailto:geoclue@ikb.at)

---

## The short version

- GeoClue is the freedesktop.org location service used by Linux desktops. Debian 13 ships `geoclue-2.0` 2.7.2-2 with BeaconDB as the compiled default Wi-Fi location service.
- On a client `Start()`, GeoClue asked `wpa_supplicant` for a passive Wi-Fi scan, enumerated the BSS cache, waited for scan completion, and made one HTTPS request to `api.beacondb.net`.
- The observed request was a TLS 1.3 connection using HTTP/2 to IPv4 `49.13.72.183:443`. The client sent **12,783 bytes in 12 TLS records** and received **5,173 bytes in 13 TLS records**. The largest application record was **11,316 bytes**.
- The encrypted request body is consistent with a JSON object containing about **131 Wi-Fi access points** (INFERRED). Debian's package source sends `macAddress`, `ssid`, `signalStrength`, and `age` for each access point. No file contents, account name, host name, or API key are part of that schema.
- The server answered with `fallback: ipf` and a 25 km accuracy radius. That is an IP-fallback response. GeoClue's phrase `from WiFi data` describes what GeoClue sent, not proof that BeaconDB used the Wi-Fi observations to compute the coordinates.
- GeoClue does not send continuously by default. It queries while a client is active and a fresh scan is needed. In this 56-second observation there was no idle traffic before the trigger, one request, and one graceful close 15.002 seconds after the response.
- The demo agent is not the location requester. It is an authorization agent. KDE's `kded6` Night Light component activated GeoClue at 22 recorded logins between 11 June and 26 December 2026; the real requester of a lookup is whichever client calls `Start()`.
- After the audit, the demo agent was hidden and stopped. GeoClue itself remained active, with its default settings unchanged. Hiding the demo agent does not stop GeoClue, and it is not a privacy switch.
- No packet capture or request log exists for any earlier day. Only this controlled request proves the endpoint, timing, and byte flow. Historical frequency is a **GAP**.
- The GeoClue package is pristine: the installed binary and all package files match the signed Debian trixie `.deb` byte for byte. No Trojan, hidden executable, injected library, or `LD_PRELOAD` was found.
- The "in-process thing" is stock code, not a separate visible process: KDE Night Light's `colorcorrectlocationupdater.so` and Qt's `libqtposition_geoclue2.so` load inside `/usr/bin/kded6`, which talks over D-Bus to `/usr/libexec/geoclue`.
- The microphone is not held by a rogue process. The default internal microphone was muted at volume 0.69; unmuted, its raw DMIC stream is frozen at a constant negative full-scale value. This matches a known ACP63 PDM freeze after a 12 h 23 min s2idle suspend; a full reboot is the pending confirmation.
- GeoClue had **no previously assigned CVE** when this audit began. The real GeoClue privacy bug is upstream issue #218 (below-threshold location property broadcast), fixed in 2.8.1 and absent from trixie 2.7.2-2. A CVE request was submitted on 2026-12-28 and its CVE ID remains pending. The stack has latent CVEs; none explains the BeaconDB request, the microphone, or the process list.

---

## Where and when

The observed request occurred at the **University Hospital in Innsbruck** (**Universitätsklinikum Innsbruck**) while the laptop was connected to the hospital Wi-Fi network **`tk-patienten-internet`**. The passive scan looked at the whole radio neighborhood, not just that one network. From the D-Bus BSS replies, **160 access point entries** remained at query time, **131** had non-empty SSIDs and survived GeoClue's filters, and those 131 represented **8 distinct SSIDs** (the recovered SSIDs and BSSIDs are published in [evidence/followup/bss-recovered.tsv](evidence/followup/bss-recovered.tsv), including the connected hospital network name above). GeoClue's own filter ignores empty or hidden SSIDs and SSIDs ending in `_nomap`, and ignores signals at or below -90 dBm.

The request happened inside a 56-second trace window on **26 December 2026 at 19:03:39 CET**. The TLS exchange completed at 19:03:45.164 CET, with the final server response read at 19:03:45.163 CET. The host clock was CET (UTC+1). Convert everything to UTC before comparing with server or router logs: 19:03:45 CET is 18:03:45 UTC.

A hospital Wi-Fi network is not a private place. It is a crowd of radios. GeoClue reported the crowd.

---

## What was installed, and when

`geoclue-2.0` version **2.7.2-2** (amd64, Debian 13 trixie) is installed. The package database records an installation on **11 September 2025 at 12:11:21 +0200**; its `.list` metadata was born and modified at that second. Many unrelated KDE and Qt packages have the same installation minute, so GeoClue arrived in a large desktop package batch, not as a lone installation. The Debian installer itself ran on 9 July 2025, so GeoClue was added later.

The package was **auto-installed**: `/var/lib/apt/extended_states` marks it `Auto-Installed: 1`, and the only installed package that depends on or recommends it is `libqt5positioning5` (which recommends `geoclue-2.0`). No shell history command names GeoClue.

No later unpack, upgrade, or removal appears in the retained APT and dpkg logs. Those logs begin on 3 December 2025; any history before that date is rotated away. The exact `apt` command that installed GeoClue on 11 September 2025 is a **GAP**. We can say no later change is evidenced; we cannot say "never upgraded".

All three GeoClue conffiles match the package defaults and `dpkg -V geoclue-2.0` is clean:

- `/etc/geoclue/geoclue.conf` with `[wifi] enable=true`, `submit-data=false`, `submission-nick=geoclue`, no `url=`, `[static-source] enable=true`, and no local `conf.d` override files.
- `/etc/xdg/autostart/geoclue-demo-agent.desktop`, which starts the authorization helper at login.
- `/etc/apparmor.d/usr.libexec.geoclue`, in enforce mode.

`/etc/geolocation` is absent. `/var/lib/geoclue` is empty. GeoClue keeps no persistent query cache or request history in these directories.

The compiled default location endpoint is **`https://api.beacondb.net/v1/geolocate`**. A naive `strings /usr/libexec/geoclue` prints `https://api.beacondb.net/v1/geol` and stops. That is a compiler storage trick, not the URL. Debian's `debian/rules` builds the full `/v1/geolocate`; disassembly of the installed binary constructs the same string, and `POST /v1/geol` returns 404 while `POST /v1/geolocate` returns 200. Do not trust a string when you can inspect the code.

---

## What GeoClue is, and who asks it

GeoClue 2 is free software. It runs as the system service `geoclue.service`, user `geoclue`, D-Bus name `org.freedesktop.GeoClue2`. The unit is static and starts on system D-Bus activation. `PrivateNetwork=false`, so the service has network access. AppArmor confines it; the confinement does not make the request private from BeaconDB.

A local client creates a client object, sets `DesktopId` and `RequestedAccuracyLevel`, and calls `Start()`. GeoClue chooses sources: Wi-Fi, 3G, CDMA, modem GPS, network NMEA, compass, and a static file. Wi-Fi at accuracy level 6 (STREET) triggers a passive scan and a web lookup. Accuracy 6 is the highest accuracy the Wi-Fi source offers; it is STREET, not EXACT.

The **demo agent** autostarts as `/usr/libexec/geoclue-2.0/demos/agent`. It registers `org.freedesktop.GeoClue2.Agent`, calls `AddAgent("geoclue-demo-agent")`, and shows an authorization notification when asked. It never creates a client and never calls `Start()`. It is the clerk, not the customer.

Two kinds of requesters were observed in the retained system journal:

- **KDE `kded6`** (`org.kde.colorcorrectlocationupdater`, which provides location updates for Night Light) activated GeoClue at 22 recorded logins between 11 June and 26 December 2026. The demo agent registered as `InUse=false` at those logins. A login-time lookup is plausible but not proven by the journal.
- **KDE System Settings** (`systemsettings kcm_nightlight`) produced the only two recorded pre-trap `InUse=true` intervals: 5 June 2026 for 12 seconds and 27 June 2026 for 18 seconds. Whether either completed a BeaconDB request is not logged.

GeoClue activations are recorded only from 5 June 2026 in the retained system journal. The journal begins 31 March 2026; earlier history is gone. Any local app with system D-Bus access can ask GeoClue unless policy or its desktop agent refuses it. The two observed desktop requesters used the desktop's ordinary integration.

---

## When it sends

The trigger is a client request, not a clock.

1. A client calls `Start()` with accuracy level 6. In the controlled probe, `DistanceThreshold=0` and `TimeThreshold=0` disabled throttling.
2. GeoClue calls `wpa_supplicant` over system D-Bus: `Scan(Type=passive)`. The passive scan took **4.126 seconds** in the trace and produced 62 new BSS signals alongside the existing cache.
3. GeoClue enumerates BSS properties and waits one second after `ScanDone`.
4. If the BSS list changed, GeoClue sends a POST to the configured Wi-Fi location URL. In this run, DNS began 1.55 seconds after `ScanDone`; the full exchange from `Start()` to `LocationUpdated` took **5.975 seconds**.
5. If the client stays active, GeoClue schedules another scan in **10 seconds** at accuracy 6, or 300 seconds at lower accuracy. This probe's client called `Stop()` 4 milliseconds after receiving the result, so no second scan or request occurred.
6. A network-change event can also refresh the web source when the URL becomes reachable. This was not tested in the audit window.
7. GeoClue caches locations in memory for up to 48 hours, keyed by cell tower tuple and sorted BSSID list, with a 5 dBm signal tolerance. A cache hit suppresses the HTTP request and gives the result a fresh timestamp. The cache is lost when the service restarts. No cache-hit test was done.

In the observed window there was no continuous polling: no established TCP connection before the trigger, no traffic during idle before `Start()`, one query, and one close. Do not turn this into "GeoClue never sends unless you ask" for all systems. Other clients, active requests, network changes, or cache misses can send again. Historical request frequency on this laptop is a **GAP**.

`submit-data=false` is not "send nothing". It disables the separate GPS/NMEA geosubmit path. The locate lookup itself always uploads the Wi-Fi observations. With `submit-data=false`, `submission-nick=geoclue` is not an extra submitted identity and no `X-Nickname` header is sent.

---

## What it sent exactly

### Observed at the wire

| Item | Observed value | Basis |
| --- | --- | --- |
| Query name | `api.beacondb.net` | DNS packets, VERIFIED |
| DNS answers | CNAME `hz16gb0.beacondb.net`; A `49.13.72.183`; AAAA `2a01:4f8:1c17:4f88::`; TTL 300 | VERIFIED; only IPv4 was used |
| Destination | `49.13.72.183:443`, TCP | VERIFIED |
| TLS | TLS 1.3, cipher `TLS_AES_256_GCM_SHA384`, ALPN offered `h2,http/1.1,http/1.0` | VERIFIED handshake; HTTP/2 chosen by inference |
| TLS quirk | HelloRetryRequest (88-byte payload, 93-byte record), second ClientHello, then ServerHello | VERIFIED from record bytes |
| Client to server | **12,783 bytes in 12 TLS records / 12 `sendto` calls** | VERIFIED return values |
| Server to client | **5,173 bytes in 13 TLS records** | VERIFIED return values |
| Largest application record | **11,316 bytes** sent at 19:03:45.099060 CET | VERIFIED record size |
| Other application records | 46, 49, 35, 129 bytes before it; 31 bytes after it | VERIFIED sizes |
| Response records | 303, 303, 71, 35, 374 bytes; idle 39, 39, 24 bytes | VERIFIED sizes |
| Other remote endpoints | None in the trace | VERIFIED |

The 46, 49, 35, 129, and 11,316-byte records line up with HTTP/2 frames: connection preface (24 bytes plaintext), SETTINGS (27), WINDOW_UPDATE (13), HEADERS (107), and DATA (11,294 bytes of plaintext including a 9-byte frame header, leaving an **11,285-byte JSON body**). Those frame labels and body length are **INFERRED** from exact sizes and source. TLS hides the bytes on the wire.

The server response record is 374 bytes on the wire, 352 bytes of TLS plaintext. An independent `POST /v1/geolocate` from this host returned a 173-byte JSON body matching `accuracy:25000`, `fallback:"ipf"`, and the coordinates below. That corroborates the framing; the trap response itself was not decrypted.

Full record-by-record counts are in [evidence/byte-accounting.tsv](evidence/byte-accounting.tsv). A normalized syscall excerpt is in [evidence/sanitized-network-excerpt.txt](evidence/sanitized-network-excerpt.txt). Structured values are in [evidence/transmission.json](evidence/transmission.json).

### What the request contained

From Debian's patched GeoClue 2.7.2-2 source and the installed binary, the POST body has this form:

```json
{
  "wifiAccessPoints": [
    {
      "macAddress": "xx:xx:xx:xx:xx:xx",
      "ssid": "network name",
      "signalStrength": -71,
      "age": 5000
    }
  ]
}
```

- `POST https://api.beacondb.net/v1/geolocate`
- `Content-Type: application/json`
- User agent: `geoclue/2.7.2 (Debian GNU/Linux; 13 (trixie))`
- No API key. No cell towers were observed (no modem traffic); `cellTowers` is possible in general when a modem has a tower. No `frequency` or `channel` in this locate query; frequency appears only in the unused geosubmit query. `fallback` is a response field, not a request field.
- `macAddress` is the access point BSSID as a lowercase colon-separated string.
- `ssid` is the network name. Debian carries patch `0001` that adds `ssid` to the locate query; plain upstream 2.7.2 does not send it for locate. The patch is present in the installed binary.
- `signalStrength` is an integer in dBm. Access points at or below -90 dBm are filtered before the query.
- `age` is the age of the scan observation in milliseconds (wpa_supplicant `Age` seconds times 1000).
- GeoClue emits `wifiAccessPoints` only when at least two non-ignored access points exist. With fewer than two and no tower, the body is `{}` and BeaconDB may answer by IP.

The exact access point list is not recoverable byte-for-byte from the trace. The trace captured full SSIDs and BSSIDs for the 160 remaining BSS entries and signal strengths for 112 of the 131 candidates; 19 signal fields and every `Age`/`Frequency` value were truncated by `strace -s 200`. The 131 count is strongly inferred: 160 proxies remained after removals, 29 had empty SSIDs, 131 were non-empty; rendering 131 objects with `age:0` gives about 10,875 bytes, and the observed 11,285-byte JSON adds 410 bytes, which fits 131 small age values (`3 x 131 + 17 = 410`). The exact ages and exact AP count remain **INFERRED**, not decrypted facts.

### What the response said

GeoClue received and exposed this D-Bus `Location`:

| Property | Value |
| --- | --- |
| Latitude | `47.2833` |
| Longitude | `11.5167` |
| Accuracy | `25000.0` metres |
| Description | `ipf fallback (from WiFi data)` |
| Altitude | `-1.7976931348623157e+308` (unknown sentinel) |
| Speed / Heading | `-1.0` / `-1.0` (unknown sentinels) |
| Timestamp | `1798308225` = 2026-12-26T18:03:45Z |

GeoClue builds `ipf fallback (from WiFi data)` from the response's `fallback: "ipf"` and its own query label `WiFi`. The `ipf` tag means an IP fallback. The coordinates are city-scale, 25 km wide, and do not prove a Wi-Fi position match. The laptop sent the neighborhood and received a shrug with a coordinate. Whether BeaconDB used any of the access points in choosing that shrug is a **GAP**.

### What did not leave

In this request, no file contents, document names, account identifier, user name, host name, browser history, or API key were part of GeoClue's JSON schema. That is a statement about GeoClue's payload, not a guarantee about every byte on the wire: BeaconDB necessarily saw the source IP address, request time, TLS metadata, HTTP headers, and the Wi-Fi list. The resolver and network path saw the DNS name `api.beacondb.net`, destination IP, timing, packet sizes, and normally TLS SNI. No TLS keys or decrypted capture were saved, so the exact plaintext headers, JSON bytes, and response body remain encrypted evidence.

No account name, host name, or device identifier is added to the JSON. No proxy resolver was configured. No persistent cookie jar is configured. The request carried the neighborhood's BSSIDs, SSIDs, signal strengths, and ages; that is a radio-environment fingerprint, not a random number. It can be more identifying than the coarse answer.

---

## What happened afterwards

- At 19:03:45.164679 CET, GeoClue emitted `LocationUpdated`.
- At 19:03:45.168980 the probe called `Stop()`, and at 19:03:45.249124 it called `DeleteClient()`. The probe had used a fresh synthetic client with `DesktopId=geoclue-demo-agent`; the real demo agent was only the authorization helper and was not the requester.
- At 19:04:00.165262, **15.002 seconds after the response**, the server sent a 39-byte TLS record matching an HTTP/2 GOAWAY or PING. The client replied with 39 bytes and then a 24-byte TLS `close_notify`. No second request or reconnect followed. GOAWAY is the better fit for libsoup's code path; PING has the same frame size, so the label is **INFERRED**.
- The socket was gone by the post-check at 19:04:33. GeoClue's file descriptors were unchanged, no TCP connection remained, and the real demo agent was still running. No system or browser config changed during the trap.
- GeoClue wrote no request record to disk. Its query cache is in memory only, and `/var/lib/geoclue` is empty. At the default log level GeoClue logs no per-query line. If you want history, you must turn on debug logging or capture packets before the event; debug output is itself full of SSIDs and BSSIDs, so treat it as private.
- During hardening on 27 December 2026 at 09:17:56 CET, the user autostart override `~/.config/autostart/geoclue-demo-agent.desktop` with `Hidden=true` was created and the running demo agent was stopped. The user journal recorded the stop.
- A second controlled probe on 27 December, after the demo agent was stopped, first stalled in `CreateClient`. GeoClue 2.7.2 waits for an authorization agent for the user before returning a client. Starting `/usr/libexec/geoclue-2.0/demos/agent` temporarily let the request through; it returned the same 25 km `ipf` fallback. The temporary agent was stopped again after the test.
- **GeoClue itself was not changed.** `geoclue.service` remained active, the config files stayed package-default, and the Wi-Fi source stayed enabled. Any client that can complete `CreateClient` and call `Start()` can still cause a scan and a BeaconDB lookup. Hiding the demo agent may block a client as well as remove its prompt; it does not disable the service. Whether a future KDE login request succeeds without the demo agent is a **GAP**.
- What the hospital's Wi-Fi controllers or DHCP servers logged is unknown. The laptop's evidence proves the destination name and TLS traffic; it does not prove what the hospital retained or noticed.

The demo agent was hidden. The service stayed awake. That is the kind of privacy fix that looks better in a summary than in a packet.

---

## Follow-up: is GeoClue pristine, what happened to the microphone, and where is the in-process thing?

A second pass checked the package, the audio stack, the full process table, three short honey-trap rounds, the relevant CVEs, and the installation provenance. A third pass closed the remaining GAPs where the machine still had evidence. The complete notes and raw artifacts are in [evidence/followup/](evidence/followup/). The short answer: the package is pristine, the microphone is muted above a DMIC path frozen by a 12 h 23 min s2idle suspend, there is no conventional Trojan process, and the hidden actor in the process list is stock KDE code loaded inside `kded6`.

### Package integrity: pristine Debian trixie package

The installed `geoclue-2.0` 2.7.2-2 is the official Debian trixie package, not a locally rebuilt or patched one.

- The downloaded `.deb` matches the signed trixie archive metadata and has SHA256 `5985a3d5e4b31aae1c5c038f7a8004a3de6c66cf6416f527cb0f0c82d4330207`. The archive `InRelease` verified with `gpgv` against the Debian keyring.
- `/usr/libexec/geoclue` has SHA256 `b5144ce1008187a1e18268c59b686ef065cf42eb05b54a64d29d2b90f3c8d4d8`; `/usr/libexec/geoclue-2.0/demos/agent` has SHA256 `902d0fbf614a7c985a9a98918c41bcbe52a30088ff743996a68f5dfced999908`.
- `dpkg -V geoclue-2.0` is clean. All 20 md5sum entries and all 3 conffiles match. All 23 regular files and 33 directories match the extracted `.deb` payload: **56/56 MATCH, 0 DIFF**.
- The source package matches the Debian archive, and applying Debian patches `0001` (SSID), `0002`, and `0003` (User-Agent) to upstream 2.7.2 reproduces the patched tree. The binary contains only the expected URL `https://api.beacondb.net/v1/geolocate`, the SSID field, and `geoclue/2.7.2`; no extra endpoint or unexpected library is present.
- The running service uses the packaged unit, no systemd drop-ins, no `LD_PRELOAD` or `LD_LIBRARY_PATH`, no local AppArmor additions, empty `/etc/geoclue/conf.d` and `/var/lib/geoclue`, and `/usr/libexec/geoclue (enforce)` AppArmor. All resolved libraries are package-owned Debian packages with clean `dpkg -V`.
- The only change outside the package is the benign user autostart override `~/.config/autostart/geoclue-demo-agent.desktop` with `Hidden=true`, created after the service started. It is not a package modification.
- The local `voxtype` 1.0.1-1 `.deb` is not from the Debian archive and has one `dpkg -V` mismatch: `/usr/bin/voxtype` is a symlink to package-owned `voxtype-vulkan` after `voxtype setup gpu --enable`; the target's hash matches. That is a packaging inconsistency in a local tool, not GeoClue.

Limits: no sudo, so `/proc/4036/maps`, `/proc/4036/environ`, `/proc/4036/exe`, and local polkit rules under `/etc/polkit-1/rules.d` were not readable. A source rebuild was not done; package files, signed `.deb`, patch stack, and binary strings/disassembly agree. Memory-only tampering in PID 4036 cannot be ruled out from outside. The full report is [evidence/followup/integrity.md](evidence/followup/integrity.md), with raw checks under [evidence/followup/raw/integrity/](evidence/followup/raw/integrity/).

### Where the in-process thing lives, how it was installed, and when

The location request has no standalone client process to see. The client code is loaded **inside `/usr/bin/kded6`**:

| Component | Path | Package / version | Loaded where |
| --- | --- | --- | --- |
| Night Light location plugin | `/usr/lib/x86_64-linux-gnu/qt6/plugins/kf6/kded/colorcorrectlocationupdater.so` | `plasma-workspace` 4:6.3.6-2 | In-process in `kded6` PID 3787 |
| Qt GeoClue2 positioning plugin | `/usr/lib/x86_64-linux-gnu/qt6/plugins/position/libqtposition_geoclue2.so` | `libqt6positioning6-plugins` 6.8.2-3 | In-process in `kded6` |
| Qt6 Positioning library | `/usr/lib/x86_64-linux-gnu/libQt6Positioning.so.6.8.2` | `libqt6positioning6` 6.8.2-3 | In-process in `kded6` |
| GeoClue daemon | `/usr/libexec/geoclue` | `geoclue-2.0` 2.7.2-2 | Separate process, PID 4036, activated over system D-Bus |
| Demo authorization agent | `/usr/libexec/geoclue-2.0/demos/agent` | `geoclue-2.0` 2.7.2-2 | Separate process, currently hidden and stopped |

`/proc/3787/maps` confirms the plugins and `libQt6Positioning` are mapped inside `kded6`. `kded6` opens a client on the system bus to `org.freedesktop.GeoClue2`; systemd activates `/usr/libexec/geoclue`; GeoClue talks to out-of-process `wpa_supplicant`, `NetworkManager`, and `ModemManager`, and posts to BeaconDB. The demo agent is a separate authorization helper, not the caller.

**How it arrived:** all of it came in the ordinary Debian desktop package batch on **11 September 2025**. In that batch, PipeWire and WirePlumber were written at 12:03, Qt6 positioning and its GeoClue plugin at 12:04, `kded6` at 12:08:17, `geoclue-2.0` at 12:11:21, and `plasma-workspace` at 12:43:15 (+0200). `geoclue-2.0` was auto-installed as the `Recommends` of `libqt5positioning5`; the runtime caller is the Qt6/KDE stack. The Debian installer ran on 9 July 2025. The exact `apt` command that pulled the batch is lost because apt and dpkg logs start on 3 December 2025, a **GAP**. No bespoke installer, no locally built geo package, no local Qt plugin, no `/etc/ld.so.preload`, no `LD_PRELOAD` or `LD_LIBRARY_PATH`, and no local PipeWire or WirePlumber module was found. The "Trojan" is stock KDE Night Light calling stock GeoClue.

Two side effects worth knowing:
- GeoClue currently keeps a lingering `/org/freedesktop/GeoClue2/Client/1` object with `InUse=false`; `kded6` is the inferred owner. It is a live D-Bus object, not a visible client process.
- `kdeconnectd` restarted at 12:01:59 on 27 December via D-Bus activation from `plasma-browser-integration-host`, even though its user autostart unit was masked during hardening. Masking an autostart unit does not disable D-Bus activation. Its port 1716 was already dropped by nftables.

Raw provenance and maps are under [evidence/followup/raw/provenance/](evidence/followup/raw/provenance/); the full note is [evidence/followup/provenance.md](evidence/followup/provenance.md).

### Microphone: muted source above a stuck DMIC stream

The microphone is not held by a suspicious process. At capture there were **zero source outputs**, no `/dev/snd/pcm*` open at idle, and only PipeWire and WirePlumber held the ALSA control devices. Voxtype was idle with no open PCM, keyd and ydotoold do not touch audio, and Brave and Chromium had registered audio services but no active capture streams.

The follow-up found the physical cause. Two layers are present:

1. **VERIFIED immediate cause: the default source is muted.** Source 59, `alsa_input.pci-0000_c3_00.6.HiFi__Mic1__source` (internal Digital Microphone), was `MUTED` at volume **0.69** (0.90 on 26 December 19:12). The ThinkPad `platform::micmute` LED was on and the UCM switch `Mic ACP LED Capture Switch` was off. Recording from the default source produced pure digital zeros. Unmuting via `wpctl set-mute 59 0` turned the UCM switch on and the LED off; state was restored afterward. Restore the mute with:

```sh
wpctl set-mute @DEFAULT_AUDIO_SOURCE@ 0
```

2. **VERIFIED symptom, strong inferred cause: the ACP63 PDM DMIC froze after a long s2idle suspend.** Raw ALSA capture from `hw:2,0` (`acp63`, `snd_soc_ps_mach` / `snd_ps_pdm_dma` / `snd_soc_dmic`) delivers frames with no errors and active DAPM/runtime state, but after a ~0.2 s start transient every sample is `-1.0` full scale (`0x80000000`), with zero variation and no response to a 1 kHz speaker tone. The PipeWire value `-0.32852` is the same `-1.0` multiplied by the source volume `0.69^3 = 0.328512`; it is not a second PipeWire fault. The user journal has a **12 h 23 min gap from 2026-12-26 20:49:18 to 2026-12-27 09:12:43** in the same boot, ending with a lock-screen unlock, and `/sys/power/mem_sleep` is `[s2idle]` with `suspend_stats/success=7` totaling about 12.8 h. This matches the public 1 October 2026 report *[BUG] ALSA: amd: ps: acp63 DMIC capture freezes/rails after prolonged s2idle suspend on AMD Phoenix* (same ACP6.3 Phoenix silicon and frozen negative-full-scale signature; only a full reboot clears it). **The remaining confirmation GAP is a full reboot and immediate retest.**

Kernel 7.3.8 is **not** an evidenced regression: the ACP63 PDM suspend/resume code is unchanged from the installed 7.3.4 kernel; 7.3.8 only adds the 7.3.6 `.open()` rollback fix and an unrelated ACP7.x change; the public freeze report predates it on kernels 6.8 and 7.0. Kernel 7.3.4 remains installed in `/boot` for an optional A/B boot. The local `dmic_detect=0` option and `snd_pci_acp6x` blacklist do not participate in the `snd_pci_ps` ACP63 path. PipeWire 1.4.2-1 and WirePlumber 0.5.8-2 verify clean; no custom PipeWire or WirePlumber rules are active. One old custom `99-acp63-microphone.conf` override was created on 8 October 2025 and renamed `.disabled` on 2 November 2026.

The `Device or resource busy` and `Start error: Operation not supported` lines in earlier audit notes are from **2 April 2026 on an old boot**, not this boot. The current boot emitted no PipeWire or ALSA errors during tests. The raw `hw:acp63` device has one substream and returns busy only if another stream is still closing.

The timeline narrows the mute but not the actor:

- 4 August 2025: local `/etc/modprobe.d/blacklist.conf` blacklists `snd_pci_acp6x`.
- 15 September 2025: unowned `/etc/modprobe.d/audio-fix.conf` sets `snd_hda_intel dmic_detect=0`; these two files are local audio configuration, not package defaults.
- 8 October 2025: custom ACP63 PipeWire override created; 2 November 2026: disabled.
- 21 October 2026: voxtype 1.0.1-1 installed from a local `.deb`.
- 25 December 2026 10:52: **kernel 7.3.8** installed; not an evidenced cause of the freeze.
- 26 December 19:12: Mic1 is 0.90 and not muted. **20:49:18 to 27 December 09:12:43:** 12 h 23 min s2idle suspend; DMIC latch freezes. 27 December 13:32:24: WirePlumber `default-routes` records `mute=true`, volume 0.69. The mute actor is **not logged (GAP)**; a local user/Plasma/F4-key/CLI action is most likely, with no background process implicated. The physical LED follows software mute, so a physical hardware latch is ruled out.
- 27 December tests: muted default produces zeros; unmuted default and raw `hw:2,0` produce frozen `-1.0`/`-0.32852`; source-outputs stay empty. State restored to muted at 0.69.

Recommended next step: **full reboot or power cycle**, then unmute and retest raw `hw:2,0` and PipeWire source 59 before any long suspend. If audio returns, avoid suspends longer than about 2 hours (the public report says short suspends do not trigger the latch; suspend-then-hibernate is a possible workaround). If it stays frozen after a full reboot, hardware/DMIC failure becomes the leading explanation. Kernel A/B boot of 7.3.4 is optional confirmation, not the expected fix. Full detail: [evidence/followup/gaps-microphone.md](evidence/followup/gaps-microphone.md), earlier tests: [evidence/followup/microphone.md](evidence/followup/microphone.md), raw tests: [evidence/followup/raw/microphone/](evidence/followup/raw/microphone/).

### Trojan-horse hunt and three short trap rounds

A full process snapshot, thread list, `/proc` check, systemd unit and timer scan, D-Bus name scan, socket scan, autostart/cron/udev scan, and loaded-library check found **no conventional Trojan process, no hidden executable, no executable memfd, no deleted binary running, and no injected library**.

- Every visible executable is package-owned or a known local tool: `geoclue` PID 4036, `voxtype` PID 4162 plus OSD 4349, `keyd` PID 1304, `ydotoold` PID 2220, `pipewire`/`wireplumber`/`pipewire-pulse`, `kded6` PID 3787, `kdeconnectd` PID 246552, Dropbox, Brave/Chromium, Docker containers, and audit tooling.
- `voxtype` runs the local `.deb` with `/usr/bin/voxtype` repointed to `voxtype-vulkan` after the GPU setup command; it has no open microphone, no network socket, and no hotkey enabled. It is a capability holder, not a microphone thief.
- `keyd` swaps left alt and left control in `/etc/keyd/default.conf`; `ydotoold` is idle; neither opens audio.
- Three reversible rounds ran on 27 December around 13:36-13:47 CET with cleanup verified:
  - **Round A, microphone, 55 s plus validation:** no unknown process opened `/dev/snd` or a PipeWire source; default Mic1 muted at 69 % produced digital zero; unmuted produced stuck DC; CVE/process noise absent. Mic2 low noise floor did not hear the test tone.
  - **Round B, file/process canary, 65 s:** three canary files received zero inotify, fd, or atime hits. All 50 new PIDs were accounted for by other audit shells, Docker PostgreSQL `pg_isready` health checks every ~8-17 s, Brave/Chromium churn, and kernel workers.
  - **Round C, loopback listeners, 65 s:** listeners on `127.0.0.1:53099`, `9229`, `1747`, and `17500` received **zero connections**. New TCP rows belonged to other audit commands; no geoclue, voxtype, Dropbox, or unknown process touched them.
- Trap cleanup: ports free, canary files removed, no trap processes, PipeWire state and default source unchanged. Raw logs: [evidence/followup/raw/traps/](evidence/followup/raw/traps/); findings: [evidence/followup/traps2.md](evidence/followup/traps2.md); process report: [evidence/followup/processes.md](evidence/followup/processes.md).

### CVEs and where the real vulnerability is

**GeoClue had no assigned CVE before this audit.** Debian's Security Tracker has no open or resolved CVE for source package `geoclue-2.0`; the full tracker JSON has no `geoclue-2.0` key or GeoClue description; NVD keyword search returns zero; CVE.org search returns zero. Debian's 2.7.2-2 changelog has no CVE references; patches `0001`-`0003` are SSID and User-Agent features. The installed version is the current trixie candidate; trixie has no GeoClue security update. Forky and sid have 2.8.2-2. A CVE request for issue #218 was submitted on 2026-12-28 through the MITRE CNA-LR form with Daniel Nouri as requester and independent verifier. It carries tracking number `CAN-2026-2060298`; the CVE ID is pending CNA-LR review. `CAN-2026-2060298` is not a CVE ID. Public sources were rechecked on 2026-12-28 and still had no assigned CVE ID. Debian bug [#1159473](https://bugs.debian.org/1159473) was filed on 2026-12-28 and is open with severity `important`, tags `patch, security, upstream`, and a forward to upstream issue #218. See [CVE.md](CVE.md), [evidence/followup/cve-submission.txt](evidence/followup/cve-submission.txt), the [Debian submission record](evidence/followup/debian-bug-submission.txt), and the [dated CVE status check](evidence/followup/raw/cve/status-2026-12-28.txt).

Two distinct things are worth separating:

1. **Design and privacy exposure, no CVE:** Wi-Fi source enabled plus a client `Start()` at accuracy 6 passively scans nearby access points and POSTs BSSID, SSID, signal, and age to BeaconDB. `submit-data=false` only disables separate GPS/NMEA geosubmit; it does not disable the lookup. Debian patch `0001` adds SSID to the locate payload. `DesktopId` is self-asserted; a client with no XDG desktop ID is treated as a `system_app` and skips `AuthorizeApp`; `CreateClient` waits indefinitely for a registered agent. These are code/design behaviours, not CVEs.
2. **A real GeoClue privacy bug, fixed upstream in 2.8.1 and absent from trixie 2.7.2-2:** upstream issue #218, "Leaks Location data on below threshold updates". In 2.7.2 a below-threshold update still mutates the client's `Location` property and emits a broadcast `PropertiesChanged` signal on the system bus, readable by other bus peers, despite per-client property and `LocationUpdated` restrictions. Fixed by commit `e2d5ae9a` in upstream 2.8.1 (9 April 2026). The vulnerable pattern is present in sampled 2.x tags from 2.0.0 through 2.8.0. It requires a client with a non-zero `TimeThreshold` or `DistanceThreshold`.

   Follow-up results: **KDE's Night Light client does not trigger #218** because Qt/KDE sends `TimeThreshold=0` and `DistanceThreshold=0` (and requests accuracy 0, clamped to COUNTRY 1). A controlled client with `TimeThreshold=300`, `DistanceThreshold=10000` reproduced the below-threshold broadcast on trixie 2.7.2-2: no `LocationUpdated` fired, but an unrelated peer received the undirected `PropertiesChanged` signal carrying changed `Timestamp`, `Heading`, and `Speed`. Coordinates in that run were unchanged IPF values, so `Latitude`/`Longitude` were not in the captured signal; source and upstream #218 establish the coordinate case when a differing fix is below threshold. The lingering `Client/1` is explained by Qt's login `GetClient`/agent-wait lifecycle and has no `Location/0`, so it is not evidence of a completed request. The one stored `qtposition-geoclue2` position (2026-06-27 03:42:12 local, `55.6325, 13.0714`) proves one historical location result reached KDE; historical BeaconDB query frequency remains a **GAP**.

The installed stack carries latent CVEs; none was observed or explains the events:

| Package, installed version | Key open CVEs (Debian tracker, 2026-12-27) | Relevance |
| --- | --- | --- |
| `libsoup-3.0-0` 3.6.5-3 | **CVE-2026-85197** (HTTP/2 client UAF, 7.6), **CVE-2026-1761** (multipart stack overflow, 8.6), **CVE-2025-12105** (HTTP/2 queue UAF, 7.5), CVE-2026-15712/15713; 46 open trixie entries | GeoClue uses HTTP/2 to BeaconDB; plausible library attack surface, no malformed frames or crash seen |
| `glib-networking` 2.80.1-1 / GnuTLS 3.8.9 | CVE-2026-113623, CVE-2026-10028, CVE-2026-103963; minor GnuTLS DoS entries | TLS handshake/memory DoS under malicious or slow peer; no redirect/query cause |
| `libglib2.0-0t64` 2.84.4-3~deb13u5 | CVE-2026-140124/140063/139844, CVE-2026-113626/86469 | GDBus DoS and local temp-file races; installed version has the earlier GDBus fixes |
| `pipewire` 1.4.2-1 | **CVE-2026-5674** (PulseAudio layer library load, sandbox escape/RCE, 8.8), **CVE-2026-133004** (client overwrites access label, bypassing audio restrictions), CVE-2026-14330/14324 | Audio access bypass/DoS; no evidence of exploitation and no ordinary desktop cause of the muted/stuck DMIC |
| `wireplumber` 0.5.8-2 | None listed | Current trixie candidate |
| `wpasupplicant` 2:2.10-24+deb13u2 | Applicable 2026 client CVEs fixed in trixie-security | No applicable open client CVE found |
| `systemd` 257.13-1~deb13u1 | CVE-2026-15059 (oomd process termination, 5.5), CVE-2026-16742 (homed LPE, 6.7) | No evidence oomd killed anything; unrelated to hidden process |
| `polkitd` 126-2 | CVE-2026-4897 (helper OOM DoS), CVE-2025-7519 | Not used by GeoClue's own agent |
| `alsa-lib` 1.2.14-1+deb13u1 | CVE-2026-90781/96674/96675/56109 | Crafted ALSA config/topology parsing; no evidence tied to this failure |

Bottom line: the real vulnerability is **stock KDE Night Light plus stock GeoClue defaults** sending the surrounding Wi-Fi environment to BeaconDB, plus one GeoClue privacy bug (#218) that broadcasts location properties to system-bus peers when a client uses thresholds. KDE itself uses zero thresholds and does not trigger #218; Debian trixie 2.7.2-2 still carries the bug for other clients. No stack CVE explains the observed request, microphone freeze, process list, or stalled `CreateClient`. Table and sources: [evidence/followup/cves.tsv](evidence/followup/cves.tsv), CVE dossier: [evidence/followup/cve-dossier.md](evidence/followup/cve-dossier.md), record: [CVE.md](CVE.md), machine-readable summary: [evidence/followup/summary.json](evidence/followup/summary.json).

### GAP closure after the follow-up

The follow-up left several questions open. A third pass searched the remaining local evidence; the detailed notes are [evidence/followup/gaps-install.md](evidence/followup/gaps-install.md), [evidence/followup/gaps-218.md](evidence/followup/gaps-218.md), and [evidence/followup/gaps-microphone.md](evidence/followup/gaps-microphone.md).

| Gap | Result | Evidence |
| --- | --- | --- |
| Exact `apt` command that installed GeoClue on 2025-09-11 | **CLOSED as lost by rotation.** APT/dpkg keep 12 monthly generations beginning 2025-12-03; `term.log*` is root-only; no packagekit, Discover, or shell log retains the command. The batch touched 2,250 packages between 11:41 and 12:55; `geoclue-2.0` was auto-installed, and the earliest state backup confirms `Auto-Installed: 1`. | [evidence/followup/raw/gaps/](evidence/followup/raw/gaps/) |
| Root-only `/proc/4036/maps`, `environ`, `exe`; local polkit rules | **PARTIAL.** Still root-only; readable substitutes cover process status, cgroup, unit environment, package-verified libraries, and the packaged polkit rule. Local polkit overrides cannot be enumerated without root. | [evidence/followup/gaps-install.md](evidence/followup/gaps-install.md) §2 |
| Historical queries and stored location state | **PARTIAL.** `~/.local/share/qtposition-geoclue2` is a 41-byte `QGeoPositionInfo`: 2026-06-27 03:42:12 local, `55.6325, 13.0714`, altitude NaN. It matches the one System Settings Night Light session and the rounded `LatitudeAuto=55.63`/`LongitudeAuto=13.07` values in `kwinrc`, proving one historical geolocation result reached KDE. It does not prove a BeaconDB HTTP request or the pre-Dec-26 query count; that remains **OPEN**. | [evidence/followup/gaps-install.md](evidence/followup/gaps-install.md) §3, [evidence/followup/raw/gaps/](evidence/followup/raw/gaps/) |
| KDE thresholds and issue #218 applicability | **CLOSED.** KDE sends `TimeThreshold=0`, `DistanceThreshold=0`, accuracy 0 (clamped to COUNTRY 1), so KDE does not trigger #218. A controlled 300 s / 10,000 m client reproduced the below-threshold broadcast on 2.7.2-2 without `LocationUpdated`; coordinate payload not shown because the fixes had identical IPF coordinates. | [evidence/followup/gaps-218.md](evidence/followup/gaps-218.md) §2-3, [evidence/followup/raw/g218/](evidence/followup/raw/g218/) |
| Historical AP list and missing signal values | **PARTIAL.** Added the recovered BSS table [evidence/followup/bss-recovered.tsv](evidence/followup/bss-recovered.tsv): 160 rows, 131 candidates, 29 empty-SSID, 19 missing signals. The table publishes the observed SSIDs and BSSIDs. TLS plaintext, `Age`, `Frequency`, and 19 signals remain unrecoverable; raw trace SHA256 is `95cf2a62...`. | [evidence/followup/bss-recovered.tsv](evidence/followup/bss-recovered.tsv), [evidence/followup/raw/gaps/](evidence/followup/raw/gaps/) |
| Network-side DHCP/DNS/router logs | **OPEN WITH REASON.** `/var/lib/NetworkManager` and connection files are root-only; only the current lease (IP `10.253.16.246/20`, gateway `10.253.31.250`, DNS `10.253.254.1`, domain `tirol-kliniken`, lease expiry 15:05:27) and journal lease events exist locally. Resolver and hospital logs are remote. | [evidence/followup/raw/gaps/network-side.txt](evidence/followup/raw/gaps/network-side.txt) |
| Microphone freeze cause | **LARGELY CLOSED (strong inferred match).** A 12 h 23 min same-boot s2idle suspend (20:49:18 to 09:12:43) preceded the frozen negative-full-scale DMIC; it matches the public ACP63 PDM freeze/rail report. Kernel 7.3.8 regression is unlikely; driver suspend/resume code is the same as 7.3.4. Confirmation by full reboot remains. | [evidence/followup/gaps-microphone.md](evidence/followup/gaps-microphone.md) |
| Who muted the microphone at 13:32:24 | **PARTIAL.** Time pinned to the WirePlumber `default-routes` write; actor unlogged. Local user/Plasma/F4-key/CLI most likely; no background process implicated. | [evidence/followup/gaps-microphone.md](evidence/followup/gaps-microphone.md) §4 |
| Live state / residual GAPs | **CLOSED for current state.** At 15:05 on 27 December: GeoClue active PID 4036, demo agent hidden/stopped, microphone still `0.69 [MUTED]`, no new location activity. Root process maps/environ, historical query count, TLS plaintext, 19 signals, Age/Frequency, router/DNS logs, and post-reboot mic confirmation remain open. | [evidence/followup/raw/gaps/live-status.txt](evidence/followup/raw/gaps/live-status.txt) |

## Check whether your computer is affected

The scripts run without root for the basics and do not modify configuration. They are written for Debian and Ubuntu-like systemd systems.

```sh
git clone https://github.com/dnouri/geoclue-ikb.at.git
cd geoclue-ikb.at
./scripts/check-geoclue.sh
```

`check-geoclue.sh` is read-only and makes no network request. It checks the package, binary, effective config including `conf.d`, service and D-Bus state, demo agent autostart/process, KDE Night Color hints, `/etc/hosts` blocking, and readable journal lines. Exit codes:

| Exit code | Meaning |
| --- | --- |
| `0` | GeoClue/BeaconDB risk not found |
| `1` | GeoClue is installed and configured for BeaconDB lookups (potentially affected) |
| `2` | Usage or unexpected error |

The check proves configuration and potential, not that a past request was sent. GeoClue does not keep that history by default.

Optional active probe, which **sends a real GeoClue request** and may send nearby Wi-Fi data to the configured service:

```sh
./scripts/probe-geoclue.sh
./scripts/probe-geoclue.sh --yes
```

It uses `python3` and Python Gio (`python3-gi`), requests accuracy 6 as `geoclue-demo-agent`, waits up to 40 seconds for `LocationUpdated`, prints the location properties, and calls `Stop`/`DeleteClient` even on failure. GeoClue 2.7.2 waits for an authorization agent before `CreateClient` returns, so if no `/usr/libexec/geoclue-2.0/demos/agent` process is running the script starts one temporarily and stops it afterward; pass `--no-agent` to leave the agent alone. Run it on a machine whose location service you are prepared to ask. If the result says `ipf fallback` and 25 km, you have reproduced the hospital's shrug.

Collect local evidence for a report or a case:

```sh
./scripts/collect-geoclue-evidence.sh --yes /path/to/output-base
```

It writes a timestamped directory with package state, binary hashes, config copies, effective settings, service state, DNS, socket snapshot, readable journal excerpts, and a `manifest.sha256`. Its output can contain host names, user paths, SSIDs, MACs, private IPs, or coordinates; sanitize before publishing.

Manual quick checks, if you prefer not to clone:

```sh
dpkg-query -W geoclue-2.0 2>&1
grep -nE '^\[|^[[:space:]]*(enable|submit-data|url|submission-nick)=' /etc/geoclue/geoclue.conf
grep -RIn 'beacondb' /usr/libexec/geoclue /etc/geoclue 2>/dev/null
systemctl status geoclue.service --no-pager
```

---

## How to stop BeaconDB lookups

`submit-data=false` does not stop lookups. Hiding the demo agent does not stop GeoClue. Blocking the name hides the symptom; the scan still happens. Choose the level you want.

| Measure | What it does | Limit |
| --- | --- | --- |
| `[wifi] enable=false` **and** `[static-source] enable=true` with a valid `/etc/geolocation` | Stops GeoClue's Wi-Fi scan and its BeaconDB web query; returns your chosen fixed location | Requires root edit and service restart; the fixed point is a lie you choose, which is often better than a 25 km guess |
| `[wifi] enable=false`, `[static-source] enable=false` | **Still queries BeaconDB** with an empty/GeoIP request | A config trap: the locator creates a city-accuracy web source for IP fallback |
| Hide or stop the demo agent | Removes the authorization helper and notification prompt | GeoClue 2.7.2 can leave `CreateClient` waiting when no user agent is registered; starting the agent again unblocks it. It can still query BeaconDB; the demo agent was never the requester |
| Turn off KDE Night Light automatic location | Stops the observed desktop requester | Other apps can still ask GeoClue |
| Override `[wifi] url=https://...` | Redirects the lookup to another endpoint | Still egresses; scanning remains |
| `/etc/hosts`, DNS, router, or firewall block of `api.beacondb.net` | Fails or hides the request | No lookup reaches BeaconDB, but GeoClue still scans and tries; IPs change; other apps are unaffected |
| Disable the Night Light module or session integration | Fewer desktop requests | Not a service-level guarantee |
| `systemctl mask --now geoclue.service` or purge `geoclue-2.0` | Strongest stop for the GeoClue path | Clients lose GeoClue; browsers and other apps can use their own location services |

An example that stops GeoClue's Wi-Fi lookup and supplies a fixed location. It changes system config; read it before running it. Choose your own four numbers; the example values are placeholders.

```sh
sudo install -d /etc/geoclue/conf.d
sudo tee /etc/geoclue/conf.d/99-no-beacondb.conf >/dev/null <<'EOF'
[static-source]
enable=true
[wifi]
enable=false
[3g]
enable=false
[cdma]
enable=false
[modem-gps]
enable=false
[network-nmea]
enable=false
EOF

# /etc/geolocation: latitude, longitude, altitude in metres, accuracy in metres.
printf '%s\n' '<lat>' '<lon>' '0' '1000' | sudo tee /etc/geolocation >/dev/null
sudo chown geoclue:geoclue /etc/geolocation
sudo chmod 600 /etc/geolocation
sudo systemctl restart geoclue.service
```

This machine only had the demo agent hidden and stopped. Its GeoClue config and service were left alone, so it remains able to query BeaconDB. That was a deliberate minimal change, not a claim that the hole is closed.

Verify after any change:

```sh
systemctl status geoclue.service --no-pager
grep -vE '^\s*(#|$)' /etc/geoclue/geoclue.conf /etc/geoclue/conf.d/*.conf 2>&1
pgrep -af '/usr/libexec/geoclue-2.0/demos/agent' || echo 'demo agent not running'
ss -tnp | grep -E 'geoclue|:443' || true
```

If a client still gets a location, ask which source answered. A static source should not phone BeaconDB. A hidden demo agent proves only that the clerk went home.

---

## White-hat evidence and a possible case

This is a technical evidence record, not legal advice. It separates what the machine proves from what needs the server, the router, or the hospital network.

| Artifact | What it proves | Limits |
| --- | --- | --- |
| `/etc/geoclue/geoclue.conf` and package version | The installed policy: Wi-Fi source enabled, BeaconDB compiled default, no local `url=`, `submit-data=false` | Policy gives potential, not that a lookup ran |
| system journal (`journalctl -u geoclue.service`) | Service activation time and requester (`kded6`, systemsettings), start/stop, unit state | Does not log HTTPS requests, APs, or coordinates at default level; rotates or gets vacuumed |
| D-Bus (`org.freedesktop.GeoClue2`, `wpa_supplicant1`) | Client `Start`/`Stop`/`DeleteClient`, passive scan call, BSS properties, `LocationUpdated` and coordinates | Volatile; raw bus exposes SSIDs/BSSIDs; live capture must be done before the event or reproduced |
| Network syscall trace (`strace -f -e trace=network`) | Exact timing, DNS query and answer, destination IP/port, TLS record sizes, byte counts, D-Bus scans, socket lifetime | Needs root/ptrace; TLS body is opaque; `-s 200` truncated some fields; only one window |
| Packet capture (`tcpdump` or similar) | Independent wire-level timing, DNS, TLS SNI/ALPN/certificate, TCP behavior | No pcap was saved in this case; passive capture cannot read TLS body without keys |
| GeoClue D-Bus `Location` result | What the application received: coordinates, accuracy, description, timestamp | Does not prove BeaconDB used the Wi-Fi list; `ipf` fallback is explicit |
| wpa_supplicant BSS cache | Nearby access points at scan time | In-memory and overwritten; not logged by default; raw SSIDs/BSSIDs are personal |
| Router/DHCP/DNS/AP logs | Source IP/NAT, lease/MAC/time mapping, resolver query logs, association records | Outside the laptop; retention unknown; not captured here |
| Local binary and Debian source package | Exact code path, endpoint, JSON schema, filters, SSID patch, cache behavior | Package upgrades can change behavior; record version and hash |

Strongest sequence for a case:

1. **Freeze time and identity.** Record UTC and local time, timezone, NTP state, kernel, package version, binary hash, config hash, and who ran each command. Use `sha256sum`.
2. **Preserve raw state before it rotates.** Copy `/var/log/journal` to write-protected media before any vacuum, then hash it. Copy `/etc/geoclue`, `/etc/geolocation` if present, `/etc/resolv.conf`, DHCP leases, and the current systemd unit and status. Keep originals read-only.
3. **Capture the live ephemeral state.** Snapshot `ip addr`, route, `ss -tn`, BSS cache (`wpa_cli scan_results` or `iw scan dump`), and the running process command line and environment. The BSS table changes with every scan.
4. **Reproduce with a controlled request.** Run `probe-geoclue.sh` while tracing GeoClue or capturing packets. Keep the old trace and the new trace separate; record that the probe itself sent data. If you need plaintext proof of payload fields, use a controlled endpoint via `[wifi] url=` or server-side cooperation; TLS hides the body from a passive observer.
5. **Obtain outside records promptly.** BeaconDB's published privacy notice says it keeps nginx-style HTTP logs (IP, date/time, URL, user agent) for 28 days and does not record geolocate body identifiers such as MACs. That is a published policy, not an audited fact here. Ask the resolver, router, or hospital network for logs while DHCP leases and resolver caches still exist.
6. **Write a custody log.** Who captured what, when in UTC, with which command, on which machine, how it was transferred, and the hash. For a legal proceeding, keep original media and a working copy; do not publish raw SSIDs/BSSIDs or exact home AP data by accident.

What the laptop alone **cannot** prove:

- The exact plaintext JSON, exact headers, certificate chain details, and exact server response body. TLS 1.3 encrypted them; record sizes plus source code plus the D-Bus result are strong inference, not decryption.
- That BeaconDB used the Wi-Fi observations rather than its IP fallback. The `ipf` label says fallback.
- How many requests happened on earlier days, whether every login produced one, or what was sent before 26 December 2026. No request log or packet capture survives.
- What BeaconDB stored, retained, linked, or shared. Its policy is external to this evidence.
- Whether any other device was co-located, or whether two devices' access point sets were correlated. No cross-device capture exists.
- What the hospital network logged or retained. The laptop sees its own traffic; the network is a separate witness.

Clock warning: the audit host used CET (UTC+1). The D-Bus timestamp is Unix epoch UTC. Correlate in UTC and record timezone; an hour of confusion is a lawyer's gift.

The raw trace is larger than the public excerpt and contains all SSIDs, BSSIDs, local addresses, and D-Bus payloads. The published artifacts are in [evidence/](evidence/), and selected raw artifacts intentionally expose local identifiers. Ask at [geoclue@ikb.at](mailto:geoclue@ikb.at) for the evidence details you need; do not publish your own raw scan without sanitizing it.

---

## Limits and gaps

- **Historical frequency:** unknown before 26 December 2026. The journal shows 22 `kded6` activations and two `InUse=true` windows; the decoded Qt state proves one historical location result on 2026-06-27, but not a BeaconDB request or query count. No network/DNS logs survive. This remains **OPEN**.
- **Exact payload:** TLS encrypted. Schema and approximate size are verified from source/binary and record lengths; exact bytes are not decrypted.
- **Exact AP list:** about 131 entries inferred; the recovered BSS table with its observed SSIDs and BSSIDs is published in `bss-recovered.tsv` (160 rows, 131 candidates, 112 signals, 19 signals missing, 29 empty-SSID rows); all `Age`/`Frequency` values were truncated by the trace.
- **IP fallback:** the 25 km answer is an IP fallback; Wi-Fi positioning was not demonstrated. The exact BeaconDB response JSON was not read from the capture; an independent request returned the same shape.
- **Demo agent role:** it is an authorization agent, not the requester. Hiding it stopped the helper, not GeoClue. With no agent registered, `CreateClient` stalled in the 27 December test until a demo agent was started. Next-login authorization was not tested.
- **Logger visibility:** default GeoClue logging records no per-query line. Debug logging would record SSIDs/BSSIDs and was not enabled for the trap.
- **Hospital network:** its DNS, DHCP, NAT, controller, and request logs are outside this evidence. No claim is made about what the hospital retained.
- **Package integrity:** verified byte-for-byte against the signed Debian `.deb`; source rebuild not performed; `/proc/4036/maps`, `/proc/4036/environ`, `/proc/4036/exe`, and local polkit rules unreadable without root. Memory-only tampering is not ruled out.
- **Microphone:** default source muted at capture; who muted it and changed volume from 0.90 to 0.69 is unlogged. The DMIC freeze strongly matches the known ACP63 PDM s2idle suspend latch after a 12 h 23 min suspend; kernel 7.3.8 is not an evidenced cause. A full reboot and immediate retest is still required to confirm recovery. State remains muted at 0.69.
- **Trojan hunt:** no sudo, so root process maps, environ, and fds were mostly unreadable; trap windows were ~1 minute each with 0.4-1 s sampling. No tcpdump or eBPF capture; no packet capture was made in the follow-up traps.
- **CVEs:** checked against Debian tracker, NVD, CVE.org, and changelogs on 2026-12-27; no previously assigned GeoClue CVE was found. Public sources were rechecked on 2026-12-28 and still had no assigned CVE ID. Issue #218 reproduced on Debian 2.7.2-2 for a non-zero threshold client; KDE's real client uses zero thresholds. A CVE request was submitted on 2026-12-28 with tracking number `CAN-2026-2060298`; CVE ID pending review. See `CVE.md`.
- **Host privacy:** the public report and selected raw artifacts intentionally expose the hospital, city, connected SSID, observed coordinates, host name `redhotcar`, machine user name `daniel`, local paths, private LAN addresses and the DNS suffix `tirol-kliniken`, the observed SSIDs and BSSIDs in `evidence/followup/bss-recovered.tsv`, and a past `NOPASSWD: ALL` rule in `evidence/followup/raw/microphone/evidence_latest.txt`. Only secrets, passwords, and personal accounts other than the requester email `daniel.nouri@gmail.com` are not published. The CVE record and blog post include Daniel Nouri as requested, and the GitHub account `dnouri` and contact `geoclue@ikb.at` are the public identity and contact.

---

## References

- GeoClue upstream: <https://gitlab.freedesktop.org/geoclue/geoclue/>
- Debian source package 2.7.2-2: <https://sources.debian.org/src/geoclue-2.0/2.7.2-2/>
- Debian package page: <https://packages.debian.org/trixie/geoclue-2.0>
- Debian package tracker: <https://tracker.debian.org/pkg/geoclue-2.0>
- Debian packaging repository: <https://salsa.debian.org/freedesktop-team/geoclue-2.0>
- BeaconDB: <https://beacondb.net/>
- BeaconDB privacy notice (published policy, not audited here): <https://beacondb.net/privacy/>
- BeaconDB source: <https://codeberg.org/beacondb/beacondb>
- Ichnaea/MLS-compatible geolocate API reference: <https://ichnaea.readthedocs.io/en/latest/api/geolocate.html>
- Local installed documentation: `man 5 geoclue`, `/usr/share/doc/geoclue-2.0/README.Debian`, `/etc/geoclue/geoclue.conf`
- Sanitized evidence and byte accounting: [evidence/transmission.json](evidence/transmission.json), [evidence/byte-accounting.tsv](evidence/byte-accounting.tsv), [evidence/sanitized-network-excerpt.txt](evidence/sanitized-network-excerpt.txt)
- Follow-up reports and raw artifacts: [evidence/followup/](evidence/followup/), [evidence/followup/summary.json](evidence/followup/summary.json), [evidence/followup/cves.tsv](evidence/followup/cves.tsv)
- Gap-closure notes and added artifacts: [evidence/followup/gaps-install.md](evidence/followup/gaps-install.md), [evidence/followup/gaps-218.md](evidence/followup/gaps-218.md), [evidence/followup/gaps-microphone.md](evidence/followup/gaps-microphone.md), [evidence/followup/bss-recovered.tsv](evidence/followup/bss-recovered.tsv), [CVE.md](CVE.md), [evidence/followup/cve-submission.txt](evidence/followup/cve-submission.txt), [evidence/followup/debian-bug-submission.txt](evidence/followup/debian-bug-submission.txt)

## Technical assistance

Write to [geoclue@ikb.at](mailto:geoclue@ikb.at). Include your Debian or Ubuntu version, the output of `./scripts/check-geoclue.sh`, and whether you can run a controlled probe. Keep passwords, private keys, exact home addresses, and unsanitized SSID lists out of the first message. The repository lives at [github.com/dnouri/geoclue-ikb.at](https://github.com/dnouri/geoclue-ikb.at).

Free software lets you read the program. It does not make the network keep your secrets. A 25 km answer is still an answer, and the receipt is in the packet sizes.
