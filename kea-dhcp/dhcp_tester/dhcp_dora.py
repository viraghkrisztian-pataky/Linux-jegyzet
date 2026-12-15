#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Python port of DHCP_DORA.ps1. Uses UDP sockets; no Scapy or Npcap."""
import argparse, ipaddress, os, random, socket, struct, sys, time
try:
    import psutil
except ImportError:
    psutil = None

COOKIE = b"\x63\x82\x53\x63"
BROADCAST = "255.255.255.255"

def admin():
    if os.name == "nt":
        try:
            import ctypes
            return bool(ctypes.windll.shell32.IsUserAnAdmin())
        except Exception:
            return False
    return hasattr(os, "geteuid") and os.geteuid() == 0

def adapters():
    if psutil is None:
        raise RuntimeError("Hiányzik a psutil. Telepítés: py -m pip install psutil")
    stats, result = psutil.net_if_stats(), []
    for name, addrs in psutil.net_if_addrs().items():
        ip, mac = None, "-"
        for a in addrs:
            if a.family == socket.AF_INET and not a.address.startswith("127."):
                ip = a.address
            elif a.family == getattr(psutil, "AF_LINK", object()):
                mac = a.address
        if ip:
            try: idx = socket.if_nametoindex(name)
            except OSError: idx = 0
            result.append({"name": name, "index": idx, "ip": ip, "mac": mac,
                           "status": "Up" if stats.get(name) and stats[name].isup else "Down"})
    return result

def select_adapter(alias=None, index=None):
    items = adapters()
    if alias is not None:
        found = [x for x in items if x["name"].lower() == alias.lower()]
    elif index is not None:
        found = [x for x in items if x["index"] == index]
    else:
        print("\nElérhető IPv4 hálózati adapterek:")
        for n, x in enumerate(items, 1):
            print(f' {n}. {x["name"]} | Index: {x["index"]} | IP: {x["ip"]} | MAC: {x["mac"]} | {x["status"]}')
        while True:
            try:
                n = int(input("\nVálaszd ki az interfészt (sorszám): "))
                if 1 <= n <= len(items): return items[n-1]
            except ValueError: pass
            print("Érvénytelen választás.")
    if not found: raise RuntimeError("A megadott adapter nem található vagy nincs IPv4-címe.")
    return found[0]

def build_packet(msg, mac, xid, broadcast=True, ciaddr="0.0.0.0", requested=None, server=None):
    p = bytearray(300)
    p[0:4] = b"\x01\x01\x06\x00"
    p[4:8] = xid
    if broadcast and msg != 7: p[10:12] = b"\x80\x00"
    if ciaddr != "0.0.0.0": p[12:16] = ipaddress.IPv4Address(ciaddr).packed
    p[28:34], p[236:240] = mac, COOKIE
    o = 240
    p[o:o+3] = bytes((53, 1, msg)); o += 3
    if requested:
        p[o:o+6] = bytes((50, 4)) + ipaddress.IPv4Address(requested).packed; o += 6
    if server:
        p[o:o+6] = bytes((54, 4)) + ipaddress.IPv4Address(server).packed; o += 6
    if msg in (1, 3):
        p[o:o+7] = bytes((55, 5, 1, 3, 6, 15, 51)); o += 7
    p[o] = 255
    return bytes(p)

def parse_options(data):
    out, i = {}, 240
    if len(data) < 240 or data[236:240] != COOKIE: return out
    while i < len(data):
        code = data[i]; i += 1
        if code == 255: break
        if code == 0: continue
        if i >= len(data): break
        ln = data[i]; i += 1
        if i + ln > len(data): break
        v = data[i:i+ln]; i += ln
        if code == 1 and ln == 4: out["mask"] = str(ipaddress.IPv4Address(v))
        elif code == 3 and ln >= 4: out["router"] = str(ipaddress.IPv4Address(v[:4]))
        elif code == 6 and ln >= 4 and ln % 4 == 0:
            out["dns"] = ", ".join(str(ipaddress.IPv4Address(v[j:j+4])) for j in range(0, ln, 4))
        elif code == 51 and ln == 4: out["lease"] = struct.unpack("!I", v)[0]
        elif code == 53 and ln == 1: out["type"] = v[0]
        elif code == 54 and ln == 4: out["server"] = str(ipaddress.IPv4Address(v))
    return out

def receive(sock, xid, timeout):
    end = time.monotonic() + timeout
    while True:
        remain = end - time.monotonic()
        if remain <= 0: return None
        sock.settimeout(remain)
        try: data, _ = sock.recvfrom(4096)
        except socket.timeout: return None
        if len(data) < 240 or data[4:8] != xid: continue
        opts = parse_options(data)
        typ = opts.get("type")
        return {"yiaddr": str(ipaddress.IPv4Address(data[16:20])),
                "type": typ, "name": {2:"DHCPOFFER",5:"DHCPACK",6:"DHCPNAK"}.get(typ, f"Type({typ})"),
                "server": opts.get("server"), "mask": opts.get("mask"),
                "router": opts.get("router"), "dns": opts.get("dns"), "lease": opts.get("lease")}

