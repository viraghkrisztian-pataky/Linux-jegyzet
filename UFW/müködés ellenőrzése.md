## 14. UFW és NAT szabályok számlálóinak ellenőrzése

Az iptables minden szabályhoz csomag- és adatforgalmi számlálót vezet. Ezek segítségével ellenőrizhető, hogy az adott tűzfalszabályra érkezik-e forgalom.

### 14.1. UFW szabályok számlálóinak megtekintése

```bash
sudo iptables -L ufw-user-input -n -v
```

A kimenetben a következő oszlopok a fontosak:

| Oszlop | Jelentés |
|---|---|
| `pkts` | A szabályra illeszkedő csomagok száma |
| `bytes` | Az illeszkedő csomagok összesített mérete bájtban |
| `target` | A szabály művelete, például ACCEPT vagy DROP |
| `prot` | Protokoll: TCP, UDP vagy ALL |
| `in` | Bejövő hálózati interfész |
| `out` | Kimenő hálózati interfész |
| `source` | Forrás IP-cím vagy hálózat |
| `destination` | Cél IP-cím |

Ha egy szabály számlálója növekszik, akkor a forgalom illeszkedik az adott szabályra.

### 14.2. Számlálók folyamatos figyelése

Az UFW bejövő szabályainak folyamatos figyelése:

```bash
watch -n 1 'iptables -L ufw-user-input -n -v'
```

Az összes iptables-lánc megtekintése:

```bash
watch -n 1 'iptables -L -n -v'
```

A `watch -n 1` parancs másodpercenként frissíti a megjelenített adatokat.

Kilépés a figyelésből: `Ctrl+C`.

### 14.3. NAT-szabály számlálójának ellenőrzése

A NAT POSTROUTING láncának megtekintése:

```bash
sudo iptables -t nat -L POSTROUTING -n -v
```

Folyamatos figyelése:

```bash
watch -n 1 'iptables -t nat -L POSTROUTING -n -v'
```

A NAT-szabályban a következő értékeket kell figyelni:

- `pkts`: a NAT-szabályra illeszkedő csomagok száma.
- `bytes`: az érintett adatforgalom mérete.
- `MASQUERADE`: a címfordítást végrehajtó művelet.
- `enp1s0`: a kimenő hálózati interfész.
- `10.0.0.0/24`: a belső hálózat.

Ha a belső hálózatból internetes forgalmat indítunk, a NAT-szabály számlálójának növekednie kell.

### 14.4. Számlálók nullázása

A számlálók nullázása nem törli a tűzfalszabályokat, kizárólag a hozzájuk tartozó csomag- és bájtszámlálókat állítja vissza nullára.

**Az UFW bejövő szabályainak számlálóinak nullázása:**

```bash
sudo iptables -Z ufw-user-input
```

**Az összes szűrőtáblabeli számláló nullázása:**

```bash
sudo iptables -Z
```

**A NAT POSTROUTING számlálóinak nullázása:**

```bash
sudo iptables -t nat -Z POSTROUTING
```

**Az összes NAT-számláló nullázása:**

```bash
sudo iptables -t nat -Z
```

A nullázás után újra elindítható a folyamatos figyelés, így pontosan látható, hogy az adott teszt során mely szabályok számlálói növekednek.

### 14.5. Gyakorlati tesztelés Windows kliensről

A Debian szerveren indítsuk el a számlálók figyelését:

```bash
watch -n 1 'iptables -L ufw-user-input -n -v'
```

Ezután a Windows kliensről indítsunk DNS-lekérdezést:

```powershell
nslookup dc1
```

SMB-megosztás elérése:

```powershell
\\dc1
```

A Debian szerveren figyeljük meg, hogy a megfelelő szabályok számlálói növekednek-e.

**Fontos:** a számláló növekedése azt mutatja, hogy a csomag illeszkedett a tűzfalszabályra. Ez önmagában még nem bizonyítja, hogy a mögöttes szolgáltatás megfelelően működik. A szolgáltatás válaszát külön is ellenőrizni kell.