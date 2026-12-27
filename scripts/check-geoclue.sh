#!/usr/bin/env bash
# check-geoclue.sh - read-only check for GeoClue and BeaconDB exposure.
#
# No root privileges are required and no files or configuration are modified.
# Exit codes: 0 = no risk found, 1 = GeoClue configured for BeaconDB, 2 = error.

set -u
LC_ALL=C

usage() {
  cat <<'EOF'
Usage: check-geoclue.sh [--help]

Read-only check for whether this computer has GeoClue installed and configured
to use BeaconDB for Wi-Fi geolocation lookups.

The check inspects:
  - the installed geoclue-2.0 package and /usr/libexec/geoclue
  - effective GeoClue settings from /etc/geoclue/geoclue.conf and conf.d/*.conf
  - whether /etc/geolocation is present (its contents are not printed)
  - geoclue.service state and D-Bus ownership of org.freedesktop.GeoClue2
  - the demo agent autostart file and whether the demo agent is running
  - KDE Night Color presence in ~/.config/kwinrc, if readable
  - active /etc/hosts lines mentioning beacondb
  - recent journal lines readable without root

No network request is made. The check reports configuration and potential
exposure. It cannot prove that a past request was sent without logs or a
capture. Use probe-geoclue.sh for one controlled active request and
collect-geoclue-evidence.sh to gather local evidence.

Exit codes:
  0  GeoClue/BeaconDB risk not found
  1  GeoClue is installed and configured for BeaconDB lookups (potentially affected)
  2  Usage or unexpected error

Options:
  -h, --help  Show this help and exit.
EOF
}

section() {
  printf '\n== %s ==\n' "$1"
}

item() {
  printf '%-32s %s\n' "$1:" "$2"
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    *)
      printf 'error: unknown option: %s\n' "$1" >&2
      printf 'Try --help for usage.\n' >&2
      exit 2
      ;;
  esac
done

for tool in awk grep sed; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    printf 'error: required command not found: %s\n' "$tool" >&2
    exit 2
  fi
done

# Read a value safely from /etc/os-release without executing it.
os_name="unknown"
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

section "System"
item "Operating system" "$os_name"
item "Kernel" "$kernel"
if [ -d /run/systemd/system ]; then
  item "systemd" "present"
else
  item "systemd" "not detected"
fi

section "GeoClue package and binary"
pkg_installed=no
pkg_version=""
pkg_arch=""
if command -v dpkg-query >/dev/null 2>&1; then
  pkg_line=$(dpkg-query -W -f='${Status}\t${Version}\t${Architecture}' geoclue-2.0 2>/dev/null || true)
  if [ -n "$pkg_line" ]; then
    IFS=$'\t' read -r pkg_status pkg_version pkg_arch <<< "$pkg_line"
    if [ "$pkg_status" = "install ok installed" ]; then
      pkg_installed=yes
      item "Package" "geoclue-2.0 $pkg_version ($pkg_arch), installed"
    else
      item "Package" "geoclue-2.0 $pkg_version, status: $pkg_status"
    fi
  else
    item "Package" "geoclue-2.0 not found by dpkg-query"
  fi
else
  item "Package" "dpkg-query not available"
fi

binary=/usr/libexec/geoclue
binary_present=no
compiled_beacondb=unknown
beacon_string=""
if [ -e "$binary" ]; then
  binary_present=yes
  if [ -x "$binary" ]; then
    item "Binary" "$binary (present, executable)"
  else
    item "Binary" "$binary (present, not executable)"
  fi
  if [ -r "$binary" ]; then
    if command -v strings >/dev/null 2>&1; then
      beacon_string=$(strings -a "$binary" 2>/dev/null | grep -m1 -F 'beacondb.net' || true)
    fi
    if [ -z "$beacon_string" ]; then
      beacon_string=$(grep -aoE '[A-Za-z0-9./:_-]*beacondb\.net[A-Za-z0-9./:_-]*' "$binary" 2>/dev/null | head -n 1 || true)
    fi
    if [ -n "$beacon_string" ]; then
      compiled_beacondb=yes
      item "Compiled BeaconDB string" "yes: $beacon_string"
      case "$beacon_string" in
        *'/v1/geol')
          item "String note" "string can stop at /v1/geol; Debian 2.7.2-2 builds /v1/geolocate"
          ;;
      esac
    else
      compiled_beacondb=no
      item "Compiled BeaconDB string" "not found"
    fi
  else
    item "Compiled BeaconDB string" "binary not readable"
  fi
else
  item "Binary" "$binary not found"
fi

# Known Debian packaging fallback if the binary cannot be read.
if [ "$compiled_beacondb" = "unknown" ] && [ "$pkg_installed" = "yes" ]; then
  case "$pkg_version" in
    2.7.2-2*)
      compiled_beacondb=yes
      item "Compiled default note" "Debian 2.7.2-2 uses https://api.beacondb.net/v1/geolocate"
      ;;
  esac
fi

section "Effective configuration"
main_conf=/etc/geoclue/geoclue.conf
conf_files=()
conf_d_total=0
conf_d_unreadable=0

if [ -r "$main_conf" ]; then
  conf_files+=("$main_conf")
  item "Main config" "$main_conf (readable)"
elif [ -e "$main_conf" ]; then
  item "Main config" "$main_conf (present, not readable)"
else
  item "Main config" "$main_conf (not present; package defaults may apply)"
fi

conf_d_dir=/etc/geoclue/conf.d
if [ -d "$conf_d_dir" ]; then
  for f in "$conf_d_dir"/*.conf; do
    [ -f "$f" ] || continue
    conf_d_total=$((conf_d_total + 1))
    if [ -r "$f" ]; then
      conf_files+=("$f")
    else
      conf_d_unreadable=$((conf_d_unreadable + 1))
    fi
  done
  if [ "$conf_d_total" -eq 0 ]; then
    item "conf.d overrides" "$conf_d_dir is present and has no .conf files"
  elif [ "$conf_d_unreadable" -gt 0 ]; then
    item "conf.d overrides" "$conf_d_total file(s), $conf_d_unreadable unreadable"
    for f in "$conf_d_dir"/*.conf; do
      [ -f "$f" ] && printf '  %s\n' "$f"
    done
  else
    item "conf.d overrides" "$conf_d_total file(s), read in this order"
    for f in "${conf_files[@]}"; do
      case "$f" in
        "$main_conf") ;;
        *) printf '  %s\n' "$f" ;;
      esac
    done
  fi
else
  item "conf.d overrides" "$conf_d_dir not present"
fi

# Parse selected settings with the same precedence as GeoClue:
# main file first, then conf.d/*.conf in C-locale (byte) order. Missing keys
# keep the previous value; defaults match GeoClue 2.7.2 (sources enabled).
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
  local u=$1
  u=$(printf '%s' "$u" | sed -E 's#://[^/@]+@#://<redacted>@#')
  u=$(printf '%s' "$u" | sed -E 's#([?&]key=)[^&]*#\1<redacted>#g')
  printf '%s' "$u"
}

url_host() {
  printf '%s\n' "$1" | sed -E 's#^[A-Za-z][A-Za-z0-9+.-]*://##; s#^[^/@]*@##; s#[/?#].*$##; s#:[0-9]+$##' | tr '[:upper:]' '[:lower:]'
}

if [ "$wifi_enable_present" = "1" ]; then
  item "wifi enable" "$wifi_enable (set in $wifi_enable_source)"
else
  item "wifi enable" "$wifi_enable (default)"
fi

if [ "$submit_data_present" = "1" ]; then
  submit_src="set in $submit_data_source"
else
  submit_src="default"
fi
if [ "$submit_data" = "true" ]; then
  item "wifi submit-data" "true ($submit_src); separate GPS/NMEA submission on; locate lookup still sends Wi-Fi data"
else
  item "wifi submit-data" "false ($submit_src); separate GPS/NMEA submission off; locate lookup still sends Wi-Fi data"
fi

if [ "$static_enable_present" = "1" ]; then
  item "static-source enable" "$static_enable (set in $static_enable_source)"
else
  item "static-source enable" "$static_enable (default)"
fi

if [ -f /etc/geolocation ]; then
  if [ -r /etc/geolocation ]; then
    geo_lines=$(wc -l < /etc/geolocation 2>/dev/null | tr -d ' ' || true)
    item "/etc/geolocation" "present (${geo_lines:-unknown} line(s), contents not printed)"
  else
    item "/etc/geolocation" "present, not readable"
  fi
else
  item "/etc/geolocation" "absent"
fi

url_state=unset
if [ "$wifi_url_present" = "1" ]; then
  if [ -z "$wifi_url" ]; then
    url_state=empty
  else
    url_state=set
  fi
fi

eff_url_kind=unknown
eff_url_beacondb=unknown
eff_url_display="not determined"
eff_url_source="compiled default"

if [ "$url_state" = "set" ]; then
  eff_url_kind=configured
  eff_url_source="$wifi_url_source"
  eff_url_display="$(url_redact "$wifi_url")"
  host_lc=$(url_host "$wifi_url")
  case "$host_lc" in
    beacondb.net|*.beacondb.net) eff_url_beacondb=yes ;;
    *) eff_url_beacondb=no ;;
  esac
  if [ "$eff_url_beacondb" = "yes" ]; then
    host_item="host $host_lc (BeaconDB)"
  else
    host_item="host ${host_lc:-unknown} (not BeaconDB)"
  fi
  if [ "$wifi_url" != "$eff_url_display" ]; then
    host_item="$host_item; API key parameter redacted"
  fi
  item "wifi url" "$eff_url_display"
  item "wifi url source" "$eff_url_source"
  item "wifi url check" "$host_item"
elif [ "$url_state" = "empty" ]; then
  eff_url_kind=empty
  eff_url_source="$wifi_url_source"
  eff_url_beacondb=no
  eff_url_display="(empty; disables WiFi and 3G sources)"
  item "wifi url" "$eff_url_display"
  item "wifi url source" "$eff_url_source"
  item "wifi url check" "empty URL disables WiFi and 3G sources in GeoClue"
else
  case "$compiled_beacondb" in
    yes)
      eff_url_kind=compiled
      eff_url_beacondb=yes
      case "$pkg_version" in
        2.7.2-2*)
          eff_url_display="compiled default https://api.beacondb.net/v1/geolocate"
          ;;
        *)
          eff_url_display="compiled default containing BeaconDB host ($beacon_string)"
          ;;
      esac
      item "wifi url" "not set in config; $eff_url_display"
      item "wifi url source" "compiled default"
      item "wifi url check" "BeaconDB default is in effect"
      ;;
    no)
      eff_url_kind=compiled
      eff_url_beacondb=no
      eff_url_display="compiled default (no BeaconDB host in binary)"
      item "wifi url" "not set in config; $eff_url_display"
      item "wifi url source" "compiled default"
      item "wifi url check" "not BeaconDB"
      ;;
    *)
      eff_url_kind=unknown
      eff_url_beacondb=unknown
      eff_url_display="compiled default not verified"
      item "wifi url" "not set in config; $eff_url_display"
      item "wifi url source" "compiled default"
      item "wifi url check" "unknown"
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
item "Lookup source path" "$web_path_desc"

section "Service, D-Bus, and desktop integration"
load_state=unknown
active_state=unknown
sub_state=unknown
unit_file_state=unknown
service_type=unknown
if command -v systemctl >/dev/null 2>&1; then
  unit_info=$(systemctl show geoclue.service -p LoadState -p ActiveState -p SubState -p UnitFileState -p Type 2>/dev/null || true)
  if [ -n "$unit_info" ]; then
    while IFS='=' read -r key value; do
      case "$key" in
        LoadState) load_state=$value ;;
        ActiveState) active_state=$value ;;
        SubState) sub_state=$value ;;
        UnitFileState) unit_file_state=$value ;;
        Type) service_type=$value ;;
      esac
    done <<< "$unit_info"
    if [ "$load_state" = "not-found" ]; then
      item "geoclue.service" "not found by systemd"
    else
      item "geoclue.service" "load=$load_state active=$active_state ($sub_state) type=$service_type unit-file=$unit_file_state"
    fi
  else
    item "geoclue.service" "systemctl produced no state (systemd may not be running)"
  fi
else
  item "geoclue.service" "systemctl not available"
fi
if [ -r /usr/lib/systemd/system/geoclue.service ]; then
  if [ "$service_type" = "unknown" ]; then
    service_type=$(awk -F= '/^[[:space:]]*Type[[:space:]]*=/{gsub(/[[:space:]]/,"",$2); print $2; exit}' /usr/lib/systemd/system/geoclue.service 2>/dev/null || true)
    [ -n "$service_type" ] && item "Unit file Type" "$service_type"
  fi
fi
if [ -e /usr/share/dbus-1/system-services/org.freedesktop.GeoClue2.service ]; then
  item "D-Bus activation" "file present; service can be started on demand"
else
  item "D-Bus activation" "activation file not present"
fi

if command -v busctl >/dev/null 2>&1; then
  dbus_line=$(busctl --system --no-pager list --no-legend 2>/dev/null | awk '$1 == "org.freedesktop.GeoClue2" { print; exit }')
  if [ -n "$dbus_line" ]; then
    dbus_summary=$(printf '%s\n' "$dbus_line" | awk '{printf "owned (pid=%s, process=%s, unit=%s)", $2, $3, $6}')
    item "D-Bus name" "org.freedesktop.GeoClue2 $dbus_summary"
  else
    item "D-Bus name" "org.freedesktop.GeoClue2 not currently owned"
  fi
else
  item "D-Bus name" "busctl not available"
fi

demo_system=/etc/xdg/autostart/geoclue-demo-agent.desktop
demo_user=""
if [ -n "${HOME:-}" ]; then
  demo_user="$HOME/.config/autostart/geoclue-demo-agent.desktop"
fi
demo_effective=""
if [ -e "$demo_system" ]; then
  item "Demo agent autostart" "$demo_system present"
else
  item "Demo agent autostart" "$demo_system not present"
fi
if [ -n "$demo_user" ] && [ -e "$demo_user" ]; then
  item "Demo agent user override" "~/.config/autostart/geoclue-demo-agent.desktop present"
  demo_effective=$demo_user
elif [ -e "$demo_system" ]; then
  demo_effective=$demo_system
fi

demo_hidden=unknown
demo_notshowin=""
if [ -n "$demo_effective" ]; then
  if [ -r "$demo_effective" ]; then
    demo_hidden=$(awk -F= '
      /^[[:space:]]*Hidden[[:space:]]*=/ {
        v=$2; gsub(/^[[:space:]]+|[[:space:]]+$/, "", v); print tolower(v); found=1; exit
      }
      END { if (!found) print "false" }
    ' "$demo_effective" 2>/dev/null || printf 'unknown')
    demo_notshowin=$(awk -F= '
      /^[[:space:]]*NotShowIn[[:space:]]*=/ {
        v=$2; gsub(/^[[:space:]]+|[[:space:]]+$/, "", v); print v; exit
      }
    ' "$demo_effective" 2>/dev/null || true)
    if [ "$demo_effective" = "$demo_user" ]; then
      demo_src="user override"
    else
      demo_src="system autostart"
    fi
    if [ "$demo_hidden" = "true" ]; then
      item "Demo agent autostart state" "hidden=true ($demo_src)"
    else
      item "Demo agent autostart state" "hidden=false ($demo_src)${demo_notshowin:+; NotShowIn=$demo_notshowin}"
    fi
  else
    item "Demo agent autostart state" "file not readable"
  fi
else
  item "Demo agent autostart state" "no desktop file found"
fi

demo_running=unknown
if command -v ps >/dev/null 2>&1; then
  if ps -eo args= 2>/dev/null | awk '$1 == "/usr/libexec/geoclue-2.0/demos/agent" { found=1 } END { exit !found }'; then
    demo_running=yes
  else
    demo_running=no
  fi
elif command -v pgrep >/dev/null 2>&1; then
  if pgrep -f '^/usr/libexec/geoclue-2\.0/demos/agent' >/dev/null 2>&1; then
    demo_running=yes
  else
    demo_running=no
  fi
else
  demo_running="unknown (no ps or pgrep)"
fi
item "Demo agent running" "$demo_running"
printf '  Note: the demo agent is an authorization agent, not a location requester.\n'
printf '  Hiding or stopping it does not disable GeoClue or prevent other clients\n'
printf '  from requesting location.\n'

kwinrc=""
if [ -n "${HOME:-}" ]; then
  kwinrc="$HOME/.config/kwinrc"
fi
if [ -n "$kwinrc" ] && [ -r "$kwinrc" ]; then
  night_color=$(awk '
    /^[[:space:]]*\[/ {
      sec=$0; sub(/^[[:space:]]*\[/, "", sec); sub(/\][[:space:]]*$/, "", sec); next
    }
    sec == "NightColor" && /=/ {
      k=$0; sub(/=.*/, "", k); gsub(/[[:space:]]/, "", k);
      v=$0; sub(/^[^=]*=/, "", v); gsub(/^[[:space:]]+|[[:space:]]+$/, "", v);
      if (k == "Active") active=v;
      if (k == "LatitudeAuto" || k == "LongitudeAuto" || k == "LatitudeFixed" || k == "LongitudeFixed") loc=1;
    }
    END {
      if (active == "") print "not configured in kwinrc";
      else printf "Active=%s, location keys=%s (values not printed)\n", active, (loc ? "present" : "absent");
    }
  ' "$kwinrc" 2>/dev/null || printf 'not readable\n')
  item "KDE Night Color" "$night_color"
