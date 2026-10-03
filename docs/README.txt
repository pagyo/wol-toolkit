WOL TOOLKIT 1.3
===============

Cel
---
Egyszeru Wake-on-LAN parancs DietPi, Linux Mint es regi Synology DSM 5.2+
rendszerekhez.

A fo program POSIX /bin/sh script. Bash csak az opcionalis TAB-kiegesziteshez
szukseges.


1. /etc/hosts FORMATUM
----------------------

A gep MAC-cimei az /etc/hosts sor vegen, a # utani megjegyzesben tarolhatok.

Pelda:

  192.168.1.100  napsugar      # 00:11:32:64:14:99
  192.168.1.101  camera        # wifi: 94:F8:27:5F:5C:E4
  192.168.1.201  piros         # 00:26:B9:0B:DC:66, wifi: 70:1A:04:68:D2:DB

A MAC-ek sorrendje NEM kotott. Ez is ervenyes:

  192.168.1.201  piros         # WIFI : 70:1A:04:68:D2:DB, 00:26:B9:0B:DC:66

A parser szabalyai:

  1. Csak a # utani megjegyzest elemzi.
  2. MAC-cim mintakat keres:

       XX:XX:XX:XX:XX:XX

  3. Minden megtalalt MAC alapertelmezesben Ethernet MAC.
  4. Egy MAC csak akkor Wi-Fi MAC, ha kozvetlenul elotte szerepel a "wifi"
     jeloles es egy kettospont.
  5. A "wifi" kis- es nagybetus irasa tetszoleges:

       wifi:
       WIFI:
       WiFi:
       wIfI:

     mind ugyanazt jelenti.
  6. A wifi szo es a kettospont kozott, valamint a kettospont es a MAC kozott
     tetszoleges szamu space vagy TAB lehet. Peldaul mind ervenyes:

       wifi:AA:BB:CC:DD:EE:FF
       wifi: AA:BB:CC:DD:EE:FF
       wifi   :AA:BB:CC:DD:EE:FF
       WiFi   :    AA:BB:CC:DD:EE:FF

  7. Ha egy megjegyzesben tobb MAC van, a WOL az elso olyan MAC-et hasznalja,
     amely elott nincs wifi: jeloles.

Pelda:

  # wifi: 11:22:33:44:55:66, AA:BB:CC:DD:EE:FF

Ebben:

  11:22:33:44:55:66 = Wi-Fi
  AA:BB:CC:DD:EE:FF = Ethernet, WOL-ra hasznalhato

A vesszo nem kotelezo a parser szamara, de az emberi olvashatosag miatt
erdemes a kulonbozo interfeszeket vesszovel elvalasztani.


2. TELEPITES
------------

Csomagold ki, majd:

  cd wol-toolkit-1.3
  sudo ./install.sh

DietPi / Debian / Linux Mint alatt ajanlott WOL backend:

  sudo apt update
  sudo apt install wakeonlan

Synology DSM 5.2+ alatt a script a kovetkezo programok kozul az elsot hasznalja,
amelyik elerheto:

  wakeonlan
  wakelan
  etherwake

A telepito szandekosan nem futtat automatikusan csomagkezelot, mert a DSM es
a Debian-alapu rendszerek csomagkezelese elter.


3. HASZNALAT
------------

A WOL-ra alkalmas, Ethernet MAC-cimmel rendelkezo gepek listaja:

  wol

Egy gep ebresztese:

  wol napsugar
  wol np900x3c

Mukodes:

  1. gepnev -> IP: getent, majd /etc/hosts fallback;
  2. IP -> aktualis MAC: ip neigh, majd arp -n fallback;
  3. tartos Ethernet MAC: /etc/hosts megjegyzes parser;
  4. ha az aktualis es a tarolt MAC elter, a script NEM kuld WOL-t;
  5. ha neighbour/ARP cache-ben nincs MAC, a tarolt Ethernet MAC-et hasznalja;
  6. a cel IP alapjan, ha lehet, meghatarozza a kimeneti interfeszt;
  7. az interfesz IPv4 broadcast cimet is felderiti;
  8. a magic packetet ketszer kuldi el;
  9. wakeonlan eseten a helyi broadcast mellett tartalekkent a
     255.255.255.255:9 limited broadcastot is hasznalja, ha a ket cim elter;
 10. etherwake eseten, ha ismert, explicit megadja a kimeneti interfeszt.


