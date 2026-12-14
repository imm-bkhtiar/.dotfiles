#!/usr/bin/env python3
import json
import time
import dbus
import dbus.service
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib

NOTIF_BUS_NAME = "org.freedesktop.Notifications"
NOTIF_OBJ_PATH = "/org/freedesktop/Notifications"

notifications = []
next_id = 1

def emit():
    print(json.dumps(notifications, ensure_ascii=False), flush=True)

class NotificationServer(dbus.service.Object):
    def __init__(self, bus):
        bus_name = dbus.service.BusName(NOTIF_BUS_NAME, bus=bus)
        super().__init__(bus_name, NOTIF_OBJ_PATH)

    @dbus.service.method(NOTIF_BUS_NAME, in_signature="susssasa{sv}i", out_signature="u")
    def Notify(self, app_name, replaces_id, app_icon, summary, body, actions, hints, expire_timeout):
        global next_id, notifications
        notif_id = int(replaces_id) if replaces_id else next_id
        if not replaces_id:
            next_id += 1

        item = {
            "id": notif_id,
            "app": str(app_name),
            "summary": str(summary),
            "body": str(body),
            "time": time.strftime("%H:%M"),
        }

        # Ganti jika replaces_id sama, atau tambahkan ke paling atas
        notifications = [n for n in notifications if n["id"] != notif_id]
        notifications.insert(0, item)
        emit()
        return dbus.UInt32(notif_id)

    @dbus.service.method(NOTIF_BUS_NAME, in_signature="u", out_signature="")
    def CloseNotification(self, notif_id):
        global notifications
        notifications = [n for n in notifications if n["id"] != int(notif_id)]
        emit()

    @dbus.service.method(NOTIF_BUS_NAME, in_signature="", out_signature="as")
    def GetCapabilities(self):
        return ["body"]

    @dbus.service.method(NOTIF_BUS_NAME, in_signature="", out_signature="ssss")
    def GetServerInformation(self):
        return ("eww-notif-daemon", "custom", "0.1", "1.2")

if __name__ == "__main__":
    DBusGMainLoop(set_as_default=True)
    session_bus = dbus.SessionBus()
    server = NotificationServer(session_bus)
    emit()
    loop = GLib.MainLoop()
    loop.run()
