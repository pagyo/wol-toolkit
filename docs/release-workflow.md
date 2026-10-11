# WOL Toolkit – RC build és publikáció

## Cél

Új RC csak akkor készül, ha a kiadásba kerülő, Gitben követett tartalom megváltozott az utolsó RC óta. Az RC-sorszám, a build dátuma és a release-commit metaadatai nem számítanak önmagukban változásnak.

## Kiadási forrás

A csomag a Git HEAD állapotából, `git archive` segítségével épül. Automatikusan bekerülnek az új, commitolt fájlok a `bin/`, `lib/` és `bash_completion/` könyvtárakból, valamint az `install.sh`, `uninstall.sh`, `README.md` és `LICENSE`. A `VERSION` és `RELEASE` a csomagban generált metaadat. A `tests/`, `scripts/`, `docs/`, `.idea/`, `dist/` nem kerül a csomagba.

A build ellenőrzi a követett munkakönyvtár tisztaságát és a kijelölt csomagforrások között a követetlen fájlokat. A helyi HEAD-nek egyeznie kell az összes origin push URL `main` ágával; a tageknek is egyezniük kell.

## RC változásvizsgálat

A legmagasabb korábbi RC tag és a HEAD között a csomagforrások Git-diffje dönt. Ez felismeri az új/törölt fájlokat, tartalmi és Gitben követett futtatási mód változását. Ha nincs eltérés, a builder sikeresen kilép **új sorszám, archívum, manifest, commit és tag nélkül**. Ha a korábbi RC tag helyben hiányzik vagy nem őse a HEAD-nek, a build hibával megáll.

A változásvizsgálat jelenleg a *Gitben tárolt* csomagforrásokat ellenőrzi, nem az előző, GitHubról letöltött archívum teljes byte-szintű tartalmát. A `git archive`-alapú csomagolás és a figyelt útvonalak azonosak; a generált metaadatok nem váltanak ki új RC-t.

## Release-commit és távoli állapot

Sikeres tesztek és archívum-előállítás után a builder frissíti a `RELEASE` dátumot és a `RELEASE_TAG` fájlt, majd `release: vX.Y.Z-rcN` commitot és az erre mutató tag-et készít. A commitot először minden origin push URL `main` ágára, majd a tag-et mindegyikre feltölti. A részleges push nem tranzakció: hibánál az állapotot kézzel kell egyeztetni, és az újabb buildet a HEAD/tag szinkronellenőrzés blokkolja.

## GitHub Releases

A `publish-package.sh` külön művelet. Ellenőrzi a manifestet, SHA-256-ot, a helyi és távoli tag-eket, majd a GitHub Release assetjeit. Sikeres feltöltés és mindkét asset SHA-256 ellenőrzése után a publisher törli az összes többi GitHub Release-bejegyzést, hogy csak az aktuális kiadás maradjon. A régi Git-tagek és commitok megmaradnak. Sikertelen feltöltéskor nincs törlés. **A build jelenleg nem kérdezi le közvetlenül a GitHub Releases publikációs állapotát**: ez a publisher feladata.

## Tesztek

A `tests/test-package.sh` izolált Git repositorykkal teszteli a HEAD-egyezést, az új RC nélküli kilépést, az új commitolt `lib/` fájl becsomagolását, a release-commitot és a részleges tag push hibáját. A `tests/test-publish-package.sh` ál-`gh` paranccsal ellenőrzi a publikálást, asseteket és a sikeres publikáció utáni korábbi Release-ek törlését és a hibás publikáció esetén a régi kiadás megőrzését.

Futtatás:

```sh
sh tests/test-package.sh
sh tests/test-publish-package.sh
sh tests/run-tests.sh
```

## Nyitott kockázatok

A GitHub Release tényleges állapotának build előtti összehangolása, a félbeszakadt két-távoli push automatikus helyreállítása és az archívumok byte-szintű összevetése még további fejlesztést igényel. A kiadási ág változtatásait a tesztek helyi futtatása és ellenőrzése előtt ne egyesítsük a `main` ággal.
