# Gap-closure wave B  -  KDE thresholds and GeoClue issue #218

**Date:** 2026-12-27/28 (read-only probe; completed 2026-12-28 09:21 CET)
**Scope:** `geoclue-2.0` 2.7.2-2, `libqt6positioning6-plugins` 6.8.2-3, `plasma-workspace` 4:6.3.6-2 on Debian 13.
**Raw artifacts:** `/home/daniel/tmp/geoclue-case3/g218/`
**Labels:** `VERIFIED` = direct observation in this run or exact source/binary; `INFERRED` = supported by correlated evidence; `GAP` = not established.

| Gap | Disposition | Key fact |
|---|---|---|
| Does KDE's Night Light client use non-zero `TimeThreshold`/`DistanceThreshold`? | **CLOSED  -  no, both are 0 (`VERIFIED`)** | KDE never calls `setUpdateInterval()` or `setPreferredPositioningMethods()`; Qt defaults are 0; plugin never sets `DistanceThreshold`. |
| Does issue #218 apply to KDE's client? | **CLOSED  -  no (`VERIFIED`)** | `below_threshold()` returns false whenever both thresholds are 0; KDE's client always has 0/0. |
| Can #218 be reproduced on this host? | **VERIFIED mechanism; coordinate payload is INFERRED** | A controlled client with 300 s / 10 000 m thresholds produced a below-threshold `Location` mutation and an undirected `PropertiesChanged` broadcast, with no `LocationUpdated`. Host coordinates did not change, so the observed signal carried `Timestamp`/`Heading`/`Speed`, not `Latitude`/`Longitude`. |
| Lingering `/org/freedesktop/GeoClue2/Client/1` | **NARROWED (`VERIFIED` object, `INFERRED` origin)** | Object exists with no `Location/0`; non-creator `Get` denied; `GetAll` returns empty. Consistent with Qt's login-time `GetClient`/agent-wait/lifecycle race; `kded6` never completed a location fix on that client. |
| Why 22 kded6 activations had `InUse=false` | **NARROWED (`INFERRED`)** | `kded6`'s Qt source creates `GetClient` (activating GeoClue) then is torn down/unloaded before agent appears or before an active location request completes; client remains Active=false, `InUse=false`. Historical query frequency remains `GAP`. |
| Issue #232 cache/VPN pattern | **Consistent, not separately tested (`INFERRED`)** | 48 h BSS-keyed cache with 10 dBm signal window; both stored and probe results are IPF fallbacks and differ in city (`55.6325/13.0714` vs `57.3624/12.0884`). No VPN toggle test was performed. |

---

## 1. Lingering Client/1 over system D-Bus

Exact commands and output saved in `dbus-lingering.txt`. Reproduced 2026-12-27 14:22 CET:

```sh
busctl --system tree org.freedesktop.GeoClue2
busctl --system tree --list org.freedesktop.GeoClue2
busctl --system introspect org.freedesktop.GeoClue2 /org/freedesktop/GeoClue2/Client/1
busctl --system call org.freedesktop.GeoClue2 /org/freedesktop/GeoClue2/Client/1 \
  org.freedesktop.DBus.Properties GetAll s org.freedesktop.GeoClue2.Client
for p in DesktopId RequestedAccuracyLevel DistanceThreshold TimeThreshold Active Location; do
  busctl --system get-property org.freedesktop.GeoClue2 \
    /org/freedesktop/GeoClue2/Client/1 org.freedesktop.GeoClue2.Client "$p"
done
busctl --system call org.freedesktop.GeoClue2 /org/freedesktop/GeoClue2/Client/1/Location/0 \
  org.freedesktop.DBus.Properties GetAll s org.freedesktop.GeoClue2.Location
```

**Results (`VERIFIED`):**

- Tree/list: exactly `/org/freedesktop/GeoClue2/Manager`, `/Client`, `/Client/1`. No `/Client/1/Location/0`.
- `Manager.GetAll`: `InUse=false`, `AvailableAccuracyLevel=6`.
- `Client/1` introspects normally, but **every** `Properties.Get` on `Client/1` fails:
  `Failed to get property <name> on interface org.freedesktop.GeoClue2.Client: Access denied`
  (for `DesktopId`, `RequestedAccuracyLevel`, `DistanceThreshold`, `TimeThreshold`, `Active`, `Location`).
  Note the asymmetry: `Properties.GetAll` on `Client/1` returns **empty `a{sv} 0`** with no error, while individual `Get` calls return `Access denied`.
