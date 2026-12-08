# Samba Active Directory Tartományvezérlő (AD DC) Telepítési és Konfigurációs Jegyzet

> **Jelmagyarázat:** A dokumentumban a környezettől függő változók – mint például a hosztnév (*dc1*), a tartománynév (*debian.lan* / *DEBIAN*), az IP-címek (*10.0.0.1*) és a hálózati tartományok – *dőlt betűvel* vannak kiemelve. (Megjegyzés: a kódblokkokon belül a szabványos Markdown nem formázza a szöveget, ezért a változók ott `<változó>` vagy közvetlen elnevezés formájában szerepelnek, a szöveges részekben pedig *dőlt* kiemeléssel.)

---

## 1. Alapbeállítások és hálózati névfeloldás

A telepítés előtt állítsuk be a szerver hosztnevét (amely nem egyezhet meg a későbbi NetBIOS domain névvel).

```bash
hostnamectl set-hostname dc1
```

Módosítsuk az `/etc/hosts` fájlt úgy, hogy a szerver statikus IP-címe (*10.0.0.1*) a teljes minősített domain névre (*dc1.debian.lan*) és a rövid hosztnévre (*dc1*) mutasson (a `127.0.1.1`-es sort töröljük):

```text
127.0.0.1       localhost       localhost.localdomain
10.0.0.1        dc1.debian.lan  dc1

# The following lines are desirable for IPv6 capable hosts
::1     localhost ip6-localhost ip6-loopback
ff02::1 ip6-allnodes
ff02::2 ip6-allrouters
```

---

## 2. Szükséges csomagok telepítése és előkészítés

Telepítsük a Samba AD DC, a Kerberos, a Winbind, a DNS-eszközök és az időszinkronizáció (Chrony) működéséhez szükséges csomagokat:

```bash
apt-get update
apt-get install acl attr samba smbclient samba-ad-dc winbind krb5-config krb5-user libpam-winbind libnss-winbind libpam-krb5 dnsutils chrony -y
```

Töröljük az alapértelmezett Kerberos és Samba konfigurációs fájlokat, hogy a tartomány létrehozása tiszta lappal induljon:

```bash
rm -f /etc/krb5.conf
rm -f /etc/samba/smb.conf
```

---

## 3. Tartomány létrehozása (Provisioning)

Hozzuk létre az Active Directory tartományt a megadott Realm (*DEBIAN.LAN*) és NetBIOS domain (*DEBIAN*) adatokkal:

```bash
samba-tool domain provision --use-rfc2307 --realm=DEBIAN.LAN --domain=DEBIAN --server-role=dc --dns-backend=SAMBA_INTERNAL
```

Másoljuk a generált Kerberos konfigurációs fájlt a rendszer megfelelő könyvtárába:

```bash
cp /var/lib/samba/private/krb5.conf /etc/
```

---

## 4. NTP (Időszinkronizációs) szerver beállítása

Az Active Directory (Kerberos) működéséhez elengedhetetlen a pontos időszinkronizáció. Hozzuk létre a Samba NTP aláíró socket könyvtárát, és állítsuk be a jogosultságokat:

```bash
mkdir -p /var/lib/samba/ntp_signd
chown root:_chrony /var/lib/samba/ntp_signd
chmod 750 /var/lib/samba/ntp_signd
```

Nyissuk meg az `/etc/chrony/chrony.conf` fájlt, és adjuk hozzá a következő sorokat a fájl végéhez (beállítva a szerver IP-címét, mint *10.0.0.1* és a helyi alhálózatot, mint *10.0.0.0/24*):

```text
# Samba NTP beállítások
bindaddress 10.0.0.1
allow 10.0.0.0/24
ntpsigndsocket /var/lib/samba/ntp_signd
```

Indítsuk újra a szolgáltatást, és ellenőrizzük a szinkronizációt:

```bash
systemctl restart chrony
chronyc tracking
chronyc sources
```

---

