#!/usr/bin/env bash
# probe-geoclue.sh - trigger one controlled GeoClue location request.
#
# This is an active probe: it asks GeoClue for location and may send nearby
# Wi-Fi data to the configured location service. It changes no configuration.

set -u
LC_ALL=C

usage() {
  cat <<'EOF'
Usage: probe-geoclue.sh [--yes] [--no-agent] [--desktop-id ID] [--accuracy N] [--help]

Send one location request to GeoClue on the system D-Bus and print the result.
GeoClue may scan nearby Wi-Fi networks and send their BSSIDs and SSIDs to the
configured location service. No configuration is changed.

Defaults:
  --desktop-id geoclue-demo-agent  whitelisted GeoClue demo agent ID
  --accuracy 6                     STREET (4=CITY, 5=NEIGHBORHOOD, 6=STREET, 8=EXACT)

GeoClue 2.7.2 waits for an authorization agent before CreateClient returns.
If no /usr/libexec/geoclue-2.0/demos/agent process is running, the script
starts one for the duration of the probe and stops it afterward. Pass
--no-agent to leave the agent alone.

Options:
  -y, --yes             Do not ask for confirmation. Required when stdin is
                        not a terminal.
      --no-agent        Do not start the demo agent if none is running.
      --desktop-id ID   DesktopId sent to GeoClue (default: geoclue-demo-agent).
      --accuracy N      RequestedAccuracyLevel from 1 to 8 (default: 6).
  -h, --help            Show this help and exit.

The probe sets DistanceThreshold=0 and TimeThreshold=0, waits up to 40 seconds
for LocationUpdated, prints the returned location properties and elapsed time,
then calls Stop and DeleteClient. The returned location may be coarse, for
example an IP fallback with a large accuracy radius.

Exit codes:
  0  Location received, or confirmation declined before requesting
  1  Request failed, timed out, or was interrupted
  2  Usage error or missing Python/Gio dependency

Requirements:
  python3 and Python Gio bindings (Debian/Ubuntu package: python3-gi).
EOF
}

desktop_id=geoclue-demo-agent
accuracy=6
assume_yes=0
start_agent=1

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
    --no-agent)
      start_agent=0
      shift
      ;;
    --desktop-id)
      if [ "$#" -lt 2 ]; then
        printf 'error: --desktop-id requires a value\n' >&2
        exit 2
      fi
      desktop_id=$2
      shift 2
      ;;
    --desktop-id=*)
      desktop_id=${1#*=}
      shift
      ;;
    --accuracy)
      if [ "$#" -lt 2 ]; then
        printf 'error: --accuracy requires a value\n' >&2
        exit 2
      fi
      accuracy=$2
      shift 2
      ;;
    --accuracy=*)
      accuracy=${1#*=}
      shift
      ;;
    *)
      printf 'error: unknown option: %s\n' "$1" >&2
      printf 'Try --help for usage.\n' >&2
      exit 2
      ;;
  esac
done

if [ -z "$desktop_id" ]; then
  printf 'error: --desktop-id must not be empty\n' >&2
  exit 2
fi
case "$accuracy" in
  ''|*[!0-9]*)
    printf 'error: --accuracy must be an integer from 1 to 8\n' >&2
    exit 2
    ;;
esac
if [ "$accuracy" -lt 1 ] || [ "$accuracy" -gt 8 ]; then
  printf 'error: --accuracy must be an integer from 1 to 8\n' >&2
  exit 2
fi

if ! command -v python3 >/dev/null 2>&1; then
  printf 'error: python3 is required but was not found.\n' >&2
  printf 'Install python3 (Debian/Ubuntu: sudo apt install python3).\n' >&2
  exit 2
fi

if ! python3 -c 'import gi; gi.require_version("Gio", "2.0"); from gi.repository import Gio' >/dev/null 2>&1; then
  printf 'error: Python Gio bindings (python3-gi) are required but could not be imported.\n' >&2
  printf 'Install them with: sudo apt install python3-gi\n' >&2
  exit 2
