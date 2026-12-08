# Debian UFW tűzfal konfigurálása – NAT és Samba AD DC

## 1. Alapállapot

A konfiguráció megkezdése előtt ellenőrizzük a hálózati interfészeket és azok IP-címeit.

```bash
ip -br a
```

**A szerver hálózati konfigurációja:**

| Interfész | IP-cím | Szerep |
|---|---|---|
| `lo` | `127.0.0.1/8` | Loopback |
| `enp1s0` | `192.168.50.113/24` | Külső interfész |
| `enp7s0` | `10.0.0.1/24` | Belső interfész |

- Külső interfész: `enp1s0`
- Belső interfész: `enp7s0`
- Belső hálózat: `10.0.0.0/24`
- Debian DC belső IP-címe: `10.0.0.1`

## 2. Tűzfal telepítése

Az UFW (Uncomplicated Firewall) telepítése:

```bash
apt install ufw
```

A konfigurációt még a tűzfal aktiválása előtt készítjük el.

## 3. IPv4 forwarding engedélyezése

A NAT működéséhez engedélyezni kell az IPv4 csomagtovábbítást.

A szükséges kernelparaméter:

```ini
net.ipv4.ip_forward = 1
```

### 3.1. Beállítás az `/etc/sysctl.conf` fájlban

A módosítás előtt készítsünk biztonsági másolatot az eredeti konfigurációról.

A beállítás hozzáadása:

```bash
echo 'net.ipv4.ip_forward = 1' >> /etc/sysctl.conf
```

A beállítás érvényesítése:

```bash
sysctl -p
```

Ellenőrzés:

```bash
sysctl net.ipv4.ip_forward
```

Elvárt eredmény:

```text
net.ipv4.ip_forward = 1
```

### 3.2. Alternatív, tisztább megoldás: külön sysctl konfigurációs fájl

A beállítás külön fájlban is elhelyezhető:

```bash
nano /etc/sysctl.d/99-ip-forward.conf
```

A fájl tartalma:

```ini
net.ipv4.ip_forward = 1
```

A fájlnév két részből áll:

- `99` – a betöltési sorrendet befolyásoló sorszám.
- `ip-forward` – a beállítás témája.

A beállítások betöltése:

```bash
sysctl --system
```

Ellenőrzés:

```bash
sysctl net.ipv4.ip_forward
```

A várt érték:

```text
net.ipv4.ip_forward = 1
```

## 4. NAT és UFW konfigurálása

A NAT (Network Address Translation) feladata, hogy a belső hálózatból érkező forgalmat a külső interfészen keresztül továbbítsa.

A jelenlegi konfigurációban a `10.0.0.0/24` hálózat forgalma az `enp1s0` interfészen keresztül jut ki a külső hálózatba.

### 4.1. Útválasztási táblázat ellenőrzése

```bash
ip route
```

Példa kimenet:

```text
default via 192.168.50.1 dev enp1s0 proto dhcp src 192.168.50.113 metric 1002
10.0.0.0/24 dev enp7s0 proto kernel scope link src 10.0.0.1
192.168.50.0/24 dev enp1s0 proto dhcp scope link src 192.168.50.113 metric 1002
```

A fontosabb útvonalak:

- Alapértelmezett átjáró: `192.168.50.1`
- Külső interfész: `enp1s0`
- Belső hálózat: `10.0.0.0/24`
- Belső átjáró: `10.0.0.1`

### 4.2. Hálózati topológia

```text
                 INTERNET
                     |
              192.168.50.1
                 Átjáró
                     |
          enp1s0: 192.168.50.113
                 Debian DC1
            enp7s0: 10.0.0.1
                     |
              10.0.0.0/24
                     |
              Belső kliensek
```

### 4.3. NAT konfiguráció az UFW-ben

A NAT szabályokat az UFW `before.rules` konfigurációs fájljában kell elhelyezni.

A fájl megnyitása:

```bash
nano /etc/ufw/before.rules
```

A NAT konfigurációt a fájl elejére, még a meglévő `*filter` sor elé kell beilleszteni.

**NAT konfiguráció:**

```bash
# NAT configuration
*nat
:PREROUTING ACCEPT [0:0]
:POSTROUTING ACCEPT [0:0]

-A POSTROUTING -s 10.0.0.0/24 -o enp1s0 -j MASQUERADE

COMMIT
```

A `MASQUERADE` szabály a belső hálózat forráscímét a külső interfész aktuális IP-címére fordítja át.

Ez különösen hasznos DHCP-vel kiosztott külső IP-cím esetén.

