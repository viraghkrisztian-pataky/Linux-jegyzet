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

# DHCP DORA Tester Bash v2.1

Kea DHCPv4 szerver tesztelésére szolgáló Bash program. Alapértelmezésben 5 különálló virtuális DHCP-klienssel végzi el a DORA folyamatot.

## Követelmények

Debian/Ubuntu:

```bash
sudo apt update
sudo apt install -y iproute2 socat tcpdump tshark xxd coreutils gawk
```

A program root jogosultságot igényel, mert DHCP kliensoldali UDP/68 forgalmat kezel és csomagokat küld.

## Futtatás

```bash
chmod +x dhcp_dora.sh
sudo ./dhcp_dora.sh
```

Interfész megadásával:

```bash
sudo ./dhcp_dora.sh -i ens36
```

Tíz klienssel, 8 másodperces válaszidővel:

```bash
sudo ./dhcp_dora.sh -i ens36 -c 10 -t 8
```

Sikeres ACK után DHCP RELEASE küldése:

```bash
sudo ./dhcp_dora.sh -i ens36 --release-after
```

## DORA folyamat

Minden szimulált kliensnél külön megjelenik:

- **D – DHCPDISCOVER:** klienskérés elküldése broadcast címre.
- **O – DHCPOFFER:** a szerver ajánlatának fogadása, felajánlott IP és szerverazonosító.
- **R – DHCPREQUEST:** a felajánlott IP és a kiválasztott DHCP-szerver kérése.
- **A – DHCPACK vagy DHCPNAK:** a szerver végleges válasza és a kiosztott paraméterek.

A végső táblázat külön oszlopban tartalmazza az OFFER IP-t, az ACK IP-t, a DHCP-szerver címét, maszkot, gateway-t, DNS-t, lease időt és a D/O/R/A lépések eredményét.

## Fontos korlátok

- A program a DHCP/BOOTP `CHADDR` mezőben használ egyedi, helyileg adminisztrált MAC-címeket. Az Ethernet keret tényleges forrás MAC-címe a tesztinterfész MAC-címe marad; ez nem L2 MAC-cím-hamisítás.
- A kliensek egymás után futnak, nem párhuzamos terhelésmérés történik.
- A szkript Bash-szintaktikai ellenőrzése megtörtént, de a konkrét hálózaton való működést a felhasználó Kea laborjában kell ellenőrizni.
- A DHCP-tesztet kizárólag saját vagy engedéllyel tesztelt hálózaton futtasd.