fi

if [ "$assume_yes" -ne 1 ]; then
  if [ -t 0 ]; then
    printf 'This will request one location from GeoClue and may send nearby Wi-Fi data to the configured location service. Continue? [y/N] '
    IFS= read -r reply || reply=""
    case "$reply" in
      [yY]|[yY][eE][sS])
        ;;
      *)
        printf 'Aborted; no location request was sent.\n'
        exit 0
        ;;
    esac
  else
    printf 'error: confirmation required; pass --yes when not running interactively.\n' >&2
    exit 2
  fi
fi

# GeoClue waits for an authorization agent for the user before returning a
# client. If the demo agent is hidden or stopped, start it temporarily so the
# probe can run. It is a user-session helper, not a system configuration change.
agent_pid=""
cleanup_agent() {
  if [ -n "$agent_pid" ]; then
    kill "$agent_pid" 2>/dev/null || true
    wait "$agent_pid" 2>/dev/null || true
    agent_pid=""
  fi
}
trap cleanup_agent EXIT INT TERM
if [ "$start_agent" -eq 1 ] && [ -x /usr/libexec/geoclue-2.0/demos/agent ] && ! pgrep -f '^/usr/libexec/geoclue-2.0/demos/agent$' >/dev/null 2>&1; then
  printf 'No GeoClue demo agent is running; starting a temporary one for this probe.\n'
  /usr/libexec/geoclue-2.0/demos/agent >/dev/null 2>&1 &
  agent_pid=$!
  sleep 1
  if ! kill -0 "$agent_pid" 2>/dev/null; then
    agent_pid=""
  fi
fi

python3 - "$desktop_id" "$accuracy" <<'PY'
import signal
import sys
import time

try:
    import gi
    gi.require_version("Gio", "2.0")
    from gi.repository import Gio, GLib
except Exception as exc:
    print(f"error: could not load Python Gio bindings: {exc}", file=sys.stderr)
    print("Install them with: sudo apt install python3-gi", file=sys.stderr)
    sys.exit(2)

desktop_id = sys.argv[1]
try:
    accuracy = int(sys.argv[2])
except (ValueError, IndexError):
    print("error: accuracy argument is not an integer", file=sys.stderr)
    sys.exit(2)

WAIT_SECONDS = 40
CALL_TIMEOUT_MS = 10000
CLIENT_IFACE = "org.freedesktop.GeoClue2.Client"
LOCATION_IFACE = "org.freedesktop.GeoClue2.Location"
MANAGER_PATH = "/org/freedesktop/GeoClue2/Manager"
MANAGER_IFACE = "org.freedesktop.GeoClue2.Manager"


def iso_now():
    return time.strftime("%Y-%m-%dT%H:%M:%S%z")


def say(message):
    print(f"{iso_now()} {message}", flush=True)


