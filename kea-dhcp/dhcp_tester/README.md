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
