# WOL Toolkit – Design

## Tartalomjegyzék

- [1. Alapelvek](#1-alapelvek)
- [2. Repository- és telepítési struktúra](#2-repository-és-telepítési-struktúra)
- [3. Shell és AWK felelőssége](#3-shell-és-awk-felelőssége)
- [4. POSIX shell konvenciók](#4-posix-shell-konvenciók)
- [5. CLI és gépi interfészek](#5-cli-és-gépi-interfészek)
- [6. WOL-küldés](#6-wol-küldés)
- [7. VERSION és RELEASE](#7-version-és-release)
- [8. Biztonságos telepítés, frissítés és eltávolítás](#8-biztonságos-telepítés-frissítés-és-eltávolítás)
- [9. Tesztelési stratégia](#9-tesztelési-stratégia)
- [10. Kompatibilitási határok](#10-kompatibilitási-határok)
- [11. Dokumentációs szabály](#11-dokumentációs-szabály)
- [12. Release tranzakció](#12-release-tranzakció)
- [13. GitHub publikációs tranzakció](#13-github-publikációs-tranzakció)

Ez a dokumentum a WOL Toolkit jelenlegi architektúráját és a tartós
tervezési döntéseket rögzíti. A felhasználói dokumentáció a repository
gyökerében található `README.md`, a még nyitott fejlesztési feladatokat pedig
a `docs/TODO.md` tartalmazza.

## 1. Alapelvek

- A kód legyen egyszerű, olvasható és tesztelhető.
- Egy felelősség lehetőség szerint egy helyen legyen megvalósítva.
- Ugyanazt a domainlogikát ne implementáljuk több helyen.
- A refaktorálás indokolatlanul ne változtassa meg a külső viselkedést.
- A főprogram maradjon POSIX `/bin/sh` kompatibilis.
- A POSIX hordozhatóság és a régi Synology DSM támogatása fontosabb a
  Bash-specifikus kényelmi megoldásoknál.
- A Clean Code elvek iránymutatások, nem öncélú szabályok.
- A felhasználói interfész és a belső fájlnevek különválhatnak.

## 2. Repository- és telepítési struktúra

A shell forrásfájlok `.sh` kiterjesztést kapnak. A főprogram forrása
`bin/wol.sh`, miközben a felhasználói parancs neve továbbra is `wol`.

```text
wol-toolkit/
├── bin/
│   └── wol.sh
├── lib/
│   ├── wol.awk
│   ├── network.awk
│   └── install-common.sh
├── bash_completion/
│   └── wol
├── tests/
│   ├── fixtures/
│   └── ...
├── docs/
│   ├── DESIGN.md
│   ├── RELEASE.md
│   └── TODO.md
├── README.md
├── install.sh
├── uninstall.sh
├── VERSION
└── RELEASE
```

A telepített alkalmazás fájljai együtt maradnak:

```text
/usr/local/share/wol-toolkit/
├── bin/
│   └── wol.sh
├── lib/
│   ├── wol.awk
│   └── network.awk
├── VERSION
└── RELEASE
```

A felhasználói parancs relatív szimbolikus link:

```text
/usr/local/bin/wol
    -> ../share/wol-toolkit/bin/wol.sh
```

A Bash completion helye `/etc/bash_completion.d/wol`. Az
`install-common.sh` telepítési segédmodul: az installer és az uninstaller
közös felismerési, verzió-összehasonlítási és eltávolítási logikáját
tartalmazza, ezért nem része a futó alkalmazás telepített fájljainak.

## 3. Shell és AWK felelőssége

A shell réteg kezeli a CLI-t, a vezérlési folyamatot, a hálózati
rendszerparancsokat, a WOL backend kiválasztását, a hibakezelést és a
felhasználói üzeneteket.

Az érdemi szövegfeldolgozó logika külön AWK modulokban van, nem shell
stringekbe ágyazva:

- `lib/wol.awk`: a hosts-fájl WOL-specifikus feldolgozása, MAC-felismerés,
  `wifi:` jelölés, Ethernet MAC kiválasztása, hostadatok;
- `lib/network.awk`: hálózati rendszerparancsok strukturált kimenetének
  feldolgozása.

Ez egyszerre szünteti meg a parserduplikációt és teszi az AWK-kódot az IDE
számára önállóan értelmezhetővé.

### A wol.awk publikus interfésze

A shell nem belső AWK függvényeket hív, hanem a `mode` változóval kér
magasabb szintű műveletet:

```sh
awk -v mode=host_ip   -v host_name="$host_name" -f lib/wol.awk "$HOSTS_FILE"
awk -v mode=saved_mac -v host_name="$host_name" -f lib/wol.awk "$HOSTS_FILE"
awk -v mode=list                     -f lib/wol.awk "$HOSTS_FILE"
awk -v mode=complete                 -f lib/wol.awk "$HOSTS_FILE"
```

A publikus módok:

- `host_ip`: a host IPv4-címe;
- `saved_mac`: a host első használható Ethernet MAC-címe;
- `list`: a WOL-képes gépek formázott listája;
- `complete`: a shell completion számára használható hostnevek.

A `mode` az AWK modul stabil interfésze; a belső függvénystruktúra ettől
függetlenül refaktorálható.

### AWK dokumentációs konvenció

A nem magától értetődő AWK függvények JavaDoc-szerű dokumentációs blokkot
kapnak, amely a szerződést, paramétereket, lokális változókat és szükség
szerint a visszatérési értéket dokumentálja, nem a kód sorait ismétli.

POSIX AWK-ban nincs `local` kulcsszó. A valódi paramétereket és a lokális
változóként használt további paramétereket nagyobb szóköz választja el:

```awk
function line_contains_host_name(expected_host_name,    field_index)
```

## 4. POSIX shell konvenciók

A főprogram és a tesztvezérlés POSIX `/bin/sh` kompatibilis. Nem építünk
Bash-specifikus nyelvi elemekre.

POSIX `sh` alatt nincs hordozható `local`, ezért a függvények módosítható
változói függvényhez kötött, egyértelmű neveket kapnak. A command substitution
formája `$(...)`, nem a régi backtick szintaxis.

A telepített `wol` szimbolikus linken keresztül indul. A főprogram ezért
feloldja a saját indítási útvonalát, hogy a mellette lévő `lib` modulokat és
metaadatokat a tényleges alkalmazáskönyvtárból találja meg.

## 5. CLI és gépi interfészek

A normál, embernek szánt futás bannerrel indul:

```text
WOL Toolkit v1.4.0 r20261004 - pagyo & ChatGPT
```

A verzió- és release-adatok nem a shell-kódban vannak hardcode-olva, hanem a
`VERSION` és `RELEASE` fájlból származnak. A főprogram ezeket POSIX shell
beépített `read` művelettel olvassa, ezért a verziókezelés nem vezet be
külön `cat` vagy más külső parancsfüggőséget.

A `wol --version` stabil, tömör gépi interfész. Kimenete kizárólag:

```text
v1.4.0 r20261004
```

Nem ír ki bannert, nem dolgozza fel a hosts fájlt és nem végez hálózati
műveletet.

A `wol --complete` szintén gépi interfész: csak completion-adatot írhat ki,
banner nélkül. A Bash completion ezt használja, így nincs külön
completion-parser.

## 6. WOL-küldés

A főprogram `main()` belépési pontot használ. A host felébresztésének
magasabb szintű folyamata és a backend-specifikus küldés külön felelősség.

A backend prioritása:

```text
wakeonlan -> etherwake -> ether-wake -> wakelan
```

A `wakeonlan` UDP broadcastot használ; a program a felismert helyi
broadcast címre ismételten küld, és szükség esetén
`255.255.255.255:9` limited-broadcast fallbacket is használ.

Az `etherwake` és `ether-wake` esetén a felismert hálózati interfész explicit
átadható. Az `ether-wake` támogatása a régi Synology DSM 5.2 BusyBox
appletjét is lefedi. A `wakelan` további fallback.

A backendek viselkedését fake parancsokkal izolált integrációs tesztek védik,
így a tesztek nem küldenek valódi magic packetet.

## 7. VERSION és RELEASE

A repository `VERSION` fájlja a kézzel kezelt célverziót tartalmazza,
például `1.4.0`. A kiadási csomag effektív VERSION értéke RC esetén
`MAJOR.MINOR.PATCH-rcN` (például `1.4.0-rc2`), final esetén pedig a
repository alapverziója marad. A repository VERSION fájlját az RC build nem
módosítja.

A `RELEASE` az adott kiadás nyolc számjegyű release-azonosítója, jelenleg
dátumformátumban, például `20261004`.

A telepítő mind a csomag, mind a már telepített példány metaadatait validálja.
Az aktuális csomagverzió három numerikus komponensből és opcionális
`-rcN` utótagból áll. A történeti numerikus pontozott verziók felismerése
megmarad a kompatibilis frissítéshez. A RELEASE pontosan nyolc számjegy.

Frissítési döntéskor először a numerikus alapverzió számít. Azonos
alapverzión belül `rc1 < rc2 < ... < final`. A RELEASE csak akkor dönt,
ha a teljes effektív VERSION azonos. Emiatt sem egy nagyobb RELEASE nem
írhat felül egy újabb RC-t, sem egy RC nem írhat felül ugyanazon alapverzió
final kiadását.

## 8. Biztonságos telepítés, frissítés és eltávolítás

Az alapelv: automatikusan csak olyan korábbi telepítést módosítunk vagy
törlünk, amelyet biztonságosan WOL Toolkitként azonosítottunk. Ismeretlen
eredetű `wol` programot az installer és az uninstaller is érintetlenül hagy.

Az aktuális VERSION + RELEASE modellnél a metaadat önmagában nem bizonyít
tulajdonjogot. Saját telepítésnek csak akkor tekintjük, ha a VERSION és RELEASE
érvényes, az alkalmazáskönyvtárban megtalálható a főprogram és mindkét AWK
modul, továbbá a felhasználói `wol` parancs pontosan a várt relatív
`../share/wol-toolkit/bin/wol.sh` symlink.

Az azonos vagy újabb, így azonosított telepített kiadás no-op. Régebbi,
azonosított kiadás eltávolítható és az új csomag telepíthető. Sérült vagy
hiányzó metaadat, hiányos alkalmazásstruktúra vagy eltérő symlink ismeretlen
telepítésnek számít, ezért automatikusan nem törölhető.

### Legacy v1.0–v1.3 béta telepítések felismerése

A történeti v1.0–v1.3 változatok belső fejlesztési/béta verziók voltak, nem
nyilvános kiadások. Korábbi helyi telepítéseik közvetlenül a
`/usr/local/bin/wol` fájlt és opcionálisan az
`/etc/bash_completion.d/wol` fájlt telepítették. Saját
`/usr/local/share/wol-toolkit` könyvtáruk nem volt.

A legacy főprogramot a történeti tagben rögzített `bin/wol` fájl pontos SHA-256
ellenőrzőösszegével azonosítjuk:

| Verzió | SHA-256 |
| --- | --- |
| v1.0 | `fd91718dc84b6de06350869e020d5f9c0ea32a10ae6d15d6b6968cc082edf7d1` |
| v1.1 | `7a90608a2cab0dde930ec9c0840f51f0265882da8a9f67a5a09f35932b16aa97` |
| v1.2 | `3844a5aa6503d225931829c47ece7eb125f0b28f1858aee02687b5a1d1600bfc` |
| v1.3 | `a18d52a366723eaff300f33bc4e9a6aa8e7cdf901b9fdf8a538ced9fbd7b409d` |

Elsődleges hash-eszköz a `sha256sum`, fallback az
`openssl dgst -sha256`. Ha egyik sem érhető el, a legacy fájl nem
azonosítható biztonságosan és nem törölhető. A kézzel módosított legacy fájl
hash-e eltér, ezért szintén ismeretlenként marad érintetlen.

A történeti tagek eredeti főprogramjai teszt-fixture-ként is szerepelnek, így
a legacy upgrade és uninstall nem csak mesterséges hash-értékekkel van
tesztelve. Külön regressziós teszt védi azt is, hogy egy kézzel módosított
legacy fájl, illetve a hash-számítás elérhetetlensége ne vezethessen
azonosításhoz vagy automatikus törléshez.

## 9. Tesztelési stratégia

A refaktorálást characterization/regressziós tesztekkel védjük. A tesztek
célja a külső szerződések és az elkülönített komponensek viselkedésének
védelme, nem a belső implementáció konzerválása.

A közös belépési pont:

```text
tests/run-tests.sh
```

A runner minden tesztcsoportot megpróbál lefuttatni, majd összesített
eredményt és megfelelő kilépési kódot ad.

A tesztkészlet külön ellenőrzi többek között:

- a CLI külső viselkedését;
- a hosts/WOL AWK interfészt;
- a hálózati AWK feldolgozást;
- a MAC-választást és MAC-eltérés kezelését;
- a WOL backendek küldési szerződését fake parancsokkal;
- a telepítést, eltávolítást és symlinkes futást;
- a VERSION/RELEASE frissítési döntéseket;
- a legacy v1.0–v1.3 felismerést és frissítést;
- a release-csomag felépítését, az automatikus RC-sorszámozást, a final ágat,
  a RELEASE dátumkezelését, a RELEASE commit és helyi Git tag létrehozását,
  a tiszta tracked working tree követelményét és a végleges Git tag utáni tiltást.

A közvetlenül futtatható scripteket Git executable (`+x`) jogosultsággal
tartjuk nyilván. A runner maga is POSIX `/bin/sh` kompatibilis.

## 10. Kompatibilitási határok

A célrendszerek modern Linux rendszerek és régebbi Synology DSM rendszerek.
Ezért POSIX shell és POSIX AWK megoldásokat használunk, és nem támaszkodunk
GNU AWK-specifikus capture arrayre vagy `IGNORECASE`-re.

A `lib/wol.awk` önállóan is futtatható AWK program
`#!/bin/awk -f` shebanggel. `mode` nélkül rövid súgót és a publikus módokat
írja ki.

A hordozhatósági kompromisszumokat tudatosan kezeljük: ahol POSIX-on kívüli
rendszereszközre van szükség, ott azt a támogatott célrendszereken való
elérhetőség alapján választjuk, és lehetőség szerint fallbacket biztosítunk.

## 11. Dokumentációs szabály

A `README.md` a felhasználónak szól: telepítés, használat és külső
viselkedés.

A `DESIGN.md` csak a jelenlegi architektúrát és a tartós tervezési
döntéseket tartalmazza. A jövőbeli munkát nem „tervezett” fejezetekben
halmozzuk benne.

A `RELEASE.md` a WOL Toolkit-specifikus verziózási és disztribúciós
csomagkészítési folyamat tartós dokumentációja.

A `TODO.md` kizárólag a még nyitott feladatok listája. Ha egy feladat
elkészül, kivesszük a TODO-ból; ha a megoldás tartósan fontos, az eredményét a
DESIGN, RELEASE vagy README dokumentálja.

## 12. Release tranzakció

Az 1.4.0 az első nyilvános kiadásnak szánt verzió; a korábbi 1.0–1.3
változatok belső béta előzmények.

A `scripts/build-package.sh` csak nem commitolt tracked változások nélküli
repositoryból indulhat. A build előtt read-only lekérdezéssel ellenőrzi, hogy
a helyi `HEAD` pontosan megegyezik az `origin` minden beállított push
repositoryjának `main` ágával. A builder a `main` ágat nem pusholja;
eltérés vagy elérhetetlen repository esetén leáll, és a forrás
szinkronizálása kézi művelet marad.

A tesztek és az archívum sikeres elkészülése után a builder szükség esetén
külön commitban rögzíti a megváltozott `RELEASE` fájlt, majd az aktuális
`HEAD`-re létrehozza a kiadást azonosító taget
(`v<VERSION>-rcN` vagy `v<VERSION>`). Ha a RELEASE dátuma már megegyezik
az aktuális nappal, üres commit nem készül.

A sikeres release taget a builder automatikusan publikálja az `origin`
összes push URL-jére. Ettől az RC vagy final kiadás publikáltnak számít.
A már minden push célon publikált RC tag nem írható át; a következő build a
következő RC-számot használja.

A push célok tagállapotának teljesen egyeznie kell, beleértve a tag által
jelölt objektumot is. Ha egy tag push csak részben sikerül, a következő build
felismeri az inkonzisztens állapotot, leáll, és konkrét javító Git-parancsot
ad a hiányzó repositoryhoz. Elérhetetlen remote esetén szintén biztonságosan
leáll, és nem következtet a távoli állapotra.


## 13. GitHub publikációs tranzakció

A disztribúciós csomag elkészítése és a GitHubon való közzététele két külön
tranzakció. A `scripts/build-package.sh` felelőssége a tesztelt csomag
elkészítése, a VERSION/RELEASE release-identitás rögzítése, a release tag
létrehozása és a tag automatikus publikálása az `origin` összes beállított
push repositoryjába.

A GitHub Release létrehozása, valamint a kész `.tar.gz` archívum és a
`.release` manifest release assetként való feltöltése a külön
`scripts/publish-package.sh` feladata. A publikáló script kizárólag már
elkészült kiadást publikálhat: nem módosíthatja
a VERSION vagy RELEASE metaadatot, nem készíthet release commitot vagy új
release taget, és meglévő taget nem mozgathat vagy írhat felül.

A publikáció újrafuttatható művelet. Ha a GitHub Release létrehozása vagy az
asset feltöltése félbeszakad, ugyanannak a már kiadott tagnek és csomagnak a
publikációját kell folytatni vagy helyreállítani. Emiatt publikációs hiba után
nem futtatjuk újra a `build-package.sh` scriptet: egy új package build RC
esetén új RC-sorszámot jelenthet, final után pedig a végleges tag miatt eleve
tiltott.

Az RC csomag GitHubon pre-release, a final csomag normál release. A publisher
az assetek sikeres feltöltése és digest-ellenőrzése után eltávolítja a
megtartási szabály szerint felülírt GitHub Release-eket, de Git taget soha nem
töröl. RC publikálás csak ugyanazon alapverzió régebbi RC Release-eit érinti;
final publikálás ugyanazon MAJOR.MINOR ág korábbi finaljait és a jelenlegi
vagy korábbi patch-ek RC-it takaríthatja. Újabb patch, más MINOR vagy más
MAJOR Release-e érintetlen marad.

A build és publikáció által közösen használt, mellékhatásmentes
release-segédfüggvények külön közös shell modulba emelhetők, de a két
tranzakció felelőssége ettől függetlenül külön marad.