### Forward szabály hozzáadása
/etc/default/ufw
```bash
DEFAULT_FORWARD_POLICY="ACCEPT"
````

Összefoglalva egy hasonlattal: A net.ipv4.ip_forward = 1 megnyitja a hidat két sziget között, a DEFAULT_FORWARD_POLICY="ACCEPT" pedig utasítja a hídon álló biztonsági őrt (UFW), hogy valóban át is engedje rajta az autókat. Mindkettőre szükség van a működéshez.

### 4.4. A NAT konfiguráció ellenőrzése

Az UFW aktuális állapotának ellenőrzése:

```bash
ufw status verbose
```

Ebben a szakaszban a tűzfal még nem aktív.

A NAT szabály szintaktikai ellenőrzése:

```bash
iptables-restore --test < /etc/ufw/before.rules
```

A NAT tábla ellenőrzése:

```bash
iptables -t nat -L POSTROUTING -n -v
```

A NAT szabály tényleges betöltése az UFW aktiválásakor történik.

## 5. UFW alapértelmezett házirendek

A tűzfal aktiválása előtt állítsuk be az alapértelmezett házirendeket.

**Bejövő forgalom tiltása:**

```bash
ufw default deny incoming
```

**Kimenő forgalom engedélyezése:**

```bash
ufw default allow outgoing
```

Ennek eredménye:

- A bejövő kapcsolatok alapértelmezetten tiltva vannak.
- A szerver által kezdeményezett kimenő kapcsolatok engedélyezettek.

## 6. LAN → WAN forgalom engedélyezése

A belső hálózat interneteléréséhez engedélyezni kell a csomagtovábbítást az `enp7s0` és az `enp1s0` interfész között.

```bash
ufw route allow in on enp7s0 out on enp1s0 from 10.0.0.0/24
```

A szabály engedélyezi, hogy a belső hálózat (`10.0.0.0/24`) az `enp7s0` interfészen keresztül elérje a külső hálózatot az `enp1s0` interfészen át.

Ellenőrzés:

```bash
ufw show added
```

## 7. SSH hozzáférés engedélyezése

A tűzfal aktiválása előtt engedélyezni kell az SSH-hozzáférést, hogy ne veszítsük el a távoli kapcsolatot.

### 7.1. SSH engedélyezése a belső interfészen

```bash
ufw allow in on enp7s0 to 10.0.0.1 port 22 proto tcp
```

Ez a belső interfészen, a `10.0.0.1` címen engedélyezi a TCP 22-es portot.

### 7.2. SSH engedélyezése a külső interfészen

Mivel a külső interfész DHCP-vel kapja az IP-címét, a szabályt az interfészhez kötjük, nem egy konkrét IP-címhez.

```bash
ufw allow in on enp1s0 to any port 22 proto tcp
```

Ellenőrzés:

```bash
ufw show added
```

## 8. UFW aktiválása

A konfiguráció előkészítése után bekapcsolhatjuk a tűzfalat.

```bash
ufw enable
```

A rendszer figyelmeztetést jeleníthet meg:

```text
Command may disrupt existing ssh connections.
Proceed with operation (y|n)?
```

A folytatáshoz válaszoljunk:

```text
y
```

Sikeres aktiválás esetén:

```text
Firewall is active and enabled on system startup
```

### 8.1. A tűzfal állapotának ellenőrzése

```bash
ufw status
```

Példa kimenet:

```text
Status: active

To                         Action      From
--                         ------      ----
10.0.0.1 22/tcp on enp7s0  ALLOW       Anywhere
22/tcp on enp1s0           ALLOW       Anywhere
22/tcp (v6) on enp1s0      ALLOW       Anywhere (v6)
Anywhere on enp1s0         ALLOW FWD   10.0.0.0/24 on enp7s0
```

### 8.2. A NAT működésének ellenőrzése

```bash
iptables -t nat -L POSTROUTING -n -v
```

Példa kimenet:

```text
Chain POSTROUTING (policy ACCEPT 87 packets, 6873 bytes)

pkts bytes target     prot opt in  out     source          destination
   1    60 MASQUERADE all  --   *  enp1s0  10.0.0.0/24    0.0.0.0/0
