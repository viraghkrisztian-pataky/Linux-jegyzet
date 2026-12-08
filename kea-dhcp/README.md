# Kea DHCP-szerver telepítése és konfigurálása Debian 13 rendszeren

## 1. A Kea DHCP-szerver feladata

A DHCP (Dynamic Host Configuration Protocol) feladata, hogy a hálózathoz csatlakozó kliensek számára automatikusan hálózati konfigurációt biztosítson.

A DHCP-szerver többek között az alábbi adatokat oszthatja ki:

- IP-cím
- Alhálózati maszk
- Alapértelmezett átjáró (Default Gateway)
- DNS-szerver címe
- DNS-tartománynév
- IP-cím bérleti ideje

A laborhálózatban a Kea DHCP-szerver a Debian gépen fut.

### Hálózati kialakítás

| Eszköz / interfész | IP-cím | Feladat |
|---|---|---|
| Debian `enp1s0` | `192.168.50.113/24` | Külső hálózati kapcsolat |
| Debian `enp7s0` | `10.0.0.1/24` | Belső laborhálózat |
| DHCP-kliensek | `10.0.0.150–160` | Automatikusan kiosztott címek |

A Kea kizárólag az `enp7s0` interfészen figyeli a DHCP-kéréseket.

## 2. A Kea legfontosabb konfigurációs fájlja

A DHCP-szerver fő konfigurációs fájlja:

`/etc/kea/kea-dhcp4.conf`

Ebben a fájlban határozzuk meg, hogy a DHCP-szerver melyik hálózaton működjön, milyen IP-címeket oszthat ki, és milyen további hálózati paramétereket adjon át a klienseknek.

### A konfiguráció felépítése

#### 2.1. Interfész kiválasztása

```json
"interfaces-config": {
    "interfaces": ["enp7s0"]
},
```

A Kea kizárólag az `enp7s0` hálózati interfészen fogad DHCP-kéréseket.

Ez azért fontos, mert a Debian gépnek két hálózati interfésze van, és nem szeretnénk, hogy a DHCP-szerver a külső hálózaton is címeket osszon.

#### 2.2. Bérleti adatbázis

```json
"lease-database": {
    "type": "memfile",
    "persist": true,
    "name": "/var/lib/kea/kea-leases4.csv"
},
```

A DHCP-szerver az IP-címek kiosztásának adatait ebben az adatbázisban tárolja.

A beállítások jelentése:

- `type`: az adatbázis típusa. A `memfile` fájlalapú tárolást használ.
- `persist`: a bérleti adatok tartós mentését engedélyezi.
- `name`: az adatbázisfájl elérési útja.

A fájl helye:

`/var/lib/kea/kea-leases4.csv`

Ebben találhatók a kiosztott IP-címekhez kapcsolódó bérleti adatok.

Fontos: ez nem naplófájl, hanem a DHCP-szerver működéséhez szükséges adatállomány.

#### 2.3. Bérleti idő

```json
"valid-lifetime": 28800,
```

A kiosztott IP-cím alapértelmezett bérleti ideje másodpercben értendő.

28800 másodperc = 8 óra.

A kliensnek a bérleti idő lejárta előtt meg kell újítania az IP-cím használatának jogosultságát.

#### 2.4. Globális DHCP-beállítások

```json
"option-data": [
    {
        "name": "domain-name",
        "data": "debian-domain.lan"
    },
    {
        "name": "domain-name-servers",
        "data": "10.0.0.1"
    }
],
```

Ezek a DHCP-szerver által a klienseknek átadott hálózati paraméterek.

| Paraméter | Jelentése |
|---|---|
| `domain-name` | A kliens DNS-tartományneve |
| `domain-name-servers` | A kliens által használandó DNS-szerver címe |

A `10.0.0.1` címen ténylegesen működő DNS-szolgáltatásnak kell lennie. Ha később a Samba AD DC külön virtuális gépre kerül, ezt a címet az AD DC DNS-szerverének címére kell módosítani.

#### 2.5. Alhálózat meghatározása

```json
"subnet4": [{
    "id": 1,
    "subnet": "10.0.0.0/24",
```

Itt határozzuk meg azt az IPv4-es alhálózatot, amelyben a Kea DHCP-szolgáltatást biztosít.

- `id`: az alhálózat egyedi azonosítója.
- `subnet`: az alhálózat címe és prefixhossza.

A `10.0.0.0/24` hálózat címtartománya:

- Hálózati cím: `10.0.0.0`
- Első használható cím: `10.0.0.1`
- Utolsó használható cím: `10.0.0.254`
- Broadcast cím: `10.0.0.255`

#### 2.6. Dinamikus IP-címtartomány

```json
"pools": [{
    "pool": "10.0.0.150 - 10.0.0.160"
}],
```

