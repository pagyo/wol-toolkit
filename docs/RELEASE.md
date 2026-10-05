# WOL Toolkit – disztribúciós csomag készítése

Ez a dokumentum a `scripts/build-package.sh` feladatát és a WOL Toolkit
kiadási csomagjainál használt verziózási szabályokat rögzíti.

A script WOL Toolkit-specifikus csomagkészítő. Nem általános
release-management eszköz: a programverzió megválasztása továbbra is
fejlesztői döntés.

## 1. Felelősségi határ

Kézzel a repository `VERSION` fájljában lévő alap-programverziót kezeljük.

A csomagkészítő automatikusan kezeli:

- az RC sorszáma (`rc1`, `rc2`, ...), és RC esetén ezt az elkészült
  csomag saját `VERSION` értékéhez fűzi;
- a `RELEASE` értéke, amely az adott csomag készítésének dátuma
  `YYYYMMDD` formátumban;
- a disztribúciós archívum neve és tartalma;
- a `RELEASE` változás Git commitját;
- az elkészült kiadáshoz tartozó helyi Git taget.

A Git push és a GitHub Release publikálása továbbra is külön, kézi kiadási
lépés. A builder távoli módosítást nem végez; a release tagek állapotát
read-only `git ls-remote` lekérdezésekkel ellenőrzi.

## 2. Programverzió: MAJOR.MINOR.PATCH

Az új kiadások verziója három numerikus komponensből áll:

```text
MAJOR.MINOR.PATCH
1.4.0
```

A komponensek jelentése:

- PATCH: kompatibilis hibajavítás. Például `1.4.0 -> 1.4.1`.
- MINOR: új, visszafelé kompatibilis funkció. Például
  `1.4.1 -> 1.5.0`.
- MAJOR: visszafelé nem kompatibilis változtatás. Például
  `1.5.3 -> 2.0.0`.

Magasabb szint növelésekor az alacsonyabb komponensek nullázódnak:

```text
1.4.7 + hibajavítás             -> 1.4.8
1.4.7 + új kompatibilis funkció -> 1.5.0
1.8.6 + inkompatibilis változás -> 2.0.0
```

Nem a módosítás mérete vagy a megváltozott sorok száma dönti el a
verziószintet, hanem a felhasználó számára látható szerződés változása.

A történeti `1.0`–`1.3` verziók neveit utólag nem írjuk át. A
háromkomponensű forma az új verziózási szabály.

## 3. Release candidate és végleges csomag

Az RC ugyanannak a készülő programverziónak egy kiadásra jelölt példánya.
A repositoryban lévő, kézzel kezelt `VERSION` az alapverzió marad. A builder
RC csomag készítésekor csak a staging/csomag `VERSION` fájljában egészíti ki
ezt az automatikusan meghatározott RC-sorszámmal.

Példa egy új funkciókat tartalmazó kiadási ciklusra:

```text
repository VERSION = 1.4.0

RC1 csomag VERSION = 1.4.0-rc1
RC2 csomag VERSION = 1.4.0-rc2
final csomag VERSION = 1.4.0
```

A repository `VERSION` értéke mindhárom build során `1.4.0` marad.

Ha az `1.4.0` stabil kiadása után hibát javítunk, először a `VERSION`
értékét kézzel `1.4.1`-re emeljük. Ezután új RC-sorozat indul:

```text
1.4.1-rc1
1.4.1-rc2
1.4.1
```

RC állapotban új funkciót már nem teszünk a kiadásba. Ha az RC tesztelése
hibát talál, a hibajavítás után ugyanahhoz a VERSION értékhez következő RC
készül.

## 4. RC sorszám

A cél az, hogy az RC sorszámot ne kelljen kézzel nyilvántartani.

A következő RC számának tartós forrása a távoli push repositorykban már
publikált Git tag. A builder az `origin` összes beállított push URL-jét
ellenőrzi. Ha mindegyik távoli repositoryban megtalálható például:

```text
v1.4.0-rc1
v1.4.0-rc2
```

akkor a következő RC `v1.4.0-rc3`.

A csak helyben létező RC tag még nem számít publikált RC-nek, ezért nem
fogyaszt RC-sorszámot. Ha például a helyi `v1.4.0-rc1` még egyik távoli
repositoryban sincs jelen, egy új build ugyanazt az `rc1` sorszámot
használja, és a sikeres build végén lecseréli a korábbi helyi taget.

A távoli repositoryk release-tag állapotának egyeznie kell. Ha egy tag csak
a push célok egy részén található meg, vagy valamelyik repository nem
ellenőrizhető, a builder biztonsági okból leáll. A hibaüzenet kiírja a
helyreállításhoz szükséges kézi `git push` vagy `git ls-remote` parancsot.
A builder ezeket a hálózati módosításokat maga nem hajtja végre.