- `/Client/1/Location/0`:
  - `Introspect`/`GetAll`: `Call failed: Object does not exist at path "/org/freedesktop/GeoClue2/Client/1/Location/0"`.
  - Every `Location` property `Get`: `Access denied` for the interface was not reached; same `Object does not exist at path …`.
- `Manager.GetClient` call from an unprivileged, non-agent peer: `Call failed: Connection timed out` (25 s bus timeout). Source explains this: with no agent registered, `GetClient` waits in `clients_waiting_agent` (`src/gclue-service-manager.c:347-365`).
- Therefore no property of the lingering client (desktop id, thresholds, active, location) is readable by uid 1000; `Client/1` is **not** evidence of a completed request, because no `Location/0` child exists and `InUse=false`.

**Why the object exists (`INFERRED`):** `kded6`'s Qt GeoClue plugin called `Manager.GetClient` (`reuse_client=TRUE`) at login. GeoClue queued the reply waiting for the demo agent. The `kded6` source object was torn down before the agent registered (see §4); the `kded6` bus name remained alive, so GeoClue created `/Client/1` for that peer, but the Qt pending watcher was gone. No `Start()` completed, so `Active=false` and no `Location/0` exists. `InUse` is false because `sync_in_use_property()` only sets it for Active clients that are not configured system components (`src/gclue-service-manager.c:121-146`), and `kded6` is not in `/etc/geoclue/geoclue.conf`.

---

## 2. Qt6 Positioning GeoClue plugin and KDE `colorcorrectlocationupdater`

### Sources examined (`VERIFIED`)

- Debian source `qt6-positioning` 6.8.2-3 (`apt-get source --download-only qt6-positioning`; no Debian patches) and upstream `v6.8.2`:
  - `/home/daniel/tmp/geoclue-case3/g218/qt-geoclue2.cpp` (copied from `https://raw.githubusercontent.com/qt/qtpositioning/v6.8.2/src/plugins/position/geoclue2/qgeopositioninfosource_geoclue2.cpp`)
  - Qt base defaults in `src/positioning/qgeopositioninfosource.cpp` (extracted in `qt-src/`).
- Debian source `plasma-workspace` 4:6.3.6-2 via `sources.debian.org`:
  - `libcolorcorrect/kded/locationupdater.cpp` (`kde-locationupdater.cpp`)
  - `libcolorcorrect/compositorcoloradaptor.cpp` (`kde-compositorcoloradaptor.cpp`)
- KWin `v6.3.6` `src/plugins/nightlight/nightlightmanager.cpp` and `nightlightsettings.kcfg` (downloaded; `/tmp/nightlightmanager.cpp`).
- Installed binaries: `colorcorrectlocationupdater.so` import table has only `QGeoPositionInfoSource::createDefaultSource`, `positionUpdated`, `staticMetaObject`, `QGeoPositionInfo`/`QGeoCoordinate` accessors; it **does not import** `setUpdateInterval`, `setPreferredPositioningMethods`, `startUpdates`, or `stopUpdates` from Qt. (It calls virtual `startUpdates()` through the vtable.)

### What KDE does

`LocationUpdater::resetLocator()` (`kde-locationupdater.cpp:29-60`) checks only:

```cpp
const bool enabled = group.readEntry("Active", false);
const QString mode = group.readEntry("Mode", "Automatic");
if (m_adaptor->running() && enabled && mode == "Automatic") {
    m_positionSource = QGeoPositionInfoSource::createDefaultSource(this);
    ... lastKnownPosition() -> sendAutoLocationUpdate(...)
    ... connect(positionUpdated)
    m_positionSource->startUpdates();
} else { delete m_positionSource; disableSelf(); log("Geolocator stopped"); }
```

No call to `setUpdateInterval()`, `setPreferredPositioningMethods()`, `requestUpdate()`, or any threshold setter.

### Resulting GeoClue client parameters (`VERIFIED` from source)

`QGeoPositionInfoSource` initializes `updateInterval=0` and `preferredPositioningMethods=NoPositioningMethods` (`qgeopositioninfosource.cpp:410-417`). The GeoClue plugin's `configureClient()` (`qt-geoclue2.cpp:315-351`) does:

| Property | Value sent by KDE/Qt | Reason |
|---|---|---|
| `DesktopId` | `QCoreApplication::applicationName()` (`kded6`) | `qt-geoclue2.cpp:320-328, 418-425` |
| `TimeThreshold` | **0** | `updateInterval()` = 0 ms; `qMax(0,0)/1000 = 0` (`qt-geoclue2.cpp:330-332`) |
| `DistanceThreshold` | **0** (server default; never set by plugin) | No `setDistanceThreshold` call in `qt-geoclue2.cpp`; property default is 0 |
| `RequestedAccuracyLevel` | **0 (`NONE`)** sent | `preferredPositioningMethods()` = `NoPositioningMethods` falls into `default` (`qt-geoclue2.cpp:334-347`) |
| Effective accuracy | **`COUNTRY` = 1** after server clamp | `ensure_valid_accuracy_level()` clamps to `[COUNTRY=1, max]` (`gclue-service-client.c:278-287`, called at `:462`) |
| Update interval | **0 ms / no periodic cadence**; `startUpdates()` starts one client and returns; plugin reads one `LocationUpdated` and calls `stopClient()` | `qt-geoclue2.cpp:125-144, 362-416` |

Consequences:

1. **KDE's Night Light client uses `TimeThreshold=0` and `DistanceThreshold=0`.** In `gclue-service-client.c:131-132` and `:158-159`, each threshold check returns `FALSE` immediately when its threshold is 0; `below_threshold()` (`:179-185`) is therefore always false. The `g_object_set()` path at `:212-217` is unreachable for KDE's client. **#218 cannot apply to `kded6`'s Night Light client.** (`VERIFIED`)
2. KDE asks for accuracy 0 (`NONE`), clamped to `COUNTRY` (1), not STREET/EXACT. This is consistent with the observed `ipf fallback (from WiFi data)` result rather than a fine AP fix. (`VERIFIED` source; `INFERRED` mapping to observed fallback.)
3. #218 applies only to clients that set a non-zero threshold: `libgeoclue` clients using `TimeThreshold`/`DistanceThreshold`, `where-am-i -t 300 -i 300 -a 8`, or Qt Positioning apps that call `setUpdateInterval(≥1000)`. KDE's Night Light plugin is not one. (`VERIFIED`)

### KDE/Qt client lifecycle (why no Stop/Delete)

When KDE calls `startUpdates()`, the plugin sets `m_running=true`, calls `startClient()`, and emits any restored `lastKnownPosition()` (`qt-geoclue2.cpp:125-144`). `createClient()` calls `Manager.GetClient()` asynchronously and on reply configures then calls `Start()` (`:211-250`, `:253-289`). On `LocationUpdated`, `handleNewLocation()` reads the location and calls `stopClient()` (`:362-416`), but `stopClient()` returns early while `m_running` is true (`:291-295`); KDE never calls `stopUpdates()`. Deleting the source (`~QGeoPositionInfoSourceGeoclue2`) only saves `m_lastPosition`; it does not call `Stop()` or `Manager.DeleteClient` (`:68-71`). This explains both the persistent client object and why `Location` can be absent when the source is destroyed before the async `GetClient` reply.

---

## 3. Controlled reproduction of issue #218

Scripts: `g218_probe.py` (client), `g218_observer.py` (unrelated peer). Logs: `probe-client.log`, `observer.log`, `probe-state-before/after.txt`, `demo-agent.log`.

Setup:

- Temporary demo agent `/usr/libexec/geoclue-2.0/demos/agent` run in background with session env, stopped/reaped afterwards.
- Observer process unique bus name `:1.1584` subscribed to `PropertiesChanged` from `org.freedesktop.GeoClue2` (same pattern as issue #218).
- Client process unique bus name `:1.1585`; `CreateClient` → `/org/freedesktop/GeoClue2/Client/6`.
- Properties set: `DesktopId=geoclue-demo-agent`, `RequestedAccuracyLevel=6`, `DistanceThreshold=10000` m, `TimeThreshold=300` s.

Run (2026-12-28 09:20:33-09:21:01 CET):

1. **Start #1** at 09:20:33. `LocationUpdated` at 09:20:39: old `/`, new `/org/freedesktop/GeoClue2/Client/6/Location/0`.
   Location props: `Latitude=57.3624`, `Longitude=12.0884`, `Accuracy=25000.0`, `Description='ipf fallback (from WiFi data)'`, `Timestamp=(1798446039, 0)`.
2. **Stop #1** at 09:20:39; client props show `Active=False`, but `Location` still points to `/Client/6/Location/0` (GeoClue keeps `priv->location` and `priv->signaled_location` across Stop).
3. **Start #2** at 09:20:40 with same thresholds. **No `LocationUpdated` was emitted** (`loc_events_delta=0`).
   At 09:20:46 the old Location object's `Timestamp` changed from `1798446039` to `1798446046` (same coordinates), observed by polling the creator and by the unrelated peer:
   ```
   :1.89 path=/org/freedesktop/GeoClue2/Client/6/Location/0
   iface=org.freedesktop.DBus.Properties member=PropertiesChanged
   payload=('org.freedesktop.GeoClue2.Location',
            {'Timestamp': <(uint64 1798446046, uint64 0)>, 'Heading': <-1.0>, 'Speed': <0.0>},
            @as [])
   ```
   This is exactly the `g_object_set(priv->location, "location", new_location, NULL)` path in `gclue-service-client.c:212-217`; `gclue-service-location.c:151-171` copies latitude/longitude/accuracy/description/speed/heading/timestamp onto the existing Location object.
4. **Stop #2** and **`DeleteClient`** succeeded; after cleanup the tree contains only the original `/Client/1`; no demo-agent, observer, or client processes remain.

**What this proves (`VERIFIED`):** With non-zero thresholds on 2.7.2-2, a below-threshold location update mutates the existing `Location` object and broadcasts an undirected `PropertiesChanged` signal to an unrelated system-bus peer, with no `LocationUpdated`. The client's thresholds (10 000 m / 300 s) were respected: the new fix was within both thresholds, so GeoClue took the below-threshold branch.

**Caveat  -  coordinates in the signal (`VERIFIED`/`INFERRED`):** In this run the new fix had the **same** latitude/longitude (`ipf fallback` is static per public IP), and the generated D-Bus property setters only emit changed properties, so the broadcast contained `Timestamp`, `Heading`, and `Speed`, **not** `Latitude`/`Longitude`. The code unconditionally writes latitude and longitude (`gclue-service-location.c:151-154`); when a below-threshold fix differs in coordinates, those properties change and are included in the same broadcast (`INFERRED`; upstream issue #218 reports a constant coordinate stream on a warmed GPS client). No coordinate-differing test was possible without changing network/VPN state.

**CVE dossier recommendation:** Cite the controlled reproduction as **VERIFIED for the below-threshold broadcast mechanism on 2.7.2-2**, with the explicit note that this host's identical IPF coordinates meant the captured payload carried timestamp/heading/speed rather than lat/lon. Do **not** claim this host's payload exposed coordinates; cite `gclue-service-location.c` and upstream #218 for the coordinate case. Do **not** cite KDE as a triggering client.

Cleanup commands used: `kill` observer and demo agent (with `kill -9` fallback), `Stop` + `DeleteClient` on `/Client/6`; verified `busctl --system tree --list org.freedesktop.GeoClue2` returns only `/Client/1` and `ps` shows no probe/demo-agent process.

---

## 4. `kded6`, Night Light activity, and `Geolocator stopped`

No configuration was changed. Observed state (`VERIFIED`):

- `~/.config/kwinrc` `[NightColor]`: `Active=true`, no `Mode` key, `DayTemperature=6000`, `NightTemperature=2800`, `LatitudeAuto=55.63`, `LongitudeAuto=13.07`, `LatitudeFixed=55.76`, `LongitudeFixed=13.31`. Schema default for `Mode` is `Automatic` (`/usr/share/config.kcfg/nightlightsettings.kcfg:11-19`), so the condition `enabled && mode=="Automatic"` is true. Coordinates match the decoded stored fix `2026-06-27 03:42:12`, `55.6325/13.0714` (see `research/gaps-install.md` §3); KWin's `autoLocationUpdate()` ignores deviations `<2° lat` and `<1° lon` from stored `LatitudeAuto`/`LongitudeAuto` (`nightlightmanager.cpp:588-610`), so the login-time restored fix does not rewrite kwinrc.
- `~/.local/share/qtposition-geoclue2` (41 bytes, birth/mtime `2026-12-26 18:14:47.941`) holds the restored June 27 position; its mtime is the save by `~QGeoPositionInfoSourceGeoclue2()` when the source was destroyed at login. It was not modified by this probe.
- Journal at login (`journal_full.txt` around line 5060108/5060240): `kded6` logs `org.kde.colorcorrectlocationupdater: Geolocator stopped` in the same second as system D-Bus activation of `org.freedesktop.GeoClue2` requested by `kded6`; the demo agent starts one second later (`18:14:48`).
- `LocationUpdater` logs `Geolocator stopped` **only** in the else branch of `resetLocator()`, when `m_adaptor->running() && enabled && mode=="Automatic"` is false; it also deletes `m_positionSource` and calls `disableSelf()` to unload itself (`kde-locationupdater.cpp:52-70`). `m_adaptor->running()` is the KWin `org.kde.KWin.NightLight` D-Bus `running` property (`kde-compositorcoloradaptor.cpp:91-116`), read asynchronously. At login the module is created before/while that property settles; `resetLocator()` is connected to both `runningChanged` and `kwinrc` config changes (`kde-locationupdater.cpp:23-26`).

**Explanation of the lingering Client/1 and `InUse=false` (`INFERRED`):**

1. `resetLocator()` briefly enters the true branch, creates the Qt GeoClue source, calls `startUpdates()`, and Qt sends `Manager.GetClient` (activating `geoclue.service`). Its restored `lastKnownPosition` is sent to KWin; KWin's tolerance check ignores it.
2. `resetLocator()` then runs its else branch (running false or a config event) within the same second: deletes the source (saving the restored position), logs `Geolocator stopped`, and unloads the KDED module.
3. GeoClue's `Manager.GetClient` is waiting for an agent (`gclue-service-manager.c:347-365`); the demo agent registers at `18:14:48`, so GeoClue creates `/Client/1` for the still-alive `kded6` bus peer. But the Qt pending-call watcher/source is already destroyed, so `configureClient()`/`Start()` never complete. Client/1 stays `Active=false` with `Location=/` and no `Location/0`; `InUse=false`.
4. The 22 historical `kded6` activations therefore need not represent 22 completed queries or even 22 started scans: each is consistent with a `GetClient` call from a short-lived `LocationUpdater` instance, often followed by module unload. The June 27 stored fix (from the one `systemsettings` KCM session where the demo agent logged `in use`/`not in use`) proves at least one historical location result reached the KDE path, but **historical BeaconDB query frequency remains a `GAP`**.

Limitation: no login/logout or config toggle was performed, so the race above was not replayed live; it is reconstructed from source, the login journal ordering, the decoded state file, and the live Client/1 shape. `kwinrc` mtime `2026-12-27 22:14:22` predates this probe (values unchanged); `qtposition-geoclue2` mtime remains `2026-12-26 18:14:47`.

---

## 5. Cache / issue #232 (brief)

- `gclue-wifi.c:47-57`: in-memory cache entries expire after 48 h; BSS cache key is the sorted BSS list, with a 10 dBm signal match window; cache hit duplicates a fresh-timestamp location (`:1418-1443`).
- Our two requests each took ~6 s and returned the same `ipf fallback (from WiFi data)` at `57.3624/12.0884`, while the stored June 27 fix was `55.6325/13.0714` (also an IP/BeaconDB-derived fallback per state file). Both are Sweden-area IPF coordinates despite the same Wi-Fi environment, consistent with #232's VPN/IP-keyed cache flapping pattern (`INFERRED`; VPN state was not toggled in this probe).
- For KDE's thresholds-0 client, a cached/IPF result cannot trigger #218, but can still hand KWin a stale or VPN-derived coarse coordinate whenever the fix differs from `LatitudeAuto`/`LongitudeAuto` by more than KWin's tolerance (`2°/1°`). No extra #232 test was run.

---

## 6. Bottom line

- **KDE's real Night Light client does not use non-zero thresholds:** `TimeThreshold=0`, `DistanceThreshold=0`, update interval 0 ms, accuracy requested 0 clamped to COUNTRY 1. Therefore **issue #218 does not apply to KDE's client** (`VERIFIED`).
- **#218 is still a real bug in 2.7.2 for other clients:** a controlled `DistanceThreshold=10000`/`TimeThreshold=300` client reproduced the below-threshold broadcast `PropertiesChanged` path on this host (`VERIFIED`), but coordinates were unchanged in the captured payload; coordinate disclosure is established by source and upstream #218 (`INFERRED` for a differing-coordinate run).
- The lingering `Client/1` is a KDE/Qt `GetClient`/agent-wait/lifecycle artifact, not an active or completed request; `InUse=false` is expected.
- All temporary processes and probe Client/6 were removed; only the pre-existing `/Client/1` remains; no configuration or user state file was changed.
