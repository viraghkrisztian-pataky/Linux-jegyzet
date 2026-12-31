# Simple NetFlow Server – telepítés és tesztelés

## 1. A laborfeladat célja

A feladat célja egy Debian 13 alapú NetFlow-gyűjtő szerver telepítése és működésének ellenőrzése egy Windows 11 kliens segítségével.

A labor során:

1. Telepítjük a Docker környezetet Debian 13-ra.
2. Telepítjük a Simple NetFlow Server alkalmazást Docker Compose segítségével.
3. Ellenőrizzük a webes felület és a konténerek működését.
4. Ellenőrizzük a NetFlow fogadására szolgáló UDP-portokat.
5. A `softflowd` segítségével valódi NetFlow v9 exportot állítunk elő.
6. Ellenőrizzük a csomagok megérkezését és az adatok feldolgozását.
7. A Windows kliensről forgalmat generálunk, majd megvizsgáljuk az eredményt a webes felületen.

A feladatban használt Simple NetFlow Server egy könnyű NetFlow/IPFIX/sFlow elemzőrendszer.

## 2. A labor hálózati felépítése

### 2.1. Eszközök és IP-címek

| Eszköz | Operációs rendszer | IP-cím | Szerep |
|---|---|---|---|
| Router | Cisco IOS | `10.0.0.1` | Alapértelmezett átjáró |
| NetFlow szerver | Debian 13 | `10.0.0.11` | NetFlow gyűjtés és elemzés |
| Windows kliens | Windows 11 | `10.0.0.14` | Tesztforgalom előállítása |

A DHCP-tartomány: `10.0.0.15–10.0.0.30`.

A Debian szerver és a Windows kliens statikus IP-címet használ.

### 2.2. A Simple NetFlow Server portjai

| Port | Protokoll | Funkció |
|---|---|---|
| 8080 | TCP | Webes kezelőfelület |
| 2055 | UDP | NetFlow v5/v9 és IPFIX fogadás |
| 6343 | UDP | sFlow fogadás |

A webes felület a Windows kliensről az alábbi címen érhető el:

`http://10.0.0.11:8080`

## 3. Docker telepítése Debian 13 rendszerre

A Simple NetFlow Server Docker konténerekben fut, ezért először telepíteni kell a Docker Engine és a Docker Compose környezetet.

A telepítéshez root jogosultság szükséges.

### 3.1. Szükséges csomagok telepítése

```bash
apt update
apt install -y ca-certificates curl
```

A `ca-certificates` a HTTPS-kapcsolatok tanúsítványainak ellenőrzéséhez, a `curl` pedig a Docker hivatalos GPG-kulcsának letöltéséhez szükséges.

### 3.2. Docker kulcstároló könyvtár létrehozása

```bash
install -m 0755 -d /etc/apt/keyrings
```

A Docker csomagtároló hitelesítéséhez szükséges GPG-kulcsot ebben a könyvtárban helyezzük el.

### 3.3. Docker GPG-kulcs letöltése

```bash
curl -fsSL \
https://download.docker.com/linux/debian/gpg \
-o /etc/apt/keyrings/docker.asc

chmod a+r /etc/apt/keyrings/docker.asc
```

A kulcs segítségével az APT ellenőrizni tudja a Docker csomagok hitelességét.

### 3.4. Docker APT-tároló felvétele

```bash
echo \
"deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian \
$(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
| tee /etc/apt/sources.list.d/docker.list > /dev/null
```

A parancs automatikusan meghatározza:
- a processzor architektúráját;
- a Debian kiadás kódnevét.

Ezután frissítsük a csomaglistát:

```bash
apt update
```

### 3.5. Docker telepítése

```bash
apt install -y \
docker-ce \
docker-ce-cli \
containerd.io \
docker-buildx-plugin \
docker-compose-plugin
```

A telepített összetevők:

- `docker-ce`: Docker Engine.
- `docker-ce-cli`: Docker parancssori kliens.
- `containerd.io`: konténer-futtatási környezet.
- `docker-buildx-plugin`: Docker image-ek építését támogató bővítmény.
- `docker-compose-plugin`: Docker Compose V2.