A DHCP-szerver ebből a tartományból oszthat ki automatikusan IP-címeket.

A kiosztható címek:

`10.0.0.150 – 10.0.0.160`

Ez összesen 11 dinamikusan kiosztható IP-cím.

#### 2.7. Alapértelmezett átjáró

```json
"option-data": [{
    "name": "routers",
    "data": "10.0.0.1"
}],
```

A DHCP-szerver a klienseknek a `10.0.0.1` címet adja meg alapértelmezett átjáróként.

Ez azt jelenti, hogy a kliens más hálózatok eléréséhez ezt az eszközt próbálja használni.

A beállítás csak akkor helyes, ha a Debian gép valóban ellátja az átjáró szerepét, például útválasztással és szükség esetén NAT-tal.

#### 2.8. MAC-cím alapú IP-címfoglalás

```json
"reservations": [{
    "hw-address": "1a:1b:1c:1d:1e:1f",
    "ip-address": "10.0.0.20"
}],
```

A DHCP-szerver egy meghatározott MAC-címhez mindig ugyanazt az IP-címet rendeli hozzá.

Ebben az esetben:

| MAC-cím | Lefoglalt IP-cím |
|---|---|
| `1a:1b:1c:1d:1e:1f` | `10.0.0.20` |

Ezt a megoldást DHCP reservationnek, azaz DHCP-címfoglalásnak nevezzük.

Hasznos például szerverek, nyomtatók, hálózati eszközök vagy állandó laborállomások esetén.

A lefoglalt cím kívül esik a dinamikus címtartományon, így nem ütközik a `10.0.0.150–160` közötti kiosztással.

#### 2.9. Naplózás konfigurációja

```json
"loggers": [{
    "name": "kea-dhcp4",
    "output_options": [{
        "output": "/var/log/kea/kea-dhcp4.log",
        "maxver": 10
    }],
    "severity": "INFO"
}]
```

Ez a rész határozza meg a Kea saját naplózását.

- `name`: a naplózó neve.
- `output`: a naplófájl helye.
- `maxver`: a naplófájlok forgatásánál megtartandó korábbi fájlverziók száma.
- `severity`: a naplózás részletességi szintje.

Az `INFO` szint az általános működési eseményeket rögzíti.

## 3. A Kea által használt fontos könyvtárak és fájlok

A működés megértéséhez érdemes különbséget tenni a konfigurációs fájlok, a naplófájlok és a bérleti adatbázis között.

| Elérési út | Feladat |
|---|---|
| `/etc/kea/` | Konfigurációs fájlok |
| `/etc/kea/kea-dhcp4.conf` | IPv4 DHCP-szerver konfigurációja |
| `/var/log/kea/` | Kea saját naplófájljai |
| `/var/log/kea/kea-dhcp4.log` | DHCP-szerver eseménynaplója |
| `/var/log/kea/kea-dhcp4.log.lock` | Naplózáshoz használt zárolási fájl |
| `/var/lib/kea/` | DHCP-bérleti adatbázis |
| `/var/lib/kea/kea-leases4.csv` | Kiosztott IP-címek bérleti adatai |

### 3.1. A DHCP naplófájlja

Elérési út:

`/var/log/kea/kea-dhcp4.log`

A naplófájlban a Kea működésével kapcsolatos eseményeket láthatjuk.

Például:

- A DHCP-szerver elindulását.
- A konfiguráció betöltését.
- A hálózati interfész használatát.
- A DHCP-kliensek kéréseit.
- Az IP-címek kiosztását.
- A bérleti adatok megújítását.
- A konfigurációs és működési hibákat.

A napló megtekintése:

```bash
cat /var/log/kea/kea-dhcp4.log
```

Az utolsó 30 sor megjelenítése:

```bash
tail -n 30 /var/log/kea/kea-dhcp4.log
```

A napló folyamatos figyelése:

```bash
tail -f /var/log/kea/kea-dhcp4.log
```

Ez különösen hasznos, amikor egy Windows vagy Linux kliens IP-címet kér a DHCP-szervertől.

### 3.2. A naplózási zárolási fájl

Elérési út:

`/var/log/kea/kea-dhcp4.log.lock`

Ez a fájl a naplózási mechanizmushoz kapcsolódó zárolási célokat szolgálja.

Nem tartalmaz DHCP-kliensekre vagy IP-címekre vonatkozó eseménynaplót.

A fájl megléte önmagában nem hiba, és normál esetben nem kell kézzel módosítani vagy törölni.

### 3.3. A DHCP-bérleti adatbázis

Elérési út:

`/var/lib/kea/kea-leases4.csv`

Ez a fájl a DHCP-szerver által kezelt bérleti adatokat tartalmazza.

A fájl megtekintése:

