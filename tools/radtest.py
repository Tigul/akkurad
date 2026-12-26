#!/usr/bin/env python3
"""Prüft, ob das Rad Akku und Kilometer per Bluetooth herausgibt.

    pip install bleak
    python radtest.py               # Rad einschalten, Tenways-App schließen
    python radtest.py --selbsttest  # ohne Rad und ohne bleak

Protokoll: tenways-bridge, MIT, (c) 2026 Stein Milder
https://github.com/stein155/tenways-bridge
"""
import argparse
import asyncio
import sys

WRITE = "6e400002-b5a3-f393-e0a9-e50e24dcca9e"
NOTIFY = "6e400003-b5a3-f393-e0a9-e50e24dcca9e"
STATUS = bytes([0x07, 0x11, 0x12, 0x13, 0x14, 0x15, 0x16, 0x17, 0x21, 0x1A, 0x2D])


def crc16(data: bytes) -> int:
    crc = 0xFFFF
    for byte in data:
        crc ^= byte
        for _ in range(8):
            crc = (crc >> 1) ^ 0xA001 if crc & 1 else crc >> 1
    return crc


def request(fields: bytes) -> bytes:
    body = bytes([0x52, len(fields)]) + fields
    return body + crc16(body).to_bytes(2, "little") + b"\x45"


def take_frames(buffer: bytearray) -> list[dict[int, bytes]]:
    """Holt alle vollständigen, gültigen Frames aus dem Puffer."""
    frames = []
    while (start := buffer.find(0x52)) >= 0:
        del buffer[:start]
        if len(buffer) < 2 or len(buffer) < buffer[1] + 5:
            return frames
        end = 2 + buffer[1]
        if buffer[end + 2] != 0x45:
            del buffer[0]
            continue
        crc = bytes(buffer[end:end + 2])
        # Das CGO600 Pro sendet das niedrige CRC-Byte zuerst, das CGO600 das hohe.
        if crc16(bytes(buffer[:end])) in (int.from_bytes(crc, "big"), int.from_bytes(crc, "little")):
            fields, pos = {}, 2
            while pos + 2 <= end and pos + 2 + buffer[pos + 1] <= end:
                size = buffer[pos + 1]
                fields[buffer[pos]] = bytes(buffer[pos + 2:pos + 2 + size])
                pos += 2 + size
            frames.append(fields)
        del buffer[:end + 3]
    buffer.clear()
    return frames


def values(fields: dict[int, bytes]) -> dict[str, float]:
    def number(key: int) -> int | None:
        raw = fields.get(key, b"")
        return None if not raw or (len(raw) > 1 and set(raw) == {0xFF}) else int.from_bytes(raw, "big")

    result = {}
    if (battery := number(0x1A)) is not None and battery <= 100:
        result["Akku %"] = battery
    for key, name in ((0x17, "Gesamt km"), (0x14, "Strecke km")):
        if (raw := number(key)) is not None:
            result[name] = raw / 10
    # Der Wert kann mit 0x0000 aufgefüllt sein; 0xFFFF heißt: nicht bekannt.
    reach = fields.get(0x16, b"")
    if len(reach) >= 4 and reach[2:4] == b"\x00\x00":
        reach = reach[:2]
    if len(reach) >= 2 and set(reach) != {0xFF}:
        result["Reichweite km"] = int.from_bytes(reach, "big") / 10
    return result


async def run(seconds: int) -> int:
    from bleak import BleakClient, BleakScanner

    print("Suche 15 Sekunden nach dem Rad …")
    devices = await BleakScanner.discover(timeout=15, return_adv=True)
    named = [(d, a.local_name or d.name or "") for d, a in devices.values()]
    bikes = [(d, n) for d, n in named if "CGO" in n.upper() or "TENWAYS" in n.upper()]
    if not bikes:
        print("Kein Rad gefunden. Gesehene Geräte:", ", ".join(sorted({n for _, n in named if n})) or "keine")
        return 1
    device, name = bikes[0]
    print(f"Verbinde mit {name} …")

    buffer, latest, chunks = bytearray(), {}, 0

    def on_data(_, data: bytearray) -> None:
        nonlocal chunks
        chunks += 1
        print("  ←", data.hex(" "))
        if data.startswith(b"AT+"):
            print("  Das Display meldet einen Fehler:", data.decode("ascii", "replace").strip())
            return
        buffer.extend(data)
        for frame in take_frames(buffer):
            latest.update(values(frame))

    async with BleakClient(device) as client:
        writer = client.services.get_characteristic(WRITE)
        if writer is None or client.services.get_characteristic(NOTIFY) is None:
            print("Das Rad nutzt ein anderes Protokoll. Vorhandene Dienste:")
            for service in client.services:
                print("  ", service.uuid)
            return 2
        await client.start_notify(NOTIFY, on_data)
        for _ in range(max(1, seconds // 3)):
            await client.write_gatt_char(writer, request(STATUS), response="write-without-response" not in writer.properties)
            await asyncio.sleep(3)

    if "Akku %" in latest and "Gesamt km" in latest:
        print("\nKlappt:", ", ".join(f"{k}: {v}" for k, v in latest.items()))
        if "Reichweite km" not in latest:
            print("Eine Reichweite meldet das Rad gerade nicht.")
        return 0
    print(f"\nKeine vollständigen Werte ({chunks} Antworten, gelesen: {latest or 'nichts'}).")
    return 3


def selftest() -> None:
    assert request(bytes([0xD2])) == bytes.fromhex("5201d251dc45")
    body = bytes([0x52, 9, 0x1A, 1, 63, 0x17, 4, 0, 0, 0x30, 0x39])
    for order in ("little", "big"):
        frame = body + crc16(body).to_bytes(2, order) + b"\x45"
        buffer = bytearray(b"\x00" + frame[:5])
        assert take_frames(buffer) == []
        buffer.extend(frame[5:])
        assert values(take_frames(buffer)[0]) == {"Akku %": 63, "Gesamt km": 1234.5}
    assert values({0x16: b"\x02\x26\x00\x00"}) == {"Reichweite km": 55}
    assert values({0x16: b"\xff\xff"}) == {}
    print("Selbsttest bestanden")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Liest Akku und Kilometer vom Rad")
    parser.add_argument("--sekunden", type=int, default=15, help="Dauer der Messung")
    parser.add_argument("--selbsttest", action="store_true")
    args = parser.parse_args()
    if args.selbsttest:
        selftest()
    else:
        try:
            sys.exit(asyncio.run(run(args.sekunden)))
        except ImportError:
            sys.exit("bleak fehlt: pip install bleak")
