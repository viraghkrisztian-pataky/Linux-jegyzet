## 16. További hálózati és szerverszolgáltatások tűzfalszabályai (`ens33` és `ens35`)

Az alábbi beállítások a külső (`ens33`) interfész védelmét, valamint a belső (`ens35`) interfészen futó alapvető hálózati szolgáltatások (DHCP, NTP, Samba) elérését szabályozzák.

### 16.1. Bejövő ICMP (ping) tiltása az `ens33` interfészen

Az UFW alapértelmezett konfigurációja a `/etc/ufw/before.rules` fájlban engedélyezi a bejövő ICMP `echo-request` (ping) csomagokat. Ha a külső (`ens33`) interfészen el szeretnénk rejteni a szervert a ping-kérések elől, módosítani kell ezt a szabályt.

A konfigurációs fájl megnyitása:

```bash
nano /etc/ufw/before.rules
```

Keressük meg az `# ok icmp codes for INPUT` szakaszt, és módosítsuk az `echo-request` sort úgy, hogy kifejezetten az `ens33` interfészre vonatkozóan `DROP` műveletet hajtson végre (vagy adjuk hozzá elé a tiltó szabályt):

```bash
# ok icmp codes for INPUT
-A ufw-before-input -i ens33 -p icmp --icmp-type echo-request -j DROP
-A ufw-before-input -p icmp --icmp-type destination-unreachable -j ACCEPT
-A ufw-before-input -p icmp --icmp-type time-exceeded -j ACCEPT
-A ufw-before-input -p icmp --icmp-type parameter-problem -j ACCEPT
-A ufw-before-input -p icmp --icmp-type echo-request -j ACCEPT
```

A szabályok betöltése:

```bash
ufw reload
```

**Ellenőrzés:**

Egy külső hálózaton lévő eszközről indítsunk ping-kérést a szerver `ens33` interfészének IP-címére:

```bash
ping -c 4 <ens33_IP_címe>
```

Elvárt eredmény: `100% packet loss` (a csomagok válasz nélkül eldobásra kerülnek), miközben a belső (`ens35`) hálózatból a ping továbbra is működik.

---

### 16.2. Kea DHCP szerver kérések fogadása – UDP 67 (`ens35`)

A belső hálózaton lévő kliensek automatikus IP-cím-kiosztásához engedélyezni kell a DHCP-kérések fogadását az `ens35` interfészen. Mivel a kliensek még nem rendelkeznek IP-címmel a kérés pillanatában (broadcast forgalmat használnak a `0.0.0.0` forráscímről a `255.255.255.255` célcímre), a szabályt nem szabad forrás IP-tartományra szűkíteni.

```bash
ufw allow in on ens35 to any port 67 proto udp
```

**Megjegyzés:** A Kea DHCPv4 konfigurációjában (`/etc/kea/kea-dhcp4.conf`) szintén az `ens35` interfészt kell megadni a `"interfaces-config"` szakaszban.

**Ellenőrzés:**

A szabály listázása és a Kea szolgáltatás állapotának ellenőrzése:

```bash
ufw status numbered
systemctl status kea-dhcp4-server
```

---

### 16.3. NTP kérések fogadása – UDP 123 (`ens35`)

A belső hálózat klienseinek pontos időszinkronizálásához engedélyezni kell az NTP-forgalmat az `ens35` interfészen.

```bash
ufw allow in on ens35 from 10.0.0.0/24 to any port 123 proto udp
```

*(Amennyiben a belső hálózat IP-tartománya eltér a `10.0.0.0/24` címtől, a `from` paramétert a saját alhálózatodra kell módosítani.)*

A Chrony konfigurációjában (`/etc/chrony/chrony.conf`) szintén engedélyezni kell a belső alhálózatot:

```ini
pool 2.debian.pool.ntp.org iburst
bindaddress 10.0.0.1
allow 10.0.0.0/24
```

**Ellenőrzés:**

A tűzfalszabály ellenőrzése és a Chrony kliensek listázása:

```bash
ufw status numbered
chronyc clients
```

Elvárt eredmény: a `chronyc clients` kimenetében megjelennek a belső hálózatról szinkronizáló kliensek IP-címei.

---

### 16.4. Samba fájlmegosztás engedélyezése – TCP 445 (`ens35`)

A megosztott mappák eléréséhez kizárólag a belső hálózat irányából (`ens35`) engedélyezzük az SMB protokollt.

```bash
ufw allow in on ens35 from 10.0.0.0/24 to any port 445 proto tcp
```

*(Opcionális: ha régebbi kliensek vagy hálózati felderítés miatt NetBIOS névfeloldásra is szükség van, a `137,138/udp` és `139/tcp` portok is engedélyezhetők ugyanerre az interfészre és alhálózatra.)*

**Ellenőrzés:**

A szabály és a Samba szolgáltatás állapotának ellenőrzése:

```bash
ufw status numbered
systemctl status smbd
```

Windows kliensről a megosztás elérésének tesztelése:

```powershell
\\<szerver_belső_IP_címe>
```

---

### 16.5. Összesített ellenőrzés és forgalomszámlálók figyelése

Az új szabályok hozzáadása után ellenőrizzük az aktív tűzfalszabályokat és a csomagszámlálókat:

```bash
ufw status verbose
watch -n 1 'iptables -L ufw-user-input -n -v'
```

A `watch` kimenetében a kliensek csatlakozásakor növekednie kell a `pkts` és `bytes` értékeknek a `67/udp`, `123/udp` és `445/tcp` portokra vonatkozó `ens35` soroknál.