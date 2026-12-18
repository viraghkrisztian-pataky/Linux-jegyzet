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

# DHCP DORA Tester – Bash v2.0

Önálló Bash-alapú DHCPv4 tesztelő Kea DHCP-szerverek vizsgálatához. Alapértelmezésben öt virtuális klienst szimulál, mindegyik külön DISCOVER → OFFER → REQUEST → ACK/NAK folyamatot hajt végre, majd táblázatban jeleníti meg a kapott paramétereket.

## Függőségek (Debian 12/13)

```bash
sudo apt update
sudo apt install -y iproute2 socat tcpdump tshark xxd coreutils gawk
```

A script root jogosultságot igényel, mert a DHCP kliens UDP/68-as forrásportját használja és csomagokat rögzít.

## Futtatás

```bash
chmod +x dhcp_dora.sh
sudo ./dhcp_dora.sh
```

Interfész megadása:

```bash
sudo ./dhcp_dora.sh -i ens36
```

Tíz virtuális kliens, 10 másodperces válaszidő:

```bash
sudo ./dhcp_dora.sh -i ens36 -c 10 -t 10
```

Sikeres címkiosztás után DHCP RELEASE küldése:

```bash
sudo ./dhcp_dora.sh -i ens36 --release-after
```

## Megjelenített adatok

- kliens sorszáma
- szimulált MAC-cím (BOOTP `chaddr` mező)
- kiosztott IPv4-cím
- alhálózati maszk
- alapértelmezett átjáró
- DNS-szerver
- lease idő másodpercben
- DORA eredmény (ACK, NAK, NO OFFER, NO ACK stb.)

## Fontos műszaki megjegyzések

1. A különböző MAC-címek a DHCP/BOOTP `chaddr` mezőben szerepelnek. A tényleges Ethernet keret forrás-MAC-címe továbbra is a tesztgépen lévő hálózati adapter MAC-címe. Ez nem L2 MAC-cím-hamisítás.
2. A kliensek egymás után futnak, nem egyszerre. A cél a vizsgán szükséges öt önálló címkérés ellenőrzése, nem terhelésmérés.
3. A program a szerver válaszait `tcpdump` segítségével rögzíti, majd `tshark` segítségével dolgozza fel.
4. A helyi gépen futó DHCP-szerver és tesztkliens közötti broadcast-visszajutás függhet a virtuális hálózati topológiától. Elsőként külön tesztklienssel vagy külön virtuális hálózati adapterrel célszerű ellenőrizni.
5. A program forrása Bash-szintaktikai ellenőrzésen esett át, de a célrendszeren (Debian/Kea, illetve VMware/VirtualBox) végzett valós hálózati teszt még szükséges. A `socat` és `tshark` verziók közötti eltérések miatt a működést a vizsgakörnyezetben validálni kell.

## Kea napló követése

```bash
sudo journalctl -u kea-dhcp4-server -f
```


## v2.0.1 – TShark 4.2.x mezőnév-javítás

A DHCP lease idő mező neve a Wireshark/TShark 3.x–4.x verzióiban `dhcp.option.ip_address_lease_time` (régi BOOTP dissector esetén `bootp.option.ip_address_lease_time`). A korábbi szkript tévesen `option.lease_time` mezőt keresett; ezt a verzió javítja.