4. DEBUG MOD
-------------

Reszletes halozati diagnosztika egy ebreszteshez:

  wol --debug napsugar

A normal adatok mellett kiirja a felismert kimeneti interfeszt, broadcast
cimet es a hasznalt WOL backend nevet.

Fontos: a "Magic packet elkuldve" azt jelenti, hogy a kuldo program
sikeresen lefutott. Ez onmagaban nem bizonyitja, hogy a tavoli gep mar
felebredt.


5. BASH COMPLETION
------------------

Ha letezik /etc/bash_completion.d, a telepito felrakja a kiegeszitest.
Uj Bash terminalban peldaul:

  wol nap<TAB>

kiegeszulhet erre:

  wol napsugar

A completion nem tartalmaz kulon MAC-parsert. A gepnev-listat maga a fo
program adja a rejtett `wol --complete` interfeszen keresztul. Emiatt a fo
program es a TAB-kiegeszites biztosan ugyanazt a parser-logikat hasznalja.
Csak olyan hostot ajanl fel, amelynek legalabb egy nem wifi:-vel jelolt
MAC-cime van.

Az aktualis Bash shellben kezzel betoltheto:

  . /etc/bash_completion.d/wol


6. HORDOZHATOSAG
----------------

A fo wol script nem hasznal Bash-specifikus szintaxist.

Alapeszkozok:

  /bin/sh
  awk
  tr
  command

Opcionalis nev- es neighbour-felderitesi eszkozok:

  getent
  ip
  arp

WOL backendek kozul legalabb egy szukseges:

  wakeonlan
  wakelan
  etherwake

A MAC parser POSIX awk elemeket hasznal. Nem igenyel GNU awk-specifikus
capture array-t vagy ignorecase opciot; a kis/nagybetu-fuggetlenseget a
tolower() biztosítja.


7. ELTAVOLITAS
--------------

  sudo ./uninstall.sh

Az eltavolito az /etc/hosts fajlt nem modositja.


8. MAC-ELTERES ELLENORZES
-------------------------

Ha a kernel neighbour/ARP tablajaban levo aktualis MAC nem egyezik az
/etc/hosts-ban feljegyzett Ethernet MAC-cimmel, a program megall es nem kuldi
el a magic packetet.

Ez segit eszrevenni egy elavult vagy hibas IP/MAC hozzarendelest.


9. VALTOZASOK
------------------------------

1.0:
  Az Ethernet MAC-nak a megjegyzes elejen kellett allnia.

1.1:
  A MAC-ek sorrendje tetszoleges.
  Minden MAC Ethernet MAC, kiveve ha kozvetlenul elotte whitespace-tolerans,
  kis/nagybetu-fuggetlen wifi: jeloles all.
  A fo program es a Bash completion ugyanazt a szabalylogikat koveti.


1.2:
  A Bash completion parser-duplikacioja megszunt.
  A completion a `wol --complete` kimenetet hasznalja, amely csak hostneveket
  ad vissza. Ez megszunteti annak lehetoseget, hogy a completion veletlenul
  MAC-cimeket ajanljon fel.


1.3:
  A WOL kuldes cel-IP-t is kap, igy fel tudja deriteni a kimeneti interfeszt.
  Az IPv4 broadcast cim automatikusan meghatarozhato az `ip` paranccsal.
  A magic packet ketszer megy ki a megbizhatosag javitasara.
  wakeonlan eseten a konkret broadcast utan limited-broadcast fallback is van.
  etherwake eseten az interfesz explicit megadhato.
  Uj `wol --debug gepnev` diagnosztikai mod kerult bele.
  A sikeres kuldes es a tenyleges felebredes megfogalmazasa kulonvalik.
