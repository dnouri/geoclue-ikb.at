#!/usr/bin/env bash
# collect-geoclue-evidence.sh - read-only local evidence collector for GeoClue.
#
# Collects local configuration, package, service, network, and journal evidence
# into a new timestamped directory. Does not change system configuration.

set -u
LC_ALL=C
umask 077

usage() {
  cat <<'EOF'
Usage: collect-geoclue-evidence.sh [--yes] [OUTDIR]

Collect read-only local evidence about GeoClue and BeaconDB configuration into
a new timestamped directory named geoclue-evidence-YYYYMMDDTHHMMSSZ.

OUTDIR is an optional base directory in which the new timestamped directory is
created. The default base directory is the current directory.

Without --yes, the script asks for confirmation when stdin is a terminal and
proceeds without prompting when stdin is not a terminal. --yes skips the prompt.

Collected items:
  - manifest.txt: UTC/local timestamps, OS, package version, binary hashes,
    collected files, effective configuration summary, and privacy notes
  - package.txt: dpkg package state, conffiles, and package verification
  - binary-hashes.txt and binary-strings.txt
  - config/: copies of /etc/geoclue files, /etc/geolocation, desktop autostart
    files, and local geoclue.service drop-ins when present
  - effective-config.txt: parsed effective GeoClue settings and lookup path
  - systemd-unit.txt and systemd-status.txt
  - service.txt: D-Bus ownership, processes, and demo agent state
  - dns.txt: /etc/resolv.conf and /etc/hosts entries mentioning beacondb
  - ss-tn.txt: snapshot of ss -tn
  - journal-user.txt and journal-system.txt: excerpts when readable
  - manifest.sha256: SHA-256 checksums for all collected files

The script is read-only apart from writing into the new output directory. If
the system journal is not readable as the current user, it tries one passwordless
sudo -n journalctl command for the root-only copy. It never prompts for a
password and never waits for input. If sudo -n is unavailable or fails, the
permission limitation is recorded in journal-system.txt and manifest.txt.

Exit codes:
  0  Evidence collected, or confirmation declined
  2  Usage or collection error

Privacy note:
  Journal excerpts, configuration copies, /etc/resolv.conf, /etc/geolocation,
  and ss -tn may contain personal identifiers such as hostnames, usernames,
  local paths, Wi-Fi SSIDs, MAC addresses, private IP addresses, or exact
  coordinates. Review and sanitize before publishing.
EOF
}

assume_yes=0
base_dir=.
positional_seen=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    -y|--yes)
      assume_yes=1
      shift
      ;;
    --)
      shift
      while [ "$#" -gt 0 ]; do
        if [ "$positional_seen" -ne 0 ]; then
          printf 'error: only one OUTDIR may be given\n' >&2
          exit 2
        fi
        base_dir=$1
        positional_seen=1
        shift
      done
      ;;
    -*)
      printf 'error: unknown option: %s\n' "$1" >&2
      printf 'Try --help for usage.\n' >&2
      exit 2
      ;;
    *)
      if [ "$positional_seen" -ne 0 ]; then
        printf 'error: only one OUTDIR may be given\n' >&2
        exit 2
      fi
      base_dir=$1
      positional_seen=1
      shift
      ;;
  esac
done

for tool in awk cat chmod cp date dirname find grep head mkdir sed sha256sum sort tail tr wc xargs; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    printf 'error: required command not found: %s\n' "$tool" >&2
    exit 2
  fi
done

if [ "$assume_yes" -ne 1 ] && [ -t 0 ]; then
  printf 'Collect local GeoClue evidence into a new directory under %s? [y/N] ' "$base_dir"
  IFS= read -r reply || reply=""
  case "$reply" in
    [yY]|[yY][eE][sS])
      ;;
    *)
      printf 'Aborted; no evidence directory was created.\n'
      exit 0
      ;;
  esac
fi

if ! mkdir -p "$base_dir" 2>/dev/null; then
  printf 'error: cannot create base directory: %s\n' "$base_dir" >&2
  exit 2
fi

stamp=$(date -u +%Y%m%dT%H%M%SZ)
outdir="$base_dir/geoclue-evidence-$stamp"
suffix=1
while [ -e "$outdir" ]; do
  outdir="$base_dir/geoclue-evidence-${stamp}-${suffix}"
  suffix=$((suffix + 1))
done
if ! mkdir -m 700 "$outdir" 2>/dev/null; then
  printf 'error: cannot create output directory: %s\n' "$outdir" >&2
  exit 2
fi

utc_now=$(date -u +%Y-%m-%dT%H:%M:%SZ)
local_now=$(date +%Y-%m-%dT%H:%M:%S%z)

run_with_timeout() {
  if command -v timeout >/dev/null 2>&1; then
    timeout 10s "$@"
  else
    "$@"
  fi
}

