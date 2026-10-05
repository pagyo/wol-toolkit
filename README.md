# WOL Toolkit

## Tartalomjegyzék

- [/etc/hosts formátum](#etchosts-formátum)
- [Telepítés](#telepítés)
- [Használat](#használat)
- [Bash completion](#bash-completion)
- [Hordozhatóság](#hordozhatóság)
- [Eltávolítás](#eltávolítás)
- [Verziótörténet](#verziótörténet)
- [Szerző és licenc](#szerző-és-licenc)

Egyszerű Wake-on-LAN parancs DietPi, Linux Mint és régi Synology DSM 5.2+
rendszerekhez.

A főprogram POSIX `/bin/sh` script. Bash csak az opcionális TAB-kiegészítéshez
szükséges.

> A fejlesztői és architekturális döntések a [docs/DESIGN.md](docs/DESIGN.md),
> a még nyitott feladatok pedig a [docs/TODO.md](docs/TODO.md) fájlban vannak.

## /etc/hosts formátum

A gép MAC-címei az `/etc/hosts` sor végén, a `#` utáni megjegyzésben
tárolhatók.

```text
192.0.2.10  desktop  # 02:00:00:00:00:10
192.0.2.11  laptop   # wifi: 02:00:00:00:00:11
192.0.2.12  server   # 02:00:00:00:00:12, wifi: 02:00:00:00:00:13
```

A MAC-ek sorrendje nem kötött. Minden megtalált MAC alapértelmezésben Ethernet
MAC. Egy MAC csak akkor Wi-Fi MAC, ha közvetlenül előtte kis- és
nagybetűfüggetlen `wifi` jelölés, opcionális space/TAB, kettőspont és
opcionális space/TAB áll.

Például ezek mind érvényesek:

```text
wifi:AA:BB:CC:DD:EE:FF
wifi: AA:BB:CC:DD:EE:FF
wifi   :AA:BB:CC:DD:EE:FF
WiFi   :    AA:BB:CC:DD:EE:FF
```

Ha egy megjegyzésben több MAC van, a WOL az első olyan MAC-et használja,
amely előtt nincs `wifi:` jelölés.

## Telepítés

```sh
sudo ./install.sh
```

DietPi / Debian / Linux Mint alatt ajánlott backend:

```sh
sudo apt update
sudo apt install wakeonlan
```

A program a következő elérhető backendek közül választ, ebben a prioritási sorrendben:
`wakeonlan`, `etherwake`, `ether-wake`, `wakelan`. A Synology DSM 5.2 BusyBox
`ether-wake` appletje is támogatott. A telepítő kiírja, melyik backendet fogja
használni, és szándékosan nem futtat
automatikusan csomagkezelőt.

A telepítő a korábbi WOL Toolkit telepítést csak akkor távolítja el, ha azt
biztonságosan azonosítani tudja. Az ismeretlen eredetű `wol` fájlt érintetlenül
hagyja.

## Használat

```sh
wol
wol desktop
wol --debug desktop
wol --version
```

A `wol` listázza a WOL-ra alkalmas, Ethernet MAC-címmel rendelkező gépeket.
A `wol gépnév` feloldja a gép IP-címét, ellenőrzi az aktuális és a
`/etc/hosts`-ban tárolt MAC-címet, majd elküldi a magic packetet.

Ha az aktuális neighbour/ARP MAC és a tárolt Ethernet MAC eltér, a program
biztonsági okból nem küld WOL-csomagot.

A `--debug` kiírja a felismert interfészt, broadcast címet és WOL backendet.
A „Magic packet elküldve” azt jelenti, hogy a küldőprogram sikeresen lefutott;
önmagában nem bizonyítja, hogy a távoli gép már felébredt.

A `--version` csak a géppel is könnyen feldolgozható verzióazonosítót írja ki,
például final kiadásnál `v1.4.0 r20261004`, RC csomagnál pedig
`v1.4.0-rc2 r20261004`. A normál futások bannerében ugyanez az adat jelenik
meg a telepített `VERSION` és `RELEASE` fájlból.

## Bash completion

Ha létezik az `/etc/bash_completion.d`, a telepítő felrakja a completion
fájlt. Az aktuális Bash shellben kézzel is betölthető:

```sh
. /etc/bash_completion.d/wol
```

A completion nem tartalmaz külön MAC-parsert: a főprogram rejtett
`wol --complete` interfészét használja.

## Hordozhatóság

A főprogram POSIX `/bin/sh` kompatibilis. Az AWK-kód POSIX AWK megoldásokat
használ, GNU-specifikus capture array vagy `IGNORECASE` nélkül.

Alapeszközök: `/bin/sh`, `awk`, `tr`, valamint a POSIX shell `type` beépített parancsa.
Opcionális hálózati eszközök: `getent`, `ip`, `arp`.
Legalább egy WOL backend szükséges: `wakeonlan`, `etherwake`, `ether-wake` vagy `wakelan`.

## Eltávolítás

```sh
sudo ./uninstall.sh
```

Az eltávolító ugyanazokat a biztonságos azonosítási szabályokat használja, mint
a telepítő, és az `/etc/hosts` fájlt nem módosítja.

## Verziótörténet

Az **1.0–1.3 verziók belső fejlesztési/béta változatok voltak**. Nem jelentek
meg nyilvános WOL Toolkit kiadásként. A verziószámokat a kompatibilitás és a
korábbi helyi telepítések felismerése miatt őrizzük meg.

- **1.0 (béta):** az Ethernet MAC-nak a megjegyzés elején kellett állnia.
- **1.1 (béta):** tetszőleges MAC-sorrend és whitespace-toleráns,
  kis/nagybetűfüggetlen `wifi:` jelölés.
- **1.2 (béta):** megszűnt a Bash completion parserduplikációja; bevezetésre
  került a `wol --complete` interfész.
- **1.3 (béta):** interfész- és broadcast-felderítés, ismételt WOL-küldés,
  limited-broadcast fallback, explicit etherwake interfész és `--debug` mód.
- **1.4.0:** az első nyilvános kiadásnak szánt verzió. Jelenleg RC tesztelés
  alatt áll; még nem jelent meg végleges kiadásként. Főbb változásai a Clean
  Code refaktorálás, külön shell/AWK modulok, VERSION/RELEASE metaadatok,
  biztonságos frissítés és eltávolítás, legacy 1.0–1.3 felismerés, valamint a
  modern Linux és régi Synology DSM WOL backendek egységes kezelése.


## Szerző és licenc

A WOL Toolkit szerzője **Győző Pajter (pagyo)**.

Copyright (C) 2026 Győző Pajter

A WOL Toolkit a **GNU General Public License v3.0** kizárólagos feltételei
(**GPL-3.0-only**) szerint használható, módosítható és terjeszthető.
A teljes licencszöveg a [LICENSE](LICENSE) fájlban található.