## 5. RELEASE

A `RELEASE` az adott csomag készítésének dátuma nyolc számjeggyel:

```text
YYYYMMDD
20261004
```

A `build-package.sh` ezt automatikusan az aktuális dátumra írja, de csak a
teljes regressziós tesztkészlet sikeres lefutása után. A repository VERSION
fájlját ezzel szemben nem módosítja; az RC-utótag csak a csomag effektív
VERSION értékébe kerül. Ha a RELEASE ténylegesen megváltozott, a builder
külön Git commitban rögzíti. Ha már ugyanaz a dátum szerepel benne, felesleges
üres commit nem készül.

Ugyanahhoz a VERSION értékhez ezért több csomag is tartozhat:

```text
1.4.0-rc1 r20261004
1.4.0-rc2 r20261006
1.4.0     r20261008
```

## 6. Frissítési sorrend

A telepítő a kiadások frissességét hierarchikusan hasonlítja össze:

1. először a numerikus alapverziót (`MAJOR.MINOR.PATCH`);
2. azonos alapverziónál az RC/final állapotot, ahol
   `rc1 < rc2 < rc3 < ... < final`;
3. a `RELEASE` értékét csak akkor, ha a teljes effektív VERSION azonos.

Például `1.4.0-rc2 r20261004` újabb, mint
`1.4.0-rc1 r20991231`, és `1.4.0 r20261004` újabb, mint bármely
`1.4.0-rcN`. Ugyanakkor két `1.4.0-rc2` csomag között már a RELEASE
dönt.

## 7. Csomagnevek

RC csomag:

```text
wol-toolkit-1.4.0-rc1-r20261004.tar.gz
```

Végleges csomag:

```text
wol-toolkit-1.4.0-r20261008.tar.gz
```

A `final` szó vezérlési állapot, nem része a végleges verzió vagy a
csomag nevének.

A hozzájuk tartozó Git tagek konvenciója:

```text
RC:    v1.4.0-rc1
FINAL: v1.4.0
```

## 8. A build-package.sh csomagolási feladata

A csomagkészítő:

1. ellenőrzi, hogy Git repositoryban fut és nincs nem commitolt tracked változás;
2. read-only lekérdezéssel ellenőrzi, hogy a helyi `HEAD` pontosan megegyezik az összes `origin` push repository `main` ágával; eltérés vagy elérhetetlen repository esetén a build leáll, a `main` automatikus pusholása nem történik;
3. beolvassa a VERSION értékét;
4. meghatározza a választott kiadási állapotot (RC vagy final);
5. ellenőrzi az összes `origin` push repository release-tag állapotát;
6. RC esetén a minden távoli repositoryban publikált tagekből meghatározza a következő RC-sorszámot;
7. meghatározza az aktuális RELEASE dátumot;
8. lefuttatja a teljes regressziós tesztkészletet;
9. sikeres tesztek után kiírja a RELEASE értékét és összeállítja a staging könyvtárat; RC esetén a staging VERSION értéke `<VERSION>-rcN`, final esetén `<VERSION>`;
10. beállítja a disztribúció fájljainak jogosultságait;
11. létrehozza a `dist/` könyvtárban a `tar.gz` archívumot;
12. ha a RELEASE megváltozott, Git commitban rögzíti;
13. szükség esetén lecseréli a még nem publikált helyi release taget;
14. létrehozza az RC-hez vagy final kiadáshoz tartozó helyi Git taget;
15. a sikeres build release tagjét automatikusan publikálja az összes beállított push repositoryba;
16. eltávolítja az ideiglenes staging könyvtárat.

A builder a `main` ágat nem pusholja. A build megkezdésének feltétele,
hogy a kiinduló helyi commit már minden beállított push repository `main`
ágán pontosan ugyanaz legyen. Ezt a builder read-only lekérdezésekkel
ellenőrzi; eltérés esetén megmutatja az érintett repositoryt és leáll, a
`main` szinkronizálását a fejlesztő végzi kézzel.

Sikeres tesztek és csomagkészítés után a builder létrehozza a release taget,
majd ezt a taget automatikusan publikálja minden beállított push repositoryba.
Ettől az RC vagy final kiadás publikáltnak számít.

A disztribúció futtatási, telepítési és felhasználói fájlokat tartalmaz.
A fejlesztői könyvtárak, például `.git`, `.idea`, `tests`, `docs` és
`scripts` nem részei a telepíthető archívumnak.

## 9. Package build folyamatábra

