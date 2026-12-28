#!/usr/bin/env python3
"""Unrelated system-bus peer: print GeoClue PropertiesChanged signals."""
import sys, time, gi
gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib

def iso():
    return time.strftime("%Y-%m-%dT%H:%M:%S%z")

def on_signal(conn, sender, path, iface, signal, params, *args):
    print(f"{iso()} OBSERVER sender={sender} path={path} iface={iface} member={signal} payload={params.print_(True)}", flush=True)

bus = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)
print(f"{iso()} OBSERVER unique_name={bus.get_unique_name()}", flush=True)
bus.signal_subscribe(
    "org.freedesktop.GeoClue2",
    "org.freedesktop.DBus.Properties",
    "PropertiesChanged",
    None,
    None,
    Gio.DBusSignalFlags.NONE,
    on_signal,
    None,
    None)
loop = GLib.MainLoop()
GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, 15, loop.quit)
loop.run()
