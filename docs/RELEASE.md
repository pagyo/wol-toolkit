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
- a disztribúciós archívum neve és tartalma.

A Git tag és a GitHub Release létrehozása külön, tudatos kiadási lépés.
Egy elkészített próbacsomag önmagában még nem hivatalos kiadás.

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

Egy helyben elkészített, de el nem fogadott próbacsomag nem fogyaszt el
RC-sorszámot. Emiatt a csomag elkészítése és a Git tag létrehozása két
külön művelet.

## 5. RELEASE

A `RELEASE` az adott csomag készítésének dátuma nyolc számjeggyel:

```text
YYYYMMDD
20261004
```

A `build-package.sh` ezt automatikusan az aktuális dátumra írja, de csak a
teljes regressziós tesztkészlet sikeres lefutása után. A VERSION-t ezzel
szemben nem módosítja.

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

1. beolvassa a VERSION értékét;
2. meghatározza a választott kiadási állapotot (RC vagy final);
3. RC esetén meghatározza a következő RC-sorszámot;
4. az aktuális dátumra állítja a RELEASE értékét;
5. lefuttatja a teljes regressziós tesztkészletet;
6. csak sikeres tesztek után állítja össze a staging könyvtárat;
7. beállítja a disztribúció fájljainak jogosultságait;
8. létrehozza a `dist/` könyvtárban a `tar.gz` archívumot;
9. eltávolítja az ideiglenes staging könyvtárat.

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
nevét és a tervezett Git taget, majd megerősítést kér.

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

## 10. Tudatosan külön kezelt műveletek

A csomagkészítő feladata a reprodukálható, tesztelt disztribúciós archívum
előállítása. A Git tag létrehozása, pusholása és a GitHub Release publikálása
külön kiadási művelet marad.

Ez azért fontos, mert egy elkészített RC csomag a valódi célrendszeren még
megbukhat. Ilyenkor nem akarunk automatikusan hivatalos taget vagy kiadást
létrehozni.