```bash
cat /var/lib/kea/kea-leases4.csv
```

A tartalom CSV-formátumú, ezért oszlopokban tartalmazza az egyes bérleti rekordokat.

A rekordok többek között az alábbi adatokat tartalmazhatják:

- IP-cím
- MAC-cím
- Bérleti állapot
- Bérlet kezdete és lejárata
- Kliensazonosító
- Egyéb, a bérlethez kapcsolódó adatok

A pontos oszlopok a Kea verziójától és az adatbázis sémájától függnek.

A fájl nem arra szolgál, hogy kézzel szerkesszük. A tartalmát a Kea kezeli.

## 4. Rendszernapló és szolgáltatásnapló

A Kea saját naplófájlja mellett a Debian rendszernaplójában is megjelennek az események.

A Kea szolgáltatás neve:

`kea-dhcp4-server.service`

A szolgáltatás állapotának ellenőrzése:

```bash
systemctl status kea-dhcp4-server
```

A napló utolsó 20 sorának megjelenítése:

```bash
journalctl -u kea-dhcp4-server -n 20 --no-pager
```

A napló folyamatos figyelése:

```bash
journalctl -u kea-dhcp4-server -f
```

A két naplózás közötti különbség:

| Napló | Mit mutat? |
|---|---|
| `/var/log/kea/kea-dhcp4.log` | A Kea saját, konfigurált eseménynaplója |
| `journalctl -u kea-dhcp4-server` | A systemd szolgáltatásnaplója, beleértve az indítási és leállítási eseményeket, valamint a hibákat |

Ha a Kea nem indul el, elsőként érdemes a `journalctl` kimenetét ellenőrizni.

Ha a szolgáltatás elindult, de egy kliens nem kap IP-címet, a Kea saját naplója és a hálózati forgalom vizsgálata is fontos.

## 5. A DHCP-szolgáltatás ellenőrzése

### 5.1. Szolgáltatásállapot

```bash
systemctl status kea-dhcp4-server
```

A megfelelő működés egyik jele:

```text
Active: active (running)
```

Ez azt jelenti, hogy a szolgáltatás fut.

### 5.2. Konfiguráció ellenőrzése

A konfiguráció módosítása után mindig ellenőrizzük a JSON-formátumot és a Kea konfigurációját.

```bash
kea-dhcp4 -t -c /etc/kea/kea-dhcp4.conf
```

A pontos kapcsolóhasználatot a telepített Kea verzió súgójával is ellenőrizhetjük:

```bash
kea-dhcp4 --help
```

### 5.3. DHCP-port ellenőrzése

A DHCPv4 szerver az UDP 67-es portot használja.

```bash
ss -lunp | grep ':67'
```

A DHCP-kliens az UDP 68-as portot használja.

### 5.4. Hálózati forgalom vizsgálata

A DHCP-forgalom megfigyelése az `enp7s0` interfészen:

```bash
tcpdump -ni enp7s0 'udp port 67 or udp port 68'
```

A parancs segítségével megfigyelhetjük a DHCP-kliens és a DHCP-szerver közötti kommunikációt.

## 6. A DHCP-címkérés folyamata – DORA

A DHCP-címkérés négy fő lépésből áll. Ezt DORA-folyamatnak nevezzük.

1. **Discover:** A kliens DHCP-szervert keres a hálózaton.
2. **Offer:** A DHCP-szerver felajánl egy IP-címet.
3. **Request:** A kliens jelzi, hogy elfogadja az ajánlatot.
4. **Acknowledge:** A szerver megerősíti a cím kiosztását.

A folyamat leegyszerűsítve:

```text
DHCP kliens                    DHCP szerver
     |                               |
     |-------- DHCPDISCOVER -------->|
     |                               |
     |<--------- DHCPOFFER ----------|
     |                               |
     |--------- DHCPREQUEST -------->|
     |                               |
     |<---------- DHCPACK -----------|
     |                               |
```

Windows kliensen a címkérés megújítása:

```cmd
ipconfig /release
ipconfig /renew
```

A kapott hálózati beállítások megtekintése:

```cmd
ipconfig /all
```

## 7. Gyakori hibák és megoldások

### 7.1. Hibás DHCP-opció

Ha a konfigurációban nem létező opciónevet használunk, a Kea nem tudja betölteni a konfigurációt.

Például hibás:

```json
{
    "name": "debian-domain.lan",
    "data": "10.0.0.1"
}
```

Helyesen:

```json
{
    "name": "domain-name",
    "data": "debian-domain.lan"
}
```

A DNS-szerver címét külön opcióban kell megadni:

```json
{
    "name": "domain-name-servers",
    "data": "10.0.0.1"
}
```

### 7.2. Hiányzó alhálózati azonosító

