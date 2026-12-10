# iSCSI Tároló (Target) Létrehozása Debian 13 Szerveren és Csatolása Windows Kliensen

Ez a jegyzet lépésről lépésre bemutatja, hogyan alakítsunk ki egy **iSCSI Target** (tároló szerver) szolgáltatást egy frissen telepített **Debian 13 (Trixie)** rendszeren a modern `targetcli-fb` eszköz segítségével, hogyan korlátozzuk a hozzáférést **UFW tűzfallal** a `10.0.0.0/24` hálózatra, majd hogyan csatoljuk azt **Windows kliensről** (Initiator).

---

## Kiindulási környezet (Topológia)

* **iSCSI Szerver (Target):** Debian 13 (`10.0.0.10/24`)
* **Windows Kliens (Initiator):** Windows 10 / 11 / Server (`10.0.0.20/24`)
* **Engedélyezett alhálózat:** `10.0.0.0/24`
* **Tároló típusa:** Fájl alapú virtuális lemez (*FileIO* - gyakorláshoz ideális, de éles környezetben dedikált partíció vagy LVM kötet ajánlott).

---

## 1. Lépés: Szükséges csomagok telepítése (Debian 13)

Lépjünk be a Debian szerverre `root` jogosultsággal (vagy használjunk `sudo`-t), frissítsük a csomaglistát, majd telepítsük a `targetcli-fb` csomagot (és az `ufw`-t, ha még nincs fent).

```bash
apt update
apt install -y targetcli-fb ufw
```

Ellenőrizzük, hogy a szolgáltatás fut-e:

```bash
systemctl status rtslib-fb-targetctl
```

---

## 2. Lépés: Tűzfal (UFW) konfigurálása

Az iSCSI protokoll alapértelmezés szerint a **TCP 3260**-as portot használja. A feladat szerint ezt **kizárólag a `10.0.0.0/24` alhálózatból** engedélyezzük.

> ⚠️ **Fontos:** Mielőtt bekapcsolnád az UFW tűzfalat, győződj meg róla, hogy az SSH port (TCP 22) engedélyezve van, különben kizárod magad a szerverről!

```bash
# SSH engedélyezése (hogy ne szakadjon meg a kapcsolat)
ufw allow ssh

# iSCSI (TCP 3260) engedélyezése CSAK a 10.0.0.0/24 hálózatból
ufw allow from 10.0.0.0/24 to any port 3260 proto tcp

# Tűzfal engedélyezése (ha még nem aktív)
ufw enable

# Szabályok ellenőrzése
ufw status verbose
```

---

## 3. Lépés: Windows kliens IQN nevének lekérdezése

Ahhoz, hogy a Debian szerveren beállítsuk a jogosultságokat (ACL), szükségünk van a Windows kliens egyedi azonosítójára, az **IQN** (*iSCSI Qualified Name*) névre.

1. Nyomd meg a `Win + R` billentyűkombinációt a Windows gépen, írd be: `iscsicpl`, majd nyomj Entert.
2. Ha felugrik egy ablak, hogy a *Microsoft iSCSI szolgáltatás nem fut*, kattints az **Igen** gombra (ez automatikusan elindítja a szolgáltatást).
3. Az *iSCSI kezdeményező tulajdonságai* ablakban kattints a **Konfiguráció** (*Configuration*) fülre.
4. Másold ki a **Kezdeményező neve** (*Initiator Name*) mezőben található értéket.
   * *Példa:* `iqn.1991-05.com.microsoft:desktop-win11`

---

## 4. Lépés: iSCSI Target konfigurálása (`targetcli`)

Térjünk vissza a Debian 13 szerver termináljába. Először hozzunk létre egy könyvtárat, ahol a virtuális merevlemez-fájlt tárolni fogjuk.

```bash
mkdir -p /var/lib/iscsi_disks
```

Indítsuk el a `targetcli` interaktív felületét:

```bash
targetcli
```

A `targetcli` egy mappaszerkezethez hasonló parancssori felületet ad (`/>`). Hajtsuk végre az alábbi lépéseket sorban:

### 4.1. Háttértár (Backstore) létrehozása
Hozunk létre egy 1 GB méretű virtuális lemezfájlt `lun0_disk` néven:

```text
/> cd /backstores/fileio
/backstores/fileio> create lun0_disk /var/lib/iscsi_disks/disk01.img 1G
```

### 4.2. iSCSI Target létrehozása
Hozzuk létre magát a céleszközt. Az IQN formátuma: `iqn.ÉÉÉÉ-HH.fordított-domain:azonosító`.

```text
/backstores/fileio> cd /iscsi
/iscsi> create iqn.2026-12.hu.iskola:storage.target01
```

### 4.3. LUN hozzárendelése a Targethez

A **LUN** (Logical Unit Number) maga a konkrét, logikailag elkülönített tárhelyegység (egy virtuális merevlemez), míg a Target csupán a hálózati elérési pont (egy cím és egy kapu a hálózaton).

A hozzárendelés azért szükséges, mert Target önmagában csak egy üres kapcsolódási pont, tárhely nélkül. Ahhoz, hogy a Windows kliens a csatlakozás után valóban lásson egy formázható lemezt a Lemezkezelőben, össze kell kapcsolni a kettőt.

Hogyan működik a kettő kapcsolata? Target (Célpont): Olyan, mint egy épület utcai bejárata vagy egy szerver hálózati azonosítója (**IQN** név + IP-cím + **3260**-as port). A Windows kliens ezen a néven keresztül jelentkezik be a Debian szerverre.

Backstore / Storage Object (Háttértár): Ez maga a fizikai valóság a Debian szerveren (például egy létrehozott .img fájl, egy **LVM** kötet vagy egy üres partíció).

