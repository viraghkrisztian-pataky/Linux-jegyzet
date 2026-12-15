# DHCP_DORA.ps1 — Dokumentáció

Önálló, külső modulokat nem igénylő PowerShell szkript, amely egy kiválasztott hálózati interfészen keresztül véletlenszerűen generált MAC-címekkel futtatja végig a teljes DHCP **DORA** (Discover, Offer, Request, Acknowledge) folyamatot, és táblázatba foglalja az eredményeket.

## Főbb jellemzők

* **Interfészhez kötött küldés:** A kiválasztott hálózati kártya IPv4-címéről indítja a kéréseket, miközben külön fogadó socketen figyeli a 68-as UDP porton érkező broadcast válaszokat.
* **Automatikus MAC-cím generálás:** Lépésenként egyedi, lokálisan adminisztrált unicast (LAA) MAC-címeket és tranzakcióazonosítókat (XID) hoz létre.
* **Teljes DORA folyamat és naplózás:** Élőben kiírja a folyamat minden szakaszát (`DISCOVER` → `OFFER` → `REQUEST` → `DHCPACK`/`DHCPNAK`), opcionálisan pedig `DHCPRELEASE` csomaggal azonnal fel is szabadítja a lefoglalt címeket.
* **Széles körű kompatibilitás:** Külső függőségek nélkül, ékezetmentes kimenettel fut Windows PowerShell 5.1 és PowerShell 7+ környezetben is.

## Paraméterek

| Paraméter | Típus | Kötelező | Alapértelmezett | Leírás |
| :--- | :--- | :---: | :--- | :--- |
| `-InterfaceAlias` | `string` | Igen* | — | A cél hálózati interfész neve (pl. `"Ethernet 3"`). |
| `-InterfaceIndex` | `int` | Igen* | — | A cél hálózati interfész indexe (pl. `5`). |
| `-Count` | `int` | Nem | `5` | A generálandó MAC-címek és tesztciklusok száma (`1–254`). |
| `-NoBroadcastFlag` | `switch` | Nem | `$false` | Kikapcsolja a DHCP csomag Broadcast flagjét (unicast választ kér). |
| `-ReleaseAfter` | `switch` | Nem | `$false` | A sikeres `DHCPACK` után `DHCPRELEASE` üzenettel visszaadja az IP-címet. |
| `-Timeout` | `int` | Nem | `5` | Várakozási idő másodpercben egy-egy válaszra (`1–60`). |

*\*Vagy az `-InterfaceAlias`, vagy az `-InterfaceIndex` megadása kötelező.*

## Használati példák

**Alapértelmezett futtatás (5 véletlen MAC-cím tesztelése):**
```powershell
.\DHCP_DORA.ps1 -InterfaceAlias "Ethernet 3"
```

**10 cím tesztelése interfészindex alapján, azonnali felszabadítással:**
```powershell
.\DHCP_DORA.ps1 -InterfaceIndex 5 -Count 10 -ReleaseAfter -Timeout 3
```

## Előfeltételek

* **Rendszergazdai jogosultság** ajánlott a helyi UDP 68-as port foglalásához.
* A **Windows Defender Tűzfalon** engedélyezni kell a bejövő UDP 68-as portú forgalmat, ellenkező esetben a szerver válaszai `TIMEOUT` hibával elakadhatnak.
## Eredmény

![powershell](./DHCP_DORA.png)

![wireshark](./DHCP_DORA-ws.png)

![wireshark](./DHCP_DORA-srv.png)
# DHCP DORA Tester – Python változat

A program a megadott `DHCP_DORA.ps1` logikáját követi: DHCPDISCOVER, DHCPOFFER, DHCPREQUEST, DHCPACK/NAK, opcionális DHCPRELEASE.

## Fontos
UDP socketeket használ, nem Scapy-t, raw Ethernetet vagy Npcap-et. A generált MAC a DHCP/BOOTP `CHADDR` mezőbe kerül; a tényleges Ethernet forrás-MAC továbbra is a kiválasztott adapter MAC-címe. Ez megegyezik az eredeti PowerShell-program viselkedésével.

## Követelmények
- Windows Server 2025
- Rendszergazdai futtatás
- Python 3.10+ és `psutil` a forrásból futtatáshoz
- EXE futtatásához nem kell Python; Npcap nem szükséges.

## Futtatás
```powershell
py -m pip install psutil
py .\dhcp_dora.py
py .\dhcp_dora.py -i "Ethernet 2"
py .\dhcp_dora.py -I 5 -c 10 --release-after
py .\dhcp_dora.py -i "Ethernet 2" --no-broadcast-flag -t 10
```

