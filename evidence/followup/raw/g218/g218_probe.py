#!/usr/bin/env python3
"""Controlled GeoClue client to reproduce issue #218 below-threshold leak."""
import sys, time, gi
gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib

def iso():
    return time.strftime("%Y-%m-%dT%H:%M:%S%z")

def log(*a):
    print(f"{iso()}", *a, flush=True)

bus = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)
log("PROBE unique_name=", bus.get_unique_name())

def call(path, iface, method, params=None, reply=None, timeout=15000):
    return bus.call_sync(
        "org.freedesktop.GeoClue2", path, iface, method, params,
        GLib.VariantType.new(reply) if reply else None,
        Gio.DBusCallFlags.NONE, timeout, None)

def get_props(path, iface):
    return call(path, "org.freedesktop.DBus.Properties", "GetAll",
                GLib.Variant("(s)", (iface,)), "(a{sv})").unpack()[0]

def get_loc_props(loc_path):
    p = get_props(loc_path, "org.freedesktop.GeoClue2.Location")
    return {k: p.get(k) for k in ("Latitude", "Longitude", "Accuracy", "Description", "Timestamp")}

def set_prop(path, iface, name, sig, value):
    call(path, "org.freedesktop.DBus.Properties", "Set",
         GLib.Variant("(ssv)", (iface, name, GLib.Variant(sig, value))))

r = call("/org/freedesktop/GeoClue2/Manager", "org.freedesktop.GeoClue2.Manager",
         "CreateClient", None, "(o)")
client_path = r.unpack()[0]
log("CLIENT path=", client_path)
for name, sig, val in [
    ("DesktopId", "s", "geoclue-demo-agent"),
    ("RequestedAccuracyLevel", "u", 6),
    ("DistanceThreshold", "u", 10000),
    ("TimeThreshold", "u", 300),
]:
    set_prop(client_path, "org.freedesktop.GeoClue2.Client", name, sig, val)
    log(f"SET {name}={val!r}")
log("CLIENT props after Set:", get_props(client_path, "org.freedesktop.GeoClue2.Client"))

loop = GLib.MainLoop()
state = {"loc_events": [], "waiting": True}

def on_loc(conn, sender, path, iface, signal, params, *args):
    old, new = params.unpack()
    log(f"SIGNAL LocationUpdated old={old} new={new}")
    state["loc_events"].append((old, new))
    try:
        log("LOCATION props:", get_loc_props(new))
    except Exception as e:
        log("LOCATION props error:", e)
    state["waiting"] = False
    loop.quit()

bus.signal_subscribe("org.freedesktop.GeoClue2", "org.freedesktop.GeoClue2.Client",
                     "LocationUpdated", client_path, None,
                     Gio.DBusSignalFlags.NONE, on_loc)

def wait_first(timeout=35):
    state["waiting"] = True
    deadline = time.time() + timeout
    def tick():
        if not state["waiting"]:
            return False
        if time.time() > deadline:
            log("TIMEOUT waiting LocationUpdated")
            loop.quit()
            return False
        return True
    t = GLib.timeout_add(250, tick)
    loop.run()
    GLib.source_remove(t)
    return state["loc_events"][-1][1] if state["loc_events"] else None

log("START #1")
call(client_path, "org.freedesktop.GeoClue2.Client", "Start")
loc1 = wait_first(35)
log("AFTER START #1 loc_path=", loc1, "events=", len(state["loc_events"]))
if loc1:
    log("LOCATION #1 props:", get_loc_props(loc1))

log("STOP #1")
call(client_path, "org.freedesktop.GeoClue2.Client", "Stop")
log("CLIENT props after Stop:", get_props(client_path, "org.freedesktop.GeoClue2.Client"))
time.sleep(1)

log("START #2 (thresholds Distance=10000m Time=300s; expect below-threshold update)")
events_before = len(state["loc_events"])
call(client_path, "org.freedesktop.GeoClue2.Client", "Start")
# Do not expect LocationUpdated; poll old location for mutation for 20s.
end = time.time() + 20
last_sig = None
while time.time() < end:
    # process any pending main-loop events briefly
    ctx = GLib.MainContext.default()
    while ctx.pending():
        ctx.iteration(False)
    try:
        if loc1:
            cur = get_loc_props(loc1)
            if cur != last_sig:
                log("POLL old loc props:", cur)
                last_sig = cur
    except Exception as e:
        log("POLL old loc error:", e)
    if len(state["loc_events"]) > events_before:
        log("UNEXPECTED LocationUpdated on #2")
        break
    time.sleep(1)
log("AFTER START #2 loc_events_delta=", len(state["loc_events"]) - events_before)
log("CLIENT props after #2:", get_props(client_path, "org.freedesktop.GeoClue2.Client"))

log("STOP #2")
try:
    call(client_path, "org.freedesktop.GeoClue2.Client", "Stop")
    log("STOP #2 OK")
except Exception as e:
    log("STOP #2 err:", e)
try:
    call("/org/freedesktop/GeoClue2/Manager", "org.freedesktop.GeoClue2.Manager",
         "DeleteClient", GLib.Variant("(o)", (client_path,)))
    log("DELETECLIENT OK path=", client_path)
except Exception as e:
    log("DELETECLIENT err:", e)
log("DONE")