```

A `MASQUERADE` sor mutatja, hogy a NAT szabály betöltődött.

A `pkts` és `bytes` oszlopok a szabály által kezelt csomagok és bájtok számát mutatják.

## 9. Belső AD- és fájlmegosztási szolgáltatások engedélyezése

A Samba AD DC szolgáltatásait és a fájlmegosztásokat kizárólag a belső hálózatból engedélyezzük.

A belső interfész:

```text
enp7s0
```

A belső hálózat:

```text
10.0.0.0/24
```

### 9.1. SMB fájlmegosztás – TCP 445

A Windows kliensek számára a megosztott mappák eléréséhez szükséges.

```bash
ufw allow in on enp7s0 from 10.0.0.0/24 to any port 445 proto tcp
```

### 9.2. Kerberos – TCP/UDP 88

A tartományi hitelesítéshez szükséges szolgáltatás.

```bash
ufw allow in on enp7s0 from 10.0.0.0/24 to any port 88
```

### 9.3. NTP – UDP 123

A belső kliensek időszinkronizálását teszi lehetővé a Debian szerverrel.

```bash
ufw allow in on enp7s0 from 10.0.0.0/24 to any port 123 proto udp
```

A Chrony konfigurációjában szintén engedélyezni kell a belső hálózatot:

```ini
pool 2.debian.pool.ntp.org iburst
bindaddress 10.0.0.1
allow 10.0.0.0/24
```

### 9.4. LDAP – TCP/UDP 389

A címtárszolgáltatás eléréséhez és a címtáradatok lekérdezéséhez szükséges.

```bash
ufw allow in on enp7s0 from 10.0.0.0/24 to any port 389
```

### 9.5. Kerberos jelszókezelés – TCP/UDP 464

A tartományi jelszavak módosításához és a Kerberos jelszókezeléshez szükséges.

```bash
ufw allow in on enp7s0 from 10.0.0.0/24 to any port 464
```

### 9.6. RPC Endpoint Mapper – TCP 135

A Windows távoli adminisztrációs és címtárkezelési műveletei használják az RPC-szolgáltatások felderítéséhez.

```bash
ufw allow in on enp7s0 from 10.0.0.0/24 to any port 135 proto tcp
```

### 9.7. Global Catalog – TCP 3268

A tartományi erdő globális címtárának lekérdezését teszi lehetővé.

```bash
ufw allow in on enp7s0 from 10.0.0.0/24 to any port 3268 proto tcp
```

### 9.8. LDAPS – TCP 636

Titkosított LDAP-kapcsolat. Akkor szükséges, ha a Samba AD DC-n be van állítva és használatban van az LDAPS.

```bash
ufw allow in on enp7s0 from 10.0.0.0/24 to any port 636 proto tcp
```

### 9.9. Global Catalog SSL – TCP 3269

A Global Catalog titkosított változata. Csak akkor szükséges, ha használod a TLS-alapú GC-kapcsolatot.

```bash
ufw allow in on enp7s0 from 10.0.0.0/24 to any port 3269 proto tcp
```

### 9.10. Dinamikus RPC-portok – TCP 49152–65535

A Windows tartományi adminisztráció és egyes RPC-alapú műveletek dinamikus portokat használnak. Ez különösen az RSAT eszközök és a távoli adminisztráció miatt fontos.

```bash
ufw allow in on enp7s0 from 10.0.0.0/24 to any port 49152:65535 proto tcp
```

**Megjegyzés:** ez egy széles porttartomány. Éles környezetben érdemes a Samba RPC-porttartományát szűkíteni és a tűzfalat ahhoz igazítani.

### 9.11. AD- és fájlmegosztási szabályok ellenőrzése

```bash
ufw status numbered
```

A parancs sorszámozott listában jeleníti meg az aktív szabályokat.

## 10. UFW szabályok kezelése

### 10.1. Szabály hozzáadása

Általános szintaxis:

```bash
ufw allow PORT/PROTO
ufw deny PORT/PROTO
ufw reject PORT/PROTO
```

Példák:

```bash
# SSH engedélyezése
ufw allow 22/tcp

# HTTP engedélyezése
ufw allow 80/tcp

# HTTPS engedélyezése
ufw allow 443/tcp

# DNS engedélyezése
ufw allow 53

# Port tiltása
ufw deny 23/tcp
```

- `allow`: engedélyezi a forgalmat.
- `deny`: csendben eldobja a forgalmat.
- `reject`: elutasító választ küld.

### 10.2. Szabály hozzáadása interfészhez és hálózathoz kötve

Példák a jelenlegi Samba AD DC konfigurációjához:

```bash
# SMB csak a belső hálózatból
ufw allow in on enp7s0 from 10.0.0.0/24 to any port 445 proto tcp

# SSH csak a belső hálózatból
ufw allow in on enp7s0 from 10.0.0.0/24 to any port 22 proto tcp

