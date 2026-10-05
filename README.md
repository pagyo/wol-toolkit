# WOL Toolkit

## Tartalomjegyzék

- [/etc/hosts formátum](#etchosts-formátum)
- [Telepítés](#telepítés)
- [Használat](#használat)
- [Bash completion](#bash-completion)
- [Hordozhatóság](#hordozhatóság)
- [Kiadási csomag készítése](#kiadási-csomag-készítése)
- [Eltávolítás](#eltávolítás)
- [Verziótörténet](#verziótörténet)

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
192.168.1.100  napsugar  # 00:11:32:64:14:99
192.168.1.101  camera    # wifi: 94:F8:27:5F:5C:E4
192.168.1.201  piros     # 00:26:B9:0B:DC:66, wifi: 70:1A:04:68:D2:DB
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
wol napsugar
wol --debug napsugar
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

## Kiadási csomag készítése

A kiadási csomagot az IDEA `Build release package` Run Configurationjével
vagy a repository gyökeréből lehet elkészíteni:

```sh
sh scripts/build-package.sh
```

A script interaktívan megkérdezi, hogy release candidate (RC) vagy végleges
kiadás készül. Az RC sorszámát a jelenlegi VERSION-hoz tartozó Git tagekből
határozza meg, a RELEASE értékét pedig a csomag készítésének dátumára állítja.
A repository alap-VERSION-jét a fejlesztő kezeli kézzel; RC buildnél a builder
csak a csomagba kerülő VERSION-t egészíti ki automatikusan `-rcN` utótaggal.

A sikeresen elkészült csomag GitHub Release-ként külön lépésben publikálható:

```sh
sh scripts/publish-package.sh
```

A publisher a `dist/` könyvtár validált `.release` manifestjeiből választ,
ellenőrzi a release taget és az archívum SHA-256 értékét, majd a `.tar.gz`
csomagot és a `.release` manifestet tölti fel. RC esetén GitHub pre-release,
final esetén normál Release készül. A felülírt GitHub Release-eket a
megtartási szabály szerint eltávolítja, a történeti Git tageket azonban
érintetlenül hagyja.

A részletes verziózási, kiadási és GitHub-publikálási szabályokat a
[docs/RELEASE.md](docs/RELEASE.md) dokumentálja.

A csomag csak a futtatáshoz, telepítéshez és felhasználói dokumentációhoz
szükséges fájlokat tartalmazza; a `.git`, `.idea`, `tests`, `docs` és
`scripts` fejlesztői könyvtárak nem kerülnek bele.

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
