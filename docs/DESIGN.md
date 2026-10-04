# WOL Toolkit – Design

Ez a dokumentum a WOL Toolkit fejlesztési és architekturális döntéseit rögzíti.
A felhasználói dokumentáció a repository gyökerében található `README.md` fájlban van. A még nyitott fejlesztési feladatokat a `docs/TODO.md` tartalmazza.

A dokumentum célja nemcsak annak leírása, hogy hogyan épül fel a program,
hanem annak megőrzése is, hogy az egyes megoldásokat miért választottuk.

## 1. Alapelvek

A fejlesztés során az alábbi elveket tartjuk szem előtt:

- a kód maradjon egyszerű és könnyen olvasható;
- egy felelősség lehetőség szerint egy helyen legyen megvalósítva;
- kerüljük ugyanazon domainlogika több helyen történő implementálását;
- a refaktorálás ne változtassa meg indokolatlanul a program külső viselkedését;
- a POSIX `/bin/sh` kompatibilitást megőrizzük;
- a régi Synology DSM rendszerekkel való kompatibilitást nem áldozzuk fel
  pusztán modernebb shell-megoldások kedvéért;
- a felhasználói felület és a belső implementáció neve különválhat.

A Clean Code elveket iránymutatásként használjuk, nem merev szabályrendszerként.
A cél a program érthetőségének, karbantarthatóságának és tesztelhetőségének
javítása.

## 2. Forrásfájlok elnevezése

A shell forrásfájlok `.sh` kiterjesztést kapnak.

A főprogram forrásfájljának tervezett neve:

```text
bin/wol.sh
```

A felhasználói parancs neve ettől függetlenül továbbra is:

```text
wol
```

A felhasználónak nem szükséges tudnia, hogy a program shell scriptként van
megvalósítva.

## 3. Repository-struktúra

```text
wol-toolkit/
├── bin/
│   └── wol.sh
├── lib/
│   ├── wol.awk
│   └── network.awk
├── bash_completion/
│   └── wol
├── tests/
│   └── ...
├── docs/
│   ├── DESIGN.md
│   └── TODO.md
├── README.md
├── install.sh
├── uninstall.sh
├── VERSION
└── RELEASE
```

A repository és a telepített alkalmazás belső könyvtárszerkezetét lehetőség
szerint azonosan tartjuk.

## 4. Telepítési struktúra

Az alkalmazáshoz tartozó fájlok közös könyvtárba kerülnek:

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

A felhasználói parancs:

```text
/usr/local/bin/wol
```

szimbolikus linkként mutat a tényleges főprogramra:

```text
/usr/local/bin/wol
    -> ../share/wol-toolkit/bin/wol.sh
```

A Bash completion továbbra is a rendszer erre szolgáló helyére kerül:

```text
/etc/bash_completion.d/wol
```

Ennek a felépítésnek az a célja, hogy a `/usr/local/bin` csak a felhasználó
által közvetlenül indítható parancsot tartalmazza, miközben a WOL Toolkit
összetartozó fájljai egy helyen maradnak.

## 5. AWK-kód szervezése

A jelenlegi főprogram több beágyazott AWK-programot tartalmaz.

A refaktorálás során a WOL Toolkit domainlogikájához tartozó AWK-kódot külön
fájlba szervezzük:

```text
lib/wol.awk
```

Elsősorban ide kerül a `/etc/hosts` WOL-specifikus feldolgozása, például:

- a MAC-címek felismerése;
- a `wifi:` jelölés felismerése;
- az Ethernet MAC kiválasztása;
- a hosthoz tartozó WOL-adatok feldolgozása.

A fejlesztői környezet AWK nyelvi támogatása és syntax highlightingja miatt
az érdemi AWK programkódot nem ágyazzuk shell stringekbe. A hosts/WOL
feldolgozás a `wol.awk`, a hálózati rendszerparancsok kimenetének
feldolgozása pedig a `network.awk` modulban található.

A fontos cél az, hogy ugyanaz a WOL-specifikus parserlogika ne legyen több
helyen külön implementálva.

### AWK dokumentációs konvenció

Az AWK függvényekhez JavaDoc-szerű, egységes dokumentációs blokkot használunk,
amikor a függvény működése, paraméterei, lokális változói vagy visszatérési
értéke nem teljesen magától értetődő.