# DNS csak a belső hálózatból
ufw allow in on enp7s0 from 10.0.0.0/24 to any port 53
```

### 10.3. Szabályok listázása

Általános állapot:

```bash
ufw status
```

Részletes állapot:

```bash
ufw status verbose
```

Sorszámozott lista:

```bash
ufw status numbered
```

Hozzáadott szabályok:

```bash
ufw show added
```

### 10.4. Szabály módosítása

Az UFW-ben a szabály módosítása a régi szabály törlésével és az új szabály felvételével történik.

Először listázzuk a szabályokat:

```bash
ufw status numbered
```

A módosítandó szabály törlése például a 3-as sorszám alapján:

```bash
ufw delete 3
```

Ezután az új szabály hozzáadása:

```bash
ufw allow in on enp7s0 from 10.0.0.0/24 to any port 22 proto tcp
```

**Fontos:** törlés után a sorszámok újrarendeződnek, ezért mindig ellenőrizzük újra a szabálylistát!

### 10.5. Szabály törlése

Két lehetőség áll rendelkezésre.

**Törlés sorszám alapján:**

```bash
ufw status numbered
ufw delete 3
```

**Törlés a szabály pontos megadásával:**

```bash
ufw delete allow 22/tcp
```

## 11. Hasznos UFW parancsok – HELP

| Parancs | Funkció |
|---|---|
| `ufw status` | Állapot megjelenítése |
| `ufw status verbose` | Részletes állapot |
| `ufw status numbered` | Sorszámozott szabálylista |
| `ufw show added` | Hozzáadott szabályok |
| `ufw enable` | Tűzfal bekapcsolása |
| `ufw disable` | Tűzfal kikapcsolása |
| `ufw reload` | Szabályok újratöltése |
| `ufw reset` | Visszaállítás alapállapotra |
| `ufw default deny incoming` | Bejövő forgalom alapértelmezett tiltása |
| `ufw default allow outgoing` | Kimenő forgalom alapértelmezett engedélyezése |
| `ufw --help` | Súgó megjelenítése |

**Figyelem:** az `ufw reset` törli a felhasználói szabályokat, és kikapcsolja a tűzfalat.

## 12. UFW konfigurációs fájlok

A legfontosabb konfigurációs fájlok:

| Fájl | Tartalom |
|---|---|
| `/etc/ufw/user.rules` | IPv4 felhasználói szabályok |
| `/etc/ufw/user6.rules` | IPv6 felhasználói szabályok |
| `/etc/ufw/before.rules` | Indulás előtt betöltött szabályok, például NAT |
| `/etc/ufw/after.rules` | Utólag betöltött szabályok |
| `/etc/default/ufw` | Alapértelmezett tűzfalszabályok |
| `/etc/ufw/ufw.conf` | UFW működési beállításai |

Az IP forwarding külön konfigurációs fájlja:

```text
/etc/sysctl.d/99-ip-forward.conf
```

## 13. UFW biztonsági mentése

A teljes UFW konfigurációs könyvtárat érdemes menteni, nem csak az egyes szabályokat.

### 13.1. Biztonsági mentés készítése

```bash
tar -czvf /root/ufw-backup-$(date +%F).tar.gz \
/etc/ufw \
/etc/default/ufw \
/etc/sysctl.d/99-ip-forward.conf
```

A parancs dátummal ellátott tömörített archívumot hoz létre.

Példa fájlnév:

```text
/root/ufw-backup-2026-11-29.tar.gz
```

### 13.2. A mentés ellenőrzése

```bash
tar -tzvf /root/ufw-backup-2026-11-29.tar.gz
```

A parancs megjeleníti a mentésben található fájlokat.

### 13.3. Biztonsági mentés visszaállítása

Ha valami elromlik, a konfiguráció visszaállítható:

```bash
tar -xzvf /root/ufw-backup-2026-11-29.tar.gz -C /
```

Ezután az IP forwarding beállításainak újratöltése:

```bash
sysctl --system
```

Majd az UFW újratöltése:

```bash
ufw reload
```

## 14. Ellenőrzés újraindítás után

Az UFW szabályai konfigurációs fájlokban tárolódnak, és a tűzfal automatikusan elindulhat a rendszer indításakor.

Az automatikus indulás ellenőrzése:

```bash
systemctl is-enabled ufw
```

Elvárt eredmény:

```text
enabled
```

Az aktuális szolgáltatásállapot ellenőrzése:

```bash
systemctl status ufw
```

A NAT szabály ellenőrzése:

```bash
iptables -t nat -L POSTROUTING -n -v
```

---

## 15. Összefoglalás

A konfiguráció eredményeként a Debian DC1 szerver egyszerre látja el a belső hálózat átjáró- és tűzfal-feladatait, miközben a Samba AD DC és a fájlmegosztási szolgáltatások is elérhetők maradnak a belső hálózatból.

A kialakított rendszer főbb elemei:

- IPv4 forwarding engedélyezése.
- NAT / MASQUERADE konfiguráció.
- LAN → WAN forgalom továbbítása.
- UFW alapértelmezett házirendek beállítása.
- SSH hozzáférés engedélyezése.
- Samba AD DC szolgáltatások tűzfalszabályai.
- SMB fájlmegosztás engedélyezése.
- NTP / Chrony időszinkronizálás.
- UFW szabályok kezelése és biztonsági mentése.
- Automatikus indulás ellenőrzése.
