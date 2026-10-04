# WOL Toolkit – disztribúciós csomag készítése

Ez a dokumentum a `scripts/build-package.sh` feladatát és a WOL Toolkit
kiadási csomagjainál használt verziózási szabályokat rögzíti.

A script WOL Toolkit-specifikus csomagkészítő. Nem általános
release-management eszköz: a programverzió megválasztása továbbra is
fejlesztői döntés.

## 1. Felelősségi határ

Kézzel a `VERSION` fájlban lévő programverziót kezeljük.

A csomagkészítő automatikusan kezeli:

- az RC sorszáma (`rc1`, `rc2`, ...);
- a `RELEASE` értéke, amely az adott csomag készítésének dátuma
  `YYYYMMDD` formátumban;
- a disztribúciós archívum neve és tartalma;
- a `RELEASE` változás Git commitját;
- az elkészült kiadáshoz tartozó helyi Git taget.

A Git push és a GitHub Release publikálása továbbra is külön, kézi kiadási
lépés. A builder hálózati műveletet nem végez.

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
Az RC sorszáma nem része a `VERSION` fájlnak.

Példa egy új funkciókat tartalmazó kiadási ciklusra:

```text
VERSION = 1.4.0

1.4.0-rc1
1.4.0-rc2
1.4.0
```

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

A következő RC számának tartós forrása a hivatalosan létrehozott Git tag.
Például ha a repositoryban már létezik:

```text
v1.4.0-rc1
v1.4.0-rc2
```

akkor a következő hivatalos RC jelöltje:

```text
v1.4.0-rc3
```

A `build-package.sh` sikeres RC build végén létrehozza a hozzá tartozó
helyi Git taget. Ettől az RC-sorszám elfogyasztottnak számít: a következő
RC build már a következő sorszámot választja.

A Git push ettől külön művelet. A helyi tag tehát már a kiadott RC pontos
forrásállapotát jelöli, de a távoli repositorykba csak a fejlesztő tudatos
push műveletével kerül ki.

## 5. RELEASE

A `RELEASE` az adott csomag készítésének dátuma nyolc számjeggyel:

```text
YYYYMMDD
20261004
```

A `build-package.sh` ezt automatikusan az aktuális dátumra írja, de csak a
teljes regressziós tesztkészlet sikeres lefutása után. A VERSION-t ezzel
szemben nem módosítja. Ha a RELEASE ténylegesen megváltozott, a builder
külön Git commitban rögzíti. Ha már ugyanaz a dátum szerepel benne, felesleges
üres commit nem készül.

Ugyanahhoz a VERSION értékhez ezért több csomag is tartozhat:

```text
1.4.0-rc1 r20261004
1.4.0-rc2 r20261006
1.4.0     r20261008
```

## 6. Csomagnevek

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

## 7. A build-package.sh csomagolási feladata

A csomagkészítő:

1. ellenőrzi, hogy Git repositoryban fut és nincs nem commitolt tracked változás;
2. beolvassa a VERSION értékét;
3. meghatározza a választott kiadási állapotot (RC vagy final);
4. RC esetén meghatározza a következő RC-sorszámot;
5. meghatározza az aktuális RELEASE dátumot;
6. lefuttatja a teljes regressziós tesztkészletet;
7. sikeres tesztek után kiírja a RELEASE értékét és összeállítja a staging könyvtárat;
8. beállítja a disztribúció fájljainak jogosultságait;
9. létrehozza a `dist/` könyvtárban a `tar.gz` archívumot;
10. ha a RELEASE megváltozott, Git commitban rögzíti;
11. létrehozza az RC-hez vagy final kiadáshoz tartozó helyi Git taget;
12. eltávolítja az ideiglenes staging könyvtárat.

A builder nem pushol. A futás végén egyértelműen jelzi, hogy a RELEASE
módosult-e és készült-e hozzá commit, valamint kiírja a létrehozott Git taget.
A helyi commit és tag ellenőrizhető marad, és csak ezután kerül kézi push-sal
a távoli repositorykba. A push szándékosan kézi biztonsági lépés: ha a
kiadás ellenőrzésekor hiba derül ki, a release még nem került fel a távoli
repositorykba.

A disztribúció futtatási, telepítési és felhasználói fájlokat tartalmaz.
A fejlesztői könyvtárak, például `.git`, `.idea`, `tests`, `docs` és
`scripts` nem részei a telepíthető archívumnak.

## 8. Interaktív és automatizált használat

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

## 9. Példa teljes életciklusra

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

## 10. Helyi kiadás és publikálás határa

A csomagkészítő feladata egy konzisztens helyi kiadási állapot létrehozása:
tesztelt archívum, RELEASE commit és az azt azonosító Git tag. Az RC tag azt
jelenti, hogy az adott build kiadásra került release candidate-ként és
átadható célrendszeres tesztelésre.

A Git push és a GitHub Release publikálása külön marad. Így a builder nem
végez hálózati műveletet, és nem jöhet létre olyan részleges állapot, hogy a
két beállított push cél közül csak az egyik kapta meg a kiadást.

Ha egy RC hibásnak bizonyul, a meglévő RC taget nem írjuk át. A hibajavítás
után új commitból a következő RC készül, például `rc1` után `rc2`.