**LUN** (Logikai Egységszám): Ez a sorszám (**LUN** 0, **LUN** 1, stb.), amit a háttértár kap, amikor hozzárendeled a Targethez. A Windows kliens ezeket a sorszámokat látja különálló fizikai merevlemezekként.

Miért jó, hogy ez két külön lépés? Több lemez egy kapcsolaton: Egyetlen Target alá több **LUN**-t is berakhatsz (**LUN** 0 = 20 GB a biztonsági mentéseknek, **LUN** 1 = 50 GB az adatoknak). A kliensnek elég egyszer csatlakoznia a Targethez, és azonnal megkapja mindkét meghajtót.

Rugalmas csere és bővítés: A háttértárakat függetlenül kezelheted a hálózati eléréstől. Ha egy lemezt le akarsz választani a kliensről, elég megszüntetni a **LUN** hozzárendelést a Target alatt, magát az adatfájlt vagy partíciót nem kell törölnöd.

Hozzáférés-vezérlés (**ACL**): A Target szintjén szabályozhatod, hogy melyik kliens (melyik Windows gép **IQN** azonosítója) férhet hozzá az alá rendelt **LUN**-okhoz.

Lépjünk be a létrehozott target `tpg1` (*Target Portal Group 1*) mappájába, és csatoljuk hozzá a korábban létrehozott lemezt:

```text
/iscsi> cd iqn.2026-12.hu.iskola:storage.target01/tpg1/luns
/iscsi/iqn.20.../tpg1/luns> create /backstores/fileio/lun0_disk
```

### 4.4. Hozzáférés-vezérlés (ACL) beállítása a Windows klienshez
Engedélyezzük a 3. lépésben kimásolt Windows IQN név csatlakozását:

```text
/iscsi/iqn.20.../tpg1/luns> cd ../acls
/iscsi/iqn.20.../tpg1/acls> create iqn.1991-05.com.microsoft:desktop-win11
```
*(Megjegyzés: Itt a saját Windows géped IQN nevét használd!)*

### 4.5. (Opcionális) CHAP hitelesítés beállítása
Ha jelszavas védelmet is szeretnénk az IQN szűrés mellé, az ACL-en belül beállíthatjuk:

```text
/iscsi/iqn.20.../tpg1/acls> cd iqn.1991-05.com.microsoft:desktop-win11
/iscsi/iqn.20.../acls/iqn.1991...> set auth userid=iskola_user
/iscsi/iqn.20.../acls/iqn.1991...> set auth password=TitkosJelszo123
```

### 4.6. Konfiguráció ellenőrzése és mentése
Lépjünk vissza a gyökérbe (`cd /`), nézzük meg a teljes fastruktúrát (`ls`), majd mentsük a beállításokat és lépjünk ki:

```text
/iscsi/iqn.20...> cd /
/> ls
/> saveconfig
/> exit
```

> 💡 **Tipp:** A `saveconfig` parancs elmenti a beállításokat a `/etc/rtslib-fb-target/saveconfig.json` fájlba, így a szerver újraindítása után is automatikusan betöltődik a konfiguráció.

---

## 5. Lépés: Tároló csatolása és formázása Windows kliensen

1. Nyisd meg újra az **iSCSI kezdeményezőt** (`iscsicpl`).
2. A **Célok** (*Targets*) fülön a **Cél** (*Target*) mezőbe írd be a Debian szerver IP-címét: `10.0.0.10`, majd kattints a **Gyors csatlakozás...** (*Quick Connect...*) gombra.
3. A felugró ablakban meg kell jelennie a szerveren létrehozott targetnek (`iqn.2026-12.hu.iskola:storage.target01`) **Csatlakozva** (*Connected*) állapottal.
   * *Ha CHAP hitelesítést is állítottál be:* A csatlakozás előtt kattints a **Kész** (*Done*) gombra, jelöld ki a targetet, kattints a **Csatlakozás** (*Connect*) -> **Speciális...** (*Advanced...*) gombra, pipáld be a *CHAP bejelentkezés engedélyezése* opciót, és add meg a felhasználónevet és jelszót.
4. Kattints az **OK** gombra az ablak bezárásához.

### Lemez inicializálása a Lemezkezelőben
A Windows most már egy új, fizikai merevlemezként látja az iSCSI tárolót.

1. Kattints jobb gombbal a **Start menüre**, és válaszd a **Lemezkezelés** (*Disk Management*) menüpontot.
2. Automatikusan felugrik a *Lemez inicializálása* ablak: válaszd a **GPT** partíciós stílust, majd kattints az **OK** gombra.
3. Keresd meg az új (5 GB-os, fekete sávos, *Nem lefoglalt*) lemezt a listában.
4. Kattints rá jobb gombbal -> **Új egyszerű kötet...** (*New Simple Volume...*).
5. Kövesd a varázslót (adj neki meghajtóbetűjelet, pl. `I:`, formázd **NTFS** fájlrendszerre, és adj neki nevet, pl. `iSCSI_Tarolo`).

---

## 6. Lépés: Tesztelés és hibakeresés

* **Windows oldalon:** Nyisd meg a Fájlkezelőt (*Ez a gép*), és ellenőrizd, hogy megjelent-e az új `I:` meghajtó. Hozz létre rajta egy teszt fájlt!
* **Debian oldalon:** Ellenőrizd az aktív kapcsolatokat a szerveren:
  ```bash
  ss -tulpn | grep 3260
  targetcli sessions
  ```
* **Tűzfal tesztelése:** Próbálj meg csatlakozni egy másik alhálózatból (nem `10.0.0.0/24`) – a tűzfalnak el kell dobnia a kérést (`ufw status` naplózással ellenőrizhető).