def main():
    try:
        bus = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)
    except Exception as exc:
        print(f"error: cannot connect to the system D-Bus: {exc}", file=sys.stderr)
        return 1

    def call(obj, iface, method, params=None, reply_type=None):
        return bus.call_sync(
            "org.freedesktop.GeoClue2",
            obj,
            iface,
            method,
            params,
            GLib.VariantType.new(reply_type) if reply_type else None,
            Gio.DBusCallFlags.NONE,
            CALL_TIMEOUT_MS,
            None,
        )

    loop = GLib.MainLoop()
    client_path = None
    signal_sources = []
    state = {
        "received": False,
        "timed_out": False,
        "interrupted": False,
        "location": None,
        "location_error": None,
    }
    start_mono = None

    def on_location_updated(conn, sender, path, iface, signal_name, params):
        if path != client_path:
            return
        old_path, new_path = params.unpack()
        say(f"LocationUpdated: {old_path} -> {new_path}")
        try:
            props = call(
                new_path,
                "org.freedesktop.DBus.Properties",
                "GetAll",
                GLib.Variant("(s)", (LOCATION_IFACE,)),
                "(a{sv})",
            ).unpack()[0]
            state["location"] = props
            state["received"] = True
        except Exception as exc:
            state["location_error"] = str(exc)
        loop.quit()

    def on_timeout():
        state["timed_out"] = True
        loop.quit()
        return False

    def on_signal(signum):
        state["interrupted"] = True
        loop.quit()
        return False

    exit_code = 1
    try:
        say("Creating GeoClue client")
        result = call(MANAGER_PATH, MANAGER_IFACE, "CreateClient", None, "(o)")
        client_path = result.unpack()[0]
        say(f"Client created: {client_path}")

        properties = [
            ("DesktopId", GLib.Variant("s", desktop_id)),
            ("RequestedAccuracyLevel", GLib.Variant("u", accuracy)),
            ("DistanceThreshold", GLib.Variant("u", 0)),
            ("TimeThreshold", GLib.Variant("u", 0)),
        ]
        for name, variant in properties:
            call(
                client_path,
                "org.freedesktop.DBus.Properties",
                "Set",
                GLib.Variant("(ssv)", (CLIENT_IFACE, name, variant)),
            )
            say(f"Set {name}={variant.unpack()}")

        bus.signal_subscribe(
            None,
            CLIENT_IFACE,
            "LocationUpdated",
            client_path,
            None,
            Gio.DBusSignalFlags.NONE,
            on_location_updated,
        )

        signal_sources.append(
            GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGINT, on_signal)
        )
        signal_sources.append(
            GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, on_signal)
        )
        GLib.timeout_add_seconds(WAIT_SECONDS, on_timeout)

        say("Calling Start")
        start_mono = time.monotonic()
        call(client_path, CLIENT_IFACE, "Start")
        say(f"Start returned OK; waiting up to {WAIT_SECONDS}s for LocationUpdated")
        loop.run()

        elapsed = time.monotonic() - start_mono
        if state["received"]:
            say(f"Location received after {elapsed:.3f} s from Start")
            print("Location properties:")
            location = state["location"] or {}
            for key in sorted(location):
                print(f"  {key}: {location[key]}")
            print("Note: the returned location may be coarse, for example an IP fallback;")
            print("check Accuracy and Description before drawing conclusions.")
            exit_code = 0
        elif state["location_error"] is not None:
            say(
                "LocationUpdated received but reading Location properties failed after "
                f"{elapsed:.3f} s: {state['location_error']}"
            )
            exit_code = 1
        elif state["interrupted"]:
            say(f"Interrupted after {elapsed:.3f} s while waiting for LocationUpdated")
            exit_code = 1
        else:
            say(f"Timed out after {elapsed:.3f} s waiting for LocationUpdated")
            exit_code = 1
    except KeyboardInterrupt:
        say("Interrupted")
        exit_code = 1
    except Exception as exc:
        print(f"error: GeoClue request failed: {exc}", file=sys.stderr)
        print(
            "Check that geoclue-2.0 is installed, the system bus is available, "
            "and the service can be started. If CreateClient timed out, no "
            "authorization agent may be registered; let the script start the "
            "demo agent or run it without --no-agent.",
            file=sys.stderr,
        )
        exit_code = 1
    finally:
        if client_path is not None:
            try:
                call(client_path, CLIENT_IFACE, "Stop")
                say("Stop returned OK")
            except Exception as exc:
                say(f"Stop failed (continuing cleanup): {exc}")
            try:
                call(
                    MANAGER_PATH,
                    MANAGER_IFACE,
                    "DeleteClient",
                    GLib.Variant("(o)", (client_path,)),
                )
                say("DeleteClient returned OK")
            except Exception as exc:
                say(f"DeleteClient failed: {exc}")
        for source in signal_sources:
            try:
                GLib.source_remove(source)
            except Exception:
                pass
    return exit_code


if __name__ == "__main__":
    sys.exit(main())
PY
exit $?
