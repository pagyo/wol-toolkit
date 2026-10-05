# WOL Toolkit – TODO

## Tartalomjegyzék

- [Következő kiadás előtt](#következő-kiadás-előtt)
- [GitHub publikálás](#github-publikálás)

Ez a fájl kizárólag a még nyitott fejlesztési feladatokat tartalmazza.
Az elkészült megoldások tartós dokumentációja a `DESIGN.md`, a
`RELEASE.md` vagy a gyökérben található `README.md` fájlba kerül.

## Következő kiadás előtt

- Az `1.4.0` végleges kiadás elkészítése csak a kiadásjelölt célrendszeres
  ellenőrzése után.

## GitHub publikálás

- A GitHub repository nyilvános kiadásra való előkészítése az első végleges
  WOL Toolkit kiadás előtt: README, licenc és telepítési dokumentáció
  ellenőrzése/kiegészítése.
- Külön `scripts/publish-package.sh` készítése a már elkészült és taggelt
  kiadás GitHub-publikálására; a script ne indítsa újra a package buildet.
- GitHub Release automatikus létrehozása a már publikált release taghez.
- A kész `.tar.gz` csomag automatikus feltöltése GitHub Release assetként;
  a csomag ne kerüljön Git commitba.
- A publikáló script legyen biztonságosan újrafuttatható: részleges GitHub
  Release/asset publikáció esetén ugyanazt a taget és archívumot folytassa.
- Az RC kiadások GitHubon pre-release-ként, a végleges verziók normál
  release-ként jelenjenek meg.
- A publikálás hibakezelésének megtervezése úgy, hogy GitHub Release vagy
  asset-feltöltési hiba esetén a már kiadott Git taget soha ne mozgassuk
  vagy használjuk fel újra.
- A repository publicra állítása csak a nyilvános kiadáshoz szükséges
  tartalom és a release-folyamat ellenőrzése után történjen.