A dokumentáció szükség szerint a következő részeket tartalmazza:

```text
##
# Röviden: mit csinál és miért.
#
# Parameters:
#   ...
#
# Local variables:
#   ...
#
# Returns:
#   ...
#
```

A komment nem ismétli meg soronként a kódot. Elsősorban a szerződést és azokat
a döntéseket magyarázza, amelyek pusztán a megvalósításból nem nyilvánvalók.

POSIX AWK-ban nincs külön `local` kulcsszó. A függvény valódi paramétereit és
a lokális változóként használt további paramétereket a szokásos nagyobb
szóközzel választjuk el, például:

```awk
function line_contains_host_name(expected_host_name,    field_index)
```

Itt az `expected_host_name` bemeneti paraméter, míg a `field_index` a
függvény lokális változója.

## 6. Shell és AWK felelőssége

A shell réteg feladata elsősorban:

- a parancssori interfész kezelése;
- a program vezérlési folyamatának irányítása;
- hálózati rendszerparancsok meghívása;
- a WOL backend kiválasztása és meghívása;
- hibakezelés és felhasználói üzenetek.

Az AWK réteg feladata elsősorban strukturált szöveges adatok, különösen a
hosts-fájl WOL-specifikus tartalmának feldolgozása.

A két réteg közötti interfész mode-alapú. A shell az AWK modul belső
függvényeit nem hívja közvetlenül, hanem a `mode` változóval egy magasabb
szintű műveletet kér:

```sh
awk -v mode=host_ip   -v host_name="$host_name" -f lib/wol.awk "$HOSTS_FILE"
awk -v mode=saved_mac -v host_name="$host_name" -f lib/wol.awk "$HOSTS_FILE"
awk -v mode=list                     -f lib/wol.awk "$HOSTS_FILE"
awk -v mode=complete                 -f lib/wol.awk "$HOSTS_FILE"
```

A jelenleg elfogadott publikus AWK műveletek:

- `host_ip`: a `host_name` paraméterben megadott host IPv4-címét adja vissza;
- `saved_mac`: a `host_name` paraméterben megadott host első Ethernet MAC-címét adja vissza;
- `list`: a WOL-képes gépek formázott listáját adja vissza;
- `complete`: a shell completion számára használható elsődleges hostneveket
  adja vissza.

A `mode` az AWK modul publikus interfészének része, nem egy belső
függvénynév. Így az AWK belső felépítése később módosítható anélkül, hogy a
shell rétegnek ismernie kellene annak belső függvényeit.

## 7. Tesztelési stratégia

A szerkezeti refaktorálás előtt egy kis regressziós/characterization
tesztkészletet készítünk, amely a jelenlegi 1.3-as verzió fontos külső
viselkedését rögzíti.

Ezután:

1. kialakítjuk az új fájl- és telepítési struktúrát;
2. kiszervezzük az AWK domainlogikát;
3. újrafuttatjuk a regressziós teszteket;
4. folytatjuk a Clean Code refaktorálást;
5. az új, elkülönített komponensekhez részletesebb unit teszteket készítünk;
6. külső rendszerparancsoktól függő részekhez integrációs/komponens teszteket
   készítünk;
7. a teljes CLI viselkedést regressziós tesztekkel ellenőrizzük.

A tesztek célja nem a jelenlegi belső programszerkezet konzerválása, hanem a
külső viselkedés védelme és az új komponensek helyes működésének ellenőrzése.

### Közös tesztbelépési pont

A teljes tesztkészlet közös belépési pontja:

```text
tests/run-tests.sh
```

Fejlesztőként, IntelliJ IDEA-ból és később CI-környezetből is ezt a scriptet
használjuk a teljes tesztkészlet futtatására.

A tesztvezérlő minden tesztcsoportot megpróbál lefuttatni akkor is, ha egy
korábbi tesztcsoport hibát jelez. A futás végén összesített eredményt ír ki,
és nem nulla kilépési kódot ad vissza, ha legalább egy tesztcsoport hibás.

