# WOL Toolkit – TODO

Ez a fájl kizárólag a még nyitott fejlesztési feladatokat tartalmazza.
Az elkészült megoldások tartós dokumentációja a `DESIGN.md`, a
`RELEASE.md` vagy a gyökérben található `README.md` fájlba kerül.

## Következő kiadás előtt

- Az `1.4.0-rc1` elkészítése az új remote-aware RC-sorszámozással,
  automatikus RELEASE commit + helyi Git tag release-folyamattal.
- Az elkészült RC helyi tagjának kézi pusholása a beállított távoli
  repositorykba.
- Az RC kipróbálása lehetőség szerint valódi Synology DSM környezetben is.
- Az `1.4.0` végleges kiadás elkészítése csak a kiadásjelölt célrendszeres
  ellenőrzése után; a final taget is a builder hozza létre, a push kézi.

## GitHub publikálás

- A GitHub repository nyilvános kiadásra való előkészítése az első végleges
  WOL Toolkit kiadás előtt: README, licenc és telepítési dokumentáció
  ellenőrzése/kiegészítése.
- GitHub Release támogatás beépítése a release-folyamatba: a már létrehozott
  release taghez tartozó GitHub Release automatikus létrehozása.
- A kész `.tar.gz` csomag automatikus feltöltése GitHub Release assetként;
  a csomag ne kerüljön Git commitba.
- Az RC kiadások GitHubon pre-release-ként, a végleges verziók normál
  release-ként jelenjenek meg.
- A publikálás hibakezelésének megtervezése úgy, hogy GitHub Release vagy
  asset-feltöltési hiba esetén a már kiadott Git taget soha ne mozgassuk
  vagy használjuk fel újra.
- A repository publicra állítása csak a nyilvános kiadáshoz szükséges
  tartalom és a release-folyamat ellenőrzése után történjen.
