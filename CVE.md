# CVE record: GeoClue below-threshold location leak

Status: **CVE request submitted 2026-12-28; tracking number `CAN-2026-2060298`; CVE ID pending CNA-LR review.** `CAN-2026-2060298` is a request tracking number, not a CVE ID.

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

## Submission

- Submitted 2026-12-28 through the MITRE CNA-LR CVE Request Form (<https://mitre.github.io/mitre-cve-roles/cve-id-request/>) with a publication request and no embargo.
- Tracking number: `CAN-2026-2060298`. Portal notice: submission created; notify by email on activity; a public record may appear on cve.org after review.
- Confirmation record: [evidence/followup/cve-submission.txt](evidence/followup/cve-submission.txt).
- Status check 2026-12-28 at 10:30 CET: CVE.org, NVD, and the Debian Security Tracker still had no public GeoClue CVE record. Gmail `gmcli` access was later reauthenticated and searched on 2026-12-28. No CNA-LR message or CVE assignment appeared; only the Debian BTS acknowledgement and a Google account-sharing notice about mitre.org were present. The CVE ID remains pending. Raw excerpts: [evidence/followup/raw/cve/status-2026-12-28.txt](evidence/followup/raw/cve/status-2026-12-28.txt), [evidence/followup/raw/cve/status-2026-12-28-gmcli.txt](evidence/followup/raw/cve/status-2026-12-28-gmcli.txt).
- Debian bug [#1159473](https://bugs.debian.org/1159473) was filed on 2026-12-28. It is open with severity `important`, tags `patch, security, upstream`, and is forwarded to upstream issue #218. Submission evidence: [evidence/followup/debian-bug-submission.txt](evidence/followup/debian-bug-submission.txt). This separate Debian bug does not change the pending CVE status.
- Archived pre-submission drafts and reference template: [evidence/followup/raw/cve/README.md](evidence/followup/raw/cve/README.md). The JSON template is not a portal response and its placeholder is not a CVE ID.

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
- Independent reproduction of the below-threshold broadcast on Debian 2.7.2-2: https://github.com/dnouri/geoclue-ikb.at/blob/main/evidence/followup/gaps-218.md

## Requester

Daniel Nouri <daniel.nouri@gmail.com>. No embargo; the issue is public and
the fix has been released. Public repository contact: geoclue@ikb.at.
