#!/usr/bin/env python3

import asyncio
import json
from dbus_next.aio import MessageBus
from dbus_next.service import ServiceInterface, method, signal


class NotificationServer(ServiceInterface):
    def __init__(self):
        super().__init__("org.freedesktop.Notifications")
        self._next_id = 1

    # Dipanggil otomatis oleh aplikasi atau `notify-send` saat notif masuk
    @method()
    def Notify(
        self,
        app_name: "s",
        replaces_id: "u",
        app_icon: "s",
        summary: "s",
        body: "s",
        actions: "as",
        hints: "a{sv}",
        expire_timeout: "i",
    ) -> "u":
        notif_id = replaces_id if replaces_id != 0 else self._next_id
        if replaces_id == 0:
            self._next_id += 1

        # Ambil hints seperti urgency (0 = low, 1 = normal, 2 = critical)
        clean_hints = {k: v.value for k, v in hints.items()}

        payload = {
            "id": notif_id,
            "app": app_name,
            "icon": app_icon,
            "summary": summary,
            "body": body,
            "actions": actions,
            "timeout": expire_timeout,
            "urgency": clean_hints.get("urgency", 1),
        }

        # Cetak 1 baris JSON + flush agar langsung terbaca eww deflisten
        print(json.dumps(payload), flush=True)
        return notif_id

    @method()
    def CloseNotification(self, id: "u"):
        self.NotificationClosed(id, 3)

    @method()
    def GetCapabilities(self) -> "as":
        return ["body", "actions", "persistence"]

    @method()
    def GetServerInformation(self) -> "ssss":
        return ["eww-notifd-py", "custom", "0.1.0", "1.2"]

    @signal()
    def NotificationClosed(self, id: "u", reason: "u") -> "uu":
        return [id, reason]

    @signal()
    def ActionInvoked(self, id: "u", action_key: "s") -> "us":
        return [id, action_key]


async def main():
    bus = await MessageBus().connect()
    server = NotificationServer()
    bus.export("/org/freedesktop/Notifications", server)

    # Klaim nama service (pastikan dunst mati dulu)
    await bus.request_name("org.freedesktop.Notifications")

    print(json.dumps({"status": "ready"}), flush=True)
    await asyncio.get_running_loop().create_future()


if __name__ == "__main__":
    asyncio.run(main())
