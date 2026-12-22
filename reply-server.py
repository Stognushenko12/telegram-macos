import signal
from gi.repository import Gio, GLib
XML = """<node><interface name='org.freedesktop.Notifications'>
<method name='GetCapabilities'><arg type='as' direction='out'/></method>
<method name='Notify'><arg type='s' direction='in'/><arg type='u' direction='in'/><arg type='s' direction='in'/><arg type='s' direction='in'/><arg type='s' direction='in'/><arg type='as' direction='in'/><arg type='a{sv}' direction='in'/><arg type='i' direction='in'/><arg type='u' direction='out'/></method>
<method name='CloseNotification'><arg type='u' direction='in'/></method></interface></node>"""
NAME, PATH = "org.freedesktop.Notifications", "/org/freedesktop/Notifications"
bus = Gio.bus_get_sync(Gio.BusType.SESSION)
shown = {}
def count(): open("/tmp/reply-count", "w").write(str(len(shown)))
def call(_, __, ___, ____, method, args, invocation):
    if method == "GetCapabilities": invocation.return_value(GLib.Variant("(as)", (["actions", "body", "inline-reply"],)))
    elif method == "Notify":
        actions = args.unpack()[5]; assert "inline-reply" in actions, actions
        shown[41] = actions; count(); invocation.return_value(GLib.Variant("(u)", (41,)))
    else:
        i = args.unpack()[0]; shown.pop(i, None); count(); invocation.return_value(None)
        bus.emit_signal(None, PATH, NAME, "NotificationClosed", GLib.Variant("(uu)", (i, 3)))
def reply(*_):
    bus.emit_signal(None, PATH, NAME, "NotificationReplied", GLib.Variant("(us)", (41, "да"))); return True
bus.register_object(PATH, Gio.DBusNodeInfo.new_for_xml(XML).interfaces[0], call, None, None)
Gio.bus_own_name_on_connection(bus, NAME, Gio.BusNameOwnerFlags.REPLACE, None, None)
GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGUSR1, reply)
count(); GLib.MainLoop().run()