def main():
    ap = argparse.ArgumentParser(description="DHCP DORA tesztelő – DHCP_DORA.ps1 Python változata")
    g = ap.add_mutually_exclusive_group()
    g.add_argument("-i", "--interface", help="Adapter neve/aliasa")
    g.add_argument("-I", "--interface-index", type=int, help="Adapter indexe")
    ap.add_argument("-c", "--count", type=int, default=5, help="Kliensek száma (1-254)")
    ap.add_argument("--no-broadcast-flag", action="store_true")
    ap.add_argument("--release-after", action="store_true")
    ap.add_argument("-t", "--timeout", type=int, default=5, help="Timeout másodpercben (1-60)")
    a = ap.parse_args()
    if not admin(): raise RuntimeError("A programot rendszergazdaként kell futtatni.")
    if not 1 <= a.count <= 254: raise ValueError("A --count értéke 1 és 254 között lehet.")
    if not 1 <= a.timeout <= 60: raise ValueError("A --timeout értéke 1 és 60 között lehet.")
    nic = select_adapter(a.interface, a.interface_index)
    send = socket.socket(socket.AF_INET, socket.SOCK_DGRAM, socket.IPPROTO_UDP)
    recv = socket.socket(socket.AF_INET, socket.SOCK_DGRAM, socket.IPPROTO_UDP)
    results = []
    try:
        send.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
        send.bind((nic["ip"], 0))
        recv.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
        recv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        recv.bind(("0.0.0.0", 68))
        print("="*64)
        print(f'DHCP DORA teszt ({a.count} generált MAC-cím)')
        print(f'Interfész: {nic["name"]} (Index: {nic["index"]}) | Helyi IP: {nic["ip"]}')
        print(f'BroadcastFlag: {"OFF" if a.no_broadcast_flag else "ON"} | Release utána: {"IGEN" if a.release_after else "NEM"}')
        print("="*64)
        rng = random.SystemRandom()
        for n in range(1, a.count+1):
            mac = bytearray(rng.getrandbits(8) for _ in range(6))
            mac[0] = (mac[0] & 0xFE) | 0x02
            xid = bytes(rng.getrandbits(8) for _ in range(4))
            macstr = ":".join(f"{b:02X}" for b in mac)
            print(f'\n[{n}/{a.count}] Kliens MAC: {macstr} (XID: 0x{xid.hex().upper()})')
            send.sendto(build_packet(1, bytes(mac), xid, not a.no_broadcast_flag), (BROADCAST, 67))
            offer = receive(recv, xid, a.timeout)
            if not offer or offer["type"] != 2:
                print(" [O] OFFER: TIMEOUT (nem érkezett ajánlat)")
                results.append([n, macstr, "TIMEOUT (Offer)", "-", "-", "-", "-", "-", "-"])
                continue
            server = offer["server"] or BROADCAST
            print(f' [O] OFFER -> IP: {offer["yiaddr"]} | Szerver: {server}')
            req = build_packet(3, bytes(mac), xid, not a.no_broadcast_flag,
                               requested=offer["yiaddr"], server=server)
            send.sendto(req, (BROADCAST, 67))
            ack = receive(recv, xid, a.timeout)
            if not ack:
                print(" [A] ACK: TIMEOUT")
                results.append([n, macstr, "TIMEOUT (Ack)", offer["yiaddr"], server, "-", "-", "-", "-"])
                continue
            if ack["type"] == 5:
                status = "DORA OK (ACK)"
                print(f' [A] DHCPACK -> {ack["yiaddr"]} (Lease: {ack["lease"]} mp)')
            else:
                status = f'FAILED ({ack["name"]})'
                print(f' [A] {ack["name"]} -> elutasított kérés')
            if a.release_after and ack["type"] == 5:
                rel = build_packet(7, bytes(mac), xid, False, ciaddr=ack["yiaddr"], server=server)
                send.sendto(rel, (server, 67))
                status += " + Released"
                print(" [-] DHCPRELEASE elküldve")
            results.append([n, macstr, status, ack["yiaddr"], server,
                            ack["mask"] or "-", ack["router"] or "-", ack["dns"] or "-",
                            ack["lease"] if ack["lease"] is not None else "-"])
            if n < a.count: time.sleep(0.3)
    finally:
        send.close(); recv.close()
    headers = ["#", "ClientMAC", "DORA_Status", "AssignedIP", "ServerIP", "SubnetMask", "Gateway", "DNS", "LeaseTimeSec"]
    print("\nÖsszesített DORA eredmények:")
    widths = [max(len(h), *(len(str(r[i])) for r in results)) for i, h in enumerate(headers)]
    print(" | ".join(h.ljust(widths[i]) for i, h in enumerate(headers)))
    print("-+-".join("-"*w for w in widths))
    for r in results: print(" | ".join(str(v).ljust(widths[i]) for i, v in enumerate(r)))
    ok = sum(str(r[2]).startswith("DORA OK") for r in results)
    print(f"\nEredmény: {ok}/{len(results)} sikeres DORA folyamat.")
    return 0

if __name__ == "__main__":
    try: raise SystemExit(main())
    except KeyboardInterrupt: print("\nA tesztet megszakították."); raise SystemExit(130)
    except Exception as e: print(f"\nHIBA: {e}", file=sys.stderr); raise SystemExit(1)