A közvetlenül futtatható shell scriptek Git executable (`+x`) jogosultsággal
kerülnek verziókezelésbe. Ez vonatkozik a tesztscriptekre és a közös
`tests/run-tests.sh` tesztvezérlőre is.

A tesztvezérlő maga POSIX `/bin/sh` kompatibilis marad, ugyanúgy, mint a
tesztelt főprogram.

## 8. Már elfogadott refaktorálási irányok

Az audit és refaktorálás eddigi eredménye alapján:

- a főprogram `main()` belépési pontot használ;
- a `send_wol()` backend-specifikus küldése külön függvényekre van bontva;
- a duplikált MAC/hosts parserlogika megszűnt;
- a régi backtick command substitution helyett POSIX-kompatibilis `$(...)`
  szintaxist használunk;
- a Bash completion továbbra is a főprogram `wol --complete` interfészét
  használja, így nem hozunk létre külön completion-parser implementációt.

A további refaktorálásnál továbbra is kis, tesztekkel védett lépésekben haladunk. POSIX `/bin/sh` alatt nincs hordozható `local`, ezért a shell-függvények módosítható változói függvényhez kötött, egyértelmű neveket kapnak, hogy csökkentsük a globális névütközés kockázatát.

## 9. Kompatibilitás

A WOL Toolkit célrendszerei között modern Linux rendszerek mellett régebbi
Synology DSM rendszerek is vannak.

Ezért a főprogram továbbra is:

```text
#!/bin/sh
```

alapú, és a hordozhatóság fontosabb követelmény, mint Bash-specifikus
kényelmi funkciók használata.

Az AWK-kódban ugyanezen okból POSIX AWK megoldásokat részesítünk előnyben.

A `lib/wol.awk` önállóan is futtatható AWK program. Shebang sora:

```text
#!/bin/awk -f
```

Ha `mode` nélkül indítjuk, röviden bemutatja saját célját, felsorolja a
publikus módokat és kiírja azok használatát. A közvetlenül futtatható AWK
programot ugyanúgy Git executable (`+x`) jogosultsággal tartjuk nyilván,
mint a közvetlenül futtatható shell scripteket.

## VERSION és RELEASE

A projekt jelenleg a `VERSION` fájlban tartja a verziószámot.

Későbbi feladatként bevezetünk egy külön, repository gyökerében található
`RELEASE` fájlt is. A `VERSION` és a `RELEASE` szerepét külön kell tartani:
a pontos formátumot, jelentést és a programból történő felhasználást a
bevezetéskor rögzítjük. Az installernek majd a `RELEASE` fájlt is az
alkalmazás saját könyvtárába kell telepítenie a `VERSION` mellé.

Ezt a változtatást a jelenlegi Clean Code refaktorálás után, külön lépésként
vezetjük be, megfelelő tesztekkel.

A `VERSION` és `RELEASE` adatokból egységes programazonosító sort állítunk
össze. A jelenleg javasolt formátum:

```text
WOL Toolkit v1.3 r20261004 - pagyo & ChatGPT
```

A verzió- és release-adatokat nem hardcode-oljuk a shell-kódban. A program a
`VERSION` és `RELEASE` fájlból olvassa be őket. A normál, embernek szánt
programazonosító (logo/banner) formája:

```text
WOL Toolkit v1.3 r20261004 - pagyo & ChatGPT
```

A banner **minden normál `wol` futáskor megjelenik**.

A `wol --version` ezzel szemben stabil, tömör, automatizálható interfész.
Kimenete kizárólag a verzió- és release-azonosító, például:

```text
v1.3 r20261004
```

A `--version` nem ír ki bannert vagy más szöveget, nem végez hálózati
műveletet, és nem dolgozza fel a hosts fájlt.

A `--complete` szintén gépi interfész: kimenete kizárólag a completion
adatokat tartalmazhatja, ezért ott sem jelenik meg banner.

A végleges szövegformátumot a RELEASE-mechanizmus bevezetésekor rögzítjük; a
jelenlegi preferált forma a fenti `pagyo & ChatGPT` változat.

## Telepítés, frissítés és visszafelé kompatibilis eltávolítás

