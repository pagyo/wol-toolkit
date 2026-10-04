# WOL Toolkit – TODO

Ez a fájl kizárólag a még nyitott fejlesztési feladatokat tartalmazza.
Az elkészült megoldások tartós dokumentációja a `DESIGN.md`-be vagy a
gyökérben található `README.md`-be kerül.

## Következő kiadás előtt

- Az aktuális telepítési modell azonosításának további szigorítása: csak olyan
  `VERSION` + `RELEASE` struktúrát szabad saját telepítésként eltávolítani,
  amelyről a könyvtár- és symlinkstruktúra alapján is bizonyítható, hogy a
  WOL Toolkithez tartozik.
- Az installer/uninstaller további szélső eseteinek tesztelése, beleértve a
  hiányzó hash-eszközt és a módosított legacy fájlt.
- A `bin/wol.sh` verzióadat-beolvasásának ellenőrzése: ne vezessen be
  felesleges külső parancsfüggőséget a szűkített PATH-tal futó tesztekbe.
- Teljes Clean Code audit a refaktorálás után.
- A teljes regressziós tesztkészlet futtatása Linux Mint alatt, majd lehetőség
  szerint valódi Synology DSM környezetben is.
- A következő kiadás előtt a `VERSION` emelése 1.4-re és a `RELEASE`
  véglegesítése.
- Az 1.4 kiadás/tag elkészítése csak a teljes tesztkészlet sikeres futása után.