### 3.6. Docker szolgáltatás indítása

```bash
systemctl enable --now docker
```

Az `enable` automatikus rendszerindítást állít be, a `--now` pedig azonnal elindítja a szolgáltatást.

### 3.7. Telepítés ellenőrzése

```bash
docker version
docker compose version
docker run hello-world
```

A `hello-world` konténer egy egyszerű tesztprogram. Ha a Docker megfelelően működik, a parancs sikeres üzenetet jelenít meg.

## 4. Simple NetFlow Server letöltése

### 4.1. Git telepítése

```bash
apt install -y git
```

### 4.2. Projekt letöltése

```bash
cd /opt

git clone https://github.com/RyVolodya/simple-netflow-server.git

cd simple-netflow-server
```

A projekt fájljainak ellenőrzése:

```bash
ls -lah
```

A projekt GitHub címe:

https://github.com/RyVolodya/simple-netflow-server

A telepítés során a projekt Docker Compose konfigurációját használjuk.

## 5. Környezeti változók beállítása

A projekt tartalmaz egy mintakonfigurációt:

`.env.example`

Ebből létrehozzuk a saját konfigurációs fájlt:

```bash
cp .env.example .env
```

Szerkesztés:

```bash
nano .env
```

A fájlban található környezeti változók között az adminisztrátori jelszót is be kell állítani.

**Fontos:** saját, erős jelszót használjunk. A `.env` fájl bizalmas adatokat tartalmazhat, ezért ne tegyük közzé, és ne töltsük fel nyilvános Git-tárolóba.

A fájl mentése után ellenőrizzük a Docker Compose konfigurációt:

```bash
docker compose config -q
```

Ha nem jelenik meg hibaüzenet, a konfiguráció szintaktikailag megfelelő.

A szolgáltatások listázása:

```bash
docker compose config --services
```

A telepítésben szereplő szolgáltatások:

- `postgres`
- `collector`
- `spool-guard`
- `backend`
- `frontend`

## 6. Docker image-ek letöltése

```bash
docker compose pull
```

A parancs letölti a Compose fájlban meghatározott image-eket.

A letöltött image-ek ellenőrzése:

```bash
docker images
```

A lemezterület ellenőrzése:

```bash
df -h /
```

Ez azért fontos, mert az adatbázis és az alkalmazás konténerei jelentős tárhelyet igényelhetnek.

## 7. A Simple NetFlow Server indítása

### 7.1. Konténerek indítása

```bash
docker compose up -d
```

A `-d` paraméter miatt a konténerek a háttérben futnak tovább.

### 7.2. Konténerek állapotának ellenőrzése

```bash
docker compose ps
```

A sikeres indítás után az alábbi szolgáltatásokat kell látnunk:

| Szolgáltatás | Funkció |
|---|---|
| postgres | PostgreSQL adatbázis |
| collector | NetFlow/IPFIX/sFlow adatgyűjtés |
| spool-guard | Spool könyvtár felügyelete |
| backend | API és adatfeldolgozás |
| frontend | Webes kezelőfelület |

A PostgreSQL konténernél a `healthy` állapot különösen fontos.

### 7.3. Naplók ellenőrzése

```bash
docker compose logs --tail=50
```

A naplókban ellenőrizzük:
- elindult-e a PostgreSQL;
- elindult-e a backend;
- elindult-e a GoFlow2 collector;
- elindult-e az Nginx frontend;
- történt-e indítási vagy konfigurációs hiba.

A collector külön is megvizsgálható:

```bash
docker compose logs --tail=50 collector
```

## 8. Webes felület elérése

A Windows 11 kliensen böngészőből nyissuk meg:

`http://10.0.0.11:8080`

A bejelentkezéshez az `.env` fájlban megadott adminisztrátori jelszót használjuk.

A felületen az alábbi menüpontok érhetők el:

- Dashboard
- Traffic
- Flows
- Conversation
- Firewall
- Exporters
- Settings
- Informational

A Dashboard kezdetben üres vagy kevés adatot mutathat. Ez természetes, amíg nem érkeznek feldolgozható flow rekordok.

## 9. A szerver erőforrás-használatának ellenőrzése

A Docker konténerek pillanatnyi erőforrás-használata:

```bash
docker stats --no-stream
```

A rendszer memóriahasználata:

```bash
free -h
```

A lemezterület:

```bash
df -h /
```

A vizsgálat célja annak ellenőrzése, hogy a NetFlow szerver a rendelkezésre álló virtuális gépen megfelelően működik-e.

## 10. NetFlow fogadásának ellenőrzése

A Simple NetFlow Server collector szolgáltatása UDP-n fogadja a forgalmi adatokat.

### 10.1. UDP-portok ellenőrzése Debianon

```bash
ss -lunp | grep -E '2055|6343'
```

A 2055-ös és 6343-as UDP-portnak elérhetőnek kell lennie a Docker által publikált portokon.

A portok szerepe:

- UDP 2055: NetFlow/IPFIX.
- UDP 6343: sFlow.

### 10.2. Collector naplójának követése

```bash
cd /opt/simple-netflow-server

docker compose logs -f collector
```

A `-f` paraméter folyamatosan megjeleníti az új naplóbejegyzéseket.

Ezt a terminált a tesztelés során nyitva hagyhatjuk.

## 11. Windows 11 kliens – webes kapcsolat ellenőrzése

A Windows 11 kliensen PowerShellt indítunk.

A webes felület elérésének tesztelése:

```powershell
Test-NetConnection 10.0.0.11 -Port 8080
```

Sikeres kapcsolat esetén:

```text
ComputerName     : 10.0.0.11
RemoteAddress    : 10.0.0.11
RemotePort       : 8080
TcpTestSucceeded : True
```

A `TcpTestSucceeded : True` azt jelenti, hogy a Windows kliens TCP-kapcsolatot tudott létesíteni a Debian szerver 8080-as portjával.

Ez a teszt kizárólag a webes szolgáltatás hálózati elérhetőségét ellenőrzi. Nem bizonyítja a NetFlow adatgyűjtés működését.

## 12. Valódi NetFlow adat előállítása softflowd segítségével

A Windows PowerShell önmagában nem alakítja át a hálózati forgalmat NetFlow formátumúvá.

A valódi NetFlow teszthez a Debian szerveren a `softflowd` programot használjuk.

A softflowd a kiválasztott hálózati interfészen megfigyeli a forgalmat, flow rekordokat készít belőle, majd NetFlow formátumban továbbítja azokat a gyűjtő felé.

### 12.1. softflowd telepítése

```bash
apt install -y softflowd
```

A telepített verzió ellenőrzése:

```bash
softflowd -h
```

A használható opciók között fontosak:

| Paraméter | Funkció |
|---|---|
| `-i` | Figyelt hálózati interfész |
| `-n` | Export célcím és port |
| `-v` | NetFlow verzió |
| `-d` | Előtérben futtatás |
| `-t` | Időzítési beállítások |

### 12.2. A Debian systemd szolgáltatásának vizsgálata

```bash
cat /etc/default/softflowd
```

A telepítésben ez a fájl nem létezett.

A szolgáltatás definíciójának ellenőrzése:

```bash
cat /usr/lib/systemd/system/softflowd.service
```

A vizsgált Debian csomagban a service egy egyszerű placeholder volt:

```ini
[Service]
Type=oneshot
ExecStart=/bin/true
ExecReload=/bin/true
RemainAfterExit=on
```

Ez azt jelenti, hogy a szolgáltatás indítása önmagában nem indítja el a tényleges softflowd adatgyűjtést.

Ezért először kézzel indítjuk el a programot.

### 12.3. softflowd indítása

A laborhálózatban a Debian szerver IP-címe `10.0.0.11`.

A NetFlow szerver UDP 2055-ös portjára a softflowd a helyi loopback címen küldi az exportokat:

```bash
softflowd -i enp1s0 \
-n 127.0.0.1:2055 \
-v 9 \
-d
```

A paraméterek jelentése:

- `-i enp1s0`: a Debian hálózati interfészét figyeli.
- `-n 127.0.0.1:2055`: a NetFlow exportot a helyi UDP 2055-ös portra küldi.
- `-v 9`: NetFlow v9 formátumot használ.
- `-d`: előtérben fut, így a terminálban látható az indulási állapot.

Sikeres indítás esetén hasonló üzenet jelenik meg:

```text
softflowd v1.1.1 starting data collection
Exporting flows from enp1s0 to [127.0.0.1]:2055
```

A terminált hagyjuk futni.

**Megjegyzés:** a softflowd a Debian `enp1s0` interfészén megfigyelhető forgalomból készít flow-kat. Nem kizárólag a Windows kliens forgalmát figyeli.

## 13. NetFlow exportcsomagok ellenőrzése tcpdump segítségével

A softflowd elindítása után ellenőrizzük, hogy valóban küld-e UDP exportcsomagokat.

### 13.1. tcpdump telepítése

```bash
apt install -y tcpdump
```

### 13.2. Az exportcsomagok megfigyelése

Mivel a softflowd célcíme `127.0.0.1:2055`, a loopback interfészen kell figyelnünk:

```bash
tcpdump -ni lo -vv udp port 2055
```

A sikeres működés során hasonló sorokat láthatunk:

```text
127.0.0.1.56008 > 127.0.0.1.2055
UDP, length 436
```

Ez azt igazolja, hogy a softflowd UDP-csomagokat küld a helyi 2055-ös portra.

A `tcpdump` által jelzett `bad udp cksum` önmagában nem feltétlenül valódi hálózati hiba. Helyi forgalomnál a checksum offloading miatt is megjelenhet ilyen jelzés.

**Fontos:** a `tcpdump` által látott UDP-csomag önmagában még nem bizonyítja, hogy a collector sikeresen dekódolta a NetFlow rekordokat.

## 14. Windows kliens – egyszerű UDP-kapcsolatteszt

A Windows kliensről egy egyszerű UDP tesztprogrammal is ellenőrizhető, hogy a Debian szerver UDP-portja elérhető-e.

A teszthez használt PowerShell fájl neve:

`nftest.ps1`

Futtatás előtt az aktuális PowerShell folyamatban engedélyezhetjük a szkript végrehajtását:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
```

A szkript futtatása:

```powershell
.\nftest.ps1 10.0.0.11 -Port 2055
```

Ez a teszt UDP-datagramot küld a szerverre.

**Lényeges különbség:** a szkript egyszerű UDP tesztadatot küld, nem valódi NetFlow v9 rekordot. Ezért a sikeres UDP-küldés nem jelenti automatikusan azt, hogy a Dashboardon új flow rekord jelenik meg.

A valódi NetFlow rekordokat a jelen laborban a Debianon futó softflowd állítja elő.

## 15. Docker konténer forgalmának vizsgálata

Egy másik Debian terminálban ellenőrizhetjük a konténerek hálózati forgalmát:

```bash
cd /opt/simple-netflow-server

docker stats
```

A collector sorában a `NET I/O` értékeket figyeljük.

Ha érkeznek UDP exportcsomagok, a konténer hálózati forgalma növekedhet.

A `docker stats` azonban önmagában nem bizonyítja a flow rekordok sikeres feldolgozását. Ehhez a webes felületet és a collector működését is ellenőrizni kell.

## 16. A tényleges adatfeldolgozás ellenőrzése

A Simple NetFlow Server a beérkező adatokat feldolgozza és tárolja.

A telepítés során használt egyik ellenőrzési lehetőség a collector spool könyvtárának vizsgálata:

```bash
docker compose exec collector sh -c \
'ls -lh /data && wc -l /data/flows.jsonl'
```

A parancs:
- listázza a `/data` könyvtár tartalmát;
- megmutatja a `flows.jsonl` fájl méretét;
- megszámolja a fájl sorait.

Ha a projekt aktuális konfigurációjában ez a fájl és könyvtár létezik, a sorok száma segíthet ellenőrizni a rekordok keletkezését.

Ha a fájl nem létezik, az önmagában nem bizonyítja az adatgyűjtés hibáját: a tényleges spool útvonalat a Compose konfigurációban kell ellenőrizni.

## 17. A webes felületen megjelenő adatok ellenőrzése

A Windows kliens böngészőjében nyissuk meg:

`http://10.0.0.11:8080`