Az installer a telepítés előtt megvizsgálja, hogy van-e már WOL Toolkit telepítve.
A cél az, hogy frissítéskor csak bizonyítottan a WOL Toolkithez tartozó korábbi
telepítést módosítsuk; egy ismeretlen eredetű `wol` programot soha ne töröljünk
automatikusan.

### Aktuális verziómodell

Ha a telepített példány már a `VERSION` + `RELEASE` modellt használja, az
installer kiolvassa mindkét azonosítót, és összehasonlítja a telepítendő csomag
azonosítóival.

- Ha a telepített verzió **magasabb**, mint a telepítendő verzió, az installer
  nem módosít semmit, és egyértelmű üzenetben közli, hogy újabb verzió van
  telepítve.
- Ha a verzió azonos és a telepített release **magasabb vagy egyenlő**, az
  installer nem módosít semmit, és közli, hogy azonos vagy újabb kiadás van
  telepítve.
- Csak akkor indul eltávolítás és újratelepítés, ha a telepítendő
  verzió/release ténylegesen újabb.
- Az összehasonlításnál először a `VERSION`, azonos verzión belül pedig a
  `RELEASE` dönt.

### Régi, VERSION + RELEASE előtti telepítések

A címkézett `v1.0`, `v1.1`, `v1.2` és `v1.3` kiadások telepítőit
történeti forrásként átvizsgáljuk. Minden régi változathoz olyan kellően
egyedi fájl-, tartalom- vagy struktúramintát keresünk, amely alapján
biztonságosan eldönthető, hogy a megtalált telepítés valóban a WOL Toolkit
korábbi változata.

Régi telepítést az installer **csak sikeres azonosítás után** távolíthat el.
Ha a megtalált `wol` fájlról vagy telepítésről nem bizonyítható, hogy a
WOL Toolkithez tartozik, az installer nem módosítja, hanem üzenettel leáll.

Az eltávolítás előtt az installer minden esetben kiírja, hogy milyen
telepítést azonosított és távolít el. Ez az új verziómodell szerinti
telepítésekre és a régi modell szerint azonosított `v1.0`–`v1.3`
változatokra egyaránt vonatkozik.

Az `uninstall.sh` ugyanezeket az azonosítási és biztonsági szabályokat
használja. Ismeretlen eredetű `wol` programot az uninstaller sem töröl.

A címkézett kiadások ellenőrzése alapján a `v1.0`–`v1.3` telepítők
mind közvetlenül a `/usr/local/bin/wol` fájlt és opcionálisan az
`/etc/bash_completion.d/wol` completion fájlt telepítették; saját
`/usr/local/share/wol-toolkit` alkalmazáskönyvtáruk még nem volt.

A legacy telepítéseket nem szöveges mintával, hanem a címkézett kiadások
eredeti `bin/wol` fájljának SHA-256 ellenőrzőösszegével azonosítjuk:

| Verzió | SHA-256 |
| --- | --- |
| v1.0 | `fd91718dc84b6de06350869e020d5f9c0ea32a10ae6d15d6b6968cc082edf7d1` |
| v1.1 | `7a90608a2cab0dde930ec9c0840f51f0265882da8a9f67a5a09f35932b16aa97` |
| v1.2 | `3844a5aa6503d225931829c47ece7eb125f0b28f1858aee02687b5a1d1600bfc` |
| v1.3 | `a18d52a366723eaff300f33bc4e9a6aa8e7cdf901b9fdf8a538ced9fbd7b409d` |

Az ellenőrzőösszeg számításához elsődlegesen `sha256sum` használható,
fallbackként pedig `openssl dgst -sha256`. Ha egyik sem érhető el, legacy
telepítést nem tekintünk biztonságosan azonosítottnak, ezért nem töröljük.

A hash-alapú felismerés szándékosan szigorú: ha egy régi `wol` fájlt kézzel
módosítottak, az ellenőrzőösszeg eltér, ezért az installer és az uninstaller
ismeretlen telepítésként kezeli és érintetlenül hagyja. A telepítési hely
önmagában soha nem jogosít törlésre.

A kompatibilitási felismerést és a frissítési döntéseket tesztekkel rögzítjük:
a történeti telepítési minták, az ismeretlen `wol`, a régebbi
VERSION/RELEASE, az azonos kiadás és az újabb telepített kiadás külön
tesztesetet kap.