Hibaüzenet:

```text
subnet configuration failed: missing parameter 'id'
```

Megoldás: az alhálózat definíciójában meg kell adni az egyedi azonosítót:

```json
"id": 1
```

### 7.3. Nem megfelelő adatbázis-elérési út

Hibaüzenet:

```text
Unable to open database:
unable to open '/var/lib/kea/dhcp4.leases'
```

A probléma oka az volt, hogy a konfigurációban megadott adatbázisfájl nem egyezett a Debian rendszeren már meglévő fájllal.

A rendszerben létező fájl:

```text
/var/lib/kea/kea-leases4.csv
```

A konfigurációban is ezt az elérési utat kellett megadni.

### 7.4. Jogosultsági probléma

A Kea szolgáltatás nem feltétlenül root felhasználóként fut, hanem a `_kea` rendszerfelhasználó jogosultságaival.

Ezért a szolgáltatásnak hozzá kell férnie:

- A konfigurációs fájlhoz.
- A naplózási könyvtárhoz.
- A bérleti adatbázis könyvtárához és fájljához.

Ellenőrzés:

```bash
ls -ld /var/lib/kea
ls -l /var/lib/kea
ls -ld /var/log/kea
ls -l /var/log/kea
```

A Debianon használt `_kea` felhasználó és csoport tulajdonjoga, valamint a megfelelő olvasási és írási jogosultságok fontosak.

## 8. Fontos parancsok – gyors összefoglaló

| Feladat | Parancs |
|---|---|
| Szolgáltatás állapota | `systemctl status kea-dhcp4-server` |
| Szolgáltatás indítása | `systemctl start kea-dhcp4-server` |
| Szolgáltatás leállítása | `systemctl stop kea-dhcp4-server` |
| Szolgáltatás újraindítása | `systemctl restart kea-dhcp4-server` |
| Automatikus indítás engedélyezése | `systemctl enable kea-dhcp4-server` |
| Rendszernapló megtekintése | `journalctl -u kea-dhcp4-server` |
| Utolsó 20 naplóbejegyzés | `journalctl -u kea-dhcp4-server -n 20` |
| Kea saját naplója | `tail -f /var/log/kea/kea-dhcp4.log` |
| Bérleti adatbázis | `cat /var/lib/kea/kea-leases4.csv` |
| DHCP-port ellenőrzése | `ss -lunp \| grep ':67'` |
| DHCP-forgalom figyelése | `tcpdump -ni enp7s0 'udp port 67 or udp port 68'` |

## 9. Összefoglalás

A Kea DHCP-szerver működéséhez három fontos területet kell megkülönböztetnünk:

1. **Konfiguráció:** `/etc/kea/kea-dhcp4.conf` – itt határozzuk meg a DHCP-szerver működését.
2. **Naplózás:** `/var/log/kea/kea-dhcp4.log` és a `journalctl` – itt követhetjük nyomon az eseményeket és a hibákat.
3. **Bérleti adatbázis:** `/var/lib/kea/kea-leases4.csv` – itt tárolódnak a kiosztott IP-címekhez tartozó bérleti adatok.

Rendszergazdaként fontos, hogy ne csak a konfigurációt tudjuk elkészíteni, hanem a naplókból a hibák okát is meg tudjuk állapítani.

A DHCP-szerver hibakeresésekor ezért mindig érdemes a szolgáltatás állapotával, a naplókkal, a fájljogosultságokkal és a hálózati forgalom ellenőrzésével kezdeni.
# Teljes minta konfiguráció
```json
{
  "Dhcp4": {
    "interfaces-config": {
      "interfaces": [
        "enp7s0"
      ]
    },

    "lease-database": {
      "type": "memfile",
      "persist": true,
      "name": "/var/lib/kea/kea-leases4.csv"
    },

    "valid-lifetime": 28800,

    "option-data": [
      {
        "name": "domain-name",
        "data": "debian-domain.lan"
      },
      {
        "name": "domain-name-servers",
        "data": "10.0.0.1"
      }
    ],

    "subnet4": [
      {
        "id": 1,
        "subnet": "10.0.0.0/24",

        "pools": [
          {
            "pool": "10.0.0.150 - 10.0.0.160"
          }
        ],

        "option-data": [
          {
            "name": "routers",
            "data": "10.0.0.1"
          }
        ],

        "reservations": [
          {
            "hw-address": "1a:1b:1c:1d:1e:1f",
            "ip-address": "10.0.0.20"
          }
        ]
      }
    ],

    "loggers": [
      {
        "name": "kea-dhcp4",
        "output_options": [
          {
            "output": "/var/log/kea/kea-dhcp4.log",
            "maxver": 10
          }
        ],
        "severity": "INFO"
      }
    ]
  }
}
```