## Kapcsolók
- `-i, --interface`: adapter neve
- `-I, --interface-index`: adapter indexe
- `-c, --count`: kliensek száma, 1–254 (alap: 5)
- `--no-broadcast-flag`: BOOTP broadcast flag kikapcsolása
- `--release-after`: sikeres ACK után DHCPRELEASE
- `-t, --timeout`: válaszvárakozás másodpercben, 1–60 (alap: 5)

## EXE készítése
Python 3.12 x64 és rendszergazdai PowerShell:
```powershell
Set-ExecutionPolicy -Scope Process Bypass
.\build.ps1
```
Kimenet: `dist\DHCP-DORA-Tester.exe`

A buildhez szükséges csomagokat a script telepíti: psutil, PyInstaller.

## Tesztelés
Először 1, majd 5 klienssel próbáld. Ellenőrizd a Windows DHCP konzolban a bérleteket. A Windows Server 2025 saját DHCP-szolgáltatásával, VMware és VirtualBox alatt külön gyakorlati teszt szükséges. A forrás szintaktikai ellenőrzése nem bizonyítja önmagában a hálózati működést.

A program egymás után hajtja végre a DORA folyamatokat; nem teljesítmény-/terhelésmérő eszköz.

# DHCP DORA Tester – Bash / Kea DHCPv4

A Bash változat a megadott `DHCP_DORA.ps1` program működését követi: DISCOVER → OFFER → REQUEST → ACK/NAK, opcionális RELEASE.

## Követelmények (Debian/Ubuntu)

```bash
sudo apt update
sudo apt install -y iproute2 socat tcpdump tshark xxd coreutils gawk
```

A `tshark` telepítésekor a csomagkezelő rákérdezhet, hogy nem root felhasználók is rögzíthessenek-e csomagokat. A scriptet ettől függetlenül rootként kell futtatni, mert a kliens UDP/68 portra köt.

## Futtatás

```bash
chmod +x dhcp_dora.sh
sudo ./dhcp_dora.sh
```

Példák:

```bash
sudo ./dhcp_dora.sh -i ens36
sudo ./dhcp_dora.sh -i ens36 -c 10
sudo ./dhcp_dora.sh -I 2 -c 5 --release-after
sudo ./dhcp_dora.sh -i ens36 -c 5 -t 10 --no-broadcast-flag
```

## Kapcsolók

| Kapcsoló | Jelentés | Alapérték |
|---|---|---|
| `-i`, `--interface` | Hálózati interfész neve | menüből |
| `-I`, `--interface-index` | Interfész indexe | – |
| `-c`, `--count` | Generált kliensek száma (1–254) | 5 |
| `-t`, `--timeout` | OFFER/ACK várakozás (1–60 mp) | 5 |
| `--no-broadcast-flag` | BOOTP broadcast flag kikapcsolása | kikapcsolva |
| `--release-after` | DHCPRELEASE sikeres ACK után | kikapcsolva |

## Fontos műszaki megjegyzés

Ez a script Bash-alapú UDP tesztelő. A DHCP kliens MAC-címe a BOOTP `CHADDR` mezőben változik, de az Ethernet keret forrás-MAC-címe a Linux hálózati adapter tényleges MAC-címe marad. Ez az eredeti PowerShell-szkript működésével azonos, és nem azonos a különböző Ethernet forrás-MAC címekkel küldött L2 tesztforgalommal.

A program a `socat` segítségével a helyi interfész IP-címéről, UDP/68 forrásporttal küld, a `tcpdump` rögzíti a szerver UDP/67 → kliens UDP/68 válaszát, a `tshark` pedig kiolvassa a DHCP opciókat.

## Kea tesztelés

A Kea szerveren figyeld a naplót:

```bash
sudo journalctl -u kea-dhcp4-server -f
```

A lease fájl helye a Kea konfigurációjától függ. A kiosztott címek a Kea lease adatbázisában is ellenőrizhetők.

## Korlátok / validálás

- A script szekvenciálisan teszteli a klienseket, nem terhelésmérő.
- A DHCP-szervernek a kiválasztott interfészhez tartozó hálózaton kell elérhetőnek lennie.
- Ugyanazon Linux gépen futó Kea és tesztkliens esetén a helyi broadcast visszajutása nem minden hálózati konfigurációban garantált; ilyen esetben külön tesztgép vagy külön virtuális NIC ajánlott.
- A tényleges Kea válaszformátumot, tcpdump szűrőt és tshark mezőneveket a cél Debian/Kea verzión ellenőrizni kell.
- A forrás Bash szintaktikai ellenőrzése nem helyettesíti a valós hálózati tesztet.