else
  item "KDE Night Color" "kwinrc not found or not readable"
fi
if command -v ps >/dev/null 2>&1; then
  if ps -eo comm= 2>/dev/null | awk '$1 == "kded6" { found=1 } END { exit !found }'; then
    item "KDE kded6 running" "yes"
  else
    item "KDE kded6 running" "no"
  fi
else
  item "KDE kded6 running" "unknown (ps not available)"
fi
printf '  Note: KDE Night Light (kded6) has been observed to activate GeoClue; this is\n'
printf '  a hint about possible clients, not proof that a lookup occurred.\n'

section "Local blocking hints"
hosts_active=""
if [ -r /etc/hosts ]; then
  hosts_active=$(awk '{ line=$0; sub(/#.*/, "", line); if (tolower(line) ~ /beacondb/) print $0 }' /etc/hosts 2>/dev/null || true)
fi
if [ ! -r /etc/hosts ]; then
  item "/etc/hosts" "not readable"
elif [ -n "$hosts_active" ]; then
  hosts_count=$(printf '%s\n' "$hosts_active" | grep -c . || true)
  item "/etc/hosts" "$hosts_count active line(s) mention beacondb"
  printf '%s\n' "$hosts_active" | sed 's/^/  /'
  hosts_block=$(printf '%s\n' "$hosts_active" | awk '
    {
      if ($1 == "127.0.0.1" || $1 == "0.0.0.0" || $1 == "::1" || $1 == "::") local=1;
      else other=1;
    }
    END {
      if (local && !other) print "local/unspecified address (likely block or redirect)";
      else if (local && other) print "mix of local/unspecified and other addresses";
      else print "custom mapping";
    }
  ')
  item "Hosts entry type" "$hosts_block"
else
  item "/etc/hosts" "no active entries mention beacondb"
fi
printf '  Note: /etc/hosts, DNS, or firewall blocking only hides or fails egress. It\n'
printf '  does not change GeoClue configuration or prove that no past request ran.\n'

section "Recent journal evidence"
if command -v journalctl >/dev/null 2>&1; then
  user_raw=$(journalctl --user --no-pager -b 0 -o short-iso 2>/dev/null | grep -Ei 'geoclue|Geolocator' | grep -Ev 'sudo\[[0-9]+\]:' | tail -n 8 || true)
  if [ -n "$user_raw" ]; then
    printf 'User journal (current boot, last 8 matching lines, hostname removed):\n'
    printf '%s\n' "$user_raw" | awk '{ if (NF >= 2) { $2=""; sub(/^[ \t]+/, "") }; print }' | sed 's/^/  /'
  else
    printf 'User journal: no matching entries readable (or user journal unavailable).\n'
  fi

  sys_raw=$(journalctl -u geoclue.service --no-pager -o short-iso -n 80 2>&1 || true)
  sys_hint=no
  if printf '%s\n' "$sys_raw" | grep -qiE 'not seeing messages from other users|insufficient permissions|no journal files were opened|permission denied'; then
    sys_hint=yes
  fi
  sys_clean=$(printf '%s\n' "$sys_raw" | grep -Ev '^Hint:|^[[:space:]]+Users in groups|^[[:space:]]+Pass -q|^-- No entries --$|^$' || true)
  if [ -n "$sys_clean" ]; then
    printf 'System journal (geoclue.service, last matching lines, hostname removed):\n'
    printf '%s\n' "$sys_clean" | tail -n 8 | awk '{ if (NF >= 2) { $2=""; sub(/^[ \t]+/, "") }; print }' | sed 's/^/  /'
  elif [ "$sys_hint" = "yes" ]; then
    printf 'System journal: geoclue.service entries not readable without root (skipped).\n'
  else
    printf 'System journal: no geoclue.service entries visible (may require root).\n'
  fi
else
  printf 'journalctl not available; journal skipped.\n'
fi
printf '  Note: GeoClue does not log its outgoing request at the default log level.\n'
printf '  Journal excerpts may contain personal identifiers; sanitize before publishing.\n'

section "Assessment"
if [ "$pkg_installed" = "yes" ] || [ "$binary_present" = "yes" ]; then
  installed=yes
else
  installed=no
fi

exit_code=0
verdict=""
if [ "$installed" = "no" ]; then
  exit_code=0
  verdict="No GeoClue installation found; no GeoClue/BeaconDB exposure detected."
elif [ "$web_path" = "static-only" ]; then
  exit_code=0
  verdict="GeoClue is installed, but WiFi source is disabled and static source is enabled; no WiFi/Web lookup source is created."
elif [ "$url_state" = "empty" ]; then
  exit_code=0
  verdict="GeoClue is installed, but the effective [wifi] url is empty; GeoClue disables WiFi and 3G sources."
elif [ "$eff_url_beacondb" = "yes" ]; then
  exit_code=1
  verdict="GeoClue is installed and configured for BeaconDB lookups (potentially affected)."
elif [ "$eff_url_beacondb" = "no" ]; then
  exit_code=0
  verdict="GeoClue is installed, but the effective locate URL is not BeaconDB."
else
  exit_code=1
  verdict="GeoClue is installed and the compiled default URL could not be verified; treat as potentially affected."
fi

item "GeoClue installed" "$installed"
item "WiFi/Web lookup source" "$web_path_desc"
item "Effective URL is BeaconDB" "$eff_url_beacondb"
item "Service active state" "$active_state (inactive does not remove risk; D-Bus activation can start it)"
item "Demo agent" "running=$demo_running, hidden=$demo_hidden"
item "Local hosts blocking" "$(if [ -n "$hosts_active" ]; then printf 'yes (%s line(s))' "$(printf '%s\n' "$hosts_active" | grep -c . || true)"; else printf 'no'; fi)"

printf '\nNote: This check reports configuration and potential exposure. It cannot\n'
printf 'prove that a past request was sent without logs or a capture. Use\n'
printf 'probe-geoclue.sh for one controlled request and collect-geoclue-evidence.sh\n'
printf 'to gather local evidence.\n'
printf '\nVerdict: %s\n' "$verdict"
exit "$exit_code"
