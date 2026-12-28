# CVE record: GeoClue below-threshold location leak

Status: **archived pre-submission draft dated 2026-12-27. The request was submitted on 2026-12-28 as tracking number `CAN-2026-2060298`; the CVE ID is pending CNA-LR review.** `CAN-2026-2060298` is a request tracking number, not a CVE ID. See [CVE.md](../../../../CVE.md) and [status-2026-12-28.txt](status-2026-12-28.txt).

## Summary

GeoClue 2.0.0 through 2.8.0 updates a client's D-Bus `Location` object on
below-threshold location updates and emits a broadcast `PropertiesChanged`
signal on the system bus. Other local system-bus peers can read the updated
coordinates despite GeoClue's per-client access checks. A client must set a
non-zero `TimeThreshold` or `DistanceThreshold`. Fixed in upstream 2.8.1 by
commit `e2d5ae9a` (`service-client: Do not change Location prop on below
threshold updates`).

- **CWE:** CWE-359 Exposure of Private Personal Information to an Unauthorized Actor
- **Affected:** GeoClue 2.0.0 through 2.8.0 (`< 2.8.1`); Debian 13 trixie `geoclue-2.0` `2.7.2-2`
- **Fixed:** GeoClue 2.8.1 (2026-04-09), commit `e2d5ae9a`
- **CVSS 3.1:** `CVSS:3.1/AV:L/AC:L/PR:L/UI:N/S:U/C:H/I:N/A:N` (5.5 Medium; AC:H alternative 4.7 if the threshold requirement is treated as attacker-uncontrolled)
- **Credit:** Teemu Ikonen (original reporter); Daniel Nouri (independent verification on Debian trixie and evidence)

## Evidence and references

- Upstream issue #218, "Leaks Location data on below threshold updates":
  https://gitlab.freedesktop.org/geoclue/geoclue/-/work_items/218
- Fix commit `e2d5ae9ae5cd18d406cdf513e6a65fc09366ef23`:
  https://gitlab.freedesktop.org/geoclue/geoclue/-/commit/e2d5ae9ae5cd18d406cdf513e6a65fc09366ef23
- Vulnerable source in 2.7.2, `on_locator_location_changed()`:
  https://gitlab.freedesktop.org/geoclue/geoclue/-/blob/2.7.2/src/gclue-service-client.c#L212
- Fixed source in 2.8.1:
  https://gitlab.freedesktop.org/geoclue/geoclue/-/blob/2.8.1/src/gclue-service-client.c#L216
- Release 2.8.1 notes: https://gitlab.freedesktop.org/geoclue/geoclue/-/tags/2.8.1
- Debian Security Tracker source package page (no CVE or DSA listed):
  https://security-tracker.debian.org/tracker/source-package/geoclue-2.0
- Debian 2.7.2-2 source package:
  https://sources.debian.org/src/geoclue-2.0/2.7.2-2/
- Independent Debian trixie verification and CVE status notes:
  https://github.com/dnouri/geoclue-ikb.at/blob/main/evidence/followup/cves.md
- Machine-readable findings:
  https://github.com/dnouri/geoclue-ikb.at/blob/main/evidence/followup/cves.tsv
- Installed Debian package metadata (`2.7.2-2`):
  https://github.com/dnouri/geoclue-ikb.at/blob/main/evidence/followup/raw/integrity/deb-control.txt
- Debian patch series (`0001`-`0003`; no #218 fix):
  https://github.com/dnouri/geoclue-ikb.at/blob/main/evidence/followup/raw/integrity/patches-series.txt
- Full report: https://github.com/dnouri/geoclue-ikb.at

## Requester

Daniel Nouri <daniel.nouri@gmail.com>. No embargo; the issue is public and
the fix has been released. Public repository contact: geoclue@ikb.at.