# System information (no hostname or username is added deliberately).
os_name=unknown
if [ -r /etc/os-release ]; then
  while IFS='=' read -r key value; do
    case "$key" in
      PRETTY_NAME)
        value=${value#\"}
        value=${value%\"}
        os_name=$value
        break
        ;;
    esac
  done < /etc/os-release
fi
kernel=$(uname -sr 2>/dev/null || printf 'unknown')
if [ -d /run/systemd/system ]; then
  systemd_present=yes
else
  systemd_present=no
fi

# Package information.
pkg_summary="geoclue-2.0 not found by dpkg-query (or dpkg-query unavailable)"
pkg_installed=no
pkg_version=""
if command -v dpkg-query >/dev/null 2>&1; then
  pkg_line=$(dpkg-query -W -f='${Status}\t${Version}\t${Architecture}' geoclue-2.0 2>/dev/null || true)
  if [ -n "$pkg_line" ]; then
    IFS=$'\t' read -r pkg_status pkg_version pkg_arch <<< "$pkg_line"
    if [ "$pkg_status" = "install ok installed" ]; then
      pkg_installed=yes
    fi
    pkg_summary="geoclue-2.0 $pkg_version ($pkg_arch), status: $pkg_status"
  fi
fi

package_file="$outdir/package.txt"
{
  printf '# GeoClue package information\n'
  printf '# Collected (UTC): %s\n' "$utc_now"
  printf 'Summary: %s\n\n' "$pkg_summary"
  if command -v dpkg-query >/dev/null 2>&1; then
    printf '%s\n' '--- dpkg-query -W geoclue-2.0 ---'
    dpkg-query -W -f='${Package}\t${Status}\t${Version}\t${Architecture}\n' geoclue-2.0 2>&1 || true
    printf '\n%s\n' '--- dpkg-query conffiles ---'
    dpkg-query -W -f='${Conffiles}\n' geoclue-2.0 2>&1 || true
  else
    printf '%s\n' 'dpkg-query not available'
  fi
  if command -v dpkg >/dev/null 2>&1; then
    printf '\n%s\n' '--- dpkg -V geoclue-2.0 (empty output means no deviations) ---'
    dpkg -V geoclue-2.0 2>&1 || true
  else
    printf '\n%s\n' 'dpkg not available'
  fi
  if command -v apt-mark >/dev/null 2>&1; then
    printf '\n%s\n' '--- apt-mark ---'
    printf 'auto: '
    apt-mark showauto geoclue-2.0 2>&1 | tr '\n' ' '
    printf '\nmanual: '
    apt-mark showmanual geoclue-2.0 2>&1 | tr '\n' ' '
    printf '\n'
  else
    printf '\n%s\n' 'apt-mark not available'
  fi
} > "$package_file"

# Binary hashes and BeaconDB string check.
binary_hash_summary=""
binary_hash_file="$outdir/binary-hashes.txt"
{
  printf '# SHA-256 hashes of GeoClue binaries and unit file\n'
  printf '# Collected (UTC): %s\n\n' "$utc_now"
  for path in /usr/libexec/geoclue /usr/libexec/geoclue-2.0/demos/agent /usr/lib/systemd/system/geoclue.service; do
    if [ -r "$path" ]; then
      hash_line=$(sha256sum "$path" 2>/dev/null || true)
      if [ -n "$hash_line" ]; then
        printf '%s\n' "$hash_line"
        binary_hash_summary+="$hash_line"$'\n'
      else
        printf 'failed to hash: %s\n' "$path"
      fi
    elif [ -e "$path" ]; then
      printf 'not readable: %s\n' "$path"
    else
      printf 'not present: %s\n' "$path"
    fi
  done
} > "$binary_hash_file"

compiled_beacondb=unknown
beacon_string=""
if [ -r /usr/libexec/geoclue ]; then
  compiled_beacondb=no
  if command -v strings >/dev/null 2>&1; then
    beacon_string=$(strings -a /usr/libexec/geoclue 2>/dev/null | grep -m1 -F 'beacondb.net' || true)
  fi
  if [ -z "$beacon_string" ]; then
    beacon_string=$(grep -aoE '[A-Za-z0-9./:_-]*beacondb\.net[A-Za-z0-9./:_-]*' /usr/libexec/geoclue 2>/dev/null | head -n 1 || true)
  fi
  if [ -n "$beacon_string" ]; then
    compiled_beacondb=yes
  fi
elif [ "$pkg_installed" = "yes" ]; then
  case "$pkg_version" in
    2.7.2-2*)
      compiled_beacondb=yes
      ;;
  esac
fi

{
  printf '# BeaconDB-related strings in /usr/libexec/geoclue\n'
  printf '# Collected (UTC): %s\n' "$utc_now"
  if [ -r /usr/libexec/geoclue ]; then
    if command -v strings >/dev/null 2>&1; then
      printf '%s\n' '--- strings -a /usr/libexec/geoclue | grep -i beacondb ---'
      strings -a /usr/libexec/geoclue 2>/dev/null | grep -i -F 'beacondb' || printf '%s\n' '(no match)'
    else
      printf '%s\n' 'strings command not available; using grep -a below'
    fi
    printf '\n%s\n' '--- unique host/path tokens matching beacondb.net ---'
    grep -aoE '[A-Za-z0-9./:_-]*beacondb\.net[A-Za-z0-9./:_-]*' /usr/libexec/geoclue 2>/dev/null | sort -u || printf '%s\n' '(no match)'
    printf '\n%s\n' 'Note: Debian 2.7.2-2 strings may show https://api.beacondb.net/v1/geol'
    printf '%s\n' 'because the compiler stores the tail separately. The packaged default is'
    printf '%s\n' 'https://api.beacondb.net/v1/geolocate.'
  else
    printf '%s\n' 'Binary not readable: /usr/libexec/geoclue'
  fi
} > "$outdir/binary-strings.txt"

# Copy configuration files and related desktop/unit overrides.
mkdir -p "$outdir/config"
copied_configs=()
config_notes=()

copy_config() {
  src=$1
  dest_rel=$2
  dest="$outdir/$dest_rel"
  if [ -r "$src" ]; then
    mkdir -p "$(dirname "$dest")" 2>/dev/null || true
    if cp -p "$src" "$dest" 2>/dev/null && chmod 600 "$dest" 2>/dev/null; then
      copied_configs+=("$dest_rel")
    else
      config_notes+=("failed to copy $src")
    fi
  elif [ -e "$src" ]; then
    config_notes+=("not readable: $src")
  else
    config_notes+=("not present: $src")
  fi
}

copy_config /etc/geoclue/geoclue.conf config/geoclue.conf
if [ -d /etc/geoclue/conf.d ]; then
  confd_count=0
  for f in /etc/geoclue/conf.d/*.conf; do
    [ -f "$f" ] || continue
    confd_count=$((confd_count + 1))
    copy_config "$f" "config/conf.d/$(basename "$f")"
  done
  if [ "$confd_count" -eq 0 ]; then
    config_notes+=("/etc/geoclue/conf.d is present with no .conf files")
  fi
else
  config_notes+=("not present: /etc/geoclue/conf.d")
fi
copy_config /etc/geolocation config/geolocation
copy_config /etc/xdg/autostart/geoclue-demo-agent.desktop config/geoclue-demo-agent.desktop
if [ -n "${HOME:-}" ]; then
  copy_config "$HOME/.config/autostart/geoclue-demo-agent.desktop" config/user-geoclue-demo-agent.desktop
else
  config_notes+=("HOME not set; user autostart override not checked")
fi
if [ -d /etc/systemd/system/geoclue.service.d ]; then
  dropin_count=0
  for f in /etc/systemd/system/geoclue.service.d/*.conf; do
    [ -f "$f" ] || continue
    dropin_count=$((dropin_count + 1))
    copy_config "$f" "config/systemd-geoclue.service.d/$(basename "$f")"
  done
  if [ "$dropin_count" -eq 0 ]; then
    config_notes+=("/etc/systemd/system/geoclue.service.d is present with no .conf files")
  fi
else
  config_notes+=("not present: /etc/systemd/system/geoclue.service.d")
fi

# Parse effective GeoClue configuration.
conf_files=()
if [ -r /etc/geoclue/geoclue.conf ]; then
  conf_files+=("/etc/geoclue/geoclue.conf")
fi
if [ -d /etc/geoclue/conf.d ]; then
  for f in /etc/geoclue/conf.d/*.conf; do
    [ -f "$f" ] || continue
    if [ -r "$f" ]; then
      conf_files+=("$f")
    fi
  done
fi

parse_config() {
  if [ "${#conf_files[@]}" -eq 0 ]; then
    printf 'wifi_enable_present\t0\n'
    printf 'wifi_enable\ttrue\n'
    printf 'wifi_enable_source\tdefault\n'
    printf 'wifi_url_present\t0\n'
    printf 'wifi_url\t\n'
    printf 'wifi_url_source\tcompiled default\n'
    printf 'submit_data_present\t0\n'
    printf 'submit_data\tfalse\n'
    printf 'submit_data_source\tdefault\n'
    printf 'static_enable_present\t0\n'
    printf 'static_enable\ttrue\n'
    printf 'static_enable_source\tdefault\n'
    return 0
  fi
  awk '
    function norm_bool(v, lv) {
      lv = tolower(v);
      if (lv == "true" || lv == "1" || lv == "yes" || lv == "on") return "true";
      if (lv == "false" || lv == "0" || lv == "no" || lv == "off") return "false";
      return "";
    }
    BEGIN {
      wifi_enable = "true"; wifi_enable_set = 0; wifi_enable_src = "default";
      wifi_url = ""; wifi_url_set = 0; wifi_url_src = "compiled default";
      submit_data = "false"; submit_data_set = 0; submit_data_src = "default";
      static_enable = "true"; static_enable_set = 0; static_enable_src = "default";
      section = "";
    }
    {
      line = $0;
      sub(/\r$/, "", line);
      sub(/^[ \t]+/, "", line);
      sub(/[ \t]+$/, "", line);
      if (line == "" || substr(line, 1, 1) == "#") next;
      if (substr(line, 1, 1) == "[" && substr(line, length(line), 1) == "]") {
        section = substr(line, 2, length(line) - 2);
        next;
      }
      eq = index(line, "=");
      if (eq == 0) next;
      key = substr(line, 1, eq - 1);
      val = substr(line, eq + 1);
      sub(/[ \t]+$/, "", key);
      sub(/^[ \t]+/, "", val);
      sub(/[ \t]+$/, "", val);
      if (section == "wifi") {
        if (key == "enable") {
          b = norm_bool(val);
          if (b != "") { wifi_enable = b; wifi_enable_set = 1; wifi_enable_src = FILENAME; }
        } else if (key == "url") {
          wifi_url = val; wifi_url_set = 1; wifi_url_src = FILENAME;
        } else if (key == "submit-data") {
          b = norm_bool(val);
          if (b != "") { submit_data = b; submit_data_set = 1; submit_data_src = FILENAME; }
        }
      } else if (section == "static-source" && key == "enable") {
        b = norm_bool(val);
        if (b != "") { static_enable = b; static_enable_set = 1; static_enable_src = FILENAME; }
      }
    }
    END {
      printf "wifi_enable_present\t%d\n", wifi_enable_set;
      printf "wifi_enable\t%s\n", wifi_enable;
      printf "wifi_enable_source\t%s\n", wifi_enable_src;
      printf "wifi_url_present\t%d\n", wifi_url_set;
      printf "wifi_url\t%s\n", wifi_url;
      printf "wifi_url_source\t%s\n", wifi_url_src;
      printf "submit_data_present\t%d\n", submit_data_set;
      printf "submit_data\t%s\n", submit_data;
      printf "submit_data_source\t%s\n", submit_data_src;
      printf "static_enable_present\t%d\n", static_enable_set;
      printf "static_enable\t%s\n", static_enable;
      printf "static_enable_source\t%s\n", static_enable_src;
    }
  ' "${conf_files[@]}"
}

wifi_enable=true
wifi_enable_present=0
wifi_enable_source=default
wifi_url=""
wifi_url_present=0
wifi_url_source="compiled default"
submit_data=false
submit_data_present=0
submit_data_source=default
static_enable=true
static_enable_present=0
static_enable_source=default

cfg_output=$(parse_config)
while IFS=$'\t' read -r key value; do
  case "$key" in
    wifi_enable_present) wifi_enable_present=$value ;;
    wifi_enable) wifi_enable=$value ;;
    wifi_enable_source) wifi_enable_source=$value ;;
    wifi_url_present) wifi_url_present=$value ;;
    wifi_url) wifi_url=$value ;;
    wifi_url_source) wifi_url_source=$value ;;
    submit_data_present) submit_data_present=$value ;;
    submit_data) submit_data=$value ;;
    submit_data_source) submit_data_source=$value ;;
    static_enable_present) static_enable_present=$value ;;
    static_enable) static_enable=$value ;;
    static_enable_source) static_enable_source=$value ;;
  esac
done <<< "$cfg_output"

url_redact() {
  u=$1
  u=$(printf '%s' "$u" | sed -E 's#://[^/@]+@#://<redacted>@#')
  u=$(printf '%s' "$u" | sed -E 's#([?&]key=)[^&]*#\1<redacted>#g')
  printf '%s' "$u"
}

url_host() {
  printf '%s\n' "$1" | sed -E 's#^[A-Za-z][A-Za-z0-9+.-]*://##; s#^[^/@]*@##; s#[/?#].*$##; s#:[0-9]+$##' | tr '[:upper:]' '[:lower:]'
}

url_state=unset
if [ "$wifi_url_present" = "1" ]; then
  if [ -z "$wifi_url" ]; then
    url_state=empty
  else
    url_state=set
  fi
fi

eff_url_beacondb=unknown
eff_url_display="not determined"
eff_url_source="compiled default"
if [ "$url_state" = "set" ]; then
  eff_url_source="$wifi_url_source"
  eff_url_display=$(url_redact "$wifi_url")
  host_lc=$(url_host "$wifi_url")
  case "$host_lc" in
    beacondb.net|*.beacondb.net) eff_url_beacondb=yes ;;
    *) eff_url_beacondb=no ;;
  esac
elif [ "$url_state" = "empty" ]; then
  eff_url_source="$wifi_url_source"
  eff_url_beacondb=no
  eff_url_display="(empty; disables WiFi and 3G sources)"
else
  case "$compiled_beacondb" in
    yes)
      eff_url_beacondb=yes
      case "$pkg_version" in
        2.7.2-2*)
          eff_url_display="compiled default https://api.beacondb.net/v1/geolocate"
          ;;
        *)
          eff_url_display="compiled default containing BeaconDB host ($beacon_string)"
          ;;
      esac
      ;;
    no)
      eff_url_beacondb=no
      eff_url_display="compiled default (no BeaconDB host in binary)"
      ;;
    *)
      eff_url_beacondb=unknown
      eff_url_display="compiled default not verified"
      ;;
  esac
fi

if [ "$wifi_enable" = "true" ]; then
  web_path=wifi
  web_path_desc="WiFi source enabled; WiFi/Web source can query the locate URL"
elif [ "$static_enable" = "true" ]; then
  web_path=static-only
  web_path_desc="WiFi source disabled and static source enabled; no WiFi/Web source is created"
else
  web_path=geoip-only
  web_path_desc="WiFi and static sources disabled; City-accuracy WiFi source performs a GeoIP-only lookup"
fi

geo_status=absent
if [ -f /etc/geolocation ]; then
  if [ -r /etc/geolocation ]; then
    geo_lines=$(wc -l < /etc/geolocation 2>/dev/null | tr -d ' ' || true)
    geo_status="present (${geo_lines:-unknown} line(s))"
  else
    geo_status="present, not readable"
  fi
fi

effective_file="$outdir/effective-config.txt"
{
  printf '# Effective GeoClue configuration summary\n'
  printf '# Collected (UTC): %s\n' "$utc_now"
  printf '# Raw config copies are under config/. API key query parameters are\n'
  printf '# redacted in this summary only; config copies may contain them.\n\n'
  printf '%s\n' 'Configuration sources:'
  if [ -r /etc/geoclue/geoclue.conf ]; then
    printf '  main: /etc/geoclue/geoclue.conf (readable)\n'
  elif [ -e /etc/geoclue/geoclue.conf ]; then
    printf '  main: /etc/geoclue/geoclue.conf (present, not readable)\n'
  else
    printf '  main: /etc/geoclue/geoclue.conf (not present)\n'
  fi
  confd_seen=0
  if [ -d /etc/geoclue/conf.d ]; then
    for f in /etc/geoclue/conf.d/*.conf; do
      [ -f "$f" ] || continue
      confd_seen=$((confd_seen + 1))
      if [ -r "$f" ]; then
        printf '  override: %s (readable)\n' "$f"
      else
        printf '  override: %s (not readable)\n' "$f"
      fi
    done
    if [ "$confd_seen" -eq 0 ]; then
      printf '  overrides: /etc/geoclue/conf.d is present with no .conf files\n'
    fi
  else
    printf '  overrides: /etc/geoclue/conf.d is not present\n'
  fi
  printf '\n%s\n' 'Effective settings (main then conf.d/*.conf in byte order):'
  printf '  [wifi] enable = %s (source: %s)\n' "$wifi_enable" "$wifi_enable_source"
  printf '  [wifi] url = %s (source: %s)\n' "$eff_url_display" "$eff_url_source"
  printf '  [wifi] url is BeaconDB = %s\n' "$eff_url_beacondb"
  printf '  [wifi] submit-data = %s (source: %s; separate GPS/NMEA submission, locate lookup still sends Wi-Fi data)\n' "$submit_data" "$submit_data_source"
  printf '  [static-source] enable = %s (source: %s)\n' "$static_enable" "$static_enable_source"
  printf '  /etc/geolocation = %s\n' "$geo_status"
  printf '  compiled BeaconDB check = %s%s\n' "$compiled_beacondb" "${beacon_string:+ ($beacon_string)}"
  printf '  lookup source path = %s\n' "$web_path_desc"
  if [ "${#config_notes[@]}" -gt 0 ]; then
    printf '\n%s\n' 'Collection notes:'
    for note in "${config_notes[@]}"; do
      printf '  - %s\n' "$note"
    done
  fi
} > "$effective_file"

# systemd unit and state.
{
  printf '# systemd unit for geoclue.service\n'
  printf '# Collected (UTC): %s\n\n' "$utc_now"
  if command -v systemctl >/dev/null 2>&1; then
    printf '%s\n' '--- systemctl cat geoclue.service ---'
    systemctl cat geoclue.service 2>&1 || true
  else
    printf '%s\n' 'systemctl not available'
  fi
  for unit_path in /usr/lib/systemd/system/geoclue.service /lib/systemd/system/geoclue.service /etc/systemd/system/geoclue.service; do
    if [ -r "$unit_path" ]; then
      printf '\n--- %s ---\n' "$unit_path"
      cat "$unit_path" 2>&1 || true
    fi
  done
  printf '\n%s\n' '--- drop-in directories ---'
  for dropin_dir in /etc/systemd/system/geoclue.service.d /run/systemd/system/geoclue.service.d /usr/lib/systemd/system/geoclue.service.d; do
    if [ -d "$dropin_dir" ]; then
      printf 'present: %s\n' "$dropin_dir"
      ls -la "$dropin_dir" 2>&1 || true
    else
      printf 'absent: %s\n' "$dropin_dir"
    fi
  done
} > "$outdir/systemd-unit.txt"

{
  printf '# systemd status for geoclue.service\n'
  printf '# Collected (UTC): %s\n\n' "$utc_now"
  if command -v systemctl >/dev/null 2>&1; then
    printf '%s\n' '--- systemctl show geoclue.service ---'
    systemctl show geoclue.service --no-pager \
      -p LoadState -p ActiveState -p SubState -p UnitFileState -p Type \
      -p BusName -p FragmentPath -p MainPID -p NRestarts \
      -p ActiveEnterTimestamp -p InactiveEnterTimestamp 2>&1 || true
    printf '\n%s\n' '--- systemctl is-active geoclue.service ---'
    systemctl is-active geoclue.service 2>&1 || true
    printf '\n%s\n' '--- systemctl is-enabled geoclue.service ---'
    systemctl is-enabled geoclue.service 2>&1 || true
    printf '\n%s\n' '--- systemctl status geoclue.service (first 40 lines) ---'
    systemctl status geoclue.service --no-pager -l 2>&1 | head -n 40 || true
  else
    printf '%s\n' 'systemctl not available'
  fi
} > "$outdir/systemd-status.txt"

# Service state, D-Bus ownership, processes, and demo agent state.
demo_running=unknown
if command -v ps >/dev/null 2>&1; then
  if ps -eo args= 2>/dev/null | awk '$1 == "/usr/libexec/geoclue-2.0/demos/agent" { found=1 } END { exit !found }'; then
    demo_running=yes
  else
    demo_running=no
  fi
fi
demo_hidden=unknown
demo_effective=""
if [ -n "${HOME:-}" ] && [ -e "$HOME/.config/autostart/geoclue-demo-agent.desktop" ]; then
  demo_effective="$HOME/.config/autostart/geoclue-demo-agent.desktop"
elif [ -e /etc/xdg/autostart/geoclue-demo-agent.desktop ]; then
  demo_effective=/etc/xdg/autostart/geoclue-demo-agent.desktop
fi
if [ -n "$demo_effective" ] && [ -r "$demo_effective" ]; then
  demo_hidden=$(awk -F= '
    /^[[:space:]]*Hidden[[:space:]]*=/ {
      v=$2; gsub(/^[[:space:]]+|[[:space:]]+$/, "", v); print tolower(v); found=1; exit
    }
    END { if (!found) print "false" }
  ' "$demo_effective" 2>/dev/null || printf 'unknown')
fi

{
  printf '# GeoClue service, D-Bus, processes, and demo agent state\n'
  printf '# Collected (UTC): %s\n\n' "$utc_now"
  if command -v busctl >/dev/null 2>&1; then
    printf '%s\n' '--- busctl system list matching GeoClue ---'
    busctl --system --no-pager list --no-legend 2>&1 | awk '$1 == "org.freedesktop.GeoClue2" || $6 == "geoclue.service" { print }' || true
  else
    printf '%s\n' 'busctl not available'
  fi
  printf '\n%s\n' '--- processes matching GeoClue binaries ---'
  if command -v ps >/dev/null 2>&1; then
    ps -eo pid=,ppid=,user=,args= 2>/dev/null | awk '$4 == "/usr/libexec/geoclue" || $4 == "/usr/libexec/geoclue-2.0/demos/agent" { print }' || true
  else
    printf '%s\n' 'ps not available'
  fi
  printf '\n%s\n' '--- demo agent autostart and process ---'
  printf 'system autostart present: %s\n' "$(if [ -e /etc/xdg/autostart/geoclue-demo-agent.desktop ]; then printf yes; else printf no; fi)"
  printf 'user autostart override present: %s\n' "$(if [ -n "${HOME:-}" ] && [ -e "$HOME/.config/autostart/geoclue-demo-agent.desktop" ]; then printf yes; else printf no; fi)"
  printf 'effective autostart hidden: %s\n' "$demo_hidden"
  printf 'demo agent running: %s\n' "$demo_running"
  printf '%s\n' 'Note: the demo agent is an authorization agent, not a location requester.'
} > "$outdir/service.txt"

# DNS and hosts information.
{
  printf '# DNS information\n'
  printf '# Collected (UTC): %s\n\n' "$utc_now"
  printf '%s\n' '--- /etc/resolv.conf ---'
  if [ -r /etc/resolv.conf ]; then
    printf 'resolved path: %s\n' "$(readlink -f /etc/resolv.conf 2>/dev/null || printf 'unknown')"
    cat /etc/resolv.conf 2>&1 || true
  else
    printf '%s\n' '/etc/resolv.conf not readable'
  fi
  printf '\n%s\n' '--- /etc/hosts lines mentioning beacondb ---'
  if [ -r /etc/hosts ]; then
    grep -in 'beacondb' /etc/hosts 2>/dev/null || printf '%s\n' '(none)'
  else
    printf '%s\n' '/etc/hosts not readable'
  fi
} > "$outdir/dns.txt"

# Socket snapshot.
{
  printf '# ss -tn snapshot\n'
  printf '# Collected (UTC): %s\n\n' "$utc_now"
  if command -v ss >/dev/null 2>&1; then
    ss -tn 2>&1 || true
  else
    printf '%s\n' 'ss not available'
  fi
} > "$outdir/ss-tn.txt"

# Journal excerpts: user journal, then system journal with optional sudo -n.
user_journal_status="not collected"
user_journal_file="$outdir/journal-user.txt"
{
  printf '# User journal excerpts (GeoClue-related, current boot, up to 500 lines)\n'
  printf '# Collected (UTC): %s\n' "$utc_now"
  printf '# Source: journalctl --user --no-pager -b 0 -o short-iso\n\n'
  if ! command -v journalctl >/dev/null 2>&1; then
    printf '%s\n' 'journalctl not available'
    user_journal_status="journalctl not available"
  else
    if run_with_timeout journalctl --user -n 1 --no-pager -o cat >/dev/null 2>&1; then
      user_matches=$(run_with_timeout journalctl --user --no-pager -b 0 -o short-iso 2>/dev/null | grep -Ei 'geoclue|Geolocator' | grep -Ev 'sudo\[[0-9]+\]:' | tail -n 500 || true)
      if [ -n "$user_matches" ]; then
        printf '%s\n' "$user_matches"
        user_lines=$(printf '%s\n' "$user_matches" | wc -l | tr -d ' ')
        user_journal_status="collected $user_lines matching line(s) from current boot"
      else
        printf '%s\n' 'No matching geoclue/Geolocator entries in readable user journal.'
        user_journal_status="readable; no matching entries in current boot"
      fi
    else
      user_err=$(run_with_timeout journalctl --user -n 1 --no-pager -o cat 2>&1 || true)
      printf 'User journal not readable: %s\n' "${user_err:-journalctl --user failed}"
      user_journal_status="unavailable"
    fi
  fi
} > "$user_journal_file"

system_journal_status="not collected"
system_journal_sudo=no
system_journal_file="$outdir/journal-system.txt"
{
  printf '# System journal excerpts (geoclue.service, up to 1000 recent entries)\n'
  printf '# Collected (UTC): %s\n' "$utc_now"
  printf '# Source: journalctl -u geoclue.service --no-pager -q -o short-iso -n 1000\n\n'
  if ! command -v journalctl >/dev/null 2>&1; then
    printf '%s\n' 'journalctl not available'
    system_journal_status="journalctl not available"
  else
    sys_probe=$(run_with_timeout journalctl -u geoclue.service -n 1 --no-pager -o short-iso 2>&1 || true)
    sys_readable=yes
    if printf '%s\n' "$sys_probe" | grep -qiE 'not seeing messages from other users|insufficient permissions|no journal files were opened'; then
      sys_readable=no
    fi
    if [ "$sys_readable" = "yes" ]; then
      sys_matches=$(run_with_timeout journalctl -u geoclue.service --no-pager -q -o short-iso -n 1000 2>/dev/null || true)
      if [ -n "$sys_matches" ]; then
        printf '%s\n' "$sys_matches"
        system_journal_status="collected as current user (up to 1000 recent entries)"
      else
        printf '%s\n' 'No entries visible for geoclue.service.'
        system_journal_status="readable as current user; no entries"
      fi
    else
      printf '%s\n' 'System journal is not readable as the current user.'
      if command -v sudo >/dev/null 2>&1; then
        printf '%s\n' 'Trying one passwordless sudo -n journalctl command for the root-only copy.'
        sudo_raw=$(run_with_timeout sudo -n journalctl -u geoclue.service --no-pager -q -o short-iso -n 1000 </dev/null 2>&1)
        sudo_rc=$?
        if [ "$sudo_rc" -eq 0 ]; then
          system_journal_sudo=yes
          if [ -n "$sudo_raw" ]; then
            printf '%s\n' "$sudo_raw"
            system_journal_status="collected via sudo -n (up to 1000 recent entries)"
          else
            printf '%s\n' 'No entries visible for geoclue.service via sudo -n.'
            system_journal_status="collected via sudo -n; no entries"
          fi
        else
          sudo_msg=$(printf '%s\n' "$sudo_raw" | head -n 2 | tr '\n' ' ')
          printf 'sudo -n failed or unavailable: %s\n' "${sudo_msg:-exit code $sudo_rc}"
          system_journal_status="root-only; sudo -n unavailable"
        fi
      else
        printf '%s\n' 'sudo not available; root-only journal not copied.'
        system_journal_status="root-only; sudo not available"
      fi
    fi
  fi
} > "$system_journal_file"

# Manifest.
end_utc=$(date -u +%Y-%m-%dT%H:%M:%SZ)
end_local=$(date +%Y-%m-%dT%H:%M:%S%z)
file_list=$(cd "$outdir" && find . -type f ! -name manifest.txt ! -name manifest.sha256 -print | sed 's#^\./##' | LC_ALL=C sort)

manifest_file="$outdir/manifest.txt"
{
  printf 'GeoClue local evidence manifest\n'
  printf '===============================\n\n'
  printf 'Collection started (UTC):   %s\n' "$utc_now"
  printf 'Collection started (local): %s\n' "$local_now"
  printf 'Manifest completed (UTC):   %s\n' "$end_utc"
  printf 'Manifest completed (local): %s\n' "$end_local"
  printf 'Output directory:           %s\n\n' "$(basename "$outdir")"
  printf 'System\n'
  printf '%s\n' '------'
  printf 'OS:      %s\n' "$os_name"
  printf 'Kernel:  %s\n' "$kernel"
  printf 'systemd: %s\n' "$systemd_present"
  printf 'Package: %s\n\n' "$pkg_summary"
  printf 'Binary hashes (SHA-256)\n'
  printf '%s\n' '-----------------------'
  if [ -n "$binary_hash_summary" ]; then
    while IFS= read -r line; do
      [ -n "$line" ] && printf '  %s\n' "$line"
    done <<< "$binary_hash_summary"
  else
    printf '%s\n' '  (none collected; see binary-hashes.txt)'
  fi
  printf '\nConfiguration copies (under config/)\n'
  printf '%s\n' '------------------------------------'
  if [ "${#copied_configs[@]}" -gt 0 ]; then
    for rel in "${copied_configs[@]}"; do
      printf '  %s\n' "$rel"
    done
  else
    printf '%s\n' '  (none copied)'
  fi
  if [ "${#config_notes[@]}" -gt 0 ]; then
    printf '%s\n' '  Notes:'
    for note in "${config_notes[@]}"; do
      printf '    - %s\n' "$note"
    done
  fi
  printf '\nEffective configuration summary (see effective-config.txt)\n'
  printf '%s\n' '---------------------------------------------------------'
  printf '  [wifi] enable:          %s\n' "$wifi_enable"
  printf '  [wifi] url source:      %s\n' "$eff_url_source"
  printf '  [wifi] url display:     %s\n' "$eff_url_display"
  printf '  Effective URL BeaconDB: %s\n' "$eff_url_beacondb"
  printf '  [wifi] submit-data:     %s\n' "$submit_data"
  printf '  [static-source] enable: %s\n' "$static_enable"
  printf '  /etc/geolocation:       %s\n' "$geo_status"
  printf '  Compiled BeaconDB:      %s%s\n' "$compiled_beacondb" "${beacon_string:+ ($beacon_string)}"
  printf '  Lookup source path:     %s\n\n' "$web_path_desc"
  printf 'Collected artifacts\n'
  printf '%s\n' '-------------------'
  printf '  package.txt\n'
  printf '  binary-hashes.txt\n'
  printf '  binary-strings.txt\n'
  printf '  effective-config.txt\n'
  printf '  systemd-unit.txt\n'
  printf '  systemd-status.txt\n'
  printf '  service.txt\n'
  printf '  dns.txt\n'
  printf '  ss-tn.txt\n'
  printf '  journal-user.txt\n'
  printf '  journal-system.txt\n'
  printf '  config/ (copied configuration files)\n\n'
  printf 'Collection status\n'
  printf '%s\n' '-----------------'
  printf '  User journal:              %s\n' "$user_journal_status"
  printf '  System journal:            %s\n' "$system_journal_status"
  printf '  System journal via sudo -n: %s\n' "$system_journal_sudo"
  printf '  Demo agent running:        %s\n' "$demo_running"
  printf '  Demo agent autostart hidden: %s\n\n' "$demo_hidden"
  printf 'Files in this directory (excluding manifest.txt and manifest.sha256)\n'
  printf '%s\n' '-------------------------------------------------------------------'
  if [ -n "$file_list" ]; then
    printf '%s\n' "$file_list" | sed 's/^/  /'
  else
    printf '%s\n' '  (none)'
  fi
  printf '\nPrivacy and verification notes\n'
  printf '%s\n' '------------------------------'
  printf '%s\n' '- This script only read local state and wrote into this directory.'
  printf '%s\n' '- No environment variables, shell history, or full disk contents were collected.'
  printf '%s\n' '- Journal excerpts, configuration copies, /etc/resolv.conf, /etc/geolocation,'
  printf '%s\n' '  and ss -tn may contain personal identifiers: hostnames, usernames, local paths,'
  printf '%s\n' '  Wi-Fi SSIDs, MAC addresses, private IP addresses, and exact coordinates.'
  printf '%s\n' '  Review and sanitize before publishing.'
  printf '%s\n' '- Files were created with owner-only permissions (umask 077).'
  printf '%s\n' '- Verify integrity from this directory with:'
  printf '%s\n' '    sha256sum -c manifest.sha256'
} > "$manifest_file"

if ! (
  cd "$outdir" || exit 1
  find . -type f ! -name manifest.sha256 -print0 | LC_ALL=C sort -z | xargs -0 sha256sum > manifest.sha256
); then
  printf 'error: failed to create manifest.sha256 in %s\n' "$outdir" >&2
  exit 2
fi
if ! (cd "$outdir" && sha256sum -c manifest.sha256 --quiet); then
  printf 'error: checksum verification failed for %s\n' "$outdir" >&2
  exit 2
fi

printf 'Evidence collected in: %s\n' "$outdir"
printf 'Manifest: %s/manifest.txt\n' "$outdir"
printf 'Checksums: %s/manifest.sha256\n' "$outdir"
printf 'Verify with: cd "%s" && sha256sum -c manifest.sha256\n' "$outdir"
printf '\nReminder: journal excerpts and configuration copies may contain personal\n'
printf 'identifiers (hostnames, usernames, paths, SSIDs, MAC addresses, private\n'
printf 'IPs, or coordinates). Review and sanitize before publishing.\n'
exit 0