### 17.1. Dashboard

A Dashboardon a következő információkat vizsgálhatjuk:

- forgalom időbeli alakulása;
- legnagyobb forgalmat generáló források;
- célállomások;
- forgalmi mennyiségek.

### 17.2. Flows

A Flows menüpontban részletes forgalmi rekordokat lehet vizsgálni.

A fontosabb mezők:

| Mező | Jelentés |
|---|---|
| Last Seen | Utolsó észlelés ideje |
| Exporter | Az exportáló eszköz címe |
| Source | Forrás IP-cím |
| Destination | Cél IP-cím |
| Protocol | Hálózati protokoll |
| Service | Felismert szolgáltatás |
| Input Interface | Bemeneti interfész |
| Output Interface | Kimeneti interfész |
| Traffic | Forgalom mérete |
| Packets | Csomagok száma |
| Flows | Flow rekordok száma |

A Flows oldalon a protokoll, IP-cím, port és exporter alapján is szűrhetünk.

## 18. A sikeres tesztelés feltételei

A labor akkor tekinthető működőnek, ha az alábbi ellenőrzések sikeresek:

1. A Docker Engine elindul.
2. A Simple NetFlow Server mind az öt konténere működik.
3. A PostgreSQL állapota `healthy`.
4. A Windows kliens eléri a webes felületet.
5. A collector UDP 2055-ös portja elérhető.
6. A softflowd elindul és a megfelelő interfészt figyeli.
7. A tcpdump látja a softflowd NetFlow exportcsomagjait.
8. A Dashboardon megjelennek a feldolgozott forgalmi adatok.
9. A Flows oldalon részletes flow rekordok láthatók.

A labor tesztelése során a softflowd által előállított NetFlow v9 adatok megjelentek a Simple NetFlow Server Dashboardján és Flows oldalán.

## 19. Fontos megjegyzések és hibakeresés

### Üres Dashboard

Lehetséges okok:
- még nem érkezett valódi NetFlow adat;
- a softflowd nem fut;
- rossz interfészt figyelünk;
- nem megfelelő az export célcíme vagy portja;
- a collector nem tudja feldolgozni az adatokat.

### UDP-csomagok láthatók, de nincs flow rekord

Ellenőrizzük:
- a NetFlow verziót;
- a collector naplóit;
- a softflowd exportcsomagokat;
- a Docker portpublikálást;
- a Dashboard időszűrőjét.

### softflowd systemd szolgáltatás

A vizsgált Debian csomag systemd unitja nem indítja el a tényleges softflowd folyamatot. A laborban ezért kézi indítást használtunk.

Az automatikus indításhoz külön, megfelelő systemd konfiguráció szükséges. Ezt a következő feladatban kell elkészíteni és ellenőrizni.

## 20. A labor eredménye

A feladat végére rendelkezésre áll:

- Debian 13 alapú NetFlow szerver;
- Docker Engine és Docker Compose;
- Simple NetFlow Server v0.9.2;
- működő PostgreSQL adatbázis;
- GoFlow2 alapú collector;
- NetFlow v9 exportot előállító softflowd;
- Windows 11 kliensről elérhető webes felület;
- Dashboard és részletes Flows nézet.

A labor további bővítésének alapja ez a működő NetFlow infrastruktúra. Erre építhető a következő feladat, amelyben a Windows kliensről indított, szándékosan gyanús webes aktivitást vizsgáljuk majd a monitorozó rendszerekkel.