## 5. Samba és DNS konfiguráció véglegesítése

Ellenőrizzük az `/etc/samba/smb.conf` fájlt. Győződjünk meg a külső DNS továbbító (*192.168.100.120*) helyességéről, és a `[global]` szakasz végére vegyük fel az öröklődő ACL-ek engedélyezését:

```ini
[global]
    # ... meglévő beállítások ...
    dns forwarder = 192.168.100.120
    inherit acls = yes
```

Állítsuk be az `/etc/resolv.conf` fájlt, hogy a szerver saját magát (*10.0.0.1*) használja elsődleges DNS-kiszolgálóként a *debian.lan* zónához, majd védjük le a fájlt felülírás ellen:

```text
search debian.lan
nameserver 10.0.0.1
```

```bash
chattr +i /etc/resolv.conf
```

---

## 6. Szolgáltatások indítása és alapvető tesztek

Állítsuk le és tiltsuk le a hagyományos Samba szolgáltatásokat, majd engedélyezzük és indítsuk el a `samba-ad-dc` démont:

```bash
systemctl stop smbd nmbd winbind
systemctl disable smbd nmbd winbind
systemctl unmask samba-ad-dc
systemctl start samba-ad-dc
systemctl enable samba-ad-dc
```

### DNS névfeloldás tesztelése
Ellenőrizzük az A és SRV rekordokat a *dc1.debian.lan* és *debian.lan* nevekre:

```bash
host -t A dc1.debian.lan
host -t SRV _ldap._tcp.debian.lan
host -t SRV _kerberos._udp.debian.lan
```

---

## 7. DNS zónák kezelése (Reverse Lookup és hibás A rekordok)

Ha a telepítéskor nem adtunk meg egyedi jelszót az *Administrator* fióknak, most beállíthatjuk:

```bash
samba-tool user setpassword Administrator
```

### Fordított (Reverse) DNS zóna létrehozása
Listázzuk a zónákat, majd hozzuk létre a fordított zónát (*0.0.10.in-addr.arpa* a *10.0.0.0/24* hálózathoz) és a PTR rekordot a *10.0.0.1* címhez:

```bash
samba-tool dns zonelist 127.0.0.1 -U Administrator
samba-tool dns zonecreate 127.0.0.1 0.0.10.in-addr.arpa -U Administrator
samba-tool dns add 127.0.0.1 0.0.10.in-addr.arpa 1 PTR dc1.debian.lan -U Administrator
```

Ellenőrzés:

```bash
host -t PTR 10.0.0.1
```

### Felesleges A rekord törlése (ha a szervernek több hálózati kártyája van)
Ha a *dc1* hosztnévhez egy második (pl. NAT-olt *192.168.109.113*) IP-cím is bekerült a DNS-be, töröljük azt:

```bash
samba-tool dns query 127.0.0.1 debian.lan dc1 A -U Administrator
samba-tool dns delete 127.0.0.1 debian.lan dc1 A 192.168.109.113 -U Administrator
```

---

## 8. Samba és Kerberos működésének ellenőrzése

```bash
smbclient -L localhost -U%
smbclient //localhost/netlogon -UAdministrator -c 'ls'
samba-tool domain level show
kinit administrator
klist
```

Jelszóházirend megtekintése és módosítása:

```bash
samba-tool domain passwordsettings show
samba-tool domain passwordsettings set --help
```

---

## 9. Windows kliens csatlakoztatása és RSAT eszközök

1. A Windows kliensen (pl. *win10*) állítsuk be a DNS-szervert a tartományvezérlő IP-címére (*10.0.0.1*).
2. Teszteljük a feloldást parancssorból: `nslookup debian.lan`
3. A **Rendszer tulajdonságai** ablakban léptessük be a gépet a *debian* (vagy *debian.lan*) tartományba az *Administrator* hitelesítő adataival.

### RSAT (Távoli kiszolgálófelügyeleti eszközök) telepítése PowerShellből
*(A telepítéshez internetkapcsolat szükséges)*:

```powershell
# Elérhető RSAT csomagok listázása
Get-WindowsCapability -Online | Where-Object Name -like 'RSAT*'

# Active Directory eszközök telepítése
Add-WindowsCapability -Online -Name Rsat.ActiveDirectory.DS-LDS.Tools~~~~0.0.1.0

# DNS-kezelő telepítése
Add-WindowsCapability -Online -Name Rsat.Dns.Tools~~~~0.0.1.0

# Csoportházirend-kezelő (GPO) telepítése
Add-WindowsCapability -Online -Name Rsat.GroupPolicy.Management.Tools~~~~0.0.1.0

# Telepítés állapotának ellenőrzése
Get-WindowsCapability -Online | Where-Object Name -like 'RSAT*' | Select-Object Name, State
```

---

## 10. Automatikus felhasználói kezdőkönyvtárak (Home Directory)

### 1. Megosztás létrehozása a Linux szerveren
Hozzuk létre a könyvtárat (*users*), és állítsuk be a csoporttulajdonost (*debian\domain admins*):

```bash
mkdir /users
chgrp "debian\domain admins" /users/
chmod 770 /users/
```

Adjuk hozzá a megosztást az `/etc/samba/smb.conf` fájl végéhez, majd töltsük újra a konfigurációt (`smbcontrol all reload-config`):

```ini
[users]
    path = /users
    read only = no
```

### 2. NTFS / Windows jogosultságok finomhangolása
Nyissuk meg Windows kliensről a `\\dc1.debian.lan` elérési utat, kattintsunk jobb gombbal a *users* mappára (**Tulajdonságok -> Biztonság -> Speciális**):
1. Tiltsuk le az öröklődést (*Öröklődés letiltása -> Örökölt engedélyek átalakítása explicit engedélyekké*).
2. Töröljük a felesleges bejegyzéseket, csak az *Administrator* és a *Domain Admins* maradjon teljes hozzáféréssel.
3. Adjunk hozzá két új engedélybejegyzést:
   - **Résztvevő:** *Domain Users* | **Érvényes erre:** *Csak ez a mappa* | **Engedélyek:** *Olvasás és végrehajtás*, *Mappa tartalmának listázása*, *Olvasás*.
   - **Résztvevő:** *LÉTREHOZÓ TULAJDONOS (CREATOR OWNER)* | **Érvényes erre:** *Ez a mappa, illetve almappái és fájljai* | **Engedélyek:** *Módosítás* (és az alatta lévő alapvető olvasási/írási jogok).

### 3. Felhasználói profil beállítása az Active Directory-ban
1. Nyissuk meg az **Active Directory – felhasználók és számítógépek** eszközt.
2. Hozzuk létre a felhasználót (pl. *Igazgató*, bejelentkezési név: *ig*), majd nyissuk meg a tulajdonságait.
3. A **Profil** fülön, a **Kezdőmappa** résznél válasszuk a **Meghajtóbetűjel** opciót (pl. *Z:*), és adjuk meg a következő elérési utat:
   ```text
   \\dc1.debian.lan\users\%USERNAME%
   ```
4. Az **Alkalmaz** gombra kattintva a rendszer automatikusan létrehozza a felhasználó saját mappáját (*ig*) a megfelelő jogosultságokkal.

---

## 11. Kliens oldali NTP tesztelés és hibaelhárítás

Windows kliensen az időszinkronizáció ellenőrzése és kényszerítése parancssorból (rendszergazdaként):

```cmd
w32tm /query /source
w32tm /query /status
w32tm /query /configuration
w32tm /resync /rediscover
w32tm /stripchart /computer:dc1.debian.lan /samples:5 /dataonly
```

### Csoportházirend (GPO) jogosultságok javítása
Ha a csoportházirendek alkalmazása jogosultsági hiba miatt meghiúsul a klienseken, futtassuk a szerveren:

```bash
samba-tool ntacl sysvolreset
```