```text
                         PACKAGE BUILD

                    +-------------------+
                    |  Build indítása   |
                    +---------+---------+
                              |
                              v
                    +-------------------+
                    | Tracked tree      |
                    | tiszta?           |
                    +---------+---------+
                              |
                    +---------+---------+
                    |                   |
                  nem                  igen
                    |                   |
                    v                   v
                  STOP        +-------------------+
                              | helyi HEAD ==     |
                              | minden remote     |
                              | main?             |
                              +---------+---------+
                                        |
                              +---------+---------+
                              |                   |
                            nem                  igen
                              |                   |
                              v                   v
                  +-------------------+   +-------------------+
                  | STOP              |   | VERSION + RC/final|
                  | main kézi sync    |   | meghatározása     |
                  +-------------------+   +---------+---------+
                                                  |
                                                  v
                                        +-------------------+
                                        | remote tagek      |
                                        | ellenőrzése       |
                                        +---------+---------+
                                                  |
                                                  v
                                        +-------------------+
                                        | regressziós       |
                                        | tesztek           |
                                        +---------+---------+
                                                  |
                                        +---------+---------+
                                        |                   |
                                      FAIL                 PASS
                                        |                   |
                                        v                   v
                                      STOP        +-------------------+
                                                  | staging + tar.gz  |
                                                  +---------+---------+
                                                            |
                                                            v
                                                  +-------------------+
                                                  | RELEASE commit    |
                                                  | ha szükséges      |
                                                  +---------+---------+
                                                            |
                                                            v
                                                  +-------------------+
                                                  | release tag       |
                                                  | létrehozása       |
                                                  +---------+---------+
                                                            |
                                                            v
                                                  +-------------------+
                                                  | TAG automatikus   |
                                                  | push minden       |
                                                  | push repositoryba |
                                                  +---------+---------+
                                                            |
                                                            v
                                                  +-------------------+
                                                  | RC / final KIADVA |
                                                  +-------------------+

A builder a main ágat NEM pusholja.
```

A kétféle Git-művelet tudatosan különválik: a forrás `main` ágának
szinkronizálása a build előfeltétele és kézi művelet. A sikeresen elkészült
kiadás tagjának publikálása viszont a package build része és automatikus.

## 10. Interaktív és automatizált használat

Normál használatkor nem kell kézzel `rc1`, `rc2` vagy `final` értéket megadni.
A script interaktívan megkérdezi, milyen csomag készüljön:

```text
Milyen csomagot szeretnél készíteni?

1) Release candidate
2) Végleges kiadás
```

RC választásakor a script maga állapítja meg és kijelzi a következő
RC-sorszámot. Mindkét esetben kijelzi a VERSION, RELEASE, a készülő archívum
nevét és a létrehozandó helyi Git taget, majd megerősítést kér. Sikeres build
után a tag automatikusan létrejön; push nem történik.

Tesztekhez és automatizált futtatáshoz a kérdések kihagyhatók:

```sh
sh scripts/build-package.sh --rc
sh scripts/build-package.sh --final
```

Ezek a kapcsolók a kiadási állapotot választják ki; az RC sorszám továbbra is
a Git tagekből származik.

## 11. Példa teljes életciklusra

```text
1.3                 történeti stabil kiadás

VERSION kézzel -> 1.4.0

1.4.0-rc1
1.4.0-rc2
1.4.0               stabil kiadás

hibajavítás:
VERSION kézzel -> 1.4.1

1.4.1-rc1
1.4.1               stabil hibajavító kiadás

új funkciók:
VERSION kézzel -> 1.5.0

1.5.0-rc1
1.5.0-rc2
1.5.0               stabil kiadás

kompatibilitást törő változás:
VERSION kézzel -> 2.0.0

2.0.0-rc1
2.0.0               új major stabil kiadás
```

## 12. Kiadás és publikálás határa

A csomagkészítő feladata egy konzisztens helyi kiadási állapot létrehozása:
tesztelt archívum, RELEASE commit és az azt azonosító Git tag. Az RC tag azt
jelenti, hogy az adott build kiadásra került release candidate-ként és
átadható célrendszeres tesztelésre.

A Git push és a GitHub Release publikálása külön marad. Így a builder nem végez távoli módosítást; csak read-only
`git ls-remote` lekérdezéseket használ, és nem jöhet létre olyan részleges állapot, hogy a
két beállított push cél közül csak az egyik kapta meg a kiadást.

Ha egy RC még egyik távoli push repositoryba sem került fel, helyi
próbakiadásnak számít: javítás után ugyanazzal az RC-számmal újraépíthető,
és a helyi tag lecserélhető. Ha a tag már minden távoli push repositoryban
megtalálható, publikált RC-nek számít, ezért nem írjuk át; a következő build
a következő RC-számot használja. Részleges publikálás esetén a builder
leáll, és konkrét javító push-parancsot ad.
